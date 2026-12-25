// Status bar network indicator (Ethernet or Wi-Fi).
// Displays health-aware glyph and connection name, launching nmtui or impala/iwctl on click.

import QtQuick
import "../../config"
import "../../services"
import "../../components"

BarModule {
    id: root

    readonly property color statusColor: {
        if (NetworkState.state === "limited") return Theme.error;
        if (NetworkState.state === "disconnected") return Theme.on_surface_variant;
        if (NetworkState.state === "connecting") return Theme.tertiary;
        return Theme.primary;
    }

    onClicked: {
        if (NetworkState.backend === "iwd") {
            Logger.debug("Network", `Click -> open ${Commands.iwdManager}/${Commands.iwdFallback}`);
            HardwareState.runCmd([
                Commands.terminal, "--class", "quickshell_nmtui", "-e",
                "sh", "-c", `command -v ${Commands.iwdManager} >/dev/null 2>&1 && exec ${Commands.iwdManager}; exec ${Commands.iwdFallback}`
            ]);
            return;
        }
        Logger.debug("Network", `Click -> open ${Commands.netManager}`);
        HardwareState.runCmd([Commands.terminal, "--class", "quickshell_nmtui", "-e", Commands.netManager]);
    }

    BarModule.Icon {
        text: NetworkState.netIcon
        color: root.statusColor
        scaleFactor: root.scaleFactor

        Behavior on color { ColorAnimation { duration: 150 } }
    }

    BarModule.Label {
        text: NetworkState.netName
        color: root.statusColor
        scaleFactor: root.scaleFactor

        Behavior on color { ColorAnimation { duration: 150 } }
    }
}
