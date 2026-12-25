// System environment state monitor.
// Uses native UPower (battery) and check_updates.sh; network state is delegated to NetworkState.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../config"
import "."

Item {
    id: root

    function simulateBattery(pct, status) {
        batTestActive = true;
        Logger.debug("System", `Simulate battery pct=${pct} status=${status || "Discharging"}`);
        setBatteryState(parseInt(pct) || 0, status || "Discharging");
    }

    function simulateWifi(ssid, signal) {
        NetworkState.simulateWifi(ssid, signal);
    }

    function simulateEthernet(ip) {
        NetworkState.simulateEthernet(ip);
    }

    function simulateUpdates(arch, aur, flatpak) {
        updArch = parseInt(arch) || 0;
        totArch = 800;
        updAur = parseInt(aur) || 0;
        totAur = 50;
        updFlatpak = parseInt(flatpak) || 0;
        totFlatpak = 20;
        Logger.debug("System", `Simulate updates arch=${updArch} aur=${updAur} flatpak=${updFlatpak}`);
    }

    function resetSimulation() {
        batTestActive = false;
        Logger.debug("System", "Reset simulation to live state");
        syncUPower();
        NetworkState.resetSimulation();
        refreshUpdates();
    }

    property int updArch: 0
    property int totArch: 1
    property int updAur: 0
    property int totAur: 1
    property int updFlatpak: 0
    property int totFlatpak: 1

    readonly property int updCount: updArch + updAur + updFlatpak
    readonly property real archRatio: updArch / Math.max(1, totArch)
    readonly property real aurRatio: updAur / Math.max(1, totAur)
    readonly property real flatpakRatio: updFlatpak / Math.max(1, totFlatpak)

    readonly property int archState: {
        if (updArch === 0) return 0;
        if (archRatio >= 0.05) return 2;
        if (archRatio >= 0.02) return 1;
        return 0;
    }

    readonly property int aurState: {
        if (updAur === 0) return 0;
        if (aurRatio >= 0.15) return 2;
        if (aurRatio >= 0.05) return 1;
        return 0;
    }

    readonly property int flatpakState: {
        if (updFlatpak === 0) return 0;
        if (flatpakRatio >= 0.40) return 2;
        if (flatpakRatio >= 0.20) return 1;
        return 0;
    }

    readonly property int avgState: {
        if (updCount === 0) return 0;
        let avg = (archState + aurState + flatpakState) / 3.0;
        if (avg >= 1.34) return 2;
        if (avg >= 0.67) return 1;
        return 0;
    }

    property bool batTestActive: false
    property bool idleInhibited: false
    property bool batPresent: false
    property int batPct: 100
    property string batStatus: "Discharging"
    property string batIco: "󰁹"
    property string batCap: "100%"
    readonly property bool isBatCharging: batStatus === "Charging" || batStatus === "Full"

    readonly property bool netTestActive: NetworkState.netTestActive
    readonly property string netIcon: NetworkState.netIcon
    readonly property string netName: NetworkState.netName
    readonly property string netTxt: NetworkState.netTxt

    readonly property var batDev: UPower.displayDevice

    function syncUPower() {
        if (root.batTestActive) return;
        if (!batDev || !batDev.ready || !batDev.isPresent || !batDev.isLaptopBattery) {
            root.batPresent = false;
            return;
        }

        let pct = batDev.percentage <= 1.0 ? Math.round(batDev.percentage * 100) : Math.round(batDev.percentage);
        let st = "Discharging";
        if (batDev.state === UPowerDeviceState.Charging) st = "Charging";
        else if (batDev.state === UPowerDeviceState.FullyCharged) st = "Full";

        setBatteryState(pct, st);
    }

    Connections {
        target: root.batDev || null
        function onPercentageChanged() { root.syncUPower() }
        function onStateChanged() { root.syncUPower() }
        function onReadyChanged() { root.syncUPower() }
        function onIsPresentChanged() { root.syncUPower() }
    }

    Component.onCompleted: {
        syncUPower();
    }

    function setBatteryState(cap, stat) {
        let clamped = Math.max(0, Math.min(100, cap));
        if (!root.batPresent || root.batPct !== clamped || root.batStatus !== stat) {
            Logger.debug("System", `Battery -> ${clamped}% (${stat})`);
        }
        root.batPresent = true;
        root.batPct = clamped;
        root.batStatus = stat;
        root.batCap = `${clamped}%`;

        if (stat === "Charging" || stat === "Full") {
            let chg = ["󰢜", "󰂆", "󰂇", "󰂈", "󰢝", "󰂉", "󰢞", "󰂊", "󰂋", "󰂅"];
            root.batIco = chg[Math.min(9, Math.floor(clamped / 10))];
            return;
        }

        let icons = ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"];
        root.batIco = icons[Math.min(9, Math.floor(clamped / 10))];
    }

    function refreshUpdates() {
        if (!updProc.running) {
            Logger.debug("System", "Refreshing package updates");
            updProc.running = true;
        }
    }

    Process {
        id: updProc
        command: [Commands.checkUpdatesScript]
        running: true
        stdout: SplitParser {
            onRead: d => {
                let p = d.trim().split(":");
                if (p.length < 6) return;

                root.updArch = parseInt(p[0]) || 0;
                root.totArch = parseInt(p[1]) || 1;
                root.updAur = parseInt(p[2]) || 0;
                root.totAur = parseInt(p[3]) || 1;
                root.updFlatpak = parseInt(p[4]) || 0;
                root.totFlatpak = parseInt(p[5]) || 1;
                Logger.debug("System", `Updates arch=${root.updArch} aur=${root.updAur} flatpak=${root.updFlatpak}`);
            }
        }
        onExited: (code, status) => {
            if (code !== 0) Logger.warn("System", `check_updates.sh exited with code ${code}`);
        }
    }

    Process {
        id: idleInhibitor
        command: ["systemd-inhibit", "--what=idle", "--who=quickshell", "--why=Bar inhibitor", "sleep", "infinity"]
        onExited: (code, status) => {
            if (root.idleInhibited) {
                root.idleInhibited = false;
                Logger.warn("System", `Idle inhibitor exited unexpectedly (code=${code})`);
            }
        }
    }

    function toggleIdleInhibit() {
        root.idleInhibited = !root.idleInhibited;
        // Toggling running = false cleanly stops the child process in Quickshell.
        idleInhibitor.running = root.idleInhibited;
        Logger.debug("System", `Idle inhibitor ${root.idleInhibited ? "enabled" : "disabled"}`);
    }

    Timer {
        interval: 1800000
        running: true
        repeat: true
        onTriggered: root.refreshUpdates()
    }
}
