import QtQuick

Row {
    id: root

    property bool tooltipsEnabled: true
    property bool trayOnly: false
    readonly property real trayWidth: trayLoader.visible ? trayLoader.width : 0
    readonly property real trayCenter: trayLoader.x + trayLoader.width / 2

    signal toggleNotificationsRequested()
    signal toggleTrayRequested(var trayItem)

    spacing: 5

    Text {
        id: bell

        readonly property bool hasNotifications: NotificationManager.list.length > 0

        anchors.verticalCenter: parent.verticalCenter
        visible: SettingsService.enableNotifications
        opacity: root.trayOnly ? 0 : 1
        enabled: !root.trayOnly
        text: NotificationManager.silent
            ? (hasNotifications ? "" : "")
            : (hasNotifications ? "" : "")
        color: Colors.text
        font.pixelSize: 14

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
                    root.toggleNotificationsRequested();
                }
            }
        }

        BarToolTip {
            targetItem: bell
            active: bell.visible && bellHover.hovered && root.tooltipsEnabled
            text: "Left Click: Open Notification Center\nRight Click: Toggle DND"
        }
    }

    Loader {
        id: trayLoader
        anchors.verticalCenter: parent.verticalCenter
        active: SettingsService.enableTray
        width: item?.implicitWidth ?? 0
        visible: active && (item?.itemCount ?? 0) > 0

        sourceComponent: Tray {
            noSpacer: root.trayOnly
            traytooltip: root.tooltipsEnabled
            onMenuRequested: trayItem => root.toggleTrayRequested(trayItem)
        }
    }
}
