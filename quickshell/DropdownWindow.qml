import Quickshell
import QtQuick
import Quickshell.Wayland

PanelWindow {
    id: root
    // --- STATE MANAGEMENT ---
    property string activeView: ""
    property bool isOpen: activeView !== ""
    property bool skipCloseAnimation: false
    readonly property bool keepLoaded: isOpen || (!skipCloseAnimation && (hasAttachedBar ? revealProgress > 0
        : visualBox.opacity > 0.01 || widthAnimation.running || heightAnimation.running))
    property string lastActiveView: ""
    property real mainBarWidth: 0
    property real mainBarInset: 0
    property real mainBarHeight: 0
    readonly property bool hasMainBar: mainBarWidth > 0
    readonly property real mainBarMergeProgress: hasMainBar ? revealProgress : 0
    readonly property real mainBarMergeRightAlignment: visualBox.rightAlignment
    property real secondaryBarWidth: 0
    property real secondaryBarHeight: 0
    readonly property bool centeredUnderSecondaryBar: !hasMainBar && secondaryBarWidth > 0
    readonly property bool hasAttachedBar: hasMainBar || centeredUnderSecondaryBar
    readonly property real attachedBarWidth: hasMainBar ? mainBarWidth : secondaryBarWidth
    readonly property real attachedBarHeight: hasMainBar ? mainBarHeight : centeredUnderSecondaryBar ? secondaryBarHeight : 0
    readonly property Item barSurface: hasAttachedBar ? mergeSurface : null
    readonly property bool mergingSecondaryBar: centeredUnderSecondaryBar && revealProgress > 0
    readonly property bool compactSecondaryClock: centeredUnderSecondaryBar && revealProgress === 1 && activeView === "powermenu"
    onIsOpenChanged: {
        if (isOpen) skipCloseAnimation = false;

        revealAnimation.stop();
        const target = isOpen ? 1 : 0;
        if (hasAttachedBar && !isGameMode && !skipCloseAnimation) {
            revealAnimation.to = target;
            revealAnimation.start();
        } else {
            revealProgress = target;
        }
    }
    property var currentTrayItem: null
    property string pendingAppSearch: ""
    property bool isGameMode: false
    // 💡 THE LOCK: True whenever Polkit is actively prompting
    property bool isPolkitLocked: root.activeView === "polkit"

    // ⚡ O(1) DYNAMIC MORPHING DIMENSIONS (Massive performance boost over dictionary objects)
    function getDropWidth(view) {
        switch(view) {
            case "tray": return trayMenuView.item ? trayMenuView.item.implicitWidth : 600; 
            case "dashboard": return 1080;
            case "wallpaper":
            case "clipboard": return 950;
            case "powermenu": return 400;
            case "audio":
            case "notifications": return 450;
            case "polkit": return 420;
            case "tools": return 520;
            case "settings": return 600;
            default: return 600;
        }
    }

    function getDropHeight(view) {
        switch(view) {
            case "tray": return trayMenuView.item ? trayMenuView.item.implicitHeight : 450; 
            case "dashboard": return 400;
            case "wallpaper": return 500;
            case "tools": return 570;
            case "settings": return 620;
            case "powermenu": return 360;
            case "audio":
            case "notifications": return 550;
            case "polkit": return 280;
            default: return 450;
        }
    }

    property int currentDropWidth: getDropWidth(lastActiveView)
    property int currentDropHeight: getDropHeight(lastActiveView)
    readonly property bool isRightAligned: !centeredUnderSecondaryBar
        && (lastActiveView === "tray" || lastActiveView === "audio" || lastActiveView === "notifications")
    readonly property int morphSpeed: isGameMode ? 0 :  centeredUnderSecondaryBar ? 180 : 300
    property real revealProgress: 0
    readonly property string displayedView: hasAttachedBar && revealProgress > 0 ? lastActiveView : activeView

    NumberAnimation {
        id: revealAnimation
        target: root
        property: "revealProgress"
        duration: root.morphSpeed
        easing.type: Easing.InOutCubic
    }

    onActiveViewChanged: {
        if (activeView !== "") {
            lastActiveView = activeView
        }
    }
    
    signal closeRequested()
    onCloseRequested: {
        root.activeView = ""
        root.pendingAppSearch = "" // 💡 Clear leftover search state on close
    }

    function dismissImmediately() {
        skipCloseAnimation = true;
        root.closeRequested();
        // A monitor switch can also interrupt an animation already closing the menu.
        revealAnimation.stop();
        revealProgress = 0;
    }

    // --- PROTECTED TOGGLES ---
    function toggleDashboard() { if (!isPolkitLocked) root.activeView = (root.activeView === "dashboard") ? "" : "dashboard" }
    function toggleNotifications() { if (!isPolkitLocked && SettingsService.enableNotifications) root.activeView = (root.activeView === "notifications") ? "" : "notifications" }
    function toggleTrayMenu(trayItem) {
        if (isPolkitLocked) return;
        if (root.activeView === "tray" && root.currentTrayItem === trayItem) {
            root.closeRequested()
        } else {
            root.currentTrayItem = trayItem
            root.activeView = "tray"
        }
    }
    
    function toggleApps() { if (!isPolkitLocked && SettingsService.enableLauncher) root.activeView = (root.activeView === "apps") ? "" : "apps" }
    function toggleWallpaperPicker() { if (!isPolkitLocked && SettingsService.enableWallpaperPicker) root.activeView = (root.activeView === "wallpaper") ? "" : "wallpaper" }
    function openWallpaperPicker() {
        if (isPolkitLocked || !SettingsService.enableWallpaperPicker) return;
        if (root.activeView === "wallpaper") {
            if (wallpaperPickerLoader.item) {
                wallpaperPickerLoader.item.rollRandomWallpaper()
            }
        } else {
            root.activeView = "wallpaper"
        }
    }
    function togglePowerMenu() { if (!isPolkitLocked && SettingsService.enablePowerMenu) root.activeView = (root.activeView === "powermenu") ? "" : "powermenu" }
    function toggleClipboard() { if (!isPolkitLocked && SettingsService.enableClipboard) root.activeView = (root.activeView === "clipboard") ? "" : "clipboard" }
    function toggleTools() { if (!isPolkitLocked && SettingsService.enableTools) root.activeView = (root.activeView === "tools") ? "" : "tools" }
    signal settingsRequested()
    function toggleSettings() { if (!isPolkitLocked) root.settingsRequested() }
    function toggleAudio() { if (!isPolkitLocked && SettingsService.enableAudioMenu) root.activeView = (root.activeView === "audio") ? "" : "audio" }

    function openPolkit() { root.activeView = "polkit" }
    function closePolkit() { if (root.activeView === "polkit") root.closeRequested() }

    // Cover the area below the bars to catch outside clicks while the menu is open.
    anchors { top: true; left: true; right: true; bottom: true }
    exclusionMode: ExclusionMode.Normal
    // Include the attached bar so both halves are presented in the same frame.
    margins.top: -attachedBarHeight
    color: "transparent"
    visible: hasAttachedBar || isOpen || (!skipCloseAnimation && visualBox.opacity > 0.01)
    mask: isOpen ? null : idleInputRegion

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell"
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Region {
        id: idleInputRegion
        item: root.barSurface
    }
    
    // --- CLICK AND KEY CATCHER ---
    MouseArea { 
        id: bgMouseArea
        anchors.fill: parent
        enabled: root.isOpen
        focus: true
        
        Connections {
            target: root
            function onActiveViewChanged() {
                if (root.activeView === "dashboard") {
                    Qt.callLater(function() {
                        // Explicitly clear focus from whatever view had it last, 
                        // then force it back to the background catcher.
                        bgMouseArea.parent.forceActiveFocus();
                        bgMouseArea.forceActiveFocus();
                    })
                }
            }
        }
        
        // Ensure Escape closes the window
        Keys.onEscapePressed: event => {
            if (!root.isPolkitLocked) {
                root.closeRequested()
            }
        }

        // Dashboard typing detection to switch to Apps launcher
        Keys.onPressed: event => {
            if (root.activeView === "dashboard") {
                // Matches any single printable character, including letters, numbers, and symbols (excluding whitespace)
                if (/^\S$/.test(event.text)) {
                    root.pendingAppSearch = ""; 
                    root.pendingAppSearch = event.text;
                    root.activeView = "apps";
                    event.accepted = true;
                }
            }
        }

        onClicked: {
            if (!root.isPolkitLocked) {
                root.closeRequested()
            }
        }
    }

    Item {
        id: mergeSurface
        x: visualBox.x
        width: visualBox.width
        height: root.attachedBarHeight
        z: 1
    }

    Item {
        id: visualBox
        anchors.top: parent.top
        anchors.topMargin: root.attachedBarHeight
        clip: root.hasAttachedBar
        visible: !root.skipCloseAnimation

        property real rightAlignment: root.isRightAligned ? 1 : 0
        property real menuWidth: root.hasMainBar ? Math.min(root.currentDropWidth, root.mainBarWidth) : root.currentDropWidth
        property real menuHeight: root.currentDropHeight
        readonly property real inset: root.hasMainBar ? root.mainBarInset : 8
        x: (parent.width - width) / 2 * (1 + rightAlignment) - inset * rightAlignment

        Behavior on rightAlignment {
            enabled: root.hasAttachedBar && root.revealProgress > 0 && !root.isGameMode
            NumberAnimation { duration: root.morphSpeed; easing.type: Easing.OutQuart }
        }
        Behavior on menuWidth {
            enabled: root.hasAttachedBar && root.revealProgress > 0 && !root.isGameMode
            NumberAnimation { duration: root.morphSpeed; easing.type: Easing.OutQuart }
        }
        Behavior on menuHeight {
            enabled: root.hasAttachedBar && root.revealProgress > 0 && !root.isGameMode
            NumberAnimation { duration: root.morphSpeed; easing.type: Easing.OutQuart }
        }

        width: root.hasAttachedBar ? root.attachedBarWidth + (menuWidth - root.attachedBarWidth) * root.revealProgress
            : root.isOpen ? root.currentDropWidth : parent.width - 14
        height: root.hasAttachedBar ? menuHeight * root.revealProgress : root.isOpen ? root.currentDropHeight : 0
        opacity: root.hasAttachedBar || root.isOpen ? 1 : 0

        Behavior on width {
            enabled: !root.hasAttachedBar && !root.isGameMode && !root.skipCloseAnimation
                && (root.isOpen || visualBox.opacity > 0.01)
            NumberAnimation { id: widthAnimation; duration: root.morphSpeed; easing.type: Easing.OutQuart }
        }
        Behavior on height {
            enabled: !root.hasAttachedBar && !root.isGameMode && !root.skipCloseAnimation
            NumberAnimation { id: heightAnimation; duration: root.morphSpeed; easing.type: Easing.OutQuart }
        }
        Behavior on opacity {
            enabled: !root.hasAttachedBar && !root.isGameMode && !root.skipCloseAnimation
            NumberAnimation { duration: 100 }
        }

        Rectangle {
            width: parent.width
            // Clip the top border at the surface edge so only the side borders meet the bar.
            y: root.hasAttachedBar ? -border.width : 0
            height: parent.height - y
            color: Colors.background
            border.color: Colors.border
            border.width: root.isGameMode ? 1 : 2
            radius: root.isGameMode ? 0 : root.hasAttachedBar ? Math.min(12, parent.height / 2) : 12
            topLeftRadius: root.hasAttachedBar ? 0 : radius
            topRightRadius: topLeftRadius
        }

        // Stops clicks inside the dropdown card from propagating to the background closer
        MouseArea { anchors.fill: parent }

        Item {
            id: clipWrapper
            anchors.fill: parent
            clip: true
            enabled: root.isOpen

            Item {
                id: contentContainer
                width: parent.width
                height: root.currentDropHeight 

                // ⚡ LAZY-LOAD & KEEP-ALIVE SYSTEM: Eliminates lag when reopening views
                Loader {
                    active: root.displayedView === "apps" && SettingsService.enableLauncher

                    
                    anchors.fill: parent
                    opacity: root.displayedView === "apps" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { enabled: !root.hasAttachedBar && !root.isGameMode; NumberAnimation { duration: root.morphSpeed / 2 } }
                    sourceComponent: Component {
                        Apps { 
                            isOpen: root.activeView === "apps"
                            injectedText: root.pendingAppSearch 
                            onCloseRequested: root.closeRequested() 
                        }
                    }
                }
                
                Loader {
                    id: trayMenuView
                    active: root.displayedView === "tray"

                    
                    anchors.fill: parent
                    opacity: root.displayedView === "tray" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity {
                        enabled: !root.hasAttachedBar && !root.isGameMode
                        NumberAnimation { duration: 150 }
                    }
                    sourceComponent: Component {
                        TrayMenu {
                            isOpen: root.activeView === "tray"
                            activeItem: root.currentTrayItem
                            onCloseRequested: root.closeRequested()
                        }
                    }
                }
                
                Loader {
                    id: wallpaperPickerLoader
                    active: root.displayedView === "wallpaper" && SettingsService.enableWallpaperPicker

                    
                    anchors.fill: parent
                    opacity: root.displayedView === "wallpaper" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { enabled: !root.hasAttachedBar && !root.isGameMode; NumberAnimation { duration: root.morphSpeed / 2 } }
                    sourceComponent: Component {
                        WallpaperPicker { isOpen: root.activeView === "wallpaper"; onCloseRequested: root.closeRequested() }
                    }
                }
                
                Loader {
                    active: root.displayedView === "powermenu" && SettingsService.enablePowerMenu
                        && (!root.centeredUnderSecondaryBar
                            || (visualBox.width === root.currentDropWidth && visualBox.height === root.currentDropHeight))

                    anchors.fill: parent
                    opacity: root.displayedView === "powermenu" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { enabled: !root.hasAttachedBar && !root.isGameMode; NumberAnimation { duration: root.morphSpeed / 2 } }
                    sourceComponent: Component {
                        PowerMenu { isOpen: root.activeView === "powermenu"; onCloseRequested: root.closeRequested() }
                    }
                }
                
                Loader {

                    active: root.displayedView === "clipboard" && SettingsService.enableClipboard
                    
                    anchors.fill: parent
                    opacity: root.displayedView === "clipboard" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { enabled: !root.hasAttachedBar && !root.isGameMode; NumberAnimation { duration: root.morphSpeed / 2 } }
                    sourceComponent: Component {
                        Clipboard { isOpen: root.activeView === "clipboard"; onCloseRequested: root.closeRequested() }
                    }
                }
                
                Loader {
                    active: root.displayedView === "tools" && SettingsService.enableTools
                    
                    anchors.fill: parent
                    opacity: root.displayedView === "tools" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { enabled: !root.hasAttachedBar && !root.isGameMode; NumberAnimation { duration: root.morphSpeed / 2 } }
                    sourceComponent: Component {
                        Tools {
                            isOpen: root.activeView === "tools"
                            onCloseRequested: root.closeRequested()
                            onOpenSettingsRequested: root.toggleSettings()
                        }
                    }
                }

                Loader {
                    active: root.displayedView === "audio" && SettingsService.enableAudioMenu
                    
                    anchors.fill: parent
                    opacity: root.displayedView === "audio" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { enabled: !root.hasAttachedBar && !root.isGameMode; NumberAnimation { duration: root.morphSpeed / 2 } }
                    sourceComponent: Component {
                        AudioMenu { isOpen: root.activeView === "audio"; onCloseRequested: root.closeRequested() }
                    }
                }
                
                Loader {

                    active: root.displayedView === "notifications"
                    
                    anchors.fill: parent
                    opacity: root.displayedView === "notifications" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { enabled: !root.hasAttachedBar && !root.isGameMode; NumberAnimation { duration: root.morphSpeed / 2 } }
                    sourceComponent: Component {
                        NotificationCenter { isOpen: root.activeView === "notifications"; onCloseRequested: root.closeRequested() }
                    }
                }

                Loader {
                    anchors.fill: parent
                    active: root.displayedView === "polkit"
                    opacity: root.displayedView === "polkit" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { enabled: !root.hasAttachedBar && !root.isGameMode; NumberAnimation { duration: root.morphSpeed / 2 } }
                    sourceComponent: Component {
                        PolkitDialog { 
                            isOpen: root.activeView === "polkit"
                            onOpenRequested: root.openPolkit()
                            onCloseRequested: root.closePolkit()
                        }
                    }
                }
                
                Loader {

                    active: root.displayedView === "dashboard"
                    
                    anchors.fill: parent
                    opacity: root.displayedView === "dashboard" ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { enabled: !root.hasAttachedBar && !root.isGameMode; NumberAnimation { duration: root.morphSpeed / 2 } }
                    sourceComponent: Component {
                        Dashboard {
                            isOpen: root.activeView === "dashboard"
                            targetScreen: root.screen
                            onCloseRequested: root.closeRequested()
                        }
                    }
                }
            }
        }
    }
}
