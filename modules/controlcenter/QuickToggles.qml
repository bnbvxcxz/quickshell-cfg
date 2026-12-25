// Quick action toggle buttons.
// Provides animated toggles for network, bluetooth, audio mute, DND, and DND states.

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../../config"
import "../../services"

RowLayout {
    id: root

    property bool isCompact: false
    property real scaleFactor: 1.0
    property bool wifiOn: true
    property bool btOn: true

    spacing: Math.round(6 * scaleFactor)

    onVisibleChanged: { if (visible && !radioProbe.running) radioProbe.running = true; }

    function wifiToggleCmd(enable) {
        if (NetworkState.backend === "nm") {
            return enable ? "nmcli radio wifi on" : "nmcli radio wifi off";
        }
        let power = enable ? "on" : "off";
        let rf = enable ? "unblock" : "block";
        if (NetworkState.backend === "iwd") {
            if (NetworkState.kind === "wifi" && NetworkState.iface !== "") {
                return `iwctl device ${NetworkState.iface} set-property Powered ${power} || rfkill ${rf} wifi`;
            }
            return `iface=$(iwctl device list 2>/dev/null | awk '/station/{print $2; exit}'); [ -n "$iface" ] && iwctl device "$iface" set-property Powered ${power} || rfkill ${rf} wifi`;
        }
        return `rfkill ${rf} wifi`;
    }

    Connections {
        target: NetworkState
        function onBackendChanged() {
            if (!radioProbe.running) radioProbe.running = true;
        }
    }

    Process {
        id: radioProbe
        command: [
            "bash", "-c",
            NetworkState.backend === "nm"
                ? "w=$(nmcli radio wifi 2>/dev/null); if [ -z \"$w\" ]; then r=$(rfkill -n -o SOFT list wifi 2>/dev/null | head -n1); [ \"$r\" = \"unblocked\" ] && w=enabled; [ \"$r\" = \"blocked\" ] && w=disabled; fi; b=$(rfkill -n -o SOFT list bluetooth 2>/dev/null | head -n1); echo \"${w:-unknown}:${b:-unknown}\""
                : "r=$(rfkill -n -o SOFT list wifi 2>/dev/null | head -n1); if [ -n \"$r\" ]; then [ \"$r\" = \"unblocked\" ] && w=enabled || w=disabled; elif command -v iwctl >/dev/null 2>&1; then iface=$(iwctl device list 2>/dev/null | awk '/station/{print $2; exit}'); [ -n \"$iface\" ] && iwctl device \"$iface\" show 2>/dev/null | grep -qi \"Powered.*on\" && w=enabled || w=disabled; fi; b=$(rfkill -n -o SOFT list bluetooth 2>/dev/null | head -n1); echo \"${w:-unknown}:${b:-unknown}\""
        ]
        running: true
        stdout: SplitParser {
            onRead: line => {
                let p = line.trim().split(":");
                if (p.length < 2) return;
                let wState = p[0].trim();
                let bState = p[1].trim();
                if (wState === "enabled") root.wifiOn = true;
                else if (wState === "disabled") root.wifiOn = false;
                else Logger.warn("QuickToggles", "Wi-Fi radio probe failed (no nmcli/rfkill/iwctl state)");

                if (bState === "unblocked") root.btOn = true;
                else if (bState === "blocked") root.btOn = false;
                else Logger.warn("QuickToggles", "Bluetooth radio probe failed");
            }
        }
    }

    Repeater {
        model: [
            { icon: "󰤨", kind: "wifi" },
            { icon: "󰂯", onCmd: "rfkill unblock bluetooth", offCmd: "rfkill block bluetooth", kind: "bt" },
            { icon: "󰕾", kind: "mute" },
            { icon: "󰂛", kind: "dnd" }
        ]

        Rectangle {
            id: btn
            required property var modelData

            readonly property bool toggled: {
                if (modelData.kind === "mute") return !HardwareState.isMuted;
                if (modelData.kind === "dnd") return NotificationState.dnd;
                if (modelData.kind === "wifi") return root.wifiOn;
                if (modelData.kind === "bt") return root.btOn;
                return false;
            }

            Layout.fillWidth: true
            Layout.preferredHeight: root.isCompact ? Math.round(24 * root.scaleFactor) : Math.round(32 * root.scaleFactor)
            radius: root.isCompact ? Math.max(4, Metrics.cornerRadius - 4) : Metrics.cornerRadius
            scale: btnMouse.pressed ? 0.96 : 1.0

            color: toggled ? Theme.primary : Qt.alpha(Theme.surface_container_high, Metrics.cardHighOpacity)
            border.color: toggled ? Theme.primary : Qt.alpha(Theme.outline_variant, Metrics.subtleOutlineOpacity)
            border.width: 1

            Behavior on Layout.preferredHeight {
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }
            Behavior on radius {
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }
            Behavior on scale {
                NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
            }
            Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

            Text {
                anchors.centerIn: parent
                text: {
                    if (btn.modelData.kind === "mute") return HardwareState.isMuted ? "󰖁" : "󰕾";
                    if (btn.modelData.kind === "dnd") return NotificationState.dnd ? "󰂛" : "󰂚";
                    return btn.modelData.icon;
                }
                color: btn.toggled ? Theme.on_primary : Theme.primary
                font.family: Typography.family
                font.pixelSize: root.isCompact ? Typography.sizeSmall(root.scaleFactor) : Typography.size(root.scaleFactor)
                font.weight: Typography.weightRegular
            }

            MouseArea {
                id: btnMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    let k = btn.modelData.kind;
                    if (k === "mute") { Logger.debug("QuickToggles", "Toggled mute"); return HardwareState.toggleMute(false); }
                    if (k === "dnd") { NotificationState.toggleDnd(); Logger.debug("QuickToggles", `Toggled DND=${NotificationState.dnd}`); return; }
                    if (k === "wifi") {
                        root.wifiOn = !root.wifiOn;
                        Logger.debug("QuickToggles", `Toggled Wi-Fi=${root.wifiOn} (${NetworkState.backend})`);
                        return HardwareState.runCmd(root.wifiToggleCmd(root.wifiOn));
                    }
                    if (k === "bt") {
                        root.btOn = !root.btOn;
                        Logger.debug("QuickToggles", `Toggled Bluetooth=${root.btOn}`);
                        return HardwareState.runCmd(root.btOn ? btn.modelData.onCmd : btn.modelData.offCmd);
                    }
                }
            }
        }
    }
}
