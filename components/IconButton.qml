// Reusable interactive icon glyph button.
// Standardizes typography, color transitions, and pointer cursor for bar and control center icons.

import QtQuick
import "../config"

Text {
    id: root

    property real scaleFactor: 1.0
    property real pixelSize: Typography.size(scaleFactor)

    signal clicked()

    color: Theme.primary
    font.family: Typography.family
    font.pixelSize: pixelSize
    font.bold: Typography.globalBold
    font.italic: Typography.globalItalic
    scale: btnMouse.pressed ? 0.9 : (btnMouse.containsMouse ? 1.06 : 1.0)

    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: 90; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

    MouseArea {
        id: btnMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
