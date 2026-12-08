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
        property bool mainBarAlwaysShowCava: true
        property bool secondaryBarAlwaysShowCava: true
        property bool cacheNotifications: true
        property bool enableNotifications: true
        property bool enableNotificationPopups: true
        property string notificationPopupMonitor: "auto"
        property string notificationPopupPosition: "top-right"
        property bool notificationPopupAttached: true
        property string inactiveNotificationPopupPosition: "top-right"
        property bool inactiveNotificationPopupAttached: true
        property bool notificationPopupProfilesMigrated: false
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
        property bool activeClockVisible: true
        property bool activeClockUse24Hour: true
        property bool activeClockShowSeconds: false
        property bool activeClockShowDate: false
        property bool activeClockShowDetailsOnClick: true
        property bool inactiveClockVisible: true
        property bool inactiveClockUse24Hour: true
        property bool inactiveClockShowSeconds: false
        property bool inactiveClockShowDate: false
        property bool inactiveClockShowDetailsOnClick: true
        property bool clockProfilesMigrated: false
        property bool hideBarInFullscreen: true
        property bool doNotDisturb: false
        property int notificationDuration: 6000
        property int notificationPopupLimit: 5
        property int osdDuration: 2000
        property bool osdAtTop: false
        property bool osdPersistentMic: true
        property int statsInterval: 2500
        property int networkInterval: 1000
        property int activeBarMediaMode: -1
        property int inactiveBarMediaMode: -1
        property string activeBar: ""
        property bool legacyMigrated: false
    }

    property alias enableBar: settingsStore.enableBar
    property alias enableOsd: settingsStore.enableOsd
    property alias enableWallpaper: settingsStore.enableWallpaper
    property alias enableMedia: settingsStore.enableMedia
    property alias enableVisualizer: settingsStore.enableVisualizer
    property alias mainBarAlwaysShowCava: settingsStore.mainBarAlwaysShowCava
    property alias secondaryBarAlwaysShowCava: settingsStore.secondaryBarAlwaysShowCava
    property alias cacheNotifications: settingsStore.cacheNotifications
    property alias enableNotifications: settingsStore.enableNotifications
    property alias enableNotificationPopups: settingsStore.enableNotificationPopups
    property alias notificationPopupMonitor: settingsStore.notificationPopupMonitor
    property alias activeNotificationPopupPosition: settingsStore.notificationPopupPosition
    property alias activeNotificationPopupAttached: settingsStore.notificationPopupAttached
    property alias inactiveNotificationPopupPosition: settingsStore.inactiveNotificationPopupPosition
    property alias inactiveNotificationPopupAttached: settingsStore.inactiveNotificationPopupAttached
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

    property alias activeClockVisible: settingsStore.activeClockVisible
    property alias activeClockUse24Hour: settingsStore.activeClockUse24Hour
    property alias activeClockShowSeconds: settingsStore.activeClockShowSeconds
    property alias activeClockShowDate: settingsStore.activeClockShowDate
    property alias activeClockShowDetailsOnClick: settingsStore.activeClockShowDetailsOnClick
    property alias inactiveClockVisible: settingsStore.inactiveClockVisible
    property alias inactiveClockUse24Hour: settingsStore.inactiveClockUse24Hour
    property alias inactiveClockShowSeconds: settingsStore.inactiveClockShowSeconds
    property alias inactiveClockShowDate: settingsStore.inactiveClockShowDate
    property alias inactiveClockShowDetailsOnClick: settingsStore.inactiveClockShowDetailsOnClick
    property alias hideBarInFullscreen: settingsStore.hideBarInFullscreen
    property alias doNotDisturb: settingsStore.doNotDisturb
    property alias notificationDuration: settingsStore.notificationDuration
    property alias notificationPopupLimit: settingsStore.notificationPopupLimit
    property alias osdDuration: settingsStore.osdDuration
    property alias osdAtTop: settingsStore.osdAtTop
    property alias osdPersistentMic: settingsStore.osdPersistentMic
    property alias statsInterval: settingsStore.statsInterval
    property alias networkInterval: settingsStore.networkInterval

    property alias activeBarMediaMode: settingsStore.activeBarMediaMode
    property alias inactiveBarMediaMode: settingsStore.inactiveBarMediaMode
    readonly property string mainBarMonitor: settingsStore.activeBar === "secondary" ? "inactive" : "active"
    readonly property string secondaryBarMonitor: settingsStore.activeBar === "secondary" ? "active" : "inactive"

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

        if (!settingsStore.notificationPopupProfilesMigrated) {
            settingsStore.inactiveNotificationPopupPosition = settingsStore.notificationPopupPosition;
            settingsStore.inactiveNotificationPopupAttached = settingsStore.notificationPopupAttached;
            settingsStore.notificationPopupProfilesMigrated = true;
        }

        if (settingsStore.clockProfilesMigrated) return;

        const savedBool = (key, fallback) => String(settingsStore.value(key, fallback)) === "true";
        const secondaryActive = settingsStore.activeBar === "secondary";
        const secondaryHasOwnFormat = savedBool("barSettingsMigrated", false);
        const secondaryMatchesMain = savedBool("secondaryClockMatchesMainWhenActive", true);
        const activeFormat = secondaryActive && secondaryHasOwnFormat && !secondaryMatchesMain ? "secondaryClock" : "clock";
        const inactiveFormat = !secondaryActive && secondaryHasOwnFormat ? "secondaryClock" : "clock";

        settingsStore.activeClockVisible = savedBool(secondaryActive ? "secondaryBarShowClock" : "mainBarShowClock", true);
        settingsStore.inactiveClockVisible = savedBool(secondaryActive ? "mainBarShowClock" : "secondaryBarShowClock", true);
        settingsStore.activeClockShowDetailsOnClick = savedBool(secondaryActive ? "secondaryClockShowDetailsOnClick" : "clockShowDetailsOnClick", true);
        settingsStore.inactiveClockShowDetailsOnClick = savedBool(secondaryActive ? "clockShowDetailsOnClick" : "secondaryClockShowDetailsOnClick", true);

        for (const setting of ["Use24Hour", "ShowSeconds", "ShowDate"]) {
            const defaultValue = setting === "Use24Hour";
            settingsStore["activeClock" + setting] = savedBool(activeFormat + setting, defaultValue);
            settingsStore["inactiveClock" + setting] = savedBool(inactiveFormat + setting, defaultValue);
        }
        settingsStore.clockProfilesMigrated = true;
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
