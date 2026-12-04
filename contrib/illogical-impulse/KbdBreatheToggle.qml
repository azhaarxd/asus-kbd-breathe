import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services

// Keyboard breathing: the ASUS firmware's slow fade effect, switched through
// asus-kbd-breathe.service (https://github.com/azhaarxd/asus-kbd-breathe).
// Fn+F4 keeps changing the normal brightness level.
QuickToggleModel {
    id: root
    name: Translation.tr("Keyboard breathing")

    readonly property string unit: "asus-kbd-breathe.service"
    property string loadState: ""
    property string activeState: ""
    property bool busy: false

    available: loadState === "loaded"
    toggled: activeState === "active"
    icon: toggled ? "airwave" : "keyboard"
    statusText: busy ? Translation.tr("Switching…")
        : !available ? Translation.tr("Not installed")
        : toggled ? Translation.tr("On · Breathing")
        : Translation.tr("Off · Steady")
    tooltipText: !available
        ? Translation.tr("Install asus-kbd-breathe to use this.")
        : toggled ? Translation.tr("The keyboard light is breathing. Click to keep it steady.")
        : Translation.tr("Click to make the keyboard light breathe.")

    function refresh() {
        if (!stateProc.running) stateProc.running = true
    }

    mainAction: () => {
        if (root.busy || !root.available) return
        root.busy = true
        setProc.command = ["systemctl", root.toggled ? "stop" : "start", root.unit]
        setProc.running = true
    }

    Process {
        id: setProc
        onExited: (exitCode, exitStatus) => {
            root.busy = false
            if (exitCode !== 0) {
                Quickshell.execDetached(["notify-send", "-a", "Shell", Translation.tr("Keyboard breathing"),
                    Translation.tr("Couldn't switch the effect. Details: journalctl -u asus-kbd-breathe")])
            }
            root.refresh()
        }
    }

    Process {
        id: stateProc
        running: true
        command: ["systemctl", "show", root.unit, "--property=LoadState,ActiveState"]
        stdout: StdioCollector {
            id: stateOut
            onStreamFinished: {
                const props = {}
                for (const line of stateOut.text.split("\n")) {
                    const split = line.indexOf("=")
                    if (split > 0) props[line.slice(0, split)] = line.slice(split + 1).trim()
                }
                root.loadState = props.LoadState || ""
                root.activeState = props.ActiveState || ""
            }
        }
    }

    // The effect switches off by itself when the laptop sleeps, so re-check
    // whenever the sidebar opens.
    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            if (GlobalStates.sidebarRightOpen && !root.busy) root.refresh()
        }
    }
}
