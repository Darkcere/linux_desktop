import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: secondaryBar

    required property ShellScreen targetScreen
    required property bool isGameMode
    required property bool showMedia
    property Item mergeSurface: null
    property bool isMerged: false
    property bool compactClock: false

    readonly property real restingWidth: contentRow.implicitWidth + 32

    Binding on screen {
        value: secondaryBar.targetScreen
        delayed: true
    }

    anchors.top: true
    anchors.left: true
    anchors.right: true
    WlrLayershell.layer: WlrLayer.Top

    mask: Region { item: secondaryBar.mergeSurface ? null : notchContainer }
    implicitHeight: notchContainer.height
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
            height: parent.height + radius
            y: -radius
            color: Colors.background
            radius: secondaryBar.isMerged ? 0 : isGameMode ? 1 : 12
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
            spacing: 6

            Loader {
                id: clockLoader
                anchors.verticalCenter: parent.verticalCenter
                active: SettingsService.secondaryBarShowClock
                visible: active
                sourceComponent: Clock {
                    compact: secondaryBar.compactClock
                    use24Hour: SettingsService.secondaryClockUse24Hour
                    defaultShowSeconds: SettingsService.secondaryClockShowSeconds
                    showDate: SettingsService.secondaryClockShowDate
                }
            }

            Loader {
                anchors.verticalCenter: parent.verticalCenter
                active: secondaryBar.showMedia
                visible: active

                sourceComponent: Mediaplayer { mediaEnabled: true }
            }
        }
    }
}
