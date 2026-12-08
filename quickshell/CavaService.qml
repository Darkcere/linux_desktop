pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property int viewers: 0
    property var levels: []
    property string lastFrame: ""

    Process {
        command: ["cava", "-p", Quickshell.env("HOME") + "/.config/cava/quickshell.conf"]
        running: root.viewers > 0 && SettingsService.enableVisualizer && !GameModeService.active
        onExited: {
            root.lastFrame = "";
            root.levels = [];
        }

        stdout: SplitParser {
            onRead: data => {
                if (data === root.lastFrame) return;
                root.lastFrame = data;
                const previous = root.levels;
                const next = data.split(";", 10);
                let changed = next.length !== previous.length;
                for (let index = 0; index < next.length; index++) {
                    const height = Math.max(3, Math.min(18, next[index] | 0));
                    next[index] = height;
                    if (height !== previous[index]) changed = true;
                }
                if (changed) root.levels = next;
            }
        }
    }
}
