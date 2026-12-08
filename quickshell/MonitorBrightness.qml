pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var buses: null
    property double retryAfter: 0
    signal topologyChanged()

    function ensureDetected() {
        if (buses !== null || detector.running || Date.now() < retryAfter) return;
        detector.obsolete = false;
        detector.running = true;
    }

    function forgetBus(connector: string, bus: string) {
        if (buses?.[connector] === bus) buses = null;
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            detector.obsolete = detector.running;
            root.retryAfter = 0;
            root.buses = null;
            root.topologyChanged();
        }
    }

    Process {
        id: detector
        property bool obsolete: false
        command: ["ddcutil", "detect", "--verbose"]
        stdout: StdioCollector { id: output }

        onExited: (exitCode, exitStatus) => {
            if (obsolete) {
                Qt.callLater(root.topologyChanged);
                return;
            }

            const buses = {};
            for (const display of output.text.split(/\n(?=(?:Invalid )?Display \d+)/i)) {
                if (!/^Display \d+/m.test(display)) continue;
                const connector = display.match(/DRM[ _]connector:\s+card\d+-(\S+)/);
                const bus = display.match(/I2C bus:\s+\/dev\/i2c-(\d+)/);
                if (connector && bus) buses[connector[1]] = bus[1];
            }

            if (exitCode !== 0 && Object.keys(buses).length === 0) {
                root.retryAfter = Date.now() + 30000;
                return;
            }
            root.buses = buses;
        }
    }
}
