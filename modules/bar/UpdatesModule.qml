// Status bar package update counter.
// Launches update script on click and displays per-source breakdown popup on hover.

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../config"
import "../../services"
import "../../components"

BarModule {
    id: root

    property var barWindowRef: null

    readonly property int avgState: SystemState.avgState

    readonly property color currentModBg: {
        switch (avgState) {
            case 2: return Theme.error;
            case 1: return Theme.error_container;
            default: return Theme.tertiary_container;
        }
    }

    readonly property color currentModFg: {
        switch (avgState) {
            case 2: return Theme.on_error;
            case 1: return Theme.on_error_container;
            default: return Theme.tertiary;
        }
    }

    function colorForState(stateVal, fallbackColor) {
        switch (stateVal) {
            case 2: return Theme.error;
            case 1: return Theme.on_error_container;
            default: return fallbackColor;
        }
    }

    moduleColor: currentModBg
    visible: SystemState.updCount > 0
    Layout.preferredWidth: visible ? -1 : 0
    hoverEnabled: true

    readonly property bool popupHovered: root.containsMouse || popupHoverArea.containsMouse
    property bool popupOpen: false

    onPopupHoveredChanged: {
        if (popupHovered) {
            hideGrace.stop();
            popupOpen = true;
            return;
        }
        hideGrace.restart();
    }

    Timer {
        id: hideGrace
        interval: 150
        onTriggered: {
            if (!root.popupHovered) root.popupOpen = false;
        }
    }

    onClicked: {
        Logger.debug("Updates", `Click -> launch updater (${SystemState.updCount} pending)`);
        HardwareState.runCmd(["sh", "-c", 'nohup setsid "$@" >/dev/null 2>&1 &', "sh"].concat(Commands.terminalArgs("quickshell_update", [Commands.updateScript])));
    }

    BarModule.Icon {
        text: "󰏔"
        color: root.currentModFg
        scaleFactor: root.scaleFactor
    }

    BarModule.Label {
        text: `${SystemState.updCount}`
        color: root.currentModFg
        scaleFactor: root.scaleFactor
    }

    PopupWindow {
        id: updatePopupWindow
        anchor.item: root
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom

        visible: (root.popupOpen || breakdownCard.opacity > 0.01) && SystemState.updCount > 0
        color: "transparent"

        implicitWidth: breakdownCard.implicitWidth
        implicitHeight: breakdownCard.implicitHeight + Metrics.scaled(6, root.scaleFactor)

        Rectangle {
            id: breakdownCard
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter

            implicitWidth: breakdownCol.implicitWidth + Metrics.scaled(24, root.scaleFactor)
            implicitHeight: breakdownCol.implicitHeight + Metrics.scaled(16, root.scaleFactor)

            radius: Metrics.cornerRadius
            color: Theme.surface_container_high
            border.color: Qt.alpha(root.currentModBg, 0.9)
            border.width: 1
            opacity: (root.popupOpen && SystemState.updCount > 0) ? 1.0 : 0.0
            scale: (root.popupOpen && SystemState.updCount > 0) ? 1.0 : 0.96
            transformOrigin: Item.Top

            Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

            MouseArea {
                id: popupHoverArea
                anchors.fill: parent
                hoverEnabled: true
            }

            ColumnLayout {
                id: breakdownCol
                anchors.centerIn: parent
                spacing: Metrics.scaled(4, root.scaleFactor)

                Repeater {
                    model: [
                        { label: "arch:", count: SystemState.updArch, state: SystemState.archState, fallback: Theme.primary },
                        { label: "aur:", count: SystemState.updAur, state: SystemState.aurState, fallback: Theme.tertiary },
                        { label: "flatpak:", count: SystemState.updFlatpak, state: SystemState.flatpakState, fallback: Theme.secondary }
                    ]

                    RowLayout {
                        required property var modelData
                        spacing: Metrics.scaled(18, root.scaleFactor)

                        Text {
                            text: modelData.label
                            color: Theme.on_surface_variant
                            font.family: Typography.family
                            font.pixelSize: Typography.sizeSmall(root.scaleFactor)
                            font.bold: Typography.globalBold
                            font.weight: Typography.globalWeight
                            font.italic: Typography.globalItalic
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: `${modelData.count}`
                            color: modelData.count > 0 ? root.colorForState(modelData.state, modelData.fallback) : Theme.outline
                            font.family: Typography.family
                            font.pixelSize: Typography.sizeSmall(root.scaleFactor)
                            font.bold: Typography.globalBold
                            font.weight: Typography.globalWeight
                            font.italic: Typography.globalItalic
                        }
                    }
                }
            }
        }
    }
}
