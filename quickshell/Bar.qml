import Quickshell
import QtQuick
import Quickshell.Wayland

PanelWindow {
    id: mainBarWindow 
    property var modelData
    WlrLayershell.layer: WlrLayer.Top
    property bool isGameMode: false
    property bool showMedia: false
    // The layer surface reports a provisional width before Wayland configures it.
    readonly property real restingWidth: Math.max(0, (screen?.width ?? 0) - margins.left - margins.right)
    property bool dropdownVisible: false
    property real mergeProgress: 0
    property real mergeRightAlignment: 0
    property Item mergeSurface: null
    property QtObject globalTrayMenu
    
    property bool hasNotifications: NotificationManager.list.length > 0 
    property bool hasActivePopup: NotificationManager.popupList.length > 0

    property bool dndEnabled: false

    signal toggleLauncherRequested()
    signal toggleDashboardRequested()
    signal togglePowerRequested()
    signal toggleAudioRequested()
    signal toggleNotificationsRequested()
    signal toggleTrayRequested(var trayItem)

    anchors {
        top: true
        left: true
        right: true
    }

    margins { 
        top: 2
        left: 8
        right: 8
    }

    implicitHeight: 28
    color: "transparent"

    Item {
        parent: mainBarWindow.mergeSurface ?? mainBarWindow.contentItem
        width: parent.width
        height: parent.height
        clip: true

        Rectangle {
            readonly property bool merged: mainBarWindow.mergeProgress > 0
            width: parent.width
            // The clip hides the bottom border while the dropdown is attached.
            height: parent.height + (merged ? border.width : 0)
            radius: mainBarWindow.isGameMode ? 0 : 5 + 7 * mainBarWindow.mergeProgress
            bottomLeftRadius: merged ? 0 : radius
            bottomRightRadius: bottomLeftRadius
            color: Colors.background
            border {
                color: Colors.border
                width: mainBarWindow.isGameMode ? 1 : 2
            }
        }

        // Notification popup bridge
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            
            width: 348
            height: 12 
            color: Colors.background

            opacity: (!mainBarWindow.dropdownVisible && mainBarWindow.hasActivePopup) ? 1 : 0
            visible: opacity > 0 && !mainBarWindow.dropdownVisible
            
            // THE FIX: Set height back to 2 so it doesn't slice up into the bar!
            Rectangle { 
                anchors.left: parent.left; 
                anchors.bottom: parent.bottom; 
                width: 2; 
                height: 2; 
                color: Colors.border 
            }
            Rectangle { 
                anchors.right: parent.right; 
                anchors.bottom: parent.bottom; 
                width: 2; 
                height: parent.height; 
                color: Colors.border 
            }
            
            Behavior on opacity {enabled: !mainBarWindow.isGameMode; NumberAnimation { duration: 150 } }
        }

        Item {
            x: mainBarWindow.mergeSurface ? mainBarWindow.margins.left - mainBarWindow.mergeSurface.x : 0
            width: mainBarWindow.mergeSurface ? mainBarWindow.restingWidth : mainBarWindow.width
            height: parent.height

            Item {
                anchors.fill: parent
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                
                // --- LEFT ROW ---
                Loader {
                    id:leftRowbar
                    anchors.fill: parent
                    opacity: Math.max(0, 1 - 4 * mainBarWindow.mergeProgress)
                    enabled: opacity > 0
                    sourceComponent: Component {
                        Row {
                            spacing: 8 
                            
                            Behavior on opacity { 
                                enabled: !mainBarWindow.isGameMode
                                NumberAnimation { duration: 150 } 
                            }
                            
                            Text {
                                id: archlogo
                                text: "󰣇"
                                color: Colors.text
                                font.pixelSize: 14
                                anchors.verticalCenter: parent.verticalCenter
                                Behavior on color { 
                                    enabled: !mainBarWindow.isGameMode
                                    ColorAnimation { duration: 150 } 
                                }
                                
                                // 💡 THE FIX: Zero-geometry input handling
                                HoverHandler {
                                    id: archHover
                                    cursorShape: Qt.PointingHandCursor
                                }
                                TapHandler {
                                    acceptedButtons: Qt.LeftButton
                                    onTapped: mainBarWindow.toggleDashboardRequested()
                                }

                                TapHandler {
                                    acceptedButtons: Qt.RightButton
                                    onTapped: mainBarWindow.toggleLauncherRequested()
                                }
                                TapHandler {
                                    acceptedButtons: Qt.MiddleButton
                                    onTapped: mainBarWindow.togglePowerRequested()
                                }
                                BarToolTip {
                                    targetItem: archlogo
                                    active: !isGameMode && !mainBarWindow.dropdownVisible && archHover.hovered
                                    text: "<b>Left Click:</b> Open Dashboard<br><b>Right Click:</b> Open Launcher<br><b>Middle Click:<b> Open Power Menu"
                                    topMargin: 24
                                }
                            }
                            
                            Workspaces {isGameMode: mainBarWindow.isGameMode; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
                
                
                // --- CENTER ROW ---
                Loader {
                    anchors.centerIn: parent
                    active: SettingsService.mainBarShowClock || mainBarWindow.showMedia
                    opacity: 1 - mainBarWindow.mergeProgress * mainBarWindow.mergeRightAlignment
                    enabled: opacity > 0
                    
                    sourceComponent: Component {
                        Row {
                            spacing: 5 
                            Behavior on opacity {enabled: !mainBarWindow.isGameMode; NumberAnimation { duration: 150 } }
                            
                            Loader {
                                active: SettingsService.mainBarShowClock
                                visible: active
                                z: -1
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: -1

                                sourceComponent: Clock {
                                    id: barclock

                                    HoverHandler {
                                        id: clockHover
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    BarToolTip {
                                        targetItem: barclock
                                        active: clockHover.hovered && !mainBarWindow.isGameMode && !mainBarWindow.dropdownVisible
                                        text: "Left Click to toggle seconds and date"
                                        topMargin: 24
                                    }
                                }
                            }

                            Loader {
                                z: 10
                                anchors.verticalCenter: parent.verticalCenter
                                active: true
                                visible: active
                                sourceComponent: Mediaplayer {
                                    mediaEnabled: true
                                }
                            }
                        }
                    }
                }
                // --- RIGHT ROW ---
                Loader {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: 1 - mainBarWindow.mergeProgress * (1 - mainBarWindow.mergeRightAlignment)
                    enabled: opacity > 0
                    sourceComponent: Component {
                        Row {
                            spacing: 5 
                            
                            // --- 1. AUDIO ---
                            AudioModule {
                                onMenuRequested: mainBarWindow.toggleAudioRequested()
                                anchors.verticalCenter: parent.verticalCenter
                                audiotooltip: !isGameMode && !hasActivePopup && !mainBarWindow.dropdownVisible
                            }
                            
                            // --- 2. NOTIFICATIONS ---
                            Text {
                                id: notificationbell
                                
                                text: NotificationManager.silent 
                                ? (hasNotifications ? "" : "") 
                                : (hasNotifications ? "" : "")
                                color: Colors.text 
                                font.pixelSize: 14
                                anchors.verticalCenter: parent.verticalCenter
                                
                                visible: SettingsService.enableNotifications

                                // 💡 THE FIX: Zero-geometry right/left click separation
                                HoverHandler {
                                    id: bellHover
                                    cursorShape: Qt.PointingHandCursor
                                }
                                TapHandler {
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onTapped: (eventPoint, button) => {
                                        if (button === Qt.RightButton) {
                                            SettingsService.doNotDisturb = !SettingsService.doNotDisturb;
                                        } else {
                                            mainBarWindow.toggleNotificationsRequested();
                                        }
                                    }
                                }

                                BarToolTip {
                                    targetItem: notificationbell
                                    active: !isGameMode && bellHover.hovered && !hasActivePopup && !mainBarWindow.dropdownVisible
                                    text: "Left Click: Open Notification Center\nRight Click: Toggle DND"
                                    topMargin: 24 
                                }
                            }
                            
                            // --- 3. TRAY ---
                            Loader {
                                active: SettingsService.enableTray
                                anchors.verticalCenter: parent.verticalCenter
                                width: item?.implicitWidth ?? 0
                                visible: active && (item?.itemCount ?? 0) > 0

                                sourceComponent: Tray {
                                    traytooltip: !mainBarWindow.isGameMode && !mainBarWindow.hasActivePopup && !mainBarWindow.dropdownVisible
                                    onMenuRequested: trayItem => mainBarWindow.toggleTrayRequested(trayItem)
                                }
                            }
                            
                        }
                    }
                }
            }
        }
    }

}
