// Central external commands and resolved script paths.
// Keeps app launchers and script paths configurable in one place.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    property string terminal: {
        let envTerm = (Quickshell.env("TERMINAL") || "").trim();
        return envTerm.length > 0 ? envTerm : "kitty";
    }
    readonly property string mixer: "pavucontrol"
    readonly property string netManager: "nmtui"
    readonly property string iwdManager: "impala"
    readonly property string iwdFallback: "iwctl"

    readonly property string scriptsDir: Qt.resolvedUrl("../scripts").toString().replace(/^file:\/\//, "")
    readonly property string checkUpdatesScript: scriptsDir + "/check_updates.sh"
    readonly property string updateScript: scriptsDir + "/update.sh"

    // Probe common terminals once at startup when $TERMINAL is unset.
    Process {
        id: termProbe
        command: ["sh", "-c", 'for t in kitty foot alacritty ghostty wezterm; do if command -v "$t" >/dev/null 2>&1; then echo "$t"; exit 0; fi; done']
        running: (Quickshell.env("TERMINAL") || "").trim().length === 0
        stdout: SplitParser {
            onRead: line => {
                let t = line.trim();
                if (t.length > 0) root.terminal = t;
            }
        }
    }

    function terminalArgs(appClass, cmdArgs) {
        let term = root.terminal || "kitty";
        let base = term.split("/").pop();
        let args = Array.isArray(cmdArgs) ? cmdArgs : [cmdArgs];

        switch (base) {
            case "wezterm":
                return [term, "start", "--class", appClass, "--"].concat(args);
            case "foot":
                return [term, "--app-id", appClass].concat(args);
            case "kitty":
            case "alacritty":
            case "ghostty":
                return [term, "--class", appClass, "-e"].concat(args);
            default:
                return [term, "-e"].concat(args);
        }
    }
}
