// Compositor ABI facade.
// Dynamically loads only the active compositor backend (Niri, Hyprland, etc.) via Loader.

pragma Singleton
import QtQuick
import Quickshell

Item {
    id: root

    readonly property string compositor: {
        if (Quickshell.env("NIRI_SOCKET")) return "niri";
        return "hyprland";
    }

    Loader {
        id: backendLoader
        source: Qt.resolvedUrl(`backends/${root.compositor === "niri" ? "NiriBackend.qml" : "HyprlandBackend.qml"}`)
    }

    readonly property var backend: backendLoader.item
    Component.onCompleted: Logger.info("Compositor", `Using ${compositor} backend`)

    readonly property int activeWsId: backend ? backend.activeWsId : 1
    readonly property string focusMon: backend ? backend.focusMon : ""
    readonly property var activeTop: backend ? backend.activeTop : null
    readonly property string activeWinTitle: backend ? backend.activeWinTitle : ""
    readonly property var workspaces: backend ? backend.workspaces : []

    onActiveWsIdChanged: Logger.debug("Compositor", `Focused workspace -> ${activeWsId}${focusMon ? " (" + focusMon + ")" : ""}`)

    readonly property var monitors: {
        let raw = (backend && backend.monitorLayouts && backend.monitorLayouts.length > 0)
            ? backend.monitorLayouts
            : [];

        let list = [];
        if (raw.length > 0) {
            for (let i = 0; i < raw.length; i++) {
                let m = raw[i];
                if (!m || !m.name) continue;
                let w = Math.max(1, Number(m.width || 1920));
                let h = Math.max(1, Number(m.height || 1080));
                let x = Number(m.x || 0);
                let y = Number(m.y || 0);
                list.push({
                    name: m.name,
                    x: x,
                    y: y,
                    width: w,
                    height: h,
                    cx: x + w / 2,
                    cy: y + h / 2,
                    isPrimary: !!m.isPrimary
                });
            }
        } else {
            let screens = Quickshell.screens || [];
            for (let i = 0; i < screens.length; i++) {
                let s = screens[i];
                if (!s) continue;
                let w = Math.max(1, Number(s.width || 1920));
                let h = Math.max(1, Number(s.height || 1080));
                let x = Number(s.x || 0);
                let y = Number(s.y || 0);
                list.push({
                    name: s.name || `screen-${i}`,
                    x: x,
                    y: y,
                    width: w,
                    height: h,
                    cx: x + w / 2,
                    cy: y + h / 2,
                    isPrimary: false
                });
            }
        }

        if (list.length === 0) return [];

        // Pick one primary deterministically: backend flag -> origin (0,0) -> closest to (0,0).
        let priIdx = -1;
        for (let i = 0; i < list.length; i++) {
            if (list[i].isPrimary) { priIdx = i; break; }
        }
        if (priIdx < 0) {
            for (let i = 0; i < list.length; i++) {
                if (list[i].x === 0 && list[i].y === 0) { priIdx = i; break; }
            }
        }
        if (priIdx < 0) {
            let bestDist = Infinity;
            for (let i = 0; i < list.length; i++) {
                let d = Math.hypot(list[i].x, list[i].y);
                if (d < bestDist) {
                    bestDist = d;
                    priIdx = i;
                }
            }
        }
        for (let i = 0; i < list.length; i++) {
            list[i].isPrimary = (i === priIdx);
        }
        return list;
    }

    readonly property var primaryMonitor: {
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].isPrimary) return monitors[i];
        }
        return monitors.length > 0 ? monitors[0] : null;
    }

    function screenPlacement(name) {
        if (backend && typeof backend.ensureOutput === "function" && name) backend.ensureOutput(name);

        let target = null;
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].name === name) { target = monitors[i]; break; }
        }
        if (!target) {
            return {
                name: name || "",
                isPrimary: monitors.length === 0,
                x: 0,
                y: 0,
                width: 1920,
                height: 1080,
                dx: 0,
                dy: 0,
                anchorEdge: "right"
            };
        }

        let pri = primaryMonitor || target;
        let dx = target.cx - pri.cx;
        let dy = target.cy - pri.cy;
        let deadzone = 32;
        let edge = "right";

        if (!target.isPrimary) {
            if (Math.abs(dx) >= Math.abs(dy)) {
                edge = (dx < -deadzone) ? "top" : "left";
            } else {
                edge = (dy < -deadzone) ? "top" : "right";
            }
        }

        return {
            name: target.name,
            isPrimary: target.isPrimary,
            x: target.x,
            y: target.y,
            width: target.width,
            height: target.height,
            dx: dx,
            dy: dy,
            anchorEdge: edge
        };
    }

    function transitionDirection(fromName, toName) {
        if (!fromName || !toName || fromName === toName) return "none";
        let fromPl = screenPlacement(fromName);
        let toPl = screenPlacement(toName);
        let dx = (toPl.x + toPl.width / 2) - (fromPl.x + fromPl.width / 2);
        let dy = (toPl.y + toPl.height / 2) - (fromPl.y + fromPl.height / 2);
        let deadzone = 32;
        if (Math.abs(dx) <= deadzone && Math.abs(dy) <= deadzone) return "none";
        if (Math.abs(dx) >= Math.abs(dy)) return dx > 0 ? "right" : "left";
        return dy > 0 ? "down" : "up";
    }

    function dispatchWorkspace(id) { if (backend) backend.dispatchWorkspace(id); }
    function stepWorkspace(dir) { if (backend) backend.stepWorkspace(dir); }
    function focusApp(appName, desktopEntry) { if (backend) backend.focusApp(appName, desktopEntry); }
    function resolveMode(name) {
        let p = screenPlacement(name);
        if (p.isPrimary) return 0;
        return (p.dx < -32) ? 2 : 1;
    }
}
