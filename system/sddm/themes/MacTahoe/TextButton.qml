import QtQuick 2.15

Item {
    id: root

    property string label: ""
    property color textColor: "#dfe4ff"
    property color hoverColor: "#ffffff"
    signal clicked()

    implicitWidth: labelText.implicitWidth + 26
    implicitHeight: 34
    opacity: enabled ? 1.0 : 0.5

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: mouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
    }

    Text {
        id: labelText
        anchors.centerIn: parent
        text: root.label
        color: mouse.containsMouse ? root.hoverColor : root.textColor
        font.family: "SF Pro Text"
        font.pixelSize: 13
        font.weight: Font.Medium
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
