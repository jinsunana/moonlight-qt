#include "jindambridge.h"
#include "jindamclip.h"

#include "backend/computermanager.h"
#include "backend/nvcomputer.h"
#include "backend/nvaddress.h"
#include "cli/pair.h"
#include "cli/startstream.h"
#include "settings/streamingpreferences.h"

#include <QSettings>
#include <QWriteLocker>
#include <QRandomGenerator>
#include <QSysInfo>
#include <QCoreApplication>
#include <QProcess>
#include <QProcessEnvironment>

// 진담컴 관리 서버 (손님 로그인·PC 목록·미리보기·페어링 요청)
#define JINDAM_SERVER "https://pc.jindam.shop"

QString JindamBridge::s_StreamTitle;

JindamBridge::JindamBridge(QObject* parent)
    : QObject(parent)
{
}

QString JindamBridge::serverUrl() const
{
    return QStringLiteral(JINDAM_SERVER);
}

QString JindamBridge::appTitle() const
{
    return QStringLiteral("진담컴 원격");
}

QString JindamBridge::load(const QString& key) const
{
    QSettings s;
    return s.value("jindam/" + key).toString();
}

void JindamBridge::save(const QString& key, const QString& value)
{
    QSettings s;
    if (value.isEmpty()) {
        s.remove("jindam/" + key);
    }
    else {
        s.setValue("jindam/" + key, value);
    }
}

QString JindamBridge::generatePin() const
{
    return QString::number(QRandomGenerator::global()->bounded(10000)).rightJustified(4, '0');
}

int JindamBridge::pairState(QObject* computerManager, const QString& host) const
{
    ComputerManager* cm = qobject_cast<ComputerManager*>(computerManager);
    if (cm == nullptr) {
        return -1;
    }

    const QString want = host.toLower();
    const auto computers = cm->getComputers();
    for (NvComputer* c : computers) {
        const auto addrs = c->uniqueAddresses();
        for (const NvAddress& a : addrs) {
            if (a.address().toLower() == want || a.toString().toLower() == want) {
                return c->pairState == NvComputer::PS_PAIRED ? 1 : 0;
            }
        }
    }
    return -1;
}

void JindamBridge::markPaired(QObject* computerManager, const QString& host)
{
    ComputerManager* cm = qobject_cast<ComputerManager*>(computerManager);
    if (cm == nullptr) {
        return;
    }

    const QString want = host.toLower();
    const auto computers = cm->getComputers();
    for (NvComputer* c : computers) {
        const auto addrs = c->uniqueAddresses();
        for (const NvAddress& a : addrs) {
            if (a.address().toLower() == want || a.toString().toLower() == want) {
                QWriteLocker locker(&c->lock);
                c->pairState = NvComputer::PS_PAIRED;
                return;
            }
        }
    }
}

QObject* JindamBridge::createPairLauncher(const QString& host, const QString& pin)
{
    return new CliPair::Launcher(host, pin, this);
}

QObject* JindamBridge::createStreamLauncher(const QString& host, const QString& app)
{
    return new CliStartStream::Launcher(host, app, StreamingPreferences::get(), this);
}

void JindamBridge::dispose(QObject* obj)
{
    if (obj != nullptr) {
        obj->deleteLater();
    }
}

void JindamBridge::setStreamTitle(const QString& title)
{
    s_StreamTitle = title;
}

QString JindamBridge::streamTitle()
{
    if (s_StreamTitle.isEmpty()) {
        // 새 창으로 띄운 원격은 부모 프로그램이 넘겨준 PC 이름을 씀
        return qEnvironmentVariable("JINDAM_STREAM_TITLE");
    }
    return s_StreamTitle;
}

JindamClip* JindamBridge::clip()
{
    if (!m_Clip) m_Clip = new JindamClip(serverUrl(), this);
    return m_Clip;
}

void JindamBridge::startClip(int pcId, const QString& token)
{
    clip()->add(pcId, token, 0);
}

bool JindamBridge::launchStreamWindow(const QString& host, const QString& app, const QString& title, int pcId, const QString& token)
{
    QProcess proc;
    proc.setProgram(QCoreApplication::applicationFilePath());
    proc.setArguments({ QStringLiteral("stream"), host, app });
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert(QStringLiteral("JINDAM_STREAM_TITLE"), title);
    proc.setProcessEnvironment(env);
    qint64 pid = 0;
    if (!proc.startDetached(&pid)) return false;
    if (pcId > 0 && !token.isEmpty()) clip()->add(pcId, token, pid);
    return true;
}

QString JindamBridge::deviceName() const
{
    QString n = QSysInfo::machineHostName();
    return n.isEmpty() ? QStringLiteral("PC") : n;
}
