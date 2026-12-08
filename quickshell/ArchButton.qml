import QtQuick

Text {
    id: root

    required property bool isGameMode
    property bool dropdownVisible: false

    signal toggleDashboardRequested()
    signal toggleLauncherRequested()
    signal togglePowerRequested()

    text: ""
    color: Colors.text
    font.pixelSize: 12

    Behavior on color {
        enabled: !root.isGameMode
        ColorAnimation { duration: 150 }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        onTapped: root.toggleDashboardRequested()
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: root.toggleLauncherRequested()
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: root.togglePowerRequested()
    }

    BarToolTip {
        targetItem: root
        active: !root.isGameMode && !root.dropdownVisible && hover.hovered
        text: "<b>Left Click:</b> Open Dashboard<br><b>Right Click:</b> Open Launcher<br><b>Middle Click:</b> Open Power Menu"
    }
}
