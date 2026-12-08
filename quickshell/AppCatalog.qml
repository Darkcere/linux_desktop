pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var entries: []

    function refresh(): void {
        if (scanner.running) scanner.write("\n");
        else scanner.running = true;
    }

    Component.onCompleted: root.refresh()

    Timer {
        id: retry
        interval: 3000
        onTriggered: root.refresh()
    }

    Process {
        id: scanner
        command: [Quickshell.shellPath("app-scanner/target/release/caelestia-app-scanner"), "--watch"]
        stdinEnabled: true
        onExited: retry.restart()
        stdout: SplitParser {
            onRead: data => {
                try {
                    const entries = JSON.parse(data);
                    if (Array.isArray(entries)) root.entries = entries;
                } catch (error) {
                    console.warn("Could not read the app catalog:", error);
                }
            }
        }
    }
}
