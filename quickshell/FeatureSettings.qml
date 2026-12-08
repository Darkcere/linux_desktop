pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Pane {
    id: root
    padding: 0
    palette.window: Colors.background
    palette.windowText: Colors.text
    palette.base: Qt.lighter(Colors.background, 1.3)
    palette.text: Colors.text
    palette.button: Qt.lighter(Colors.background, 1.7)
    palette.buttonText: Colors.text
    palette.highlight: Colors.workspaceactive
    palette.highlightedText: Colors.background
    palette.mid: Colors.alpha(Colors.border, 0.35)
    palette.light: Colors.alpha(Colors.border, 0.2)
    palette.dark: Colors.background
    background: Rectangle { color: Colors.background }

    signal closeRequested()
    property string searchText: ""
    property string selectedSection: "Main bar"
    readonly property var sections: ["Desktop", "Main bar", "Secondary bar", "Active clock", "Inactive clock", "Bar media", "Dashboard", "Notifications", "OSD", "Night light", "Modules"]
    readonly property bool searching: searchText.trim().length > 0

    function row(section, label, description, key, kind = "toggle", defaultValue = true, options = [], service = "shell") {
        return { section, label, description, key, kind, defaultValue, options, service };
    }

    readonly property var monitorOptions: [
        { label: "Active monitor", value: "active" },
        { label: "Inactive monitor", value: "inactive" }
    ]

    readonly property var barMediaOptions: [
        { label: "Off", value: 0 },
        { label: "Always", value: 1 },
        { label: "When the active monitor is fullscreen", value: 2 }
    ]

    readonly property var popupMonitorOptions: [
        { label: "Automatic", value: "auto" },
        { label: "Active monitor", value: "active" },
        { label: "Inactive monitor", value: "inactive" }
    ]

    readonly property var popupPositionOptions: [
        { label: "Top left", value: "top-left" },
        { label: "Top center", value: "top-center" },
        { label: "Top right", value: "top-right" },
        { label: "Bottom left", value: "bottom-left" },
        { label: "Bottom center", value: "bottom-center" },
        { label: "Bottom right", value: "bottom-right" }
    ]

    readonly property var rows: [
        row("Main bar", "Enable main bar", "Show the full top bar.", "enableBar"),
        row("Main bar", "Monitor", "Changing this placement moves the secondary bar to the other monitor.", "mainBarMonitor", "choice", "active", monitorOptions),
        row("Main bar", "Hide bars in fullscreen", "Hide each bar when an app is fullscreen on its monitor.", "hideBarInFullscreen"),
        row("Main bar", "System tray", "Show background application icons on the main bar.", "enableTray"),
        row("Main bar", "Always show CAVA", "Keep the visualizer visible without an open player when Bar media allows it.", "mainBarAlwaysShowCava"),
        row("Secondary bar", "Enable secondary bar", "Show the compact bar independently of the main bar.", "enableInactiveBar"),
        row("Secondary bar", "Monitor", "Changing this placement moves the main bar to the other monitor.", "secondaryBarMonitor", "choice", "inactive", monitorOptions),
        row("Secondary bar", "Always show CAVA", "Keep the visualizer visible without an open player when Bar media allows it.", "secondaryBarAlwaysShowCava"),
        row("Active clock", "Show clock", "Display the clock on the focused monitor.", "activeClockVisible"),
        row("Active clock", "24-hour clock", "Use 18:30 instead of 6:30 PM on the focused monitor.", "activeClockUse24Hour"),
        row("Active clock", "Show seconds", "Display seconds by default.", "activeClockShowSeconds", "toggle", false),
        row("Active clock", "Show date", "Include the weekday and date.", "activeClockShowDate", "toggle", false),
        row("Active clock", "Toggle clock details on click", "Left-click the clock to toggle the date and seconds.", "activeClockShowDetailsOnClick"),
        row("Inactive clock", "Show clock", "Display the clock on the monitor without focus.", "inactiveClockVisible"),
        row("Inactive clock", "24-hour clock", "Use 18:30 instead of 6:30 PM on the monitor without focus.", "inactiveClockUse24Hour"),
        row("Inactive clock", "Show seconds", "Display seconds by default.", "inactiveClockShowSeconds", "toggle", false),
        row("Inactive clock", "Show date", "Include the weekday and date.", "inactiveClockShowDate", "toggle", false),
        row("Inactive clock", "Toggle clock details on click", "Left-click the clock to toggle the date and seconds.", "inactiveClockShowDetailsOnClick"),
        row("Bar media", "Active monitor", "Choose when the bar on the focused monitor shows playback controls.", "activeBarMediaMode", "choice", 1, barMediaOptions),
        row("Bar media", "Inactive monitor", "Choose when the bar on the other monitor shows playback controls.", "inactiveBarMediaMode", "choice", 2, barMediaOptions),
        row("Desktop", "Desktop wallpaper", "Render the wallpaper on each monitor.", "enableWallpaper"),
        row("Dashboard", "Media controls", "Show playback controls in the dashboard.", "enableMedia"),
        row("Dashboard", "System statistics", "Show CPU, GPU, memory, and disk usage.", "enableSystemStats"),
        row("Dashboard", "Statistics refresh", "Slower updates reduce background work while the dashboard is open.", "statsInterval", "choice", 2500, [{label:"1 second",value:1000},{label:"2.5 seconds",value:2500},{label:"5 seconds",value:5000},{label:"10 seconds",value:10000}]),
        row("Dashboard", "Network monitor", "Show live upload and download graphs.", "enableNetworkMonitor"),
        row("Dashboard", "Network refresh", "Choose how often traffic is sampled while the dashboard is open.", "networkInterval", "choice", 1000, [{label:"1 second",value:1000},{label:"2 seconds",value:2000},{label:"5 seconds",value:5000}]),
        row("Dashboard", "Quick settings", "Show connectivity, night light, and session controls.", "enableQuickSettings"),
        row("Dashboard", "Calendar", "Show the month calendar.", "enableDashboardCalendar"),
        row("Dashboard", "Bluetooth controls", "Make Bluetooth controls available in the dashboard.", "enableBluetooth"),
        row("Notifications", "Receive notifications", "Receive notifications and keep them in the notification center.", "enableNotifications"),
        row("Notifications", "Keep history after restart", "Save and restore notifications across shell restarts. Turning this off clears saved history and keeps only this session’s notifications.", "cacheNotifications"),
        row("Notifications", "Do not disturb", "Silence popups while keeping notification history.", "doNotDisturb", "toggle", false),
        row("Notifications", "Popup banners", "Display incoming notifications above the desktop.", "enableNotificationPopups"),
        row("Notifications", "Popup monitor", "Automatic follows focus and uses the other monitor during fullscreen when available.", "notificationPopupMonitor", "choice", "auto", popupMonitorOptions),
        row("Notifications", "Active popup position", "Choose where banners appear on the focused monitor.", "activeNotificationPopupPosition", "choice", "top-right", popupPositionOptions),
        row("Notifications", "Attach active popups to bar", "Join top-positioned banners to the bar on the focused monitor when its dropdown is closed.", "activeNotificationPopupAttached"),
        row("Notifications", "Inactive popup position", "Choose where banners appear on the monitor without focus.", "inactiveNotificationPopupPosition", "choice", "top-right", popupPositionOptions),
        row("Notifications", "Attach inactive popups to bar", "Join top-positioned banners to the bar on the monitor without focus when its dropdown is closed.", "inactiveNotificationPopupAttached"),
        row("Notifications", "Popup duration", "Default duration. Application timeouts are respected; critical alerts stay visible.", "notificationDuration", "choice", 6000, [{label:"3 seconds",value:3000},{label:"6 seconds",value:6000},{label:"10 seconds",value:10000},{label:"15 seconds",value:15000}]),
        row("Notifications", "Maximum popups", "Limit the number of banners shown together.", "notificationPopupLimit", "choice", 5, [{label:"1 banner",value:1},{label:"3 banners",value:3},{label:"5 banners",value:5}]),
        row("OSD", "Volume overlays", "Show feedback when speaker volume or microphone mute changes.", "enableOsd"),
        row("OSD", "Position", "Place volume feedback at the top or bottom of the screen.", "osdAtTop", "choice", false, [{label:"Bottom",value:false},{label:"Top",value:true}]),
        row("OSD", "Display duration", "How long volume feedback stays visible.", "osdDuration", "choice", 2000, [{label:"1 second",value:1000},{label:"2 seconds",value:2000},{label:"4 seconds",value:4000}]),
        row("OSD", "Microphone mute reminder", "Keep a small indicator visible while the microphone is muted.", "osdPersistentMic"),
        row("Night light", "Night light controls", "Enable the shell's hyprsunset integration.", "enableNightLight"),
        row("Night light", "Automatic schedule", "Warm the display between the start and end times, including overnight.", "scheduleEnabled", "toggle", false, [], "night"),
        row("Night light", "Color temperature", "Lower temperatures make the display warmer.", "temperature", "temperature", 4000, [], "night"),
        row("Night light", "Start time", "Local time in 24-hour format (HH:MM).", "startTime", "time", "20:00", [], "night"),
        row("Night light", "End time", "Local time in 24-hour format (HH:MM).", "endTime", "time", "07:00", [], "night"),
        row("Modules", "Application launcher", "Search and launch installed applications.", "enableLauncher"),
        row("Modules", "Clipboard history", "Access previously copied items.", "enableClipboard"),
        row("Modules", "Tools", "Access utilities and scripts.", "enableTools"),
        row("Modules", "Power menu", "Access suspend, reboot, and shutdown actions.", "enablePowerMenu"),
        row("Modules", "Wallpaper picker", "Browse wallpaper folders and change your background.", "enableWallpaperPicker"),
        row("Modules", "Audio menu", "Choose audio devices and adjust volume.", "enableAudioMenu"),
        row("Modules", "Custom lock screen", "Allow the shell's lock screen to open.", "enableLockScreen")
    ]

    function service(item) { return item.service === "night" ? NightLightService : SettingsService; }
    function value(item) { return service(item)[item.key]; }
    function setValue(item, next) {
        if (item.key === "mainBarMonitor" || item.key === "secondaryBarMonitor") {
            SettingsService.setBarMonitor(item.key === "secondaryBarMonitor", next);
        } else {
            service(item)[item.key] = next;
        }
    }
    function filteredRows() {
        const query = searchText.trim().toLowerCase();
        return rows.filter(item => query ? (item.section + " " + item.label + " " + item.description).toLowerCase().includes(query) : item.section === selectedSection);
    }
    function resetSection() {
        rows.filter(item => item.section === selectedSection).forEach(item => setValue(item, item.defaultValue));
    }

    Shortcut { sequence: "Escape"; onActivated: root.closeRequested() }
    Shortcut { sequence: "Ctrl+F"; onActivated: { searchField.forceActiveFocus(); searchField.selectAll(); } }

    Dialog {
        id: resetDialog
        anchors.centerIn: parent
        width: Math.min(420, root.width - 40)
        modal: true
        title: "Reset " + root.selectedSection + "?"
        standardButtons: Dialog.Reset | Dialog.Cancel
        onReset: { root.resetSection(); close(); }
        contentItem: Item {
            implicitWidth: 340
            implicitHeight: 64
            Label {
                anchors.fill: parent
                text: "Restore the defaults for this section. Your other settings will be kept."
                wrapMode: Text.WordWrap
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 24

        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: root.width < 800 ? 158 : 190
            color: Colors.alpha(Colors.text, 0.035)
            radius: 12

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 12
                Label { text: "YOUR DESKTOP"; color: Colors.text; opacity: 0.5; font.pixelSize: 10; font.letterSpacing: 1; Layout.margins: 8 }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    model: root.sections
                    spacing: 4
                    clip: true
                    ScrollBar.vertical: ScrollBar { }

                    delegate: Button {
                        id: navButton
                        required property string modelData
                        width: ListView.view.width
                        height: 42
                        text: modelData
                        checkable: true
                        checked: !root.searching && root.selectedSection === modelData
                        onClicked: { root.selectedSection = modelData; root.searchText = ""; }
                        contentItem: Text {
                            text: navButton.text
                            color: navButton.checked ? Colors.background : Colors.text
                            font.pixelSize: 13
                            font.weight: navButton.checked ? Font.DemiBold : Font.Normal
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: 12
                        }
                        background: Rectangle {
                            radius: 8
                            color: navButton.checked ? Colors.workspaceactive : navButton.hovered ? Colors.alpha(Colors.text, 0.07) : "transparent"
                        }
                    }
                }
                Label { text: "Changes save automatically"; color: Colors.text; opacity: 0.55; font.pixelSize: 10; Layout.leftMargin: 6; Layout.fillWidth: true; wrapMode: Text.WordWrap }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 14
            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    Label { text: root.searching ? "Search results" : root.selectedSection; color: Colors.text; font.pixelSize: 26; font.bold: true }
                    Label { text: root.searching ? settingsList.count + " matching settings" : "Make yourself at home."; color: Colors.text; opacity: 0.6; font.pixelSize: 12 }
                }
                Button {
                    id: resetButton
                    text: "Reset section"
                    visible: !root.searching
                    onClicked: resetDialog.open()
                    leftPadding: 12; rightPadding: 12; topPadding: 9; bottomPadding: 9
                    background: Rectangle {
                        radius: 7
                        color: resetButton.hovered ? Colors.alpha(Colors.text, 0.1) : Colors.alpha(Colors.text, 0.04)
                        border.color: Colors.alpha(Colors.border, 0.25)
                    }
                }
            }
            TextField {
                id: searchField
                Layout.fillWidth: true
                placeholderText: "Search all settings…   Ctrl+F"
                text: root.searchText
                onTextChanged: root.searchText = text
                selectByMouse: true
                color: Colors.text
                placeholderTextColor: Colors.alpha(Colors.text, 0.5)
                background: Rectangle { radius: 8; color: Colors.alpha(Colors.text, 0.04); border.color: searchField.activeFocus ? Colors.workspaceactive : Colors.alpha(Colors.border, 0.3) }
                leftPadding: 12
                rightPadding: 12
                topPadding: 12
                bottomPadding: 12
                Accessible.name: "Search all settings"
            }
            ListView {
                id: settingsList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 8
                model: root.filteredRows()
                onModelChanged: positionViewAtBeginning()
                ScrollBar.vertical: ScrollBar { }

                delegate: Rectangle {
                    id: card
                    required property var modelData
                    width: settingsList.width - 12
                    implicitHeight: content.implicitHeight + 28
                    radius: 10
                    color: Colors.alpha(Colors.text, 0.035)
                    border.color: Colors.alpha(Colors.border, 0.14)

                    ColumnLayout {
                        id: content
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 16
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 5
                                Label { visible: root.searching; text: card.modelData.section.toUpperCase(); color: Colors.workspaceactive; font.pixelSize: 9; font.letterSpacing: 1 }
                                Label { text: card.modelData.label; color: Colors.text; font.pixelSize: 14; font.weight: Font.DemiBold; Layout.fillWidth: true; wrapMode: Text.WordWrap }
                                Label { text: card.modelData.description; color: Colors.alpha(Colors.text, 0.6); font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.WordWrap }
                            }
                            Switch {
                                id: toggleControl
                                visible: card.modelData.kind === "toggle"
                                checked: visible && root.value(card.modelData)
                                onToggled: root.setValue(card.modelData, checked)
                                Accessible.name: card.modelData.label
                                palette.highlight: Colors.workspaceactive
                                indicator: Rectangle {
                                    implicitWidth: 44
                                    implicitHeight: 26
                                    x: toggleControl.leftPadding
                                    y: (toggleControl.height - height) / 2
                                    radius: 13
                                    color: toggleControl.checked ? Colors.workspaceactive : Colors.alpha(Colors.text, 0.15)
                                    border.width: toggleControl.activeFocus ? 2 : 0
                                    border.color: Colors.text
                                    Rectangle {
                                        width: 18; height: 18; radius: 9
                                        y: 4
                                        x: toggleControl.checked ? 22 : 4
                                        color: toggleControl.checked ? Colors.background : Colors.text
                                        Behavior on x { enabled: !GameModeService.active; NumberAnimation { duration: 120 } }
                                    }
                                }
                            }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: card.modelData.kind !== "toggle"
                            sourceComponent: card.modelData.kind === "choice" ? choiceControl : card.modelData.kind === "time" ? timeControl : temperatureControl
                        }
                    }
                    Component {
                        id: choiceControl
                        ComboBox {
                            model: card.modelData.options
                            textRole: "label"
                            valueRole: "value"
                            currentIndex: card.modelData.options.findIndex(option => option.value === root.value(card.modelData))
                            onActivated: root.setValue(card.modelData, currentValue)
                            Accessible.name: card.modelData.label
                        }
                    }
                    Component {
                        id: timeControl
                        TextField {
                            text: root.value(card.modelData)
                            placeholderText: "HH:MM"
                            selectByMouse: true
                            maximumLength: 5
                            validator: RegularExpressionValidator { regularExpression: /([01][0-9]|2[0-3]):[0-5][0-9]/ }
                            onEditingFinished: {
                                if (acceptableInput) root.setValue(card.modelData, text);
                                else text = Qt.binding(() => root.value(card.modelData));
                            }
                            Accessible.name: card.modelData.label
                        }
                    }
                    Component {
                        id: temperatureControl
                        RowLayout {
                            Slider {
                                Layout.fillWidth: true
                                from: 2500; to: 6500; stepSize: 100
                                value: root.value(card.modelData)
                                onMoved: root.setValue(card.modelData, Math.round(value))
                                Accessible.name: card.modelData.label
                                palette.highlight: Colors.workspaceactive
                            }
                            Label { text: root.value(card.modelData) + " K"; color: Colors.text; Layout.preferredWidth: 60 }
                        }
                    }
                }
                Label {
                    anchors.centerIn: parent
                    visible: settingsList.count === 0
                    text: "No settings found. Try another search."
                    color: Colors.text
                    opacity: 0.6
                }
            }
        }
    }
}
