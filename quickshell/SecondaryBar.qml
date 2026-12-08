import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: secondaryBar

    required property ShellScreen targetScreen
    required property bool isGameMode
    required property bool showMedia
    required property bool showClock
    property bool showWorkspaces: false
    property Item mergeSurface: null
    property bool isMerged: false
    property bool compactClock: false
    property bool dropdownVisible: false
    property bool trayOnly: false

    signal toggleDashboardRequested()
    signal toggleLauncherRequested()
    signal togglePowerRequested()
    signal toggleNotificationsRequested()
    signal toggleTrayRequested(var trayItem)

    readonly property int horizontalPadding: 32
    readonly property real restingWidth: contentRow.implicitWidth + horizontalPadding
    readonly property real minimumTrayMenuWidth: (statusIcons.item?.trayWidth ?? 0) + horizontalPadding
    property ShellScreen assignedScreen: null

    Binding on assignedScreen {
        value: secondaryBar.targetScreen
        delayed: true
    }
    screen: assignedScreen

    anchors.top: true
    anchors.left: true
    anchors.right: true
    WlrLayershell.layer: WlrLayer.Top

    mask: Region { item: secondaryBar.mergeSurface ? null : notchContainer }
    implicitHeight: notchContainer.height + contentRow.anchors.verticalCenterOffset
    color: "transparent"

    Item {
        id: notchContainer
        parent: secondaryBar.mergeSurface ?? secondaryBar.contentItem

        anchors.horizontalCenter: parent.horizontalCenter
        width: secondaryBar.mergeSurface ? parent.width : secondaryBar.restingWidth
        height: Math.max(30, clockLoader.height + 12)
        clip: true

        Rectangle {
            width: parent.width
            height: parent.height + radius + contentRow.anchors.verticalCenterOffset
            y: -radius
            color: Colors.background
            radius: secondaryBar.isMerged ? 0 : isGameMode ? 1 : 12
            bottomLeftRadius: secondaryBar.mergeSurface?.joinsLeftCorner ? 0 : radius
            bottomRightRadius: secondaryBar.mergeSurface?.joinsRightCorner ? 0 : radius
            border{
                color: Colors.border;
                width: secondaryBar.isMerged ? 0 : isGameMode ? 1 : 2;
            }
        }

        Rectangle {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: secondaryBar.isGameMode ? 1 : 2
            color: Colors.border
            visible: secondaryBar.isMerged
        }

        Rectangle {
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: secondaryBar.isGameMode ? 1 : 2
            color: Colors.border
            visible: secondaryBar.isMerged
        }

        Row {
            id: contentRow
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -2
            spacing: 6
            Loader {
                anchors.verticalCenter: parent.verticalCenter
                active: secondaryBar.showWorkspaces
                visible: active
                opacity: secondaryBar.trayOnly ? 0 : 1
                enabled: !secondaryBar.trayOnly
                sourceComponent: Row {
                    spacing: contentRow.spacing

                    ArchButton {
                        anchors.verticalCenter: parent.verticalCenter
                        isGameMode: secondaryBar.isGameMode
                        dropdownVisible: secondaryBar.dropdownVisible
                        onToggleDashboardRequested: secondaryBar.toggleDashboardRequested()
                        onToggleLauncherRequested: secondaryBar.toggleLauncherRequested()
                        onTogglePowerRequested: secondaryBar.togglePowerRequested()
                    }

                    Workspaces {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 1
                        isGameMode: secondaryBar.isGameMode
                        visibleworkspaces: 2
                    }
                }
            }
            Loader {
                id: clockLoader
                anchors.verticalCenter: parent.verticalCenter
                active: secondaryBar.showClock
                visible: active
                opacity: secondaryBar.trayOnly ? 0 : 1
                enabled: !secondaryBar.trayOnly
                sourceComponent: Clock {
                    compact: secondaryBar.compactClock
                    activeMonitor: secondaryBar.showWorkspaces
                }
            }

            Loader {
                anchors.verticalCenter: parent.verticalCenter
                active: secondaryBar.showMedia && !secondaryBar.isMerged
                visible: secondaryBar.showMedia && !secondaryBar.isMerged

                enabled: secondaryBar.showMedia && !secondaryBar.isMerged
                sourceComponent: Mediaplayer { 
                    mediaEnabled: true 
                }
            }

            Loader {
                id: statusIcons
                anchors.verticalCenter: parent.verticalCenter
                active: secondaryBar.showWorkspaces
                visible: active && width > 0
                transform: Translate {
                    // Keep the normal row width for the morph while centering the tray on its own.
                    x: secondaryBar.trayOnly && statusIcons.item
                        ? contentRow.width / 2 - statusIcons.x - statusIcons.item.trayCenter : 0
                }
                sourceComponent: BarStatusIcons {
                    trayOnly: secondaryBar.trayOnly
                    tooltipsEnabled: !secondaryBar.isGameMode && !secondaryBar.dropdownVisible
                        && NotificationManager.popupList.length === 0
                    onToggleNotificationsRequested: secondaryBar.toggleNotificationsRequested()
                    onToggleTrayRequested: trayItem => secondaryBar.toggleTrayRequested(trayItem)
                }
            }
        }
    }
}
