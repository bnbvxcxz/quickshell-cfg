// Network connectivity state monitor.
// Uses native Quickshell.Networking (NetworkManager) with standalone iwd fallback polling.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "."

Item {
    id: root

    property string backend: "none"       // "nm" | "iwd" | "none"
    property string kind: "none"          // "wired" | "wifi" | "none"
    property string state: "disconnected" // "disconnected" | "connecting" | "limited" | "connected"
    property string ssid: ""
    property string netName: "disconnected"
    property int signal: -1               // 0-100, -1 when unknown
    property int rssiDbm: 0               // negative dBm on iwd, 0 when unknown
    property string iface: ""
    property string netIcon: "󰤭"
    property string netTxt: "󰤭   disconnected"

    property bool netTestActive: false
    property var activeNetwork: null
    property var _iwdBuf: []

    function iconFor(kindVal, stateVal, sigVal) {
        if (stateVal === "disconnected" || kindVal === "none") return "󰤭";
        if (stateVal === "connecting") return kindVal === "wired" ? "󰌚" : "󰤯";
        if (stateVal === "limited") return kindVal === "wired" ? "󰈂" : "󰤫";
        if (kindVal === "wired") return "󰈀";
        if (sigVal < 0) return "󰤯";
        if (sigVal >= 75) return "󰤨";
        if (sigVal >= 50) return "󰤥";
        if (sigVal >= 25) return "󰤢";
        return "󰤟";
    }

    function applyState(nextKind, nextState, nextSsid, nextName, nextSig, nextRssi, nextIface) {
        let ico = iconFor(nextKind, nextState, nextSig);
        let txt = `${ico}   ${nextName}`;
        if (root.kind !== nextKind || root.state !== nextState || root.netName !== nextName || root.netIcon !== ico) {
            Logger.debug("Network", `${nextKind}/${nextState} (${nextName}, sig=${nextSig})`);
        }
        root.kind = nextKind;
        root.state = nextState;
        root.ssid = nextSsid;
        root.netName = nextName;
        root.signal = nextSig;
        root.rssiDbm = nextRssi;
        root.iface = nextIface;
        root.netIcon = ico;
        root.netTxt = txt;
    }

    function rssiToPercent(dbm) {
        return Math.max(0, Math.min(100, 2 * (dbm + 100)));
    }

    function nmConnectivityIsLimited() {
        let c = Networking.connectivity;
        return c === NetworkConnectivity.Portal
            || c === NetworkConnectivity.Limited
            || c === NetworkConnectivity.None;
    }

    function simulateWifi(simSsid, simSignal) {
        root.netTestActive = true;
        let clean = String(simSsid || "").trim();
        if (!clean || clean === "disconnected") {
            Logger.debug("Network", "Simulate wifi -> disconnected");
            applyState("none", "disconnected", "", "disconnected", -1, 0, "");
            return;
        }
        let parsed = parseInt(simSignal);
        let sig = isNaN(parsed) ? -1 : Math.max(0, Math.min(100, parsed));
        Logger.debug("Network", `Simulate wifi ssid=${clean} signal=${sig}`);
        applyState("wifi", "connected", clean, clean, sig, 0, "wlan0");
    }

    function simulateEthernet(ip) {
        root.netTestActive = true;
        let label = String(ip || "").trim() || "10.0.0.2/24";
        Logger.debug("Network", `Simulate ethernet ip=${label}`);
        applyState("wired", "connected", "", label, -1, 0, "eth0");
    }

    function resetSimulation() {
        root.netTestActive = false;
        Logger.debug("Network", "Reset network simulation to live state");
        if (root.backend === "nm") syncNm();
        else if (root.backend === "iwd") pollIwd();
        else applyState("none", "disconnected", "", "disconnected", -1, 0, "");
    }

    function syncNm() {
        if (root.netTestActive || root.backend !== "nm") return;
        let devs = (Networking.devices && Networking.devices.values) ? Networking.devices.values : [];

        // Prefer active wired link if connected.
        for (let i = 0; i < devs.length; i++) {
            let d = devs[i];
            if (d && d.type === DeviceType.Wired && (d.connected || d.state === ConnectionState.Connected)) {
                root.activeNetwork = null;
                let st = nmConnectivityIsLimited() ? "limited" : "connected";
                applyState("wired", st, "", d.name || "Ethernet", -1, 0, d.name || "");
                return;
            }
        }

        // Otherwise check active Wi-Fi device and its connected network.
        for (let i = 0; i < devs.length; i++) {
            let d = devs[i];
            if (!d || d.type !== DeviceType.Wifi) continue;
            if (!d.connected && d.state !== ConnectionState.Connected) continue;

            let nets = (d.networks && d.networks.values) ? d.networks.values : [];
            let activeNet = null;
            for (let j = 0; j < nets.length; j++) {
                let n = nets[j];
                if (n && (n.connected || n.state === ConnectionState.Connected)) {
                    activeNet = n;
                    break;
                }
            }

            root.activeNetwork = activeNet;
            let st = nmConnectivityIsLimited() ? "limited" : "connected";

            if (!activeNet) {
                applyState("wifi", st, "", d.name || "wifi", -1, 0, d.name || "");
                return;
            }

            let rawSig = activeNet.signalStrength;
            let sig = -1;
            if (rawSig !== undefined && rawSig !== null && !isNaN(rawSig) && rawSig >= 0) {
                sig = rawSig <= 1.0 ? Math.round(rawSig * 100) : Math.round(rawSig);
                sig = Math.max(0, Math.min(100, sig));
            }
            let ssidName = (activeNet.name || "").trim();
            applyState("wifi", st, ssidName, ssidName || d.name || "wifi", sig, 0, d.name || "");
            return;
        }

        // Fall back to any device currently in the connecting state.
        for (let i = 0; i < devs.length; i++) {
            let d = devs[i];
            if (!d || d.state !== ConnectionState.Connecting) continue;
            let k = d.type === DeviceType.Wired ? "wired" : "wifi";
            let connectingNet = null;
            if (k === "wifi" && d.networks && d.networks.values) {
                let nets = d.networks.values;
                for (let j = 0; j < nets.length; j++) {
                    if (nets[j] && nets[j].state === ConnectionState.Connecting) {
                        connectingNet = nets[j];
                        break;
                    }
                }
            }
            root.activeNetwork = connectingNet;
            let ssidName = (connectingNet && connectingNet.name) ? connectingNet.name.trim() : "";
            applyState(k, "connecting", ssidName, ssidName || d.name || "connecting", -1, 0, d.name || "");
            return;
        }

        root.activeNetwork = null;
        applyState("none", "disconnected", "", "disconnected", -1, 0, "");
    }

    Connections {
        target: Networking
        function onConnectivityChanged() { root.syncNm(); }
    }

    Connections {
        target: Networking.devices || null
        function onValuesChanged() { root.syncNm(); }
    }

    Connections {
        target: root.activeNetwork || null
        function onSignalStrengthChanged() { root.syncNm(); }
        function onNameChanged() { root.syncNm(); }
        function onStateChanged() { root.syncNm(); }
        function onConnectedChanged() { root.syncNm(); }
    }

    Repeater {
        model: Networking.devices ? Networking.devices.values : []
        Item {
            required property var modelData
            Connections {
                target: modelData || null
                function onConnectedChanged() { root.syncNm(); }
                function onStateChanged() { root.syncNm(); }
            }
            Connections {
                target: (modelData && modelData.networks) ? modelData.networks : null
                function onValuesChanged() { root.syncNm(); }
            }
            Component.onCompleted: root.syncNm()
        }
    }

    function pollIwd() {
        if (root.netTestActive || root.backend !== "iwd" || iwdProc.running) return;
        root._iwdBuf = [];
        iwdProc.running = true;
    }

    function parseIwdOutput(lines) {
        if (root.netTestActive || root.backend !== "iwd") return;

        let ifaceName = "";
        let stationState = "";
        let connectedNet = "";
        let rssi = 0;
        let hasRssi = false;
        let avgRssi = 0;
        let hasAvgRssi = false;

        for (let i = 0; i < lines.length; i++) {
            let line = lines[i].replace(/\x1b\[[0-9;]*m/g, "").trim();
            if (!line) continue;

            if (line.startsWith("WIRED:")) {
                let wiredIf = line.slice(6).trim();
                applyState("wired", "connected", "", wiredIf || "Ethernet", -1, 0, wiredIf);
                return;
            }
            if (line.startsWith("IFACE:")) {
                ifaceName = line.slice(6).trim();
                continue;
            }

            let stateMatch = line.match(/^State\s+(.+)$/);
            if (stateMatch) {
                stationState = stateMatch[1].trim().toLowerCase();
                continue;
            }

            let netMatch = line.match(/^Connected network\s+(.+)$/);
            if (netMatch) {
                connectedNet = netMatch[1].trim();
                continue;
            }

            let rssiMatch = line.match(/^RSSI\s+(-?\d+)\s*dBm$/);
            if (rssiMatch) {
                rssi = parseInt(rssiMatch[1]);
                hasRssi = !isNaN(rssi);
                continue;
            }

            let avgMatch = line.match(/^AverageRSSI\s+(-?\d+)\s*dBm$/);
            if (avgMatch) {
                avgRssi = parseInt(avgMatch[1]);
                hasAvgRssi = !isNaN(avgRssi);
            }
        }

        if (stationState === "connected") {
            let dbm = hasRssi ? rssi : (hasAvgRssi ? avgRssi : 0);
            let sig = (hasRssi || hasAvgRssi) ? rssiToPercent(dbm) : -1;
            applyState("wifi", "connected", connectedNet, connectedNet || ifaceName || "wifi", sig, dbm, ifaceName);
            return;
        }

        if (stationState === "connecting" || stationState === "roaming" || stationState === "autoconnecting") {
            applyState("wifi", "connecting", connectedNet, connectedNet || ifaceName || "connecting", -1, 0, ifaceName);
            return;
        }

        applyState("none", "disconnected", "", "disconnected", -1, 0, ifaceName);
    }

    Process {
        id: nmProbeProc
        command: ["systemctl", "is-active", "--quiet", "NetworkManager"]
        onExited: (code, status) => {
            if (code === 0 && Networking.backend === NetworkBackendType.NetworkManager) {
                if (root.backend !== "nm") {
                    root.backend = "nm";
                    Logger.info("Network", "Using NetworkManager backend");
                }
                iwdPollTimer.stop();
                root.syncNm();
                return;
            }
            root.activeNetwork = null;
            root.backend = "none";
            if (!iwdProbeProc.running) {
                iwdProbeProc.running = true;
            }
        }
    }

    Process {
        id: iwdProbeProc
        command: ["sh", "-c", "command -v iwctl >/dev/null 2>&1 && { [ -d /run/iwd ] || pgrep -x iwd >/dev/null 2>&1; }"]
        onExited: (code, status) => {
            if (code === 0) {
                root.activeNetwork = null;
                root.backend = "iwd";
                Logger.info("Network", "Using standalone iwd backend");
                root.pollIwd();
                return;
            }
            root.activeNetwork = null;
            root.backend = "none";
            Logger.info("Network", "No active network backend (NM/iwd unavailable)");
            root.applyState("none", "disconnected", "", "disconnected", -1, 0, "");
        }
    }

    Process {
        id: iwdProc
        command: [
            "sh",
            "-c",
            "for d in /sys/class/net/*; do " +
            "  [ -e \"$d/device\" ] && [ ! -d \"$d/wireless\" ] || continue; " +
            "  [ \"$(cat \"$d/operstate\" 2>/dev/null)\" = \"up\" ] || continue; " +
            "  [ \"$(cat \"$d/carrier\" 2>/dev/null)\" = \"1\" ] || continue; " +
            "  printf 'WIRED:%s\\n' \"${d##*/}\"; exit 0; " +
            "done; " +
            "iface=$(iwctl station list 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | " +
            "  awk '!/^---/ && NF>=2 && $1!=\"Name\" && $1!=\"Devices\" { " +
            "    if ($2==\"connected\" || $2==\"connecting\") { print $1; found=1; exit } " +
            "    if (!first) first=$1 " +
            "  } END { if (!found && first) print first }'); " +
            "[ -n \"$iface\" ] || exit 0; " +
            "printf 'IFACE:%s\\n' \"$iface\"; " +
            "iwctl station \"$iface\" show 2>/dev/null"
        ]
        stdout: SplitParser {
            onRead: d => root._iwdBuf.push(d)
        }
        onExited: (code, status) => root.parseIwdOutput(root._iwdBuf)
    }

    Timer {
        id: iwdPollTimer
        interval: 5000
        running: root.backend === "iwd" && !root.netTestActive
        repeat: true
        onTriggered: root.pollIwd()
    }

    function initBackend() {
        if (Networking.backend === NetworkBackendType.NetworkManager) {
            if (!nmProbeProc.running) {
                nmProbeProc.running = true;
            }
            return;
        }
        root.activeNetwork = null;
        root.backend = "none";
        if (!iwdProbeProc.running) {
            iwdProbeProc.running = true;
        }
    }

    Component.onCompleted: root.initBackend()
}
