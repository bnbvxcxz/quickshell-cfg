// Expandable grouped message accordion for stacked notifications in history.
// Displays reverse-chronological message bodies and timestamps.

import QtQuick
import QtQuick.Layouts
import "../config"

ColumnLayout {
    id: root

    property var treeItems: ([])
    property real scaleFactor: 1.0
    property var formatMarkupFn: null

    Layout.fillWidth: true
    spacing: Math.round(6 * scaleFactor)

    Rectangle {
        Layout.fillWidth: true
        height: 1
        color: Qt.alpha(Theme.outline_variant, 0.3)
    }

    Repeater {
        model: root.treeItems

        RowLayout {
            id: treeRow
            required property var modelData
            required property int index
            Layout.fillWidth: true
            spacing: Math.round(8 * root.scaleFactor)

            // Subtle left accent bar to visually group stacked entries without noisy prefixes.
            Rectangle {
                Layout.preferredWidth: Math.max(2, Math.round(2 * root.scaleFactor))
                Layout.fillHeight: true
                radius: width / 2
                color: Qt.alpha(Theme.primary, 0.45)
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: treeRow.modelData.time || ""
                    color: Theme.outline
                    font.family: Typography.family
                    font.pixelSize: Math.max(8, Typography.sizeSmall(root.scaleFactor) - 2)
                    font.bold: Typography.globalBold
                    font.weight: Typography.globalWeight
                    font.italic: Typography.globalItalic
                    visible: text.length > 0
                }

                Text {
                    text: root.formatMarkupFn ? root.formatMarkupFn(treeRow.modelData.body || "") : (treeRow.modelData.body || "")
                    textFormat: Text.StyledText
                    linkColor: Theme.primary
                    color: Theme.on_surface
                    font.family: Typography.family
                    font.pixelSize: Typography.sizeSmall(root.scaleFactor)
                    font.bold: Typography.globalBold
                    font.weight: Typography.globalWeight
                    font.italic: Typography.globalItalic
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    onLinkActivated: link => Qt.openUrlExternally(link)
                }
            }
        }
    }
}
