pragma Singleton

import QtQuick
import QtCore
import Quickshell
import Quickshell.Io

QtObject {
    property Settings store: Settings {
        id: settingsStore
        location: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/quickshell/settings.ini"
        category: "CaelestiaFeatures"

        property bool enableBar: true
        property bool enableOsd: true
        property bool enableWallpaper: true
        property bool enableMedia: true
        property bool enableVisualizer: true
        property bool cacheNotifications: true
        property bool enableNotifications: true
        property bool enableNotificationPopups: true
        property bool enableTray: true
        property bool enableDashboardStats: true
        property bool enableNetworkMonitor: true
        property bool enableBluetooth: true
        property bool enableInactiveBar: true
        property bool enableSystemStats: true
        property bool enableDashboardCalendar: true
        property bool enableQuickSettings: true
        property bool enableNightLight: true
        property bool enableLauncher: true
        property bool enableClipboard: true
        property bool enableTools: true
        property bool enablePowerMenu: true
        property bool enableWallpaperPicker: true
        property bool enableAudioMenu: true
        property bool enableLockScreen: true
        property bool clockUse24Hour: true
        property bool clockShowSeconds: false
        property bool clockShowDate: false
        property bool hideBarInFullscreen: true
        property bool doNotDisturb: false
        property int notificationDuration: 6000
        property int notificationPopupLimit: 5
        property int osdDuration: 2000
        property bool osdAtTop: false
        property bool osdPersistentMic: true
        property int statsInterval: 2500
        property int networkInterval: 1000
        property bool mainBarShowClock: true
        property int activeBarMediaMode: -1
        property int inactiveBarMediaMode: -1
        property string activeBar: ""
        property bool secondaryBarShowClock: true
        property bool secondaryClockUse24Hour: true
        property bool secondaryClockShowSeconds: false
        property bool secondaryClockShowDate: false
        property bool barSettingsMigrated: false
        property bool legacyMigrated: false
    }

    property alias enableBar: settingsStore.enableBar
    property alias enableOsd: settingsStore.enableOsd
    property alias enableWallpaper: settingsStore.enableWallpaper
    property alias enableMedia: settingsStore.enableMedia
    property alias enableVisualizer: settingsStore.enableVisualizer
    property alias cacheNotifications: settingsStore.cacheNotifications
    property alias enableNotifications: settingsStore.enableNotifications
    property alias enableNotificationPopups: settingsStore.enableNotificationPopups
    property alias enableTray: settingsStore.enableTray
    property alias enableDashboardStats: settingsStore.enableDashboardStats
    property alias enableNetworkMonitor: settingsStore.enableNetworkMonitor
    property alias enableBluetooth: settingsStore.enableBluetooth
    property alias enableInactiveBar: settingsStore.enableInactiveBar
    property alias enableSystemStats: settingsStore.enableSystemStats
    property alias enableDashboardCalendar: settingsStore.enableDashboardCalendar
    property alias enableQuickSettings: settingsStore.enableQuickSettings
    property alias enableNightLight: settingsStore.enableNightLight
    property alias enableLauncher: settingsStore.enableLauncher
    property alias enableClipboard: settingsStore.enableClipboard
    property alias enableTools: settingsStore.enableTools
    property alias enablePowerMenu: settingsStore.enablePowerMenu
    property alias enableWallpaperPicker: settingsStore.enableWallpaperPicker
    property alias enableAudioMenu: settingsStore.enableAudioMenu
    property alias enableLockScreen: settingsStore.enableLockScreen

    property alias clockUse24Hour: settingsStore.clockUse24Hour
    property alias clockShowSeconds: settingsStore.clockShowSeconds
    property alias clockShowDate: settingsStore.clockShowDate
    property alias hideBarInFullscreen: settingsStore.hideBarInFullscreen
    property alias doNotDisturb: settingsStore.doNotDisturb
    property alias notificationDuration: settingsStore.notificationDuration
    property alias notificationPopupLimit: settingsStore.notificationPopupLimit
    property alias osdDuration: settingsStore.osdDuration
    property alias osdAtTop: settingsStore.osdAtTop
    property alias osdPersistentMic: settingsStore.osdPersistentMic
    property alias statsInterval: settingsStore.statsInterval
    property alias networkInterval: settingsStore.networkInterval

    property alias mainBarShowClock: settingsStore.mainBarShowClock
    property alias activeBarMediaMode: settingsStore.activeBarMediaMode
    property alias inactiveBarMediaMode: settingsStore.inactiveBarMediaMode
    readonly property string mainBarMonitor: settingsStore.activeBar === "secondary" ? "inactive" : "active"
    readonly property string secondaryBarMonitor: settingsStore.activeBar === "secondary" ? "active" : "inactive"
    property alias secondaryBarShowClock: settingsStore.secondaryBarShowClock
    property alias secondaryClockUse24Hour: settingsStore.secondaryClockUse24Hour
    property alias secondaryClockShowSeconds: settingsStore.secondaryClockShowSeconds
    property alias secondaryClockShowDate: settingsStore.secondaryClockShowDate

    function setBarMonitor(secondary: bool, monitor: string): void {
        settingsStore.activeBar = secondary === (monitor === "active") ? "secondary" : "main";
    }

    Component.onCompleted: {
        if (settingsStore.activeBarMediaMode === -1) {
            const previous = settingsStore.value("mainBarShowMedia", settingsStore.enableMedia);
            settingsStore.activeBarMediaMode = String(previous) === "true" ? 1 : 0;
        }
        if (settingsStore.inactiveBarMediaMode === -1) {
            const previous = Number(settingsStore.value("secondaryBarMediaMode", 2));
            settingsStore.inactiveBarMediaMode = [0, 1, 2].includes(previous) ? previous : 2;
        }

        if (settingsStore.activeBar === "") {
            // Keep the visible bar on its previous monitor when loading independent settings.
            if (!settingsStore.enableBar && settingsStore.enableInactiveBar) {
                setBarMonitor(true, settingsStore.value("secondaryBarMonitor", "inactive"));
            } else {
                setBarMonitor(false, settingsStore.value("mainBarMonitor", "active"));
            }
        }

        if (settingsStore.barSettingsMigrated) return;
        settingsStore.secondaryClockUse24Hour = settingsStore.clockUse24Hour;
        settingsStore.secondaryClockShowSeconds = settingsStore.clockShowSeconds;
        settingsStore.secondaryClockShowDate = settingsStore.clockShowDate;
        settingsStore.barSettingsMigrated = true;
    }

    // FileView can read legacy local preferences without enabling QML's XMLHttpRequest access.
    property FileView legacySettings: FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/quickshell/shell_settings.json"
        printErrors: false
        preload: !settingsStore.legacyMigrated
        onLoaded: {
            if (settingsStore.legacyMigrated) return;
            try {
                const legacy = JSON.parse(text());
                if (typeof legacy.enableBar === "boolean") settingsStore.enableBar = legacy.enableBar;
                if (typeof legacy.enableOsd === "boolean") settingsStore.enableOsd = legacy.enableOsd;
            } catch (error) {
                console.log("No valid legacy feature settings found.");
            }
            settingsStore.legacyMigrated = true;
        }
        onLoadFailed: settingsStore.legacyMigrated = true
    }
}
