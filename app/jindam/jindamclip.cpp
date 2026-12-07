#include "jindamclip.h"

#include <QClipboard>
#include <QGuiApplication>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QTimer>
#include <QUrl>

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <signal.h>
#endif

static const int kMaxChars = 200000;

JindamClip::JindamClip(const QString& server, QObject* parent)
    : QObject(parent),
      m_Server(server),
      m_Net(new QNetworkAccessManager(this))
{
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, &JindamClip::onLocalChanged);
    QTimer* t = new QTimer(this);
    connect(t, &QTimer::timeout, this, &JindamClip::checkAlive);
    t->start(5000);
}

bool JindamClip::alive(qint64 pid)
{
    if (pid <= 0) return true;
#ifdef Q_OS_WIN
    HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, (DWORD)pid);
    if (!h) return false;
    DWORD code = 0;
    bool ok = GetExitCodeProcess(h, &code) && code == STILL_ACTIVE;
    CloseHandle(h);
    return ok;
#else
    return kill((pid_t)pid, 0) == 0;
#endif
}

void JindamClip::add(int pcId, const QString& token, qint64 pid)
{
    if (pcId <= 0 || token.isEmpty()) return;
    bool isNew = !m_Links.contains(pcId);
    Link& l = m_Links[pcId];
    l.token = token;
    l.pid = pid;
    if (isNew) poll(pcId);
    // 접속 전에 복사해 둔 글도 바로 붙여넣을 수 있게 지금 클립보드를 보냄
    QString cur = QGuiApplication::clipboard()->text();
    if (!cur.isEmpty() && cur.size() <= kMaxChars) send(pcId, cur);
}

void JindamClip::checkAlive()
{
    for (auto it = m_Links.begin(); it != m_Links.end();) {
        if (!alive(it->pid)) {
            if (it->wait) { QNetworkReply* r = it->wait; it->wait = nullptr; r->abort(); }
            it = m_Links.erase(it);
        } else {
            ++it;
        }
    }
}

void JindamClip::poll(int pcId)
{
    auto it = m_Links.find(pcId);
    if (it == m_Links.end() || it->wait) return;
    QNetworkRequest req(QUrl(QStringLiteral("%1/api/client/clip/%2/wait?since=%3").arg(m_Server).arg(pcId).arg(it->since)));
    req.setRawHeader("Authorization", "Bearer " + it->token.toUtf8());
    req.setTransferTimeout(40000);
    QNetworkReply* r = m_Net->get(req);
    it->wait = r;
    connect(r, &QNetworkReply::finished, this, [this, pcId, r]() {
        r->deleteLater();
        auto it = m_Links.find(pcId);
        if (it == m_Links.end() || it->wait != r) return; // 원격 창이 닫혀서 멈춤
        it->wait = nullptr;
        int code = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (r->error() != QNetworkReply::NoError || code != 200) {
            // 로그인 풀림·권한 없음이면 멈추고, 그 밖의 문제는 잠시 뒤 다시
            if (code == 401 || code == 403 || code == 404) { m_Links.erase(it); return; }
            it->fails++;
            QTimer::singleShot(qMin(30000, 3000 * it->fails), this, [this, pcId]() { poll(pcId); });
            return;
        }
        it->fails = 0;
        bool okSeq = false;
        qint64 seq = r->rawHeader("X-Seq").toLongLong(&okSeq);
        if (okSeq) it->since = seq;
        if (r->rawHeader("X-Has") == "1") {
            QString text = QString::fromUtf8(r->readAll());
            if (!text.isEmpty() && text != QGuiApplication::clipboard()->text()) {
                m_LastRemote = text;
                m_LastSent.clear();
                QGuiApplication::clipboard()->setText(text);
            }
        }
        poll(pcId);
    });
}

void JindamClip::send(int pcId, const QString& text)
{
    auto it = m_Links.find(pcId);
    if (it == m_Links.end()) return;
    QNetworkRequest req(QUrl(QStringLiteral("%1/api/client/clip/%2").arg(m_Server).arg(pcId)));
    req.setRawHeader("Authorization", "Bearer " + it->token.toUtf8());
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("text/plain; charset=utf-8"));
    req.setTransferTimeout(15000);
    QNetworkReply* r = m_Net->post(req, text.toUtf8());
    connect(r, &QNetworkReply::finished, r, &QObject::deleteLater);
}

void JindamClip::onLocalChanged()
{
    if (m_Links.isEmpty()) return;
    QString text = QGuiApplication::clipboard()->text();
    if (text.isEmpty() || text.size() > kMaxChars) return;
    if (text == m_LastRemote) return; // 원격에서 받은 글을 방금 넣은 것
    if (text == m_LastSent) return;
    m_LastSent = text;
    m_LastRemote.clear();
    for (auto it = m_Links.begin(); it != m_Links.end(); ++it) send(it.key(), text);
}
