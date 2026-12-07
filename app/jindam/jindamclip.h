#pragma once

// 진담컴 원격: 내 PC ↔ 원격 PC 클립보드(글자) 공유
// 원격 창을 연 PC마다 서버를 통해 복사한 글을 주고받음. 원격 창이 닫히면 그 PC와는 멈춤
#include <QObject>
#include <QHash>
#include <QString>

class QNetworkAccessManager;
class QNetworkReply;

class JindamClip : public QObject
{
    Q_OBJECT

public:
    explicit JindamClip(const QString& server, QObject* parent = nullptr);

    // 원격 창을 연 PC 등록 (pid: 그 원격 창 프로그램, 0이면 이 프로그램 자신)
    void add(int pcId, const QString& token, qint64 pid);

private slots:
    void onLocalChanged();
    void checkAlive();

private:
    struct Link {
        QString token;
        qint64 pid = 0;
        qint64 since = -1;
        QNetworkReply* wait = nullptr;
        int fails = 0;
    };
    void poll(int pcId);
    void send(int pcId, const QString& text);
    static bool alive(qint64 pid);

    QString m_Server;
    QNetworkAccessManager* m_Net;
    QHash<int, Link> m_Links;
    QString m_LastRemote;   // 원격에서 받아 내 클립보드에 넣은 글 (다시 보내지 않도록)
    QString m_LastSent;
};
