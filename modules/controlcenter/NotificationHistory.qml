// Scrollable notification center history list.
// Renders grouped notification cards with action execution, inline replies, swipe-to-dismiss, and scroll gestures.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../config"
import "../../services"
import "../../components"

Item {
    id: root

    property var model: NotificationState.histModel
    property real scaleFactor: 1.0
    property bool isExpanded: false

    signal scrollExpandRequested()
    signal scrollCollapseRequested()

    property real wheelAcc: 0

    Timer {
        id: decay
        interval: 140
        running: Math.abs(root.wheelAcc) > 0
        repeat: true
        onTriggered: {
            root.wheelAcc *= 0.5;
            if (Math.abs(root.wheelAcc) < 15) root.wheelAcc = 0;
        }
    }

    onIsExpandedChanged: {
        if (!isExpanded) list.contentY = 0;
    }

    function handleWheel(e) {
        let dy = e.angleDelta.y !== 0 ? e.angleDelta.y : e.pixelDelta.y;
        if (dy === 0) {
            e.accepted = false;
            return;
        }

        // Scrolling down anywhere in the notification section enters compact mode.
        if (!root.isExpanded && dy < 0) {
            e.accepted = true;
            root.wheelAcc += Math.abs(dy);
            if (root.wheelAcc >= 100) {
                root.scrollExpandRequested();
                root.wheelAcc = 0;
            }
            decay.restart();
            return;
        }

        // Scrolling up while already at the top of the list exits compact mode.
        if (root.isExpanded && dy > 0 && list.contentY <= 1) {
            e.accepted = true;
            root.wheelAcc += dy;
            if (root.wheelAcc >= 100) {
                root.scrollCollapseRequested();
                root.wheelAcc = 0;
            }
            decay.restart();
            return;
        }

        if (root.isExpanded) {
            root.wheelAcc = 0;
            let maxY = Math.max(0, list.contentHeight - list.height);
            if (maxY > 0) {
                let deltaPx = e.pixelDelta.y !== 0 ? e.pixelDelta.y : (e.angleDelta.y * 0.55);
                list.contentY = Math.max(0, Math.min(maxY, list.contentY - deltaPx));
                e.accepted = true;
                return;
            }
        }

        root.wheelAcc = 0;
        e.accepted = false;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Math.round(6 * root.scaleFactor)

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Math.round(4 * root.scaleFactor)
            Layout.rightMargin: Math.round(4 * root.scaleFactor)
            Layout.topMargin: Math.round(2 * root.scaleFactor)
            Layout.bottomMargin: Math.round(2 * root.scaleFactor)

            Text {
                text: "Notifications"
                color: Theme.on_surface
                font.family: Typography.family
                font.pixelSize: Typography.size(root.scaleFactor) + 1
                font.bold: Typography.globalBold
                font.weight: Typography.globalWeight
                font.italic: Typography.globalItalic
                Layout.alignment: Qt.AlignVCenter
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: clearText.implicitWidth + Math.round(16 * root.scaleFactor)
                implicitHeight: Math.round(22 * root.scaleFactor)
                radius: Math.round(6 * root.scaleFactor)
                color: clearMouse.containsMouse ? Theme.surface_container_highest : Qt.alpha(Theme.surface_container_high, 0.6)
                border.color: Qt.alpha(Theme.outline_variant, 0.5)
                border.width: 1
                visible: list.count > 0

                Text {
                    id: clearText
                    anchors.centerIn: parent
                    text: "Clear All"
                    color: Theme.primary
                    font.family: Typography.family
                    font.pixelSize: Typography.sizeSmall(root.scaleFactor)
                    font.bold: Typography.globalBold
                    font.weight: Typography.globalWeight
                    font.italic: Typography.globalItalic
                }

                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { Logger.debug("NotifHistory", "Clear All clicked"); NotificationState.clearHistory(); }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.centerIn: parent
                text: "No Notifications"
                color: Qt.alpha(Theme.outline, 0.6)
                font.family: Typography.family
                font.pixelSize: Typography.size(root.scaleFactor)
                font.bold: Typography.globalBold
                font.weight: Typography.globalWeight
                font.italic: Typography.globalItalic
                visible: list.count === 0
            }

            ListView {
                id: list
                anchors.fill: parent
                clip: true
                spacing: Math.round(6 * root.scaleFactor)
                model: root.model
                interactive: root.isExpanded
                boundsBehavior: Flickable.StopAtBounds

                add: Transition {
                    ParallelAnimation {
                        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }
                        NumberAnimation { property: "scale"; from: 0.97; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
                    }
                }
                remove: Transition {
                    NumberAnimation { property: "opacity"; to: 0; duration: 140; easing.type: Easing.OutCubic }
                }
                displaced: Transition {
                    NumberAnimation { properties: "x,y"; duration: 160; easing.type: Easing.OutCubic }
                }

                ScrollIndicator.vertical: ScrollIndicator {
                    active: list.contentHeight > list.height
                    contentItem: Rectangle {
                        implicitWidth: Math.max(3, Math.round(3 * root.scaleFactor))
                        radius: implicitWidth / 2
                        color: Qt.alpha(Theme.outline, 0.45)
                    }
                }

                WheelHandler {
                    target: null
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: e => root.handleWheel(e)
                }

                delegate: NotificationCard {
                    id: histCard
                    required property var model
                    required property int index

                    width: list.width
                    itemData: histCard.model
                    scaleFactor: root.scaleFactor
                    isToast: false

                    onCardClicked: {
                        Logger.debug("NotifHistory", `Clicked #${model.id} (${model.appName})`);
                        NotificationState.activateNotification(model.id, model.appName, model.desktopEntry);
                    }

                    onCloseClicked: {
                        Logger.debug("NotifHistory", `Dismissed #${model.id}`);
                        NotificationState.dismissHistory(model.id);
                    }

                    onActionTriggered: actionId => {
                        Logger.debug("NotifHistory", `Action #${model.id}: ${actionId}`);
                        NotificationState.invokeAction(model.id, actionId);
                    }

                    onInlineReplySent: text => {
                        Logger.debug("NotifHistory", `Inline reply #${model.id}`);
                        NotificationState.sendInlineReply(model.id, text);
                    }
                }
            }

            // Subtle bottom fade cue when more notifications exist below the viewport.
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Math.round(24 * root.scaleFactor)
                z: 2
                opacity: (list.contentHeight > list.height && !list.atYEnd) ? 1.0 : 0.0
                visible: opacity > 0.01

                Behavior on opacity {
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }

                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Qt.alpha(Theme.background, 0.92) }
                }
            }
        }
    }
}
