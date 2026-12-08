import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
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
    readonly property bool secondaryBarShowsWorkspaces: root.secondaryBarScreen !== null
        && root.secondaryBarScreen === root.activeScreen
    readonly property bool secondaryBarShowsClock: root.secondaryBarShowsWorkspaces
        ? SettingsService.activeClockVisible : SettingsService.inactiveClockVisible
    readonly property bool mainBarMediaAllowed: barLoader.active && root.mediaAllowedOn(root.mainBarScreen)
    readonly property bool secondaryBarMediaAllowed: root.secondaryBarEnabled && root.mediaAllowedOn(root.secondaryBarScreen)
    readonly property bool mainBarShowsMedia: root.mainBarMediaAllowed
        && root.barMediaAvailable(SettingsService.mainBarAlwaysShowCava)
    readonly property bool secondaryBarShowsMedia: root.secondaryBarMediaAllowed
        && root.barMediaAvailable(SettingsService.secondaryBarAlwaysShowCava)
    readonly property var secondaryBar: secondaryBarLoader.item
    property DropdownWindow dropdownWindow: null
    property ShellScreen dropdownScreen: null
    readonly property ShellScreen menuScreen: root.dropdownWindow ? root.dropdownScreen : root.activeScreen
    readonly property ShellScreen popupScreen: SettingsService.notificationPopupMonitor === "inactive"
        || (SettingsService.notificationPopupMonitor === "auto" && root.realFullscreen)
        ? root.inactiveScreen ?? root.activeScreen : root.activeScreen
    readonly property bool popupOnInactiveMonitor: root.popupScreen !== null && root.popupScreen !== root.activeScreen
    readonly property string popupPosition: root.popupOnInactiveMonitor
        ? SettingsService.inactiveNotificationPopupPosition : SettingsService.activeNotificationPopupPosition
    readonly property bool popupKeyboardFocusAllowed: !root.realFullscreen
        && !Quickshell.screens.some(screen => root.workspaceHasFullscreenWindow(Hyprland.monitorFor(screen)?.activeWorkspace))
    readonly property DropdownWindow popupHost: {
        const attach = root.popupOnInactiveMonitor
            ? SettingsService.inactiveNotificationPopupAttached : SettingsService.activeNotificationPopupAttached;
        if (!attach || !root.popupPosition.startsWith("top")) return null;
        const host = root.popupScreen === root.mainBarScreen ? mainDropdownLoader.item
            : root.popupScreen === root.secondaryBarScreen ? secondaryDropdownLoader.item : null;
        return host?.screen === root.popupScreen && host?.notificationSurface ? host : null;
    }

    function mediaAllowedOn(screen: ShellScreen): bool {
        if (screen === null || root.isGameMode) return false;
        const mode = screen === root.activeScreen ? SettingsService.activeBarMediaMode : SettingsService.inactiveBarMediaMode;
        return mode === 1 || (mode === 2 && root.realFullscreen);
    }

    function barMediaAvailable(alwaysShowCava: bool): bool {
        return (SettingsService.enableVisualizer && alwaysShowCava)
            || MediaService.players.length > 0;
    }

    function isFullscreenOn(screen): bool {
        if (!screen) return false;
        const workspace = Hyprland.monitorFor(screen)?.activeWorkspace;
        return workspace ? root.workspaceHasFullscreenWindow(workspace)
            : screen.name === Hyprland.focusedMonitor?.name && root.realFullscreen;
    }

    function workspaceHasFullscreenWindow(workspace): bool {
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
    readonly property string wallpaperSource: "file://" + Quickshell.env("HOME") + "/.current.wall"
        + (wallpaperToken === "" ? "" : "?t=" + wallpaperToken)

    function applySystemColors() {
        let colorCmd = `matugen --source-color-index 0 image "$HOME/.current.wall" -t scheme-content && sh "$HOME/.config/hypr/scripts/colors_mqtt.sh"`;
        Quickshell.execDetached({ command: ["bash", "-c", colorCmd] });
    }

    function updateWallpaper() {
        root.wallpaperToken = Date.now().toString();
        root.applySystemColors();
    }

    Connections {
        target: WallpaperCatalog
        function onWallpaperApplied(path) { root.updateWallpaper(); }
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
        function update(): void { root.updateWallpaper(); }
    }
    
    Loader {
        id: lockScreenLoader
        active: root.isScreenLocked && SettingsService.enableLockScreen
        sourceComponent: Component {
            LockScreen {
                wallpaperSource: root.wallpaperSource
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
                showMedia: root.mainBarShowsMedia
                showWorkspaces: root.mainBarScreen === root.activeScreen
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
            && (root.secondaryBarShowsWorkspaces || root.secondaryBarShowsClock || root.secondaryBarShowsMedia)
        sourceComponent: Component {
            SecondaryBar {
                id: secondary
                targetScreen: root.secondaryBarScreen
                isGameMode: root.isGameMode
                showMedia: root.secondaryBarShowsMedia
                showClock: root.secondaryBarShowsClock
                showWorkspaces: root.secondaryBarShowsWorkspaces
                mergeSurface: secondaryDropdownLoader.item?.barSurface ?? null
                isMerged: secondaryDropdownLoader.item?.mergingSecondaryBar ?? false
                dropdownVisible: secondaryDropdownLoader.item?.keepLoaded ?? false
                trayOnly: secondaryDropdownLoader.item?.displayedView === "tray"
                onToggleDashboardRequested: root.openDropdown(menu => menu.toggleDashboard(), secondary.targetScreen)
                onToggleLauncherRequested: root.openDropdown(menu => menu.toggleApps(), secondary.targetScreen)
                onTogglePowerRequested: root.openDropdown(menu => menu.togglePowerMenu(), secondary.targetScreen)
                onToggleNotificationsRequested: root.openDropdown(menu => menu.toggleNotifications(), secondary.targetScreen)
                onToggleTrayRequested: trayItem => root.openDropdown(menu => menu.toggleTrayMenu(trayItem), secondary.targetScreen)
            }
        }
    }

    Loader {
        id: popupsLoader
        property bool popupVisible: false
        active: root.popupScreen !== null && SettingsService.enableNotificationPopups
            && (NotificationManager.popupList.length > 0 || popupVisible)
        onActiveChanged: if (!active) popupVisible = false
        sourceComponent: Component {
            NotificationPopup {
                targetScreen: root.popupScreen
                position: root.popupPosition
                allowKeyboardFocus: root.popupKeyboardFocusAllowed
                onRevealProgressChanged: popupsLoader.popupVisible = revealProgress > 0
                attachmentSurface: root.popupHost?.notificationSurface ?? null
                dropdownOffset: root.menuScreen === targetScreen && root.dropdownWindow?.keepLoaded
                    ? root.dropdownWindow.currentDropHeight : 0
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
                property ShellScreen assignedScreen: null
                readonly property var matchingBar: assignedScreen === root.mainBarScreen ? barLoader.item : null
                // Dismiss the previous menu before moving its Wayland surface.
                Binding on assignedScreen {
                    value: root.mainBarScreen
                    delayed: true
                }
                screen: assignedScreen
                mainBarWidth: matchingBar?.restingWidth ?? 0
                mainBarInset: matchingBar?.margins.left ?? 0
                mainBarHeight: matchingBar?.implicitHeight ?? 0
                notificationInputItem: root.popupHost === mainDropdown ? popupsLoader.item?.inputItem ?? null : null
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
                property ShellScreen assignedScreen: null
                Binding on assignedScreen {
                    value: root.secondaryBarScreen
                    delayed: true
                }
                screen: assignedScreen
                secondaryBar: assignedScreen !== null && assignedScreen === root.secondaryBarScreen
                    && root.secondaryBar?.assignedScreen === assignedScreen
                    ? root.secondaryBar : null
                notificationInputItem: root.popupHost === secondaryDropdown ? popupsLoader.item?.inputItem ?? null : null
                notificationBarWidth: root.popupHost === secondaryDropdown ? popupsLoader.item?.attachmentBarWidth ?? 0 : 0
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
    
    Loader {
        id: wallpaperView
        readonly property Item mount: root.dropdownWindow?.wallpaperMount ?? null
        readonly property bool opened: mount !== null && root.dropdownWindow?.activeView === "wallpaper"
        property bool warm: false
        property size mountedSize: Qt.size(0, 0)
        active: SettingsService.enableWallpaperPicker && (mount !== null || warm)
        visible: false
        width: mountedSize.width
        height: mountedSize.height

        Binding on mountedSize {
            when: wallpaperView.mount !== null
            value: Qt.size(wallpaperView.mount?.width ?? 0, wallpaperView.mount?.height ?? 0)
            restoreMode: Binding.RestoreNone
        }

        onMountChanged: {
            if (mount) {
                warm = true;
                releaseWallpaperView.stop();
            } else if (warm) {
                releaseWallpaperView.restart();
            }
        }

        Timer {
            id: releaseWallpaperView
            interval: 15000
            onTriggered: wallpaperView.warm = false
        }

        Connections {
            target: root.dropdownWindow
            function onWallpaperRandomRequested() { wallpaperView.item?.rollRandomWallpaper(); }
        }

        sourceComponent: WallpaperPicker {
            parent: wallpaperView.mount ?? wallpaperView
            visible: wallpaperView.mount !== null
            isOpen: wallpaperView.opened
            onCloseRequested: if (wallpaperView.opened) root.dropdownWindow?.closeRequested()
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
                    readonly property real pixelRatio: modelData.devicePixelRatio || 1
                    readonly property size decodeSize: Qt.size(
                        Math.max(1, Math.ceil(width * pixelRatio)),
                        Math.max(1, Math.ceil(height * pixelRatio)))
                    
                    // Keep the source and requested size identical so matching outputs share the decode.
                    Component.onCompleted: backImage.source = root.wallpaperSource

                    Connections {
                        target: root
                        function onWallpaperTokenChanged() {
                            if (root.wallpaperToken === "init") return;
                            
                            if (wallpaperContainer.useFront) {
                                backImage.source = root.wallpaperSource;
                            } else {
                                frontImage.source = root.wallpaperSource;
                            }
                        }
                    }
                    
                    Image {
                        id: backImage
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: wallpaperContainer.decodeSize
                        asynchronous: true
                        source: ""
                        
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
                        sourceSize: wallpaperContainer.decodeSize
                        asynchronous: true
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
