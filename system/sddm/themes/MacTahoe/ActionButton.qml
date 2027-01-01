import QtQuick 2.15

Item {
    id: root

    property string label: ""
    signal clicked()

    implicitWidth: 292
    implicitHeight: 42
    opacity: enabled ? 1.0 : 0.55

    Rectangle {
        anchors.fill: parent
        radius: 21
        color: mouse.pressed
            ? Qt.rgba(0.62, 0.69, 1.0, 0.38)
            : mouse.containsMouse
                ? Qt.rgba(0.62, 0.69, 1.0, 0.30)
                : Qt.rgba(0.62, 0.69, 1.0, 0.20)
        border.width: 1
        border.color: Qt.rgba(0.78, 0.82, 1.0, 0.38)

        Text {
            anchors.centerIn: parent
            text: root.label
            color: "#f4f6ff"
            font.family: "SF Pro Text"
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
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
