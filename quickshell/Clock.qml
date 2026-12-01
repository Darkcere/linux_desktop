import QtQuick
import Quickshell

Text {
    id: root
    
    property bool use24Hour: SettingsService.clockUse24Hour
    property bool defaultShowSeconds: SettingsService.clockShowSeconds
    property bool showDate: SettingsService.clockShowDate
    property bool compact: false
    readonly property bool showDetails: !isDropdownOpen && !compact
    readonly property bool showSeconds: !GameModeService.active && showDetails && (showTemporaryDetails || defaultShowSeconds)
    property bool showTemporaryDetails: false
    property bool tooltip: true
    property bool isDropdownOpen: false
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
            ((root.showDetails && (root.showTemporaryDetails || root.showDate))
                ? "ddd, d MMM · " : "") + timeFormat
            + (root.showSeconds ? ":ss" : "")
            + (root.use24Hour ? "" : " AP"));
    }
    color: Colors.text
    font.weight: 600
    font.pixelSize: 13

    TapHandler {
        acceptedButtons: Qt.LeftButton 
        onTapped: {
            root.showTemporaryDetails = !root.showTemporaryDetails;
        }
    }

}