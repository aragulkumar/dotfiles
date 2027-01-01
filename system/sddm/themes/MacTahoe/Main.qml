import QtQuick 2.15
import QtQuick.Layouts 1.15

Rectangle {
    id: root

    width: 1920
    height: 1080
    color: "#0a0b10"

    // SDDM model roles (UserModel, SessionModel).
    readonly property int userNameRole: Qt.UserRole + 1
    readonly property int sessionFileRole: Qt.UserRole + 2
    readonly property int sessionNameRole: Qt.UserRole + 4

    // Until someone has logged in once, SDDM remembers no user or session:
    // use the first account and the plain Hyprland session.
    readonly property bool hasLastLogin: !!userModel.lastUser && userModel.lastUser.length > 0
    property string userName: hasLastLogin ? userModel.lastUser : firstUser()
    property int sessionIndex: hasLastLogin ? Math.max(0, sessionModel.lastIndex) : defaultSession()
    property bool loggingIn: false
    property string errorText: ""
    property string sessionLabel: {
        var value = sessionModel.data(sessionModel.index(root.sessionIndex, 0), sessionNameRole)
        return value ? value.toString() : "Hyprland"
    }

    function firstUser() {
        return userModel.rowCount() > 0 ? userModel.data(userModel.index(0, 0), userNameRole).toString() : ""
    }

    function defaultSession() {
        for (var i = 0; i < sessionModel.rowCount(); i++) {
            var file = sessionModel.data(sessionModel.index(i, 0), sessionFileRole)
            if (file && file.toString().endsWith("/hyprland.desktop")) {
                return i
            }
        }
        return 0
    }

    function submitLogin() {
        if (root.loggingIn) {
            return
        }
        root.errorText = ""
        root.loggingIn = true
        sddm.login(root.userName, passwordField.text, root.sessionIndex)
    }

    Connections {
        target: sddm

        function onLoginSucceeded() {
            root.loggingIn = false
            root.errorText = ""
        }

        function onLoginFailed() {
            root.loggingIn = false
            root.errorText = "Incorrect password. Try again."
            passwordField.text = ""
            passwordField.forceActiveFocus()
        }

        function onInformationMessage(message) {
            root.loggingIn = false
            root.errorText = message
            passwordField.text = ""
        }
    }

    Image {
        anchors.fill: parent
        source: config.background ? config.background : "Background.jpeg"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.02, 0.03, 0.06, 0.45) }
            GradientStop { position: 0.5; color: Qt.rgba(0.02, 0.03, 0.06, 0.04) }
            GradientStop { position: 1.0; color: Qt.rgba(0.02, 0.03, 0.06, 0.55) }
        }
    }

    Rectangle {
        id: topBar
        anchors.top: parent.top
        width: parent.width
        height: 34
        color: Qt.rgba(0.04, 0.05, 0.08, 0.42)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 22
            anchors.rightMargin: 22
            spacing: 12

            Text {
                text: "MacTahoe"
                color: "#eef1ff"
                font.family: "SF Pro Text"
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Item { Layout.fillWidth: true }

            Text {
                id: clockLabel
                text: Qt.formatDateTime(new Date(), "ddd d MMM   hh:mm AP")
                color: "#eef1ff"
                font.family: "SF Pro Text"
                font.pixelSize: 13
                font.weight: Font.Medium
            }
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 14
        width: 380
        height: 468
        radius: 30
        color: Qt.rgba(0.055, 0.065, 0.10, 0.64)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.14)

        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 1
            height: 1
            color: Qt.rgba(1, 1, 1, 0.10)
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: 26
            anchors.bottomMargin: 18
            anchors.leftMargin: 30
            anchors.rightMargin: 30
            spacing: 0

            Text {
                id: bigClock
                Layout.alignment: Qt.AlignHCenter
                text: Qt.formatDateTime(new Date(), "hh:mm")
                color: "#f3f5ff"
                font.family: "SF Pro Display"
                font.pixelSize: 62
                font.weight: Font.DemiBold
            }

            Text {
                id: dateLine
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: -4
                text: Qt.formatDateTime(new Date(), "dddd, d MMMM")
                color: Qt.rgba(0.90, 0.92, 1.0, 0.72)
                font.family: "SF Pro Text"
                font.pixelSize: 14
                font.weight: Font.Medium
            }

            Item { height: 14 }

            Image {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 86
                Layout.preferredHeight: 86
                source: config.avatar ? config.avatar : "avatar.png"
                sourceSize.width: 256
                sourceSize.height: 256
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 10
                text: root.userName.charAt(0).toUpperCase() + root.userName.slice(1)
                color: "#f3f5ff"
                font.family: "SF Pro Display"
                font.pixelSize: 19
                font.weight: Font.DemiBold
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 2
                text: root.sessionLabel
                color: Qt.rgba(0.90, 0.92, 1.0, 0.55)
                font.family: "SF Pro Text"
                font.pixelSize: 12
            }

            Item { height: 16 }

            Rectangle {
                id: pwWrap
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 292
                Layout.preferredHeight: 42
                radius: 21
                color: Qt.rgba(1, 1, 1, 0.09)
                border.width: 1
                border.color: passwordField.activeFocus
                    ? Qt.rgba(0.62, 0.69, 1.0, 0.75)
                    : Qt.rgba(1, 1, 1, 0.16)

                TextInput {
                    id: passwordField
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    passwordCharacter: "\u25CF"
                    color: "#f3f5ff"
                    selectionColor: Qt.rgba(0.62, 0.69, 1.0, 0.45)
                    selectedTextColor: "#ffffff"
                    font.family: "SF Pro Text"
                    font.pixelSize: 14
                    focus: true
                    clip: true
                    onAccepted: root.submitLogin()
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    visible: passwordField.text.length === 0
                    text: "Enter Password"
                    color: Qt.rgba(0.90, 0.92, 1.0, 0.42)
                    font.family: "SF Pro Text"
                    font.pixelSize: 14
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 8
                Layout.preferredHeight: 16
                visible: root.errorText.length > 0
                text: root.errorText
                color: "#ffb4ab"
                font.family: "SF Pro Text"
                font.pixelSize: 12
            }

            Item { Layout.fillHeight: true }

            ActionButton {
                Layout.alignment: Qt.AlignHCenter
                label: root.loggingIn ? "Signing In..." : "Sign In"
                enabled: !root.loggingIn
                onClicked: root.submitLogin()
            }

            Item { height: 12 }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 4

                TextButton {
                    label: "Sleep"
                    visible: sddm.canSuspend
                    onClicked: sddm.suspend()
                }

                TextButton {
                    label: "Restart"
                    onClicked: sddm.reboot()
                }

                TextButton {
                    label: "Shut Down"
                    onClicked: sddm.powerOff()
                }
            }
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            var now = new Date()
            clockLabel.text = Qt.formatDateTime(now, "ddd d MMM   hh:mm AP")
            bigClock.text = Qt.formatDateTime(now, "hh:mm")
            dateLine.text = Qt.formatDateTime(now, "dddd, d MMMM")
        }
    }

    Component.onCompleted: passwordField.forceActiveFocus()
}
