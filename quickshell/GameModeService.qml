pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Singleton {
    id: root

    readonly property bool active: state.active
    readonly property bool busy: gameModeProcess.running || state.refreshPending || state.restorePending

    QtObject {
        id: state

        property bool active: false
        property bool refreshPending: false
        property bool restorePending: false
        property bool ignoreStatus: false
    }

    function toggle(): bool {
        if (root.busy) return false;

        gameModeProcess.command = ["bash", Quickshell.env("HOME") + "/.config/Ax-Shell/scripts/gamemode.sh"];
        gameModeProcess.running = true;
        return true;
    }

    function refresh(): void {
        if (gameModeProcess.running || state.restorePending) {
            state.refreshPending = true;
            return;
        }

        state.refreshPending = false;
        state.ignoreStatus = false;
        gameModeProcess.command = ["hyprctl", "getoption", "animations:enabled", "-j"];
        gameModeProcess.running = true;
    }

    function restoreBalanced(): void {
        gameModeProcess.command = ["powerprofilesctl", "set", "balanced"];
        gameModeProcess.running = true;
        state.restorePending = false;
    }

    Component.onCompleted: root.refresh()

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "configreloaded") root.refresh();
        }
    }

    IpcHandler {
        target: "gamemode"

        // The external toggle script reports its result through this endpoint.
        function set(active: bool): void {
            // A check already in flight may have read the previous state.
            state.ignoreStatus = true;
            state.active = active;
        }

        function toggle(): bool {
            return root.toggle();
        }

        function status(): bool {
            return root.active;
        }
    }

    Process {
        id: gameModeProcess

        stdout: StdioCollector { id: output }

        onExited: (exitCode, exitStatus) => {
            const command = gameModeProcess.command[0];
            if (exitCode !== 0 || exitStatus !== 0) {
                console.warn("GameModeService:", command, "failed with exit code", exitCode);
            } else if (command === "hyprctl" && !state.ignoreStatus) {
                try {
                    const status = JSON.parse(output.text);
                    if (typeof status.bool === "boolean") {
                        // A compositor reload can turn off Game Mode without running the toggle script.
                        state.restorePending = state.active && status.bool;
                        state.active = !status.bool;
                    }
                } catch (error) {
                    console.warn("GameModeService: Invalid Hyprland status", error);
                }
            }

            if (state.restorePending) {
                Qt.callLater(root.restoreBalanced);
            } else if (command === "bash" || state.refreshPending) {
                // Reconcile with Hyprland even if the toggle script failed to report back.
                state.refreshPending = true;
                Qt.callLater(root.refresh);
            }
        }
    }
}
