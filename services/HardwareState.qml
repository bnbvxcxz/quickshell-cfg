// Hardware state management singleton.
// Uses native PipeWire bindings for audio/mic and brightnessctl for display backlight.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "."

Item {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    PwObjectTracker {
        objects: [root.sink, root.source]
    }

    readonly property real volume: (sink && sink.audio) ? Math.max(0.0, Math.min(1.0, sink.audio.volume)) : 0.0
    readonly property bool isMuted: (sink && sink.audio) ? !!sink.audio.muted : false

    property real brightness: 0.5
    property bool isCapsOn: false

    signal osdTriggered(string type, real value, string icon, bool muted)


    function iconForVolume(val, muted) {
        if (muted || val <= 0.0) return "󰖁";
        if (val < 0.34) return "󰕿";
        if (val < 0.67) return "󰖀";
        return "󰕾";
    }

    readonly property string volumeIcon: iconForVolume(root.volume, root.isMuted)

    readonly property string brightnessIcon: {
        if (root.brightness < 0.34) return "󰃞";
        if (root.brightness < 0.67) return "󰃟";
        return "󰃠";
    }

    Component {
        id: cmdComp
        Process {
            onExited: destroy()
        }
    }

    Process {
        id: cmdRunner
        running: false
    }

    function runCmd(cmd) {
        if (!cmd) return;
        let args = Array.isArray(cmd) ? cmd : ["bash", "-c", cmd];
        Logger.debug("Hardware", `runCmd: ${args.join(" ")}`);
        if (!cmdRunner.running) {
            cmdRunner.command = args;
            cmdRunner.running = true;
            return;
        }
        cmdComp.createObject(root, { command: args, running: true });
    }

    Process {
        id: briProc
        running: false
    }

    Timer {
        id: inputCooldown
        interval: 350
        running: false
    }

    property real lastBri: -1

    Timer {
        id: briSyncTimer
        interval: 16
        running: false
        repeat: false
        onTriggered: {
            if (root.brightness === root.lastBri) return;
            if (briProc.running) return briSyncTimer.restart();
            root.lastBri = root.brightness;
            let pct = Math.max(1, Math.min(100, Math.round(root.brightness * 100)));
            briProc.command = ["brightnessctl", "set", `${pct}%`];
            briProc.running = true;
        }
    }

    function setVolumePercent(val, show = true) {
        if (!sink || !sink.audio) return;
        let clamped = Math.max(0.0, Math.min(1.0, val));
        let nextMuted = (sink.audio.muted && clamped > 0.0) ? false : !!sink.audio.muted;
        sink.audio.volume = clamped;
        if (sink.audio.muted !== nextMuted) sink.audio.muted = nextMuted;
        Logger.debug("Hardware", `Volume -> ${Math.round(clamped * 100)}%`);
        if (show) root.osdTriggered("volume", clamped, iconForVolume(clamped, nextMuted), nextMuted);
    }

    function adjustVolume(delta, show = true) {
        if (!delta || !sink || !sink.audio) return;
        let cur = Math.round(root.volume * 100);
        let dir = delta > 0 ? 1 : -1;
        let count = Math.max(1, Math.abs(Math.trunc(delta)));

        for (let i = 0; i < count; i++) {
            if (dir > 0) {
                cur = cur < 2 ? 2 : Math.min(100, cur + (cur % 2 !== 0 ? 1 : 2));
            } else {
                cur = cur <= 2 ? 0 : Math.max(0, cur - (cur % 2 !== 0 ? 1 : 2));
            }
        }

        let next = cur / 100.0;
        let nextMuted = (sink.audio.muted && cur > 0) ? false : !!sink.audio.muted;
        sink.audio.volume = next;
        if (sink.audio.muted !== nextMuted) sink.audio.muted = nextMuted;
        Logger.debug("Hardware", `Volume step=${delta} -> ${cur}%`);
        if (show) root.osdTriggered("volume", next, iconForVolume(next, nextMuted), nextMuted);
    }

    function toggleMute(show = true) {
        if (!sink || !sink.audio) return;
        let nextMuted = !sink.audio.muted;
        sink.audio.muted = nextMuted;
        Logger.debug("Hardware", `Volume muted=${nextMuted}`);
        if (show) root.osdTriggered("volume", root.volume, iconForVolume(root.volume, nextMuted), nextMuted);
    }

    function setBrightnessPercent(val, show = true) {
        let pct = Math.max(1, Math.min(100, Math.round(val * 100)));
        root.brightness = pct / 100.0;
        inputCooldown.restart();
        briSyncTimer.restart();
        Logger.debug("Hardware", `Brightness -> ${pct}%`);
        if (show) root.osdTriggered("brightness", root.brightness, root.brightnessIcon, false);
    }

    function adjustBrightness(delta, show = true) {
        if (!delta) return;
        let cur = Math.max(1, Math.min(100, Math.round(root.brightness * 100)));
        let dir = delta > 0 ? 1 : -1;
        let count = Math.max(1, Math.abs(Math.trunc(delta)));

        // Steps by 1% between 1% and 2%, and by 2% across 2%..100% so backlight never hits 0%.
        for (let i = 0; i < count; i++) {
            if (dir > 0) {
                if (cur < 2) cur = 2;
                else if (cur % 2 !== 0) cur = Math.min(100, cur + 1);
                else cur = Math.min(100, cur + 2);
            } else {
                if (cur <= 2) cur = 1;
                else if (cur % 2 !== 0) cur = Math.max(2, cur - 1);
                else cur = Math.max(2, cur - 2);
            }
        }

        root.brightness = cur / 100.0;
        inputCooldown.restart();
        briSyncTimer.restart();
        Logger.debug("Hardware", `Brightness step=${delta} -> ${cur}%`);
        if (show) root.osdTriggered("brightness", root.brightness, root.brightnessIcon, false);
    }

    function toggleMicMute(show = true) {
        if (!source || !source.audio) return;
        source.audio.muted = !source.audio.muted;
        Logger.debug("Hardware", `Mic muted=${source.audio.muted}`);
        if (show) root.osdTriggered("microphone", 1.0, source.audio.muted ? "󰍭" : "󰍬", source.audio.muted);
    }

    property bool capsOsdPending: false

    Timer {
        id: capsSyncTimer
        interval: 30
        running: false
        repeat: false
        onTriggered: capsWatcher.reload()
    }

    function toggleCaps() {
        if (root.capsFile.length === 0) {
            root.isCapsOn = !root.isCapsOn;
            Logger.debug("Hardware", `CapsLock=${root.isCapsOn} (fallback)`);
            root.osdTriggered("capslock", root.isCapsOn ? 1.0 : 0.0, "󰪛", false);
            return;
        }
        // Delay briefly so the kernel LED sysfs value reflects the key press before reading.
        root.capsOsdPending = true;
        capsSyncTimer.restart();
    }

    property string briFile: ""
    property int briMax: 100

    // Discover the active sysfs backlight device once at startup so FileView tracks what brightnessctl modifies.
    Process {
        id: briPathProbe
        command: ["bash", "-c", 'dev=$(brightnessctl -c backlight -l -m 2>/dev/null | head -n1 | cut -d, -f1); if [ -z "$dev" ]; then for p in /sys/class/backlight/amdgpu_bl* /sys/class/backlight/intel_backlight /sys/class/backlight/*; do [ -d "$p" ] || continue; case "${p##*/}" in acpi_video*) continue ;; esac; dev="${p##*/}"; break; done; [ -z "$dev" ] && dev=$(ls -1 /sys/class/backlight 2>/dev/null | head -n1); fi; if [ -n "$dev" ] && [ -d "/sys/class/backlight/$dev" ]; then echo "/sys/class/backlight/$dev/brightness:$(cat "/sys/class/backlight/$dev/max_brightness" 2>/dev/null || echo 100)"; fi']
        running: true
        stdout: SplitParser {
            onRead: line => {
                let idx = line.lastIndexOf(":");
                if (idx <= 0) return;
                root.briFile = line.slice(0, idx).trim();
                root.briMax = Math.max(1, parseInt(line.slice(idx + 1).trim()) || 100);
                Logger.debug("Hardware", `Backlight: ${root.briFile} (max=${root.briMax})`);
            }
        }
    }

    FileView {
        id: briWatcher
        path: root.briFile
        watchChanges: root.briFile.length > 0
        onFileChanged: reload()
        onLoaded: {
            if (inputCooldown.running) return;
            let raw = parseInt(text().trim());
            if (!isNaN(raw)) {
                root.brightness = Math.max(0.01, Math.min(1.0, raw / root.briMax));
                root.lastBri = root.brightness;
            }
        }
    }

    property string capsFile: ""

    // Discover the first sysfs Caps Lock LED once at startup so FileView watches hardware state.
    Process {
        id: capsPathProbe
        command: ["bash", "-c", 'ls -d /sys/class/leds/*::capslock/brightness 2>/dev/null | head -n1']
        running: true
        stdout: SplitParser {
            onRead: line => {
                let path = line.trim();
                if (path.length === 0) return;
                root.capsFile = path;
                Logger.debug("Hardware", `CapsLock LED: ${root.capsFile}`);
            }
        }
    }

    FileView {
        id: capsWatcher
        path: root.capsFile
        watchChanges: root.capsFile.length > 0
        onFileChanged: reload()
        onLoaded: {
            let raw = parseInt(text().trim());
            if (!isNaN(raw)) root.isCapsOn = raw > 0;
            if (!root.capsOsdPending) return;
            root.capsOsdPending = false;
            capsSyncTimer.stop();
            Logger.debug("Hardware", `CapsLock=${root.isCapsOn}`);
            root.osdTriggered("capslock", root.isCapsOn ? 1.0 : 0.0, "󰪛", false);
        }
    }
}
