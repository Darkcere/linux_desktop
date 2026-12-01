import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Mpris
import QtQuick
import Quickshell.Io
import QtCore
import Quickshell.Services.Polkit
ShellRoot {
    id: root
    PolkitAgent {
        id: globalPolkitAgent

        onIsActiveChanged: {
            if (isActive) {
                root.lockedScreen = root.activeScreen;
                root.openDropdown(menu => menu.openPolkit(), root.lockedScreen);
            } else {
                root.dropdownWindow?.closePolkit();
                root.lockedScreen = null;
            }
        }
    }
    property ShellScreen lockedScreen: null
    property var _initNightLight: NightLightService
    Connections {
        target: Quickshell
        function onReloadCompleted() { Quickshell.inhibitReloadPopup() }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "fullscreen") {
                Hyprland.refreshToplevels();
            }
        }
    }
    
    property bool isScreenLocked: false

    FileView {
        id: lockMarker
        path: "/tmp/qs_locked"
        preload: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            if (!root.isScreenLocked) lockCheckProc.running = true;
        }
    }

    Process {
        id: lockCheckProc
        command: ["sh", "-c", "[ -f /tmp/qs_locked ] && rm /tmp/qs_locked && echo LOCK"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "LOCK") root.isScreenLocked = true;
            }
        }
    }
    
    property bool realFullscreen: {
        let workspaceHasFs = Hyprland.focusedWorkspace?.hasFullscreen ?? false;
        if (!workspaceHasFs) return false;

        let active = Hyprland.activeToplevel;
        return active?.lastIpcObject?.fullscreen === 2;
    }
    
    readonly property bool isGameMode: GameModeService.active

    onIsGameModeChanged: if (isGameMode) gc()

    readonly property ShellScreen activeScreen: {
        // Freeze screen tracking if Polkit is currently open
        if (root.lockedScreen) return root.lockedScreen;

        let focusName = Hyprland.focusedMonitor?.name;
        let screen = Quickshell.screens.find(s => s.name === focusName);
        return screen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
    }

    readonly property ShellScreen inactiveScreen: Quickshell.screens.find(screen => screen !== root.activeScreen) ?? null
    readonly property ShellScreen mainBarScreen: SettingsService.mainBarMonitor === "inactive"
        ? root.inactiveScreen ?? (secondaryBarLoader.active ? null : root.activeScreen) : root.activeScreen
    readonly property ShellScreen secondaryBarScreen: SettingsService.secondaryBarMonitor === "active"
        ? root.activeScreen : root.inactiveScreen
    property bool barsHidden: false
    readonly property bool secondaryBarEnabled: !root.barsHidden && SettingsService.enableInactiveBar
        && root.canShowBarOn(root.secondaryBarScreen)
    readonly property bool mainBarMediaAllowed: barLoader.active && root.mediaAllowedOn(root.mainBarScreen)
    readonly property bool secondaryBarMediaAllowed: root.secondaryBarEnabled && root.mediaAllowedOn(root.secondaryBarScreen)
    readonly property bool barMediaAvailable: (root.secondaryBarMediaAllowed || root.mainBarMediaAllowed)
        && (Mpris.players.values?.some(player => !player.dbusName.includes("playerctld")) ?? false)
    readonly property var secondaryBar: secondaryBarLoader.item
    property DropdownWindow dropdownWindow: null
    property ShellScreen dropdownScreen: null
    readonly property ShellScreen menuScreen: root.dropdownWindow ? root.dropdownScreen : root.activeScreen
    readonly property ShellScreen popupScreen: root.realFullscreen
        ? root.inactiveScreen ?? root.activeScreen : root.activeScreen

    function mediaAllowedOn(screen: ShellScreen): bool {
        if (screen === null || root.isGameMode) return false;
        const mode = screen === root.activeScreen ? SettingsService.activeBarMediaMode : SettingsService.inactiveBarMediaMode;
        return mode === 1 || (mode === 2 && root.realFullscreen);
    }

    function isFullscreenOn(screen): bool {
        if (!screen) return false;
        if (screen.name === Hyprland.focusedMonitor?.name) return root.realFullscreen;
        const workspace = Hyprland.monitorFor(screen)?.activeWorkspace;
        return (workspace?.hasFullscreen ?? false)
            && workspace.toplevels.values.some(window => window.lastIpcObject?.fullscreen === 2);
    }

    function canShowBarOn(screen: ShellScreen): bool {
        return screen !== null && (!SettingsService.hideBarInFullscreen || !root.isFullscreenOn(screen));
    }

    onActiveScreenChanged: root.dismissDropdownOnScreenChange(root.activeScreen)
    onMainBarScreenChanged: {
        if (root.dropdownWindow === mainDropdownLoader.item) {
            root.dismissDropdownOnScreenChange(root.mainBarScreen);
        }
    }
    onSecondaryBarScreenChanged: {
        if (root.dropdownWindow === secondaryDropdownLoader.item) {
            root.dismissDropdownOnScreenChange(root.secondaryBarScreen);
        }
    }

    function dismissDropdownOnScreenChange(screen) {
        if (root.dropdownWindow?.keepLoaded && !root.dropdownWindow.isPolkitLocked && root.menuScreen !== screen) {
            root.dropdownWindow.dismissImmediately();
        }
    }

    function openDropdown(action, screen = root.activeScreen) {
        if (!screen || root.dropdownWindow?.isPolkitLocked) return;

        let menu = root.menuScreen === screen ? root.dropdownWindow : null;
        if (!menu) {
            root.dismissDropdownOnScreenChange(screen);
            menu = screen === root.mainBarScreen ? mainDropdownLoader.item
                : screen === root.secondaryBarScreen ? secondaryDropdownLoader.item : null;
        }

        if (!menu) {
            dropdownLoader.targetScreen = screen;
            dropdownLoader.active = true;
            menu = dropdownLoader.item;
        }

        root.dropdownScreen = screen;
        root.dropdownWindow = menu;
        if (menu) action(menu);
        root.releaseDropdown(menu);
    }

    function releaseDropdown(menu) {
        if (!menu || menu.keepLoaded) return;
        if (root.dropdownWindow === menu) {
            root.dropdownWindow = null;
            root.dropdownScreen = null;
        }
        if (dropdownLoader.item === menu) dropdownLoader.active = false;
    }

    property string wallpaperToken: ""

    function applySystemColors() {
        let colorCmd = `matugen --source-color-index 0 image "$HOME/.current.wall" -t scheme-content && sh "$HOME/.config/hypr/scripts/colors_mqtt.sh"`;
        Quickshell.execDetached({ command: ["bash", "-c", colorCmd] });
    }
    
    property bool settingsWindowOpen: false

    function toggleBars() {
        if (SettingsService.enableBar || SettingsService.enableInactiveBar) {
            root.barsHidden = !root.barsHidden;
        }
    }

    function openSettings() {
        settingsWindowOpen = true;
        if (settingsWindowLoader.item) settingsWindowLoader.item.activate();
        if (!root.dropdownWindow?.isPolkitLocked) root.dropdownWindow?.closeRequested();
    }
    
    IpcHandler {
        target: "settings"
        function open(): void { root.openSettings(); }
        function close(): void { root.settingsWindowOpen = false; }
        function toggle(): void {
            if (root.settingsWindowOpen) root.settingsWindowOpen = false;
            else root.openSettings();
        }
    }

    GlobalShortcut { name: "toggleDashboard"; onPressed: root.openDropdown(menu => menu.toggleDashboard()) }
    GlobalShortcut { name: "toggleTools"; onPressed: root.openDropdown(menu => menu.toggleTools()) }
    GlobalShortcut { name: "toggleSettings"; onPressed: root.openSettings() }
    GlobalShortcut { name: "togglePowerMenu"; onPressed: root.openDropdown(menu => menu.togglePowerMenu()) }
    GlobalShortcut { name: "toggleClipboard"; onPressed: root.openDropdown(menu => menu.toggleClipboard()) }
    GlobalShortcut { name: "toggleLauncher"; onPressed: root.openDropdown(menu => menu.toggleApps()) }
    GlobalShortcut { name: "toggleWallpaperPicker"; onPressed: root.openDropdown(menu => menu.openWallpaperPicker()) }
    GlobalShortcut { name: "toggleAudioMenu"; onPressed: root.openDropdown(menu => menu.toggleAudio()) }
    GlobalShortcut { name: "toggleNotifications"; onPressed: root.openDropdown(menu => menu.toggleNotifications()) }
    GlobalShortcut {
        name: "toggleBar"
        onPressed: root.toggleBars()
    }
    IpcHandler {
        target: "wallpaper"
        function update(): void {
            root.applySystemColors();
            root.wallpaperToken = Date.now().toString();
        }
    }
    
    Loader {
        id: lockScreenLoader
        active: root.isScreenLocked && SettingsService.enableLockScreen
        sourceComponent: Component {
            LockScreen {
                isLocked: root.isScreenLocked
                onUnlocked: root.isScreenLocked = false
            }
        }
    }

    Loader {
        id: settingsWindowLoader
        active: root.settingsWindowOpen
        sourceComponent: Component {
            SettingsWindow {
                targetScreen: root.activeScreen
                onCloseRequested: root.settingsWindowOpen = false
            } 
        }
    }
    
    
    Loader {
        id: barLoader
        active: !root.barsHidden && SettingsService.enableBar && root.canShowBarOn(root.mainBarScreen)
        sourceComponent: Component {
            Bar {
                id: mainBar
                screen: root.mainBarScreen
                dropdownVisible: mainDropdownLoader.item?.keepLoaded ?? false
                mergeProgress: mainDropdownLoader.item?.mainBarMergeProgress ?? 0
                mergeRightAlignment: mainDropdownLoader.item?.mainBarMergeRightAlignment ?? 0
                mergeSurface: mainDropdownLoader.item?.barSurface ?? null
                showMedia: root.mainBarMediaAllowed && root.barMediaAvailable
                onToggleLauncherRequested: root.openDropdown(menu => menu.toggleApps(), mainBar.screen)
                onToggleDashboardRequested: root.openDropdown(menu => menu.toggleDashboard(), mainBar.screen)
                onTogglePowerRequested: root.openDropdown(menu => menu.togglePowerMenu(), mainBar.screen)
                onToggleAudioRequested: root.openDropdown(menu => menu.toggleAudio(), mainBar.screen)
                onToggleNotificationsRequested: root.openDropdown(menu => menu.toggleNotifications(), mainBar.screen)
                onToggleTrayRequested: trayItem => root.openDropdown(menu => menu.toggleTrayMenu(trayItem), mainBar.screen)
                isGameMode: root.isGameMode
            } 
        }
    }

    Loader {
        id: secondaryBarLoader
        active: root.secondaryBarEnabled
            && (SettingsService.secondaryBarShowClock || (root.secondaryBarMediaAllowed && root.barMediaAvailable))
        sourceComponent: Component {
            SecondaryBar {
                targetScreen: root.secondaryBarScreen
                isGameMode: root.isGameMode
                showMedia: root.secondaryBarMediaAllowed && root.barMediaAvailable
                mergeSurface: secondaryDropdownLoader.item?.barSurface ?? null
                isMerged: secondaryDropdownLoader.item?.mergingSecondaryBar ?? false
                compactClock: secondaryDropdownLoader.item?.compactSecondaryClock ?? false
            }
        }
    }

    Loader {
        id: popupsLoader
        active: root.popupScreen !== null && NotificationManager.popupList.length > 0
        sourceComponent: Component {
            NotificationPopup {
                targetScreen: root.popupScreen
                isBarVisible: barLoader.active && root.mainBarScreen === targetScreen
                    && !(root.secondaryBar?.visible && root.secondaryBar.targetScreen === targetScreen)
                    && !(root.menuScreen === targetScreen && root.dropdownWindow?.keepLoaded)
                dropdownOffset: root.menuScreen === targetScreen && root.dropdownWindow?.keepLoaded && root.dropdownWindow.isRightAligned
                    ? root.dropdownWindow.currentDropHeight + 10 : 0
            }
        }
    }
    
    // Menus on the main bar's screen use this surface even while fullscreen hides the bar.
    Loader {
        id: mainDropdownLoader
        active: root.mainBarScreen !== null
        sourceComponent: Component {
            DropdownWindow {
                id: mainDropdown
                // Dismiss the previous menu before moving its Wayland surface.
                Binding on screen {
                    value: root.mainBarScreen
                    delayed: true
                }
                mainBarWidth: barLoader.item?.restingWidth ?? 0
                mainBarInset: barLoader.item?.margins.left ?? 0
                mainBarHeight: barLoader.item?.implicitHeight ?? 0
                isGameMode: root.isGameMode
                onSettingsRequested: root.openSettings()
                onKeepLoadedChanged: if (!keepLoaded) Qt.callLater(root.releaseDropdown, mainDropdown)
            }
        }
    }

    Loader {
        id: secondaryDropdownLoader
        active: root.secondaryBarScreen !== null
        sourceComponent: Component {
            DropdownWindow {
                id: secondaryDropdown
                Binding on screen {
                    value: root.secondaryBarScreen
                    delayed: true
                }
                secondaryBarWidth: root.secondaryBar?.restingWidth ?? 0
                secondaryBarHeight: root.secondaryBar?.implicitHeight ?? 0
                isGameMode: root.isGameMode
                onSettingsRequested: root.openSettings()
                onKeepLoadedChanged: if (!keepLoaded) Qt.callLater(root.releaseDropdown, secondaryDropdown)
            }
        }
    }

    Loader {
        id: dropdownLoader
        property ShellScreen targetScreen: null
        active: false
        sourceComponent: Component {
            DropdownWindow {
                id: floatingDropdown
                screen: dropdownLoader.targetScreen
                isGameMode: root.isGameMode
                onSettingsRequested: root.openSettings()
                onKeepLoadedChanged: if (!keepLoaded) Qt.callLater(root.releaseDropdown, floatingDropdown)
            }
        }
    }
    
    Variants {
        model: SettingsService.enableOsd && root.activeScreen ? [root.activeScreen] : []
        delegate: Component {
            Osd {
                screen: modelData
            }
        }
    }
 
    Instantiator {
        id: wallpaperInstantiator
        model: SettingsService.enableWallpaper && !root.isGameMode ? Quickshell.screens : []
        delegate: LazyLoader {
            loading: !root.realFullscreen
            
            PanelWindow {
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                WlrLayershell.layer: WlrLayer.Background
                exclusionMode: ExclusionMode.Ignore
                
                Item {
                    id: wallpaperContainer
                    anchors.fill: parent
                    property bool useFront: false
                    
                    Connections {
                        target: root
                        function onWallpaperTokenChanged() {
                            if (root.wallpaperToken === "init") return;
                            
                            let newUrl = "file://" + Quickshell.env("HOME") + "/.current.wall?t=" + root.wallpaperToken;
                            if (wallpaperContainer.useFront) {
                                backImage.source = newUrl;
                            } else {
                                frontImage.source = newUrl;
                            }
                        }
                    }
                    
                    Image {
                        id: backImage
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false 
                        source: "file://" + Quickshell.env("HOME") + "/.current.wall"
                        
                        onStatusChanged: {
                            if (status === Image.Ready && wallpaperContainer.useFront) {
                                wallpaperContainer.useFront = false;
                            }
                        }
                    }
                    
                    Image {
                        id: frontImage
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false 
                        source: ""
                        opacity: wallpaperContainer.useFront ? 1 : 0
                        
                        Behavior on opacity {
                            enabled: !GameModeService.active
                            NumberAnimation { 
                                duration: 500; 
                                easing.type: Easing.InOutQuad 
                                onStopped: {
                                    if (frontImage.opacity === 1) { 
                                        backImage.source = ""; 
                                    } else if (frontImage.opacity === 0) { 
                                        frontImage.source = ""; 
                                    }
                                    gc(); 
                                }
                            }
                        }
                        
                        onStatusChanged: {
                            if (status === Image.Ready && !wallpaperContainer.useFront && source !== "") {
                                wallpaperContainer.useFront = true;
                            }
                        }
                    }
                }
            }
        }
    }
}
