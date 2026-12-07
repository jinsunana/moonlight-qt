import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3

import JindamBridge 1.0

// 진담컴 원격: 첫 화면 (손님 로그인)
Item {
    id: loginView
    objectName: JindamBridge.appTitle
    property bool busy: false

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
        x.send(body ? JSON.stringify(body) : null)
    }

    function goGrid() {
        var component = Qt.createComponent("JindamPcView.qml")
        if (component.status !== Component.Ready) {
            errorLabel.text = component.errorString()
            return
        }
        stackView.replace(loginView, component.createObject(stackView), StackView.Immediate)
    }

    function doLogin() {
        if (busy) return
        var id = idField.text.trim()
        var pw = pwField.text
        if (id === "" || pw === "") {
            errorLabel.text = qsTr("아이디와 비밀번호를 넣어 주세요.")
            return
        }
        busy = true
        errorLabel.text = ""
        api("POST", "/api/client/login", { id: id, pw: pw, ver: "ml-1" }, function(code, o) {
            busy = false
            if (code === 200 && o && o.ok && o.token) {
                JindamBridge.save("id", id)
                JindamBridge.save("token", o.token)
                JindamBridge.save("autologin", autoBox.checked ? "1" : "0")
                pwField.text = ""
                goGrid()
            }
            else if (code === 0) {
                errorLabel.text = qsTr("서버에 연결할 수 없어요. 인터넷 연결을 확인해 주세요.")
            }
            else {
                errorLabel.text = (o && o.error) ? o.error : qsTr("로그인하지 못했어요 (%1).").arg(code)
            }
        })
    }

    StackView.onActivated: {
        // 자동 로그인을 끈 경우 지난번 로그인 정보는 지움
        if (JindamBridge.load("autologin") === "0") {
            JindamBridge.save("token", "")
        }
        if (JindamBridge.load("token") !== "") {
            // 화면 전환은 이 이벤트가 끝난 뒤에
            Qt.callLater(goGrid)
            return
        }
        idField.text = JindamBridge.load("id")
        if (idField.text === "") idField.forceActiveFocus(); else pwField.forceActiveFocus()
    }

    Pane {
        anchors.centerIn: parent
        width: 380
        padding: 28

        ColumnLayout {
            anchors.fill: parent
            spacing: 12

            Image {
                Layout.alignment: Qt.AlignHCenter
                source: "qrc:/res/jindam_logo.png"
                sourceSize.width: 72
                sourceSize.height: 72
            }

            Label {
                Layout.alignment: Qt.AlignHCenter
                text: JindamBridge.appTitle
                font.pointSize: 22
                font.bold: true
            }

            Label {
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("로그인하면 빌린 PC에 바로 접속할 수 있어요")
                font.pointSize: 10
                opacity: 0.7
            }

            TextField {
                id: idField
                Layout.fillWidth: true
                placeholderText: qsTr("아이디")
                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                Keys.onReturnPressed: pwField.forceActiveFocus()
                Keys.onEnterPressed: pwField.forceActiveFocus()
            }

            TextField {
                id: pwField
                Layout.fillWidth: true
                placeholderText: qsTr("비밀번호")
                echoMode: TextInput.Password
                Keys.onReturnPressed: doLogin()
                Keys.onEnterPressed: doLogin()
            }

            CheckBox {
                id: autoBox
                text: qsTr("자동 로그인")
                checked: JindamBridge.load("autologin") !== "0"
            }

            Button {
                Layout.fillWidth: true
                text: busy ? qsTr("로그인 중...") : qsTr("로그인")
                enabled: !busy
                highlighted: true
                onClicked: doLogin()
            }

            Label {
                id: errorLabel
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: "#ff8a80"
                visible: text !== ""
            }

            Label {
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("아이디·비밀번호 문의: 카카오톡 채널 '진담컴'")
                font.pointSize: 9
                opacity: 0.6
            }
        }
    }
}
