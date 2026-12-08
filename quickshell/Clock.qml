import QtQuick
import Quickshell

Text {
    id: root
    
    property bool activeMonitor: true
    property bool use24Hour: activeMonitor ? SettingsService.activeClockUse24Hour : SettingsService.inactiveClockUse24Hour
    property bool defaultShowSeconds: activeMonitor ? SettingsService.activeClockShowSeconds : SettingsService.inactiveClockShowSeconds
    property bool showDate: activeMonitor ? SettingsService.activeClockShowDate : SettingsService.inactiveClockShowDate
    property bool detailsOnClick: activeMonitor ? SettingsService.activeClockShowDetailsOnClick : SettingsService.inactiveClockShowDetailsOnClick
    property bool compact: false
    readonly property bool showDetails: !isDropdownOpen && !compact
    readonly property bool clickedDetailsVisible: !(defaultShowSeconds && showDate)
    readonly property bool showSeconds: !GameModeService.active && showDetails
        && (showTemporaryDetails ? clickedDetailsVisible : defaultShowSeconds)
    readonly property bool showCalendarDate: showDetails && (showTemporaryDetails ? clickedDetailsVisible : showDate)
    readonly property bool canToggleDetails: detailsOnClick && showDetails
    property bool showTemporaryDetails: false
    property bool isDropdownOpen: false
    onActiveMonitorChanged: showTemporaryDetails = false
    onDetailsOnClickChanged: if (!detailsOnClick) showTemporaryDetails = false
    onIsDropdownOpenChanged: {
        if (isDropdownOpen) showTemporaryDetails = false;
    }

    // Provides the time data
    SystemClock {
        id: clock
        
        // OPTIMIZATION: Only wake the CPU every second IF we are actually displaying seconds!
        // Otherwise, let the CPU sleep for a full minute.
        precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }    
    
    text: {
        const timeFormat = root.use24Hour ? "HH:mm" : "h:mm";
        return Qt.formatDateTime(clock.date,
            (root.showCalendarDate ? "ddd, d MMM · " : "") + timeFormat
            + (root.showSeconds ? ":ss" : "")
            + (root.use24Hour ? "" : " AP"));
    }
    color: Colors.text
    font.weight: 600
    font.pixelSize: 13

    TapHandler {
        enabled: root.canToggleDetails
        acceptedButtons: Qt.LeftButton
        onTapped: {
            root.showTemporaryDetails = !root.showTemporaryDetails;
        }
    }

    HoverHandler {
        id: hover
        enabled: root.canToggleDetails
        cursorShape: Qt.PointingHandCursor
    }

    BarToolTip {
        targetItem: root
        active: root.canToggleDetails && hover.hovered
        text: "Left Click to toggle seconds and date"
    }
}
