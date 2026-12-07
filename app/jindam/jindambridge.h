#pragma once

// 진담컴 원격: QML 화면(로그인·PC 목록)과 Moonlight 내부(페어링·접속)를 잇는 도우미
#include <QObject>
#include <QString>

class JindamClip;

class JindamBridge : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString serverUrl READ serverUrl CONSTANT)
    Q_PROPERTY(QString appTitle READ appTitle CONSTANT)

public:
    explicit JindamBridge(QObject* parent = nullptr);

    QString serverUrl() const;
    QString appTitle() const;

    // 이 PC에 저장 (로그인 유지 토큰·아이디 등)
    Q_INVOKABLE QString load(const QString& key) const;
    Q_INVOKABLE void save(const QString& key, const QString& value);

    // 4자리 페어링 PIN
    Q_INVOKABLE QString generatePin() const;

    // host("주소" 또는 "주소:포트")의 페어링 상태: -1 모름(아직 목록에 없음), 0 안 됨, 1 됨
    Q_INVOKABLE int pairState(QObject* computerManager, const QString& host) const;

    // 페어링이 막 성공한 PC를 바로 '페어링됨'으로 표시 (다음 상태 확인까지 기다리지 않도록)
    Q_INVOKABLE void markPaired(QObject* computerManager, const QString& host);

    // Moonlight 명령줄 기능(pair / stream)을 화면 안에서 쓰기 위한 실행기
    Q_INVOKABLE QObject* createPairLauncher(const QString& host, const QString& pin);
    Q_INVOKABLE QObject* createStreamLauncher(const QString& host, const QString& app);
    Q_INVOKABLE void dispose(QObject* obj);

    // 원격 창 제목에 쓸 PC 이름 (session.cpp가 읽음)
    Q_INVOKABLE void setStreamTitle(const QString& title);

    // 원격 화면을 새 창(별도 프로그램 실행)으로 열기 → 여러 PC를 동시에 띄울 수 있음
    // pcId·token: 그 PC와 클립보드(복사한 글)를 서버를 통해 주고받음
    Q_INVOKABLE bool launchStreamWindow(const QString& host, const QString& app, const QString& title, int pcId = 0, const QString& token = QString());
    // 이 창 안에서 원격할 때도 클립보드 공유
    Q_INVOKABLE void startClip(int pcId, const QString& token);
    static QString streamTitle();

    // 이 컴퓨터 이름 (페어링 기록에 표시)
    Q_INVOKABLE QString deviceName() const;

private:
    JindamClip* clip();
    JindamClip* m_Clip = nullptr;
    static QString s_StreamTitle;
};
