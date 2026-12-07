import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3

import JindamBridge 1.0

// 진담컴 원격: 내 PC 목록 (그룹 탭 + 미리보기 바둑판)
Item {
    id: gridPage
    objectName: qsTr("내 PC")
    property bool isJindamGrid: true

    property string token: JindamBridge.load("token")
    property var me: null
    property var pcs: []
    property var groups: []
    property string currentGroup: ""      // "" = 전체
    property int tick: 0                 // 미리보기 갱신용
    property int tileSize: Number(JindamBridge.load("tile") || "1")   // 0 작게 1 보통 2 크게
    property string notice: ""

    function api(method, path, body, cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() {
            if (x.readyState !== XMLHttpRequest.DONE) return
            var o = null
            try { o = JSON.parse(x.responseText) } catch (e) { o = null }
            if (x.status === 401) { logout(true); return }
            cb(x.status, o)
        }
        x.open(method, JindamBridge.serverUrl + path)
        x.setRequestHeader("Content-Type", "application/json")
        x.setRequestHeader("Authorization", "Bearer " + token)
        x.send(body ? JSON.stringify(body) : null)
    }

    function logout(expired) {
        if (!expired) api("POST", "/api/client/logout", {}, function() {})
        JindamBridge.save("token", "")
        refreshTimer.stop()
        thumbTimer.stop()
        var component = Qt.createComponent("JindamLoginView.qml")
        stackView.replace(gridPage, component.createObject(stackView), StackView.Immediate)
    }

    function load() {
        api("GET", "/api/client/me", null, function(code, o) {
            if (code !== 200 || !o || !o.ok) {
                statusText.text = (o && o.error) ? o.error : qsTr("PC 목록을 불러오지 못했어요. 잠시 후 다시 시도해요.")
                return
            }
            me = o
            var g = []
            for (var i = 0; i < o.pcs.length; i++) {
                var name = o.pcs[i].group || ""
                if (name !== "" && g.indexOf(name) < 0) g.push(name)
            }
            g.sort()
            groups = g
            if (currentGroup !== "" && g.indexOf(currentGroup) < 0) currentGroup = ""
            pcs = o.pcs
            buildNotice()
            statusText.text = o.pcs.length === 0 ? qsTr("아직 배정된 PC가 없어요. 진담컴에 문의해 주세요.")
                                                 : qsTr("PC를 더블클릭하면 바로 접속돼요. 오른쪽 클릭으로 재부팅·그룹 이동을 할 수 있어요.")
        })
    }

    function buildNotice() {
        var soon = 9999, expired = false
        for (var i = 0; i < pcs.length; i++) {
            var d = pcs[i].daysLeft
            if (d === null || d === undefined) continue
            if (d < 0) expired = true
            else if (d < soon) soon = d
        }
        if (me && me.notice) notice = me.notice
        else if (expired) notice = qsTr("이용 기간이 끝난 PC가 있어요. [연장 문의]를 눌러 연장해 주세요.")
        else if (soon <= 3) notice = soon === 0 ? qsTr("오늘 이용 기간이 끝나요. [연장 문의]로 미리 연장해 주세요.")
                                                : qsTr("이용 기간이 %1일 남았어요. [연장 문의]로 미리 연장해 주세요.").arg(soon)
        else notice = ""
    }

    function visiblePcs() {
        if (currentGroup === "") return pcs
        var out = []
        for (var i = 0; i < pcs.length; i++) if ((pcs[i].group || "") === currentGroup) out.push(pcs[i])
        return out
    }

    function connectPc(pc) {
        if (pc.daysLeft !== null && pc.daysLeft !== undefined && pc.daysLeft < 0) {
            infoDialog.show(qsTr("이용 기간이 끝났어요. 연장하시면 바로 다시 접속할 수 있어요."))
            return
        }
        if (pc.online !== "on") {
            infoDialog.show(qsTr("%1이(가) 꺼져 있거나 인터넷이 끊겨 있어요. 진담컴에 문의해 주세요.").arg(pc.name))
            return
        }
        if (!pc.stream) {
            infoDialog.show(qsTr("%1은(는) 아직 원격 접속 준비 중이에요. 잠시 후 다시 시도해 주세요.").arg(pc.name))
            return
        }
        var component = Qt.createComponent("JindamConnectSegue.qml")
        if (component.status !== Component.Ready) {
            infoDialog.show(component.errorString())
            return
        }
        var segue = component.createObject(stackView, { "pcId": pc.id, "pcName": pc.name, "host": pc.stream, "token": token })
        stackView.push(segue)
    }

    function rebootPc(pc) {
        api("POST", "/api/client/reboot", { pc: pc.id }, function(code, o) {
            infoDialog.show((o && (o.msg || o.error)) ? (o.msg || o.error) : qsTr("재부팅 요청을 보내지 못했어요."))
            load()
        })
    }

    function setGroup(pc, name) {
        api("POST", "/api/client/group", { pc: pc.id, group: name }, function(code, o) {
            if (code !== 200) infoDialog.show((o && o.error) ? o.error : qsTr("그룹을 바꾸지 못했어요."))
            load()
        })
    }

    StackView.onActivated: {
        token = JindamBridge.load("token")
        load()
        refreshTimer.start()
        thumbTimer.start()
    }
    StackView.onDeactivating: {
        refreshTimer.stop()
        thumbTimer.stop()
    }

    Timer { id: refreshTimer; interval: 20000; repeat: true; onTriggered: load() }
    Timer { id: thumbTimer; interval: 3000; repeat: true; onTriggered: tick++ }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // 그룹 탭 + 칸 크기
        Rectangle {
            Layout.fillWidth: true
            height: 44
            color: "#262626"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 6

                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: tabRow.width
                    clip: true
                    flickableDirection: Flickable.HorizontalFlick

                    Row {
                        id: tabRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Repeater {
                            model: [""].concat(gridPage.groups)
                            delegate: Button {
                                text: modelData === "" ? qsTr("전체 (%1)").arg(gridPage.pcs.length) : modelData
                                flat: gridPage.currentGroup !== modelData
                                highlighted: gridPage.currentGroup === modelData
                                onClicked: gridPage.currentGroup = modelData
                            }
                        }
                    }
                }

                Label { text: qsTr("칸 크기"); opacity: 0.7 }
                ComboBox {
                    model: [qsTr("작게"), qsTr("보통"), qsTr("크게")]
                    currentIndex: gridPage.tileSize
                    onActivated: {
                        gridPage.tileSize = currentIndex
                        JindamBridge.save("tile", String(currentIndex))
                    }
                }
            }
        }

        // 기간 안내
        Rectangle {
            Layout.fillWidth: true
            height: gridPage.notice !== "" ? 40 : 0
            visible: gridPage.notice !== ""
            color: "#4a3a10"
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                Label { Layout.fillWidth: true; text: gridPage.notice; color: "#ffd479"; font.bold: true; elide: Text.ElideRight }
                Button {
                    text: qsTr("연장 문의")
                    onClicked: {
                        if (me && me.kakao) Qt.openUrlExternally(me.kakao)
                        else infoDialog.show(qsTr("카카오톡 채널 '진담컴'으로 문의해 주세요.") + (me && me.account ? "\n" + qsTr("입금 계좌: %1").arg(me.account) : ""))
                    }
                }
            }
        }

        // 미리보기 바둑판
        GridView {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            property int tileW: gridPage.tileSize === 0 ? 240 : gridPage.tileSize === 2 ? 480 : 340
            cellWidth: Math.max(tileW, Math.floor(width / Math.max(1, Math.floor(width / tileW))))
            cellHeight: Math.round(cellWidth * 9 / 16) + 34
            model: gridPage.visiblePcs()
            ScrollBar.vertical: ScrollBar {}

            delegate: Item {
                width: grid.cellWidth
                height: grid.cellHeight
                property var pc: modelData
                property bool expired: pc.daysLeft !== null && pc.daysLeft !== undefined && pc.daysLeft < 0
                property bool showThumb: pc.online === "on" && !expired

                Rectangle {
                    id: tile
                    anchors.fill: parent
                    anchors.margins: 3
                    color: "black"
                    border.width: hover.containsMouse ? 2 : 1
                    border.color: hover.containsMouse ? "#ff6a13" : "#444"

                    // 미리보기: 새 사진이 다 받아진 뒤에 바꿔서 깜빡이지 않게
                    Image {
                        id: shown
                        anchors.fill: parent
                        anchors.margins: 1
                        anchors.bottomMargin: 30
                        fillMode: Image.PreserveAspectFit
                        visible: showThumb && status === Image.Ready
                        asynchronous: true
                    }
                    Image {
                        id: loader
                        visible: false
                        asynchronous: true
                        source: showThumb ? JindamBridge.serverUrl + "/api/client/thumb/" + pc.id + "?t=" + gridPage.token + "&r=" + gridPage.tick : ""
                        onStatusChanged: if (status === Image.Ready) shown.source = source
                    }

                    Label {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -12
                        visible: !shown.visible
                        text: expired ? qsTr("기간 끝남") : pc.online === "on" ? qsTr("화면 불러오는 중") : qsTr("EMPTY")
                        color: expired ? "#b42318" : "#7a2a1a"
                        font.pointSize: 18
                    }

                    // 번호 + 이름
                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.margins: 1
                        width: nameLabel.width + 14
                        height: 24
                        color: "#aa000000"
                        Label {
                            id: nameLabel
                            anchors.centerIn: parent
                            text: (index + 1) + "  " + pc.name
                            font.bold: true
                            color: "white"
                        }
                    }

                    // 아래 상태줄
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 1
                        height: 28
                        color: "#1c1c1c"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            Rectangle { width: 9; height: 9; radius: 5; color: pc.online === "on" ? "#17b26a" : "#667085" }
                            Label { text: pc.rebooting ? qsTr("재부팅 중") : pc.onlineText; font.pointSize: 9 }
                            Item { Layout.fillWidth: true }
                            Label {
                                text: pc.daysLeft === null || pc.daysLeft === undefined ? qsTr("기간 미정")
                                      : pc.daysLeft < 0 ? qsTr("기간 끝남")
                                      : pc.daysLeft === 0 ? qsTr("오늘까지") : qsTr("%1일 남음").arg(pc.daysLeft)
                                color: pc.daysLeft !== null && pc.daysLeft !== undefined && pc.daysLeft <= 3 ? "#ffb020" : "#cfd4dc"
                                font.pointSize: 9
                            }
                        }
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onDoubleClicked: (mouse) => { if (mouse.button === Qt.LeftButton) gridPage.connectPc(pc) }
                        onClicked: (mouse) => { if (mouse.button === Qt.RightButton) pcMenu.popup() }
                    }

                    Menu {
                        id: pcMenu
                        MenuItem { text: qsTr("접속"); onTriggered: gridPage.connectPc(pc) }
                        MenuItem {
                            text: qsTr("재부팅")
                            onTriggered: {
                                rebootDialog.pc = pc
                                rebootDialog.open()
                            }
                        }
                        MenuSeparator {}
                        MenuItem {
                            text: qsTr("그룹 이동...")
                            onTriggered: {
                                groupDialog.pc = pc
                                groupDialog.open()
                            }
                        }
                    }
                }
            }
        }

        // 아래 안내줄
        Rectangle {
            Layout.fillWidth: true
            height: 30
            color: "#262626"
            Label {
                id: statusText
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: logoutBtn.left
                elide: Text.ElideRight
                opacity: 0.8
                text: qsTr("불러오는 중...")
            }
            Button {
                id: logoutBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                flat: true
                text: qsTr("로그아웃")
                onClicked: logoutDialog.open()
            }
        }
    }

    Dialog {
        id: infoDialog
        anchors.centerIn: parent
        modal: true
        standardButtons: Dialog.Ok
        property string text: ""
        function show(t) { text = t; open() }
        Label { text: infoDialog.text; wrapMode: Text.Wrap; width: Math.min(420, gridPage.width - 80) }
    }

    Dialog {
        id: rebootDialog
        anchors.centerIn: parent
        modal: true
        title: qsTr("재부팅")
        standardButtons: Dialog.Yes | Dialog.No
        property var pc: null
        Label {
            text: rebootDialog.pc ? qsTr("%1을(를) 다시 시작할까요?\n저장하지 않은 작업은 사라져요. 1~2분 뒤에 다시 접속할 수 있어요.").arg(rebootDialog.pc.name) : ""
            wrapMode: Text.Wrap
        }
        onAccepted: if (pc) gridPage.rebootPc(pc)
    }

    Dialog {
        id: logoutDialog
        anchors.centerIn: parent
        modal: true
        standardButtons: Dialog.Yes | Dialog.No
        Label { text: qsTr("로그아웃할까요?") }
        onAccepted: gridPage.logout(false)
    }

    Dialog {
        id: groupDialog
        anchors.centerIn: parent
        modal: true
        title: qsTr("그룹 이동")
        standardButtons: Dialog.Ok | Dialog.Cancel
        property var pc: null
        onOpened: {
            groupField.text = pc ? (pc.group || "") : ""
            groupField.forceActiveFocus()
        }
        onAccepted: if (pc) gridPage.setGroup(pc, groupField.text.trim())

        ColumnLayout {
            width: 320
            Label { text: groupDialog.pc ? qsTr("%1을(를) 넣을 그룹 이름 (비우면 그룹 없음)").arg(groupDialog.pc.name) : ""; wrapMode: Text.Wrap; Layout.fillWidth: true }
            TextField {
                id: groupField
                Layout.fillWidth: true
                placeholderText: qsTr("예: 메인, 리니지, 작업용")
                maximumLength: 20
                Keys.onReturnPressed: groupDialog.accept()
                Keys.onEnterPressed: groupDialog.accept()
            }
            Flow {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: gridPage.groups
                    delegate: Button { text: modelData; flat: true; onClicked: groupField.text = modelData }
                }
            }
        }
    }
}
