pragma Singleton
import QtQuick
import QtCore
import Quickshell

Item {
    id: service

    // Settings signals can fire before all persisted values have been restored.
    property bool _settingsReady: false

    // Expose settings globally
    property alias temperature: nlSettings.temperature
    property alias scheduleEnabled: nlSettings.scheduleEnabled
    property alias startTime: nlSettings.startTime
    property alias endTime: nlSettings.endTime

    Settings {
        id: nlSettings
        location: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/quickshell/settings.ini"
        category: "NightLight"
        property int temperature: 4000
        property bool scheduleEnabled: false
        property string startTime: "20:00"
        property string endTime: "07:00"
    }

    function applyNightLight(onlyIfRunning) {
        if (!service._settingsReady || !SettingsService.enableNightLight) return;
        const temp = String(Math.round(service.temperature));
        if (onlyIfRunning) {
            Quickshell.execDetached({ command: ["hyprctl", "hyprsunset", "temperature", temp] });
        } else {
            const command = 'if pgrep -x hyprsunset >/dev/null; then exec hyprctl hyprsunset temperature "$1"; else exec hyprsunset -t "$1"; fi';
            Quickshell.execDetached({ command: ["sh", "-c", command, "quickshell", temp] });
        }
    }
    
    function stopNightLight() {
        temperatureDebounce.stop();
        Quickshell.execDetached({ command: ["pkill", "-x", "hyprsunset"] });
    }
    
    // Track the active state so we only trigger changes when crossing the threshold
    property bool _isNightActive: false

    function checkSchedule() {
        if (!service._settingsReady || !service.scheduleEnabled || !SettingsService.enableNightLight) return;
        
        let d = new Date();
        let currentMins = d.getHours() * 60 + d.getMinutes();
        
        let startParts = service.startTime.split(":");
        let startMins = parseInt(startParts[0]) * 60 + parseInt(startParts[1]);
        
        let endParts = service.endTime.split(":");
        let endMins = parseInt(endParts[0]) * 60 + parseInt(endParts[1]);
        
        let shouldBeNight = false;
        
        // Handle normal times (e.g. 08:00 to 20:00) vs crossing midnight (e.g. 20:00 to 07:00)
        if (startMins <= endMins) {
            shouldBeNight = currentMins >= startMins && currentMins < endMins;
        } else {
            shouldBeNight = currentMins >= startMins || currentMins < endMins;
        }
        
        // Apply changes only if the state needs to flip
        if (shouldBeNight && !_isNightActive) {
            service.applyNightLight(false);
            _isNightActive = true;
        } else if (!shouldBeNight && _isNightActive) {
            service.stopNightLight();
            _isNightActive = false;
        }
    }

    Timer {
        interval: 60000 
        running: service.scheduleEnabled && SettingsService.enableNightLight
        repeat: true
        onTriggered: checkSchedule()
    }

    onStartTimeChanged: checkSchedule()
    onEndTimeChanged: checkSchedule()
    onTemperatureChanged: {
        if (service._settingsReady && SettingsService.enableNightLight) temperatureDebounce.restart();
    }
    Timer {
        id: temperatureDebounce
        interval: 200
        onTriggered: service.applyNightLight(true)
    }
    Connections {
        target: SettingsService
        function onEnableNightLightChanged() {
            if (!SettingsService.enableNightLight) {
                service.stopNightLight();
                service._isNightActive = false;
            } else service.checkSchedule();
        }
    }

    // Run the check immediately when the singleton boots or the schedule is toggled
    Component.onCompleted: {
        service._settingsReady = true;
        checkSchedule();
    }
    
    onScheduleEnabledChanged: {
        if (!service._settingsReady) return;
        if (scheduleEnabled) {
            checkSchedule();
        } else {
            stopNightLight();
            _isNightActive = false;
        }
    }
}
