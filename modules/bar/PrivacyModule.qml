// Status bar PipeWire privacy indicator (optional drop-in module).
// Uses native Pipewire.nodes to detect active microphone and screen-share capture streams.

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import "../../config"
import "../../components"

BarModule {
    id: root

    clickable: false
    wheelEnabled: false

    function isRelevantCapture(n) {
        if (!n || !n.isStream || n.isSink) return false;
        if (n.ready !== undefined && !n.ready) return false;

        let props = n.properties || ({});
        let label = String(
            (n.name || "") + " " + (n.description || "") + " " +
            (props["application.name"] || "") + " " + (props["node.name"] || "")
        ).toLowerCase();

        // Ignore shell's own cava visualizer and self-capture nodes.
        if (label.includes("cava") || label.includes("quickshell")) return false;
        if (props["stream.is-live"] === "false") return false;
        return true;
    }

    readonly property bool hasMic: {
        let vals = (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : [];
        for (let i = 0; i < vals.length; i++) {
            let n = vals[i];
            if (isRelevantCapture(n) && n.audio !== null) return true;
        }
        return false;
    }

    readonly property bool hasScreen: {
        let vals = (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : [];
        for (let i = 0; i < vals.length; i++) {
            let n = vals[i];
            if (isRelevantCapture(n) && n.audio === null) return true;
        }
        return false;
    }

    visible: hasMic || hasScreen
    Layout.preferredWidth: visible ? -1 : 0
    moduleColor: Theme.error_container

    BarModule.Icon {
        visible: root.hasMic
        text: "󰍬"
        color: Theme.on_error_container
        scaleFactor: root.scaleFactor
    }

    BarModule.Icon {
        visible: root.hasScreen
        text: "󰹑"
        color: Theme.on_error_container
        scaleFactor: root.scaleFactor
    }
}
