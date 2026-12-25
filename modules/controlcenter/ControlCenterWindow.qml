// Slide-out Control Center surface.
// Manages drawer layout, monitor attachment, scroll-to-expand states, and child widgets.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../services"
import "../../components"
import "."

PanelWindow {
    id: root

    signal requestClose()

    property var historyModel: null
    property bool isTargetScreen: false
    property bool isAnyPanelOpen: false
    property string activeScreenName: ""
    property string previousScreenName: ""
    property bool isExpandedMode: false

    readonly property real s: Metrics.scaleFor(root.screen)
    readonly property real screenH: root.screen ? (root.screen.height || (root.screen.geometry ? root.screen.geometry.height : 1080)) : 1080
    readonly property real baseMargin: Metrics.scaled(8, s)
    readonly property real topMargin: Metrics.scaled(Metrics.baseBarHeight + 4, s)
    readonly property real overshootPad: Metrics.scaled(64, s)
    readonly property real drawerWidth: Metrics.scaled(Metrics.baseDrawerWidth, s)
    // Clamp drawer height so it never clips off the bottom on shorter or high-DPI screens.
    readonly property real drawerHeight: Math.min(Metrics.scaled(Metrics.baseDrawerHeight, s), screenH - topMargin - baseMargin)

    readonly property var placement: CompositorAdapter.screenPlacement(root.screen ? root.screen.name : "")
    readonly property var activePlacement: CompositorAdapter.screenPlacement(activeScreenName)
    readonly property var prevPlacement: CompositorAdapter.screenPlacement(previousScreenName)
    readonly property bool anchorRight: placement.anchorEdge === "right"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-control-center"
    // Exclusive grabs keyboard focus immediately on open so Escape works without clicking inside first.
    WlrLayershell.keyboardFocus: root.isTargetScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    // Leave the top bar strip and overshoot padding unmasked so bar/backdrop clicks pass through.
    mask: Region {
        x: root.anchorRight ? root.overshootPad : 0
        y: root.topMargin
        width: root.drawerWidth + root.baseMargin
        height: root.drawerHeight
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.isTargetScreen
        context: Qt.WindowShortcut
        onActivated: root.requestClose()
    }

    anchors {
        top: true
        left: !root.anchorRight
        right: root.anchorRight
    }

    // Extend window to the screen edge plus overshootPad so spring animations never clip.
    implicitWidth: drawerWidth + baseMargin + overshootPad
    implicitHeight: drawerHeight + topMargin + overshootPad
    color: "transparent"
    visible: false

    margins.top: 0
    margins.left: 0
    margins.right: 0

    SpringBehavior {
        id: springPreset
        mode: root.isTargetScreen ? "instant" : "exit"
    }

    readonly property real openX: root.anchorRight ? root.overshootPad : root.baseMargin
    readonly property real closedX: root.anchorRight ? root.implicitWidth : (-root.drawerWidth - root.baseMargin)

    SpringAnimation {
        id: animDrop
        target: panelBox
        property: "y"
        to: root.topMargin
        spring: springPreset.stiffnessVal
        damping: springPreset.dampingVal
        mass: 1.0
        epsilon: 0.5
        onFinished: {
            if (root.isTargetScreen) Logger.debug("ControlCenter", `${root.screen ? root.screen.name : "?"} settled open (drop, edge=${placement.anchorEdge})`);
        }
    }

    SpringAnimation {
        id: animJump
        target: panelBox
        property: "y"
        to: -root.drawerHeight - root.topMargin
        spring: springPreset.stiffnessVal
        damping: springPreset.dampingVal
        mass: 1.0
        epsilon: 1.0
        onFinished: {
            if (!root.isTargetScreen) {
                root.visible = false;
                Logger.debug("ControlCenter", `${root.screen ? root.screen.name : "?"} settled closed (jump, edge=${placement.anchorEdge})`);
            }
        }
    }

    SpringAnimation {
        id: animSlideIn
        target: panelBox
        property: "x"
        to: root.openX
        spring: springPreset.stiffnessVal
        damping: springPreset.dampingVal
        mass: 1.0
        epsilon: 0.5
        onFinished: {
            if (root.isTargetScreen) Logger.debug("ControlCenter", `${root.screen ? root.screen.name : "?"} settled open (slide, edge=${placement.anchorEdge})`);
        }
    }

    SpringAnimation {
        id: animSlideOut
        target: panelBox
        property: "x"
        to: root.closedX
        spring: springPreset.stiffnessVal
        damping: springPreset.dampingVal
        mass: 1.0
        epsilon: 1.0
        onFinished: {
            if (!root.isTargetScreen) {
                root.visible = false;
                Logger.debug("ControlCenter", `${root.screen ? root.screen.name : "?"} settled closed (slide, edge=${placement.anchorEdge})`);
            }
        }
    }

    function stopAllAnimations() {
        animDrop.stop();
        animJump.stop();
        animSlideIn.stop();
        animSlideOut.stop();
    }

    onIsTargetScreenChanged: {
        if (!root.screen) return;
        let myName = root.screen.name || "";
        let transDir = CompositorAdapter.transitionDirection(previousScreenName, activeScreenName);
        Logger.debug("ControlCenter", `${myName} target=${isTargetScreen} edge=${placement.anchorEdge} dir=${transDir}`);
        stopAllAnimations();

        if (!isTargetScreen) {
            isExpandedMode = false;
            if (!root.visible) return;

            let shouldJump = (placement.anchorEdge === "top")
                || (placement.isPrimary && isAnyPanelOpen && activePlacement.anchorEdge === "top");

            if (shouldJump) {
                panelBox.x = root.openX;
                return animJump.start();
            }

            panelBox.y = root.topMargin;
            return animSlideOut.start();
        }

        let wasVisible = root.visible;
        let useDrop = (placement.anchorEdge === "top")
            || (previousScreenName !== "" && previousScreenName !== myName && (prevPlacement.anchorEdge === "top" || transDir === "up"));

        if (useDrop) {
            panelBox.x = root.openX;
            if (!wasVisible) panelBox.y = -root.drawerHeight - root.topMargin;
            root.visible = true;
            animDrop.start();
            return;
        }

        panelBox.y = root.topMargin;
        if (!wasVisible) panelBox.x = root.closedX;
        root.visible = true;
        animSlideIn.start();
    }

    Rectangle {
        id: panelBox
        width: root.drawerWidth
        height: root.drawerHeight
        x: root.closedX
        y: root.placement.anchorEdge === "top" ? (-root.drawerHeight - root.topMargin) : root.topMargin
        radius: Metrics.cornerRadius
        color: Qt.alpha(Theme.background, Metrics.drawerOpacity)
        border.color: Qt.alpha(Theme.outline_variant, 0.8)
        border.width: 1

        Loader {
            id: contentLoader
            anchors.fill: parent
            anchors.margins: Math.round(10 * root.s)
            active: true
            asynchronous: true

            sourceComponent: ColumnLayout {
                spacing: root.isExpandedMode ? Math.round(4 * root.s) : Math.round(8 * root.s)

                Behavior on spacing {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                QuickToggles {
                    Layout.fillWidth: true
                    isCompact: root.isExpandedMode
                    scaleFactor: root.s
                }

                HardwareSliders {
                    isCompact: root.isExpandedMode
                    scaleFactor: root.s
                }

                MprisCard {
                    id: mprisCardInstance
                    isScrolledCompact: root.isExpandedMode
                    scaleFactor: root.s
                    onRequestExpand: root.isExpandedMode = false
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    NotificationHistory {
                        id: notifHistory
                        anchors.fill: parent
                        model: root.historyModel
                        scaleFactor: root.s
                        isExpanded: root.isExpandedMode

                        onScrollExpandRequested: root.isExpandedMode = true
                        onScrollCollapseRequested: root.isExpandedMode = false
                    }
                }
            }
        }
    }
}
