//@ pragma UseQApplication
//@ pragma Env QT_LOGGING_RULES=qt.qpa.services.warning=false;qt.qpa.wayland.textinput=false
// Quickshell application entry point.
// Instantiates multi-screen variants, coordinates drawer state, and exposes IPC command targets.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "./config"
import "./services"
import "./modules/bar"
import "./modules/controlcenter"
import "./modules/notifications"
import "./modules/osd"

Scope {
    id: shellRoot

    function resolveTargetScreen(preferred, fallback) {
        let screens = Quickshell.screens;
        if (!screens || screens.length === 0) return "";
        let candidates = [preferred, fallback];
        for (let c = 0; c < candidates.length; c++) {
            let name = candidates[c];
            if (!name) continue;
            for (let i = 0; i < screens.length; i++) {
                if (screens[i] && screens[i].name === name) return name;
            }
        }
        return (screens[0] && screens[0].name) ? screens[0].name : "";
    }

    property string lastPointerScreen: ""
    onLastPointerScreenChanged: Metrics.pointerScreen = lastPointerScreen
    property string actScr: resolveTargetScreen("", "")
    property string prevScr: actScr
    property bool panelOpen: false
    property double panelOpenedAt: 0

    onPanelOpenChanged: {
        NotificationState.panelOpen = panelOpen;
        if (panelOpen) {
            panelOpenedAt = Date.now();
            lastWinAddr = (actWin && actWin.address) ? actWin.address : "";
        }
    }

    Connections {
        target: NotificationState
        function onToggleRequested(screenName) { shellRoot.togglePanel(screenName); }
    }

    readonly property var actWin: CompositorAdapter.activeTop
    property string lastWinAddr: ""

    onActWinChanged: {
        if (!actWin) return;
        let addr = actWin.address || "";
        if (panelOpen && lastWinAddr !== "" && addr !== lastWinAddr) {
            // Ignore Niri focus settle right after opening the drawer.
            if (Date.now() - panelOpenedAt > 250) panelOpen = false;
        }
        lastWinAddr = addr;
    }

    readonly property string focMon: CompositorAdapter.focusMon
    readonly property string targetScreen: resolveTargetScreen(lastPointerScreen, focMon)

    onFocMonChanged: {
        // Explicit compositor focus change supersedes prior pointer hover screen.
        lastPointerScreen = "";
        if (!panelOpen || focMon === "") return;
        let resolved = resolveTargetScreen(focMon, "");
        if (!resolved || resolved === actScr) return;
        prevScr = actScr;
        actScr = resolved;
    }

    Variants {
        model: Quickshell.screens
        delegate: BarWindow {
            required property var modelData
            screen: modelData
            onPointerEntered: screenName => {
                shellRoot.lastPointerScreen = screenName;
                if (shellRoot.panelOpen && screenName !== shellRoot.actScr) {
                    shellRoot.prevScr = shellRoot.actScr;
                    shellRoot.actScr = screenName;
                }
            }
        }
    }

    // Declared before ControlCenterWindow so clicking anywhere outside the drawer closes it.
    Variants {
        model: Quickshell.screens
        delegate: PanelWindow {
            required property var modelData
            screen: modelData
            visible: shellRoot.panelOpen && shellRoot.actScr !== ""
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "quickshell-drawer-backdrop"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            // Keep the top bar clickable so pill clicks toggle/switch instead of hitting the backdrop.
            margins.top: Metrics.scaled(Metrics.baseBarHeight, Metrics.scaleFor(modelData))
            color: "transparent"

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onEntered: {
                    if (!modelData || !modelData.name) return;
                    shellRoot.lastPointerScreen = modelData.name;
                    if (modelData.name !== shellRoot.actScr) {
                        shellRoot.prevScr = shellRoot.actScr;
                        shellRoot.actScr = modelData.name;
                    }
                }
                onClicked: {
                    Logger.debug("Drawer", "Backdrop click -> close");
                    shellRoot.panelOpen = false;
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: ControlCenterWindow {
            required property var modelData
            screen: modelData
            historyModel: NotificationState.histModel
            isTargetScreen: shellRoot.panelOpen && (modelData !== null && modelData.name === shellRoot.actScr)
            isAnyPanelOpen: shellRoot.panelOpen
            activeScreenName: shellRoot.actScr
            previousScreenName: shellRoot.prevScr
            onRequestClose: shellRoot.panelOpen = false
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: NotificationToast {
            required property var modelData
            screen: modelData
            model: NotificationState.toastModel
            isTargetScreen: modelData !== null && modelData.name === shellRoot.targetScreen
        }
    }

    Variants {
        model: Quickshell.screens
        delegate: OsdWindow {
            required property var modelData
            screen: modelData
            isTargetScreen: modelData !== null && modelData.name === shellRoot.targetScreen
        }
    }

    IpcHandler {
        target: "drawer"
        function toggle() { shellRoot.togglePanel(""); }
        function open() {
            let tgt = shellRoot.resolveTargetScreen(shellRoot.lastPointerScreen, CompositorAdapter.focusMon);
            if (!tgt) return;
            shellRoot.prevScr = shellRoot.actScr ? shellRoot.actScr : tgt;
            shellRoot.actScr = tgt;
            shellRoot.panelOpen = true;
            Logger.debug("Drawer", `IPC open -> ${tgt}`);
        }
        function close() {
            shellRoot.panelOpen = false;
            Logger.debug("Drawer", "IPC close");
        }
    }

    IpcHandler {
        target: "osd"
        function show(jsonStr: string) {
            try {
                let d = JSON.parse(jsonStr);
                let val = d.value !== undefined ? d.value : 0.5;
                HardwareState.osdTriggered(d.type || "volume", val, d.icon || HardwareState.volumeIcon, !!d.muted);
            } catch (err) {
                Logger.warn("OSD", "Parse error: " + err);
            }
        }
    }

    IpcHandler {
        target: "dnd"
        function toggle() { NotificationState.toggleDnd(); }
        function on() { NotificationState.dnd = true; }
        function off() { NotificationState.dnd = false; }
    }

    IpcHandler {
        target: "updates"
        function refresh() { SystemState.refreshUpdates(); }
    }

    IpcHandler {
        target: "hw"
        function volUp() { HardwareState.adjustVolume(1); }
        function volDown() { HardwareState.adjustVolume(-1); }
        function volMute() { HardwareState.toggleMute(); }
        function briUp() { HardwareState.adjustBrightness(1); }
        function briDown() { HardwareState.adjustBrightness(-1); }
        function micMute() { HardwareState.toggleMicMute(); }
        function capsToggle() { HardwareState.toggleCaps(); }
    }

    IpcHandler {
        target: "test"
        function battery(pct: string, status: string) { SystemState.simulateBattery(pct, status); }
        function wifi(ssid: string, signal: string) { NetworkState.simulateWifi(ssid, signal); }
        function ethernet(ip: string) { NetworkState.simulateEthernet(ip); }
        function updates(arch: string, aur: string, flatpak: string) { SystemState.simulateUpdates(arch, aur, flatpak); }
        function reset() { SystemState.resetSimulation(); NetworkState.resetSimulation(); }
    }

    IpcHandler {
        target: "log"
        function level(lvl: string) { Logger.setLevel(lvl); }
    }

    IpcHandler {
        target: "theme"
        function reload() { Logger.info("Theme", "Reloading theme colors"); Theme.reload(); }
        function hardReload() { Logger.info("Theme", "Hard-reloading Quickshell"); Quickshell.reload(""); }
    }

    function togglePanel(targetScreen) {
        let tgt = resolveTargetScreen(targetScreen || lastPointerScreen, CompositorAdapter.focusMon);
        if (!tgt) return;

        if (shellRoot.panelOpen) {
            if (targetScreen && tgt !== shellRoot.actScr) {
                shellRoot.prevScr = shellRoot.actScr;
                shellRoot.actScr = tgt;
                Logger.debug("Drawer", `Switched to ${tgt} (prev=${shellRoot.prevScr})`);
                return;
            }
            shellRoot.panelOpen = false;
            Logger.debug("Drawer", `Closed (was on ${shellRoot.actScr})`);
            return;
        }

        shellRoot.prevScr = shellRoot.actScr ? shellRoot.actScr : tgt;
        shellRoot.actScr = tgt;
        shellRoot.panelOpen = true;
        Logger.debug("Drawer", `Opened on ${tgt} (prev=${shellRoot.prevScr})`);
    }
}
