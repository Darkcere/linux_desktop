import Quickshell
import QtQuick
import Quickshell.Wayland

PanelWindow {
    id: mainBarWindow 
    property var modelData
    WlrLayershell.layer: WlrLayer.Top
    property bool isGameMode: false
    property bool showMedia: false
    property bool showWorkspaces: false
    readonly property bool showClock: showWorkspaces ? SettingsService.activeClockVisible : SettingsService.inactiveClockVisible
    // The layer surface reports a provisional width before Wayland configures it.
    readonly property real restingWidth: Math.max(0, (screen?.width ?? 0) - margins.left - margins.right)
    property bool dropdownVisible: false
    property real mergeProgress: 0
    property real mergeRightAlignment: 0
    property Item mergeSurface: null
    property QtObject globalTrayMenu
    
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
            bottomLeftRadius: merged || (mainBarWindow.mergeSurface?.joinsLeftCorner ?? false) ? 0 : radius
            bottomRightRadius: merged || (mainBarWindow.mergeSurface?.joinsRightCorner ?? false) ? 0 : radius
            color: Colors.background
            border {
                color: Colors.border
                width: mainBarWindow.isGameMode ? 1 : 2
            }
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
                    active: mainBarWindow.showWorkspaces
                    sourceComponent: Component {
                        Row {
                            spacing: 8 
                            
                            Behavior on opacity { 
                                enabled: !mainBarWindow.isGameMode
                                NumberAnimation { duration: 150 } 
                            }
                            
                            ArchButton {
                                anchors.verticalCenter: parent.verticalCenter
                                isGameMode: mainBarWindow.isGameMode
                                dropdownVisible: mainBarWindow.dropdownVisible
                                onToggleDashboardRequested: mainBarWindow.toggleDashboardRequested()
                                onToggleLauncherRequested: mainBarWindow.toggleLauncherRequested()
                                onTogglePowerRequested: mainBarWindow.togglePowerRequested()
                            }
                            
                            Workspaces {isGameMode: mainBarWindow.isGameMode; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
                
                
                // --- CENTER ROW ---
                Loader {
                    anchors.centerIn: parent
                    active: mainBarWindow.showClock || mainBarWindow.showMedia
                    opacity: 1 - mainBarWindow.mergeProgress * mainBarWindow.mergeRightAlignment
                    enabled: opacity > 0
                    
                    sourceComponent: Component {
                        Row {
                            spacing: 5 
                            Behavior on opacity {enabled: !mainBarWindow.isGameMode; NumberAnimation { duration: 150 } }
                            
                            Loader {
                                active: mainBarWindow.showClock
                                visible: active
                                z: -1
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: -1

                                sourceComponent: Clock {
                                    activeMonitor: mainBarWindow.showWorkspaces
                                }
                            }

                            Loader {
                                z: 10
                                anchors.verticalCenter: parent.verticalCenter
                                active: mainBarWindow.showMedia
                                visible: active
                                sourceComponent: Mediaplayer {
                                    mediaEnabled: true
                                    isDashboardopen: mainBarWindow.dropdownVisible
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
                            
                            Loader {
                                anchors.verticalCenter: parent.verticalCenter
                                active: mainBarWindow.showWorkspaces
                                visible: active && width > 0
                                sourceComponent: BarStatusIcons {
                                    tooltipsEnabled: !mainBarWindow.isGameMode && !mainBarWindow.hasActivePopup
                                        && !mainBarWindow.dropdownVisible
                                    onToggleNotificationsRequested: mainBarWindow.toggleNotificationsRequested()
                                    onToggleTrayRequested: trayItem => mainBarWindow.toggleTrayRequested(trayItem)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

}
