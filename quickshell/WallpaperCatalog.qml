pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import QtCore
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string helper: Quickshell.shellPath("app-scanner/target/release/caelestia-app-scanner")
    readonly property var directories: parseDirectories(settings.wallpaperDirectories)
    readonly property string activePath: currentPath || settings.cachedActive
    property var entries: []
    property bool watching: false
    property string currentPath: ""
    property string pendingPath: ""
    signal wallpaperApplied(string path)
    signal applyFailed(string path)

    Settings {
        id: settings
        location: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || root.home + "/.config") + "/quickshell/settings.ini"
        category: "CaelestiaWallpapers"
        property string cachedActive: ""
        property string wallpaperDirectories: "[\"~/Pictures/Wallpapers\"]"
    }

    FileView {
        path: root.home + "/.current_wall_path"
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.currentPath = text().replace(/\r?\n$/, "")
        onLoadFailed: root.currentPath = ""
    }

    function parseDirectories(value: string): var {
        try {
            const parsed = JSON.parse(value);
            return (Array.isArray(parsed) ? parsed : [parsed]).filter(path => typeof path === "string" && path.length > 0);
        } catch (error) {
            return value.trim() ? [value.trim()] : ["~/Pictures/Wallpapers"];
        }
    }

    function expandPath(path: string): string {
        return path.startsWith("~/") ? home + path.slice(1) : path;
    }

    function fileUrl(path: string): string {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function setDirectories(paths): void {
        settings.wallpaperDirectories = JSON.stringify(paths);
    }

    onDirectoriesChanged: {
        if (!watching) return;
        entries = [];
        if (scanner.running) scanner.running = false;
        else Qt.callLater(root.startScanner);
    }

    function start(): void {
        if (watching) return;
        watching = true;
        startScanner();
    }

    function refresh(): void {
        if (scanner.running) scanner.write("\n");
        else startScanner();
    }

    function startScanner(): void {
        if (!watching || scanner.running || directories.length === 0) return;
        scanner.paths = directories;
        scanner.running = true;
    }

    Process {
        id: scanner
        property var paths: []
        command: [root.helper, "--watch-wallpapers"].concat(paths.map(path => root.expandPath(path)))
        stdinEnabled: true
        onExited: {
            if (JSON.stringify(paths) !== JSON.stringify(root.directories)) Qt.callLater(root.startScanner);
            else restartScanner.restart();
        }
        stdout: SplitParser {
            onRead: data => {
                if (JSON.stringify(scanner.paths) !== JSON.stringify(root.directories)) return;
                try {
                    const entries = JSON.parse(data).map(([path, folder, version]) => {
                        const name = path.split("/").pop();
                        const section = folder.replace(/\/$/, "");
                        const relative = path.slice(section.length + 1);
                        const subfolder = relative.includes("/") ? relative.slice(0, relative.lastIndexOf("/")) : "";
                        return {
                            name: name.slice(0, name.lastIndexOf(".")),
                            path: root.fileUrl(path) + "?v=" + version,
                            rawPath: path,
                            subfolder: [section.split("/").pop(), subfolder].filter(Boolean).join("/")
                        };
                    });
                    entries.sort((a, b) => a.name.localeCompare(b.name) || a.rawPath.localeCompare(b.rawPath));
                    root.entries = entries;
                } catch (error) {
                    console.warn("Could not read the wallpaper catalog:", error);
                }
            }
        }
    }

    Timer {
        id: restartScanner
        interval: 3000
        onTriggered: root.startScanner()
    }

    function select(path: string): void {
        if (!path) return;
        pendingPath = path;
        applyNext();
    }

    function applyNext(): void {
        if (writer.running || !pendingPath) return;
        writer.path = pendingPath;
        pendingPath = "";
        writer.running = true;
    }

    Process {
        id: writer
        property string path: ""
        command: [root.helper, "--set-wallpaper", path]
        onExited: exitCode => {
            if (exitCode === 0) {
                root.currentPath = path;
                settings.cachedActive = path;
                root.wallpaperApplied(path);
            } else {
                console.warn("Could not apply wallpaper:", path);
                root.applyFailed(path);
            }
            Qt.callLater(root.applyNext);
        }
    }
}
