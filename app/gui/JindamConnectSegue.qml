import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3

import ComputerManager 1.0
import JindamBridge 1.0

// 진담컴 원격: 더블클릭 → (처음이면 자동 페어링) → 원격 화면
Item {
    id: segue
    objectName: pcName

    property int pcId: 0
    property string pcName: ""
    property string host: ""
    property string token: ""
    property bool started: false
    property bool pairTried: false
    property bool resetTried: false
    property var pairLauncher: null
    property var streamLauncher: null

    function api(method, path, body, cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() {
            if (x.readyState !== XMLHttpRequest.DONE) return
            var o = null
            try { o = JSON.parse(x.responseText) } catch (e) { o = null }
            cb(x.status, o)
        }
        x.open(method, JindamBridge.serverUrl + path)
        x.setRequestHeader("Content-Type", "application/json")
        x.setRequestHeader("Authorization", "Bearer " + token)
        x.send(body ? JSON.stringify(body) : null)
    }

    // 1분 30초가 지나도 PIN이 안 들어가면 멈춰 있지 말고 안내
    Timer {
        id: pairTimer
        interval: 90000
        onTriggered: fail(qsTr("연결 준비가 너무 오래 걸려요. PC 쪽 준비가 안 된 것 같아요. 진담컴에 문의해 주세요."))
    }

    Timer {
        id: retryTimer
        interval: 40000
        onTriggered: pair()
    }

    function cleanup() {
        retryTimer.stop()
        pairTimer.stop()
        if (pairLauncher) { JindamBridge.dispose(pairLauncher); pairLauncher = null }
        if (streamLauncher) { JindamBridge.dispose(streamLauncher); streamLauncher = null }
    }

    function fail(text) {
        cleanup()
        spinner.running = false
        stageLabel.text = text
        backButton.visible = true
    }

    // 처음 접속하는 PC: 서버에 PIN을 맡기면 임대 PC 쪽에서 자동으로 넣어 줌
    function pair() {
        pairTried = true
        stageLabel.text = qsTr("처음 접속이라 연결을 준비하고 있어요... (최대 1분)")
        pairTimer.restart()
        var pin = JindamBridge.generatePin()
        api("POST", "/api/client/pair", { pc: pcId, pin: pin, device: JindamBridge.deviceName() }, function(code, o) {
            if (code !== 200 || !o || !o.ok) {
                fail((o && o.error) ? o.error : qsTr("연결 준비를 요청하지 못했어요 (%1).").arg(code))
                return
            }
            pairLauncher = JindamBridge.createPairLauncher(host, pin)
            pairLauncher.failed.connect(function(text) {
                // 이미 페어링된 PC면 바로 접속 (오류 글은 한국어로 번역되어 나오므로 상태로 판단)
                if (JindamBridge.pairState(ComputerManager, host) === 1 || text.indexOf("already paired") >= 0) {
                    JindamBridge.dispose(pairLauncher)
                    pairLauncher = null
                    stream()
                    return
                }
                // 예전 연결 요청이 남아 있으면(409) 정리를 요청하고 한 번만 다시 시도
                if (!resetTried && text.indexOf("already exists") >= 0) {
                    resetTried = true
                    JindamBridge.dispose(pairLauncher)
                    pairLauncher = null
                    pairTimer.stop()
                    stageLabel.text = qsTr("이전 연결 요청을 정리하고 있어요... (최대 40초)")
                    api("POST", "/api/client/pair-reset", { pc: pcId }, function(code, o) {
                        if (code !== 200) { fail((o && o.error) ? o.error : qsTr("정리를 요청하지 못했어요 (%1).").arg(code)); return }
                        retryTimer.start()
                    })
                    return
                }
                fail(qsTr("연결 준비에 실패했어요. 잠시 후 다시 시도해 주세요.") + "\n\n" + text)
            })
            pairLauncher.success.connect(function() {
                JindamBridge.dispose(pairLauncher)
                pairLauncher = null
                pairTimer.stop()
                JindamBridge.markPaired(ComputerManager, host)
                stream()
            })
            pairLauncher.execute(ComputerManager)
        })
    }

    function stream() {
        // 여러 PC를 동시에 띄울 수 있게 원격 화면은 새 창으로 열고, 이 화면은 PC 목록으로 돌아감
        cleanup()
        if (JindamBridge.launchStreamWindow(host, "Desktop", pcName, pcId, token)) {
            stackView.pop()
            return
        }
        streamInWindow()
    }

    // (새 창을 못 띄우면) 이 창 안에서 원격
    function streamInWindow() {
        stageLabel.text = qsTr("%1에 연결하는 중...").arg(pcName)
        JindamBridge.setStreamTitle(pcName)
        JindamBridge.startClip(pcId, token)
        streamLauncher = JindamBridge.createStreamLauncher(host, "Desktop")
        streamLauncher.searchingApp.connect(function() {
            stageLabel.text = qsTr("원격 화면을 여는 중...")
        })
        streamLauncher.appQuitRequired.connect(function(appName) {
            // 이전 접속이 남아 있으면 정리하고 다시 연결
            stageLabel.text = qsTr("이전 연결을 정리하는 중...")
            streamLauncher.quitRunningApp()
        })
        streamLauncher.failed.connect(function(text) {
            // 페어링이 풀려 있으면 한 번만 다시 페어링 (글자 대신 실제 상태로 판단)
            if (!pairTried && JindamBridge.pairState(ComputerManager, host) !== 1) {
                JindamBridge.dispose(streamLauncher)
                streamLauncher = null
                pair()
                return
            }
            fail(qsTr("접속하지 못했어요.") + "\n\n" + text)
        })
        streamLauncher.sessionCreated.connect(function(appName, session) {
            // 원격이 끝나면 PC 목록으로 바로 돌아가도록 이 화면을 바꿔 끼움
            stackView.replace(segue, "qrc:/gui/StreamSegue.qml", { "appName": pcName, "session": session, "quitAfter": false })
        })
        streamLauncher.execute(ComputerManager)
    }

    StackView.onActivated: {
        if (started) return
        started = true
        if (JindamBridge.pairState(ComputerManager, host) === 1) stream()
        else pair()
    }

    StackView.onRemoved: cleanup()

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 560)
        spacing: 14

        BusyIndicator {
            id: spinner
            Layout.alignment: Qt.AlignHCenter
            running: true
            visible: running
        }

        Label {
            id: stageLabel
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            font.pointSize: 16
            text: qsTr("준비하는 중...")
        }

        Button {
            id: backButton
            Layout.alignment: Qt.AlignHCenter
            visible: false
            text: qsTr("PC 목록으로")
            onClicked: stackView.pop()
        }
    }
}
