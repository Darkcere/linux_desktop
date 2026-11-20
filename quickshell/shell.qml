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
            if (isActive && dropdownLoader.item) {
                dropdownLoader.item.openPolkit()
            } else if (!isActive && dropdownLoader.item) {
                dropdownLoader.item.closePolkit()
            }
        }
    }
    property var lockedScreen: null
    Connections {
        target: globalPolkitAgent
        function onIsActiveChanged() {
            if (globalPolkitAgent && globalPolkitAgent.isActive) {
                root.lockedScreen = root.activeScreen;
            } else {
                root.lockedScreen = null;
            }
        }
    }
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

    Component.onCompleted: lockCheckProc.running = true

    Timer {
        interval: 250
        running: !root.isScreenLocked
        repeat: true
        onTriggered: lockCheckProc.running = true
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
    
    property bool isGameMode: false

    onIsGameModeChanged: {
        NotificationManager.gameMode = isGameMode;
        if (isGameMode) {
            if (dropdownLoader.item) dropdownLoader.item.closeRequested();
            gc(); 
        }
    }

    IpcHandler {
        target: "gamemode"
        function set(state: bool): void {
            root.isGameMode = state;
        }
    }
    
    property var activeScreen: {
        // Freeze screen tracking if Polkit is currently open
        if (root.lockedScreen) return root.lockedScreen;

        let focusName = Hyprland.focusedMonitor?.name;
        let screen = Quickshell.screens.find(s => s.name === focusName);
        return screen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
    }

    property var inactiveScreen: {
        // Derive inactive screen relative to current activeScreen rather than raw focus
        let activeName = root.activeScreen?.name;
        let screen = Quickshell.screens.find(s => s.name !== activeName);
        return screen || root.activeScreen;
    }

    property bool isRightMenuOpen: {
        let menu = dropdownLoader.item;
        if (!menu) return false;
        return menu.isOpen && (menu.activeView === "tray" || menu.activeView === "audio" || menu.activeView === "notifications");
    }

    property string wallpaperToken: ""

    function applySystemColors() {
        let colorCmd = `matugen --source-color-index 0 image "$HOME/.current.wall" -t scheme-content && sh "$HOME/.config/hypr/scripts/colors_mqtt.sh"`;
        Quickshell.execDetached({ command: ["bash", "-c", colorCmd] });
    }
    
    property bool isBarActive: SettingsService.enableBar
    property bool settingsWindowOpen: false

    function openSettings() {
        settingsWindowOpen = true;
        if (settingsWindowLoader.item) settingsWindowLoader.item.activate();
        dropdownLoader.item?.closeRequested();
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

    GlobalShortcut { name: "toggleDashboard"; onPressed: dropdownLoader.item?.toggleDashboard() }
    GlobalShortcut { name: "toggleTools"; onPressed: dropdownLoader.item?.toggleTools() }
    GlobalShortcut { name: "toggleSettings"; onPressed: root.openSettings() }
    GlobalShortcut { name: "togglePowerMenu"; onPressed: dropdownLoader.item?.togglePowerMenu() }
    GlobalShortcut { name: "toggleClipboard"; onPressed: dropdownLoader.item?.toggleClipboard() }
    GlobalShortcut { name: "toggleLauncher"; onPressed: dropdownLoader.item?.toggleApps() }
    GlobalShortcut { name: "toggleWallpaperPicker"; onPressed: dropdownLoader.item?.openWallpaperPicker() }
    GlobalShortcut { name: "toggleAudioMenu"; onPressed: dropdownLoader.item?.toggleAudio() }
    GlobalShortcut { name: "toggleNotifications"; onPressed: dropdownLoader.item?.toggleNotifications() }
    GlobalShortcut {
        name: "toggleBar"
        onPressed: {
            var newState = !SettingsService.enableBar;
            SettingsService.enableBar = newState;
        }
    }
    Connections {
        target: dropdownLoader.item
        function onSettingsRequested() { root.openSettings(); }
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
    
    
    // Main Bar (Only on the actively focused screen)
    Loader { 
        id: barLoader
        active: root.isBarActive && (!root.realFullscreen || !SettingsService.hideBarInFullscreen) && root.activeScreen
        sourceComponent: Component {
            Bar {
                screen: root.activeScreen
                menuHandler: dropdownLoader.item
                isDropdownOpen: dropdownLoader.item?.isOpen ?? false
                dropdownWidth: dropdownLoader.item?.currentDropWidth ?? 0
                onToggleLauncherRequested: dropdownLoader.item?.toggleApps()
                onToggleDashboardRequested: dropdownLoader.item?.toggleDashboard()
                onTogglePowerRequested: dropdownLoader.item?.togglePowerMenu()
                isGameMode: root.isGameMode
            } 
        }
    }
    // The secondary bar has its own clock and media preferences.
    PanelWindow {
        id: secondaryBar
        readonly property bool mediaAllowed: SettingsService.enableInactiveBar && !root.isGameMode
            && (SettingsService.secondaryBarMediaMode === 1
                || (SettingsService.secondaryBarMediaMode === 2 && root.realFullscreen))
        // 💡 Target the specific unfocused screen object, not the whole array
        screen: root.inactiveScreen

        // The secondary bar can stay enabled while the main bar is hidden.
        visible: SettingsService.enableInactiveBar && root.inactiveScreen
            && root.inactiveScreen.name !== Hyprland.focusedMonitor?.name
            && (SettingsService.secondaryBarShowClock || notchContainer.hasMedia)
        
        anchors { top: true; left: false; right: false; bottom: false } 
        WlrLayershell.layer: WlrLayer.Top
        
        width: notchContainer.width
        height: notchContainer.height
        color: "transparent"

        Item {
            id: notchContainer
            
            property bool hasMedia: mediaLoader.status === Loader.Ready && mediaLoader.item && mediaLoader.item.player !== null
            
            width: (SettingsService.secondaryBarShowClock ? userClock.width : 0)
                + (hasMedia ? mediaLoader.width : 0)
                + (SettingsService.secondaryBarShowClock && hasMedia ? 6 : 0) + 32
            height: Math.max(30, userClock.height + 12, userClock.implicitHeight + 12)
            clip: true 
            
            Behavior on width { NumberAnimation { duration: 50; easing.type: Easing.OutExpo } }

            Rectangle {
                width: parent.width
                height: parent.height + radius
                y: -radius 
                
                color: Colors.background
                radius: 12
            }
            

             Row{   
                anchors.centerIn: parent
                spacing: 6
                Clock {
                    id: userClock
                    anchors.verticalCenter: parent.verticalCenter
                    visible: SettingsService.secondaryBarShowClock
                    use24Hour: SettingsService.secondaryClockUse24Hour
                    defaultShowSeconds: SettingsService.secondaryClockShowSeconds
                    showDate: SettingsService.secondaryClockShowDate
                }
                
                Loader {
                    id: mediaLoader
                    anchors.verticalCenter: parent.verticalCenter
                    active: secondaryBar.mediaAllowed
                    visible: notchContainer.hasMedia

                    sourceComponent: Component {
                        Mediaplayer {
                            mediaEnabled: true
                            visible: player !== null
                        }
                    }
                }
             }
        }
    }
    Loader {
        id: popupsLoader
        property var trackedScreen: root.activeScreen
        
        Timer {
            id: popupsDebounce
            interval: 150
            onTriggered: {
                if (popupsLoader.trackedScreen !== null) {
                    popupsLoader.active = true;
                }
            }
        }

        onTrackedScreenChanged: {
            active = false; 
            popupsDebounce.restart(); 
        }

        sourceComponent: Component {
            NotificationPopup {
                targetScreen: (!root.realFullscreen) ? root.activeScreen : root.inactiveScreen
                isBarVisible: root.isBarActive && (!root.realFullscreen || !SettingsService.hideBarInFullscreen) && !dropdownLoader.item?.isOpen
                dropdownOffset: root.isRightMenuOpen ? ((dropdownLoader.item?.currentDropHeight ?? 0) + 10) : 0
            }
        }
    }
    
    Loader {
        id: dropdownLoader
        property var trackedScreen: root.activeScreen
        
        Timer {
            id: dropdownDebounce
            interval: 150
            onTriggered: {
                if (dropdownLoader.trackedScreen !== null) {
                    dropdownLoader.active = true;
                }
            }
        }

        onTrackedScreenChanged: {
            active = false;
            dropdownDebounce.restart();
        }

        sourceComponent: Component {
            DropdownWindow {
                screen: dropdownLoader.trackedScreen
                isBarVisible: root.isBarActive && (!root.realFullscreen || !SettingsService.hideBarInFullscreen)
                isGameMode: root.isGameMode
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