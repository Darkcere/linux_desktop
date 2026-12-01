import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Bluetooth
import Quickshell.Networking
import QtCore

Item {
    id: root
    property bool isOpen: false
    property var targetScreen: null
    property string brightnessBus: ""
    property bool showBluetoothMenu: false
    property bool showNetworkMenu: false
    property bool showNightLightMenu: false
    signal closeRequested()

    function refreshBrightness() {
        if (!root.isOpen || !root.targetScreen) return;
        detectBrightnessDisplays.running = true;
    }

    function setMonitorBrightness(value) {
        if (root.brightnessBus === "") return;
        setBrightness.command = ["ddcutil", "-b", root.brightnessBus, "--noverify", "setvcp", "10", Math.round(value).toString()];
        setBrightness.running = true;
    }

    onIsOpenChanged: if (isOpen) refreshBrightness()
    onTargetScreenChanged: refreshBrightness()

    Shortcut {
        sequence: "Escape"
        onActivated: root.closeRequested()
    }

    property bool enableBluetooth: SettingsService.enableBluetooth
    property bool enableNotifications: SettingsService.enableNotifications
    readonly property bool showSystemStats: SettingsService.enableSystemStats
    readonly property bool showNetworkMonitor: SettingsService.enableNetworkMonitor
    readonly property bool showMedia: SettingsService.enableMedia
    // Live metrics properties
    property real cpuUsage: 0
    property real ramUsage: 0
    property real diskUsage: 0
    property real gpuUsage: 0
    property var prevCpu: [0, 0]

    // 💡 Optimized Single Poll Timer (Queries CPU, RAM, Disk, and GPU all at once)
    Timer {
        interval: SettingsService.statsInterval
        running: root.isOpen && root.showSystemStats
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            systemStatsProc.running = true;
        }
    }

    Process {
        id: getCaffeineState
        // Checks if either hypridle or swayidle is currently running
        command: ["bash", "-c", "pgrep -x hypridle || pgrep -x swayidle"]
        running: root.isOpen 
        stdout: StdioCollector {
            onStreamFinished: {
                quickSettings.caffeineOn = (text.trim() === "");
            }
        }
    }
    Process {
        id: getNightLightState
        command: ["pgrep", "-x", "hyprsunset"] 
        running: root.isOpen 
        stdout: StdioCollector {
            onStreamFinished: {
                quickSettings.nlOn = (text.trim() !== "");
            }
        }
    }
    Process {
        id: systemStatsProc
        command: ["sh", "-c", "
            awk '/^cpu / { idle = $5 + $6; total = $2 + $3 + $4 + $5 + $6 + $7 + $8 + $9; printf \"CPU %d %d\\n\", idle, total; exit }' /proc/stat
            awk '/^MemTotal:/ { total = $2 } /^MemAvailable:/ { available = $2 } END { if (total > 0) printf \"RAM %d\\n\", int((((total - available) / total) * 100) + 0.5) }' /proc/meminfo
            df -P / | awk 'NR == 2 { gsub(/%/, \"\", $5); print \"DISK\", $5 }'
            for path in /sys/class/drm/card*/device/gpu_busy_percent; do
                if [ -r \"$path\" ]; then
                    printf \"GPU %s\\n\" \"$(cat \"$path\")\"
                    break
                fi
            done
        "]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = text.trim().split('\n');
                for (let line of lines) {
                    let parts = line.split(' ');
                    if (parts.length >= 2) {
                        let type = parts[0];
                        if (type === "CPU" && parts.length === 3) {
                            let idle = parseInt(parts[1]) || 0;
                            let total = parseInt(parts[2]) || 0;
                            let diffIdle = idle - root.prevCpu[0];
                            let diffTotal = total - root.prevCpu[1];
                            if (diffTotal > 0) {
                                let usage = 100 - Math.round((diffIdle / diffTotal) * 100);
                                root.cpuUsage = Math.min(100, Math.max(0, usage));
                            }
                            root.prevCpu = [idle, total];
                        } else if (type === "RAM") {
                            root.ramUsage = parseInt(parts[1]) || 0;
                        } else if (type === "DISK") {
                            root.diskUsage = parseInt(parts[1]) || 0;
                        } else if (type === "GPU") {
                            root.gpuUsage = Math.min(100, Math.max(0, parseInt(parts[1]) || 0));
                        }
                    }
                }
            }
        }
    }
    
    RowLayout {
        anchors.fill: parent
        anchors.margins: 15
        spacing: 15

        // --- COLUMN 2: MEDIA PLAYER ---
        Rectangle {
            id: mediaCard
            visible: root.showMedia
            Layout.preferredWidth: 240
            Layout.fillHeight: true
            color: "transparent"
            border.color: mediaCard.player ? Colors.workspaceactive : Colors.border
            border.width: 2
            radius: 20
            clip: true

            Settings {
                id: mediaCache
                category: "DashboardMedia"
                property string lastPlayer: ""
            }

            property string selectedPlayerName: mediaCache.lastPlayer

            onSelectedPlayerNameChanged: {
                mediaCache.lastPlayer = selectedPlayerName;
            }

            property var validPlayers: {
                if (!root.showMedia) return [];
                const rawList = Mpris.players.values;
                if (!rawList) return [];
                return rawList.filter(p => !p.dbusName.includes("playerctld"));
            }

            property var player: {
                if (validPlayers.length === 0) return null;

                // 1. Prioritize the manually selected player (from cache or arrow clicks)
                if (selectedPlayerName !== "") {
                    let match = validPlayers.find(p => p.dbusName === selectedPlayerName);
                    if (match) return match;
                }

                // 2. If no valid selection exists, default to the currently playing media
                let playing = validPlayers.find(p => p.isPlaying);
                if (playing) {
                    selectedPlayerName = playing.dbusName;
                    return playing;
                }
                
                // 3. Fallback to the first available player if nothing is playing
                selectedPlayerName = validPlayers[0].dbusName;
                return validPlayers[0];
            }

            function cyclePlayer(direction) {
                if (validPlayers.length <= 1) return;
                
                let currentIndex = 0;
                if (player) {
                    currentIndex = validPlayers.findIndex(p => p.dbusName === player.dbusName);
                }
                if (currentIndex === -1) currentIndex = 0;
                
                let nextIndex = (currentIndex + direction + validPlayers.length) % validPlayers.length;
                selectedPlayerName = validPlayers[nextIndex].dbusName;
            }

            property real progress: 0
            property real vinylRotation: 0

            function formatTime(seconds) {
                if (seconds === undefined || seconds === null || isNaN(seconds)) return "0:00";
                let totalSec = Math.floor(Number(seconds));
                if (totalSec <= 0) return "0:00";
                let m = Math.floor(totalSec / 60);
                let s = totalSec % 60;
                return m + ":" + (s < 10 ? "0" : "") + s;
            }

            Timer {
                id: mediaTimer
                interval: 250
                running: root.isOpen && root.showMedia && mediaCard.player !== null
                repeat: true
                triggeredOnStart: true
                
                onTriggered: {
                    if (mediaCard.player && mediaCard.player.length > 0) {
                        let newProg = mediaCard.player.position / mediaCard.player.length;
                        if (newProg !== mediaCard.progress) {
                            mediaCard.progress = newProg;
                            mediaCard.vinylRotation = newProg * 360;
                            progressCanvas.requestPaint();
                        }
                    } else {
                        mediaCard.progress = 0;
                        mediaCard.vinylRotation = 0;
                        progressCanvas.requestPaint();
                    }
                    timeLabel.text = mediaCard.formatTime(mediaCard.player?.position) + " / " + mediaCard.formatTime(mediaCard.player?.length);
                }
            }
            
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 10

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8

                    Text {
                        text: ""
                        color: Colors.text
                        visible: mediaCard.validPlayers.length > 1 ? true : false
                        font.pixelSize: 14
                        Layout.alignment: Qt.AlignVCenter

                        MouseArea {
                            id: leftArrowMouse
                            anchors.fill: parent
                            anchors.margins: -10
                            enabled: mediaCard.validPlayers.length > 1
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: mediaCard.cyclePlayer(-1)
                        }
                    }

                    Item {
                        Layout.preferredWidth: 140
                        Layout.preferredHeight: 140
                        
                        Canvas {
                            id: progressCanvas
                            anchors.fill: parent
                            property color trackColor: Colors.border
                            property color progressColor: Colors.workspaceactive
                            
                            onPaint: {
                                var ctx = getContext("2d");
                                ctx.clearRect(0, 0, width, height);
                                
                                ctx.beginPath();
                                ctx.arc(width/2, height/2, width/2 - 4, Math.PI * 0.75, Math.PI * 0.25);
                                ctx.strokeStyle = trackColor;
                                ctx.lineWidth = 6;
                                ctx.lineCap = "round";
                                ctx.stroke();
                                
                                ctx.beginPath();
                                ctx.arc(width/2, height/2, width/2 - 4, Math.PI * 0.75, Math.PI * 0.75 + (mediaCard.progress * Math.PI * 1.5));
                                ctx.strokeStyle = progressColor;
                                ctx.lineWidth = 6;
                                ctx.lineCap = "round";
                                ctx.stroke();
                            }
                        }

                        Item {
                            id: artContainer
                            anchors.centerIn: parent
                            width: 110; height: 110
                            
                            rotation: GameModeService.active ? 0 : mediaCard.vinylRotation

                            Behavior on rotation {
                                enabled: !GameModeService.active
                                NumberAnimation { duration: 250; easing.type: Easing.Linear }
                            }

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: "transparent"

                                Image {
                                    id: artImage
                                    anchors.fill: parent
                                    source: mediaCard.player ? mediaCard.player.trackArtUrl : ""
                                    fillMode: Image.PreserveAspectCrop
                                }
                                
                                Rectangle {
                                    anchors.fill: parent
                                    color: Colors.workspaceactive
                                    visible: !mediaCard.player || artImage.status !== Image.Ready
                                    Text { anchors.centerIn: parent; text: "󰝚"; color: Colors.background; font.pixelSize: 40 }
                                }
                                
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: mediaCard.player && artImage.status === Image.Ready
                                    width: 14; height: 14; radius: 7
                                    color: Colors.background
                                    opacity: 0.8
                                }
                            }
                        }
                    }

                    Text {
                        text: ""
                        color: Colors.text
                        visible: mediaCard.validPlayers.length > 1 ? true : false
                        font.pixelSize: 14
                        Layout.alignment: Qt.AlignVCenter

                        MouseArea {
                            id: rightArrowMouse
                            anchors.fill: parent
                            anchors.margins: -10
                            enabled: mediaCard.validPlayers.length > 1
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: mediaCard.cyclePlayer(1)
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Text {
                    Layout.fillWidth: true
                    text: mediaCard.player ? mediaCard.player.trackTitle : "No Media"
                    color: Colors.text
                    font.pixelSize: 18
                    font.weight: Font.Bold
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: {
                        let artist = mediaCard.player ? mediaCard.player.trackArtist : ""
                        let album = mediaCard.player ? mediaCard.player.trackAlbum : ""
                        
                        if (artist && album) return artist + " • " + album
                        return artist || album || " "
                    }
                    color: Colors.text
                    opacity: 0.7
                    font.pixelSize: 13
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: mediaCard.player !== null
                    Text {
                        text: "󰕾"
                        color: Colors.text
                        font.pixelSize: 16
                    }

                    Slider {
                        id: playerVolumeSlider
                        Layout.fillWidth: true
                        from: 0
                        to: 1.5
                        stepSize: 0.01
                        value: mediaCard.player?.volume ?? 0

                        onMoved: {
                            if (mediaCard.player) mediaCard.player.volume = value;
                        }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            onWheel: (wheel) => {
                                let delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                                mediaCard.player.volume = Math.min(1.5, Math.max(0, mediaCard.player.volume + delta));
                                wheel.accepted = true;
                            }
                        } 

                        background: Rectangle {
                            x: playerVolumeSlider.leftPadding
                            y: playerVolumeSlider.topPadding + playerVolumeSlider.availableHeight / 2 - height / 2
                            width: playerVolumeSlider.availableWidth
                            height: 4
                            radius: 2
                            color: Colors.border

                            Rectangle {
                                width: playerVolumeSlider.visualPosition * parent.width
                                height: parent.height
                                radius: 2
                                color: Colors.workspaceactive
                                
                            }
                            
                        }
                        handle: Rectangle {
                            x: playerVolumeSlider.leftPadding + playerVolumeSlider.visualPosition * (playerVolumeSlider.availableWidth - width)
                            y: playerVolumeSlider.topPadding + playerVolumeSlider.availableHeight / 2 - height / 2
                            implicitWidth: 12
                            implicitHeight: 12
                            radius: 13
                            color: Colors.background
                            border.color: Colors.workspaceactive
                        }
 
                    
                    }

                    Text {
                        text: Math.round((mediaCard.player?.volume ?? 0) * 100) + "%"
                        color: Colors.text
                        opacity: 0.7
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        Layout.preferredWidth: 32
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 15
                    
                    Text { 
                        text: "󰒟" 
                        color: (mediaCard.player && mediaCard.player.shuffle) ? Colors.workspaceactive : Colors.text
                        opacity: (mediaCard.player && mediaCard.player.shuffle) ? 1.0 : 0.5
                        font.pixelSize: 18 
                        MouseArea { 
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor; 
                            onClicked: {
                                if (!mediaCard.player) return;
                                let nextShuffle = mediaCard.player.shuffle ? "Off" : "On";
                                Quickshell.execDetached({ command: ["playerctl", "shuffle", nextShuffle] });
                                mediaCard.player.shuffle = !mediaCard.player.shuffle;
                            }
                        }
                    } 
                    
                    Text { 
                        text: "󰒮"; color: Colors.text; font.pixelSize: 22
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: mediaCard.player?.previous() }
                    }
                    Rectangle {
                        width: 46; height: 36; radius: 12
                        color: Colors.workspaceactive
                        Text { 
                            anchors.centerIn: parent
                            text: (mediaCard.player && mediaCard.player.playbackState === 1) ? "󰏤" : "󰐊"
                            color: Colors.background; font.pixelSize: 22 
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: mediaCard.player?.togglePlaying() }
                    }
                    Text { 
                        text: "󰒭"; color: Colors.text; font.pixelSize: 22
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: mediaCard.player?.next() }
                    }
                    
                    Text { 
                        property string currentLoop: mediaCard.player ? mediaCard.player.loopState.toString().toLowerCase() : "none"
                        text: (currentLoop === "1" || currentLoop === "track") ? "󰑘" : "󰑖"
                        color: (currentLoop === "0" || currentLoop === "none") ? Colors.text : Colors.workspaceactive
                        opacity: (currentLoop === "0" || currentLoop === "none") ? 0.5 : 1.0
                        font.pixelSize: 18 
                        
                        MouseArea { 
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor 
                            
                            onClicked: {
                                if (!mediaCard.player) return;
                                let nextState = "none";
                                if (parent.currentLoop === "0" || parent.currentLoop === "none") {
                                    nextState = "playlist";
                                } else if (parent.currentLoop === "2" || parent.currentLoop === "playlist") {
                                    nextState = "track";
                                } else {
                                    nextState = "none";
                                }
                                Quickshell.execDetached({ command: ["playerctl", "loop", nextState] });
                            }
                        }
                    }
                }

                Text {
                    id: timeLabel
                    Layout.fillWidth: true
                    color: Colors.text
                    opacity: 0.6
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }

       // --- COLUMN 3: TOGGLES & CALENDAR ---
        ColumnLayout {
            Layout.preferredWidth: 260
            Layout.fillHeight: true
            spacing: 15

            RowLayout {
                id: quickSettings
                visible: SettingsService.enableQuickSettings
                Layout.fillWidth: true
                Layout.preferredHeight: 46 
                Layout.maximumHeight: 46
                spacing: 10
                
                property bool hasBtAdapter: Bluetooth.defaultAdapter !== null
                property bool btOn: hasBtAdapter && Bluetooth.defaultAdapter.state === BluetoothAdapterState.Enabled
                property bool btChanging: hasBtAdapter && (Bluetooth.defaultAdapter.state === BluetoothAdapterState.Enabling || Bluetooth.defaultAdapter.state === BluetoothAdapterState.Disabling)
                property bool caffeineOn: false
                property bool netOn: Networking.connectivity === NetworkConnectivity.Full
                property bool wifiOn: Networking.wifiEnabled && Networking.wifiHardwareEnabled
                
                property bool nlOn: false
                property bool hasWifi: {
                    let count = Networking.devices.count; 
                    let devices = Networking.devices.values;
                    for (let i = 0; i < count; i++) {
                        if (devices[i] && devices[i].type === NetworkDeviceType.Wifi) {
                            return true;
                        }
                    }
                    return false;
                }

                property bool isActive: hasWifi ? wifiOn : netOn

                // 💡 Network / Wi-Fi Toggle with Split Button & Arrow
                Rectangle {
                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 12
                    color: quickSettings.isActive ? Colors.workspaceactive : "transparent"
                    border.color: quickSettings.isActive ? "transparent" : Colors.border; 
                    border.width: quickSettings.isActive ? 0 : 2
                    clip: true
                    
                    RowLayout {
                        anchors.fill: parent
                        spacing: 0
                        
                        // Main Toggle Area
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            
                            Text { 
                                anchors.centerIn: parent
                                text: quickSettings.hasWifi 
                                    ? (quickSettings.isActive ? "󰖩" : "󰖪") 
                                    : (quickSettings.isActive ? "󰈀" : "󰈂")
                                color: quickSettings.isActive ? Colors.background : Colors.text
                                opacity: quickSettings.isActive ? 1.0 : 0.7
                                font.pixelSize: 20 
                            }
                            
                            Process {
                                id: netToggleCommand
                            }
                            
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (quickSettings.hasWifi) {
                                        Networking.wifiEnabled = !Networking.wifiEnabled;
                                    } else {
                                        if (quickSettings.netOn) {
                                            netToggleCommand.command = ["nmcli", "networking", "off"]
                                        } else {
                                            netToggleCommand.command = ["nmcli", "networking", "on"]
                                        }
                                        netToggleCommand.running = true 
                                    }
                                }
                            }
                        }
                        
                        // Mini Separator Line
                        Rectangle {
                            width: 1
                            Layout.fillHeight: true
                            Layout.topMargin: 8
                            Layout.bottomMargin: 8
                            color: quickSettings.isActive ? Colors.background : Colors.border
                            opacity: 0.4
                        }
                        
                        // Menu Dropdown Arrow
                        Item {
                            Layout.preferredWidth: 25
                            Layout.fillHeight: true
                            
                            Text { 
                                anchors.centerIn: parent
                                text: root.showNetworkMenu ? "" : ""
                                color: quickSettings.isActive ? Colors.background : Colors.text
                                opacity: 0.9; font.pixelSize: 14 
                            }
                            
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    // 💡 Toggle self and close the other if opening
                                    root.showNetworkMenu = !root.showNetworkMenu;
                                    if (root.showNetworkMenu) {
                                        root.showBluetoothMenu = false;
                                        root.showNightLightMenu = false;
                                    }
                                }
                            }
                        }
                    }
                }

                // 💡 Bluetooth Toggle with Split Button & Arrow
                Rectangle {
                    enabled: SettingsService.enableBluetooth
                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 12
                    color: quickSettings.btOn ? Colors.workspaceactive : "transparent"
                    border.color: quickSettings.btOn ? "transparent" : Colors.border; border.width: quickSettings.btOn ? 0 : 2
                    clip: true
                    
                    RowLayout {
                        anchors.fill: parent
                        spacing: 0
                        
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            
                            Item {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: 2
                                width: 24
                                height: 24

                                Text {
                                    anchors.centerIn: parent
                                    text: quickSettings.btOn ? "󰂯" : "󰂲"
                                    color: quickSettings.btOn ? Colors.background : Colors.text
                                    opacity: quickSettings.btOn ? 1.0 : 0.7
                                    font.pixelSize: 20
                                }

                                Text {
                                    visible: !quickSettings.hasBtAdapter
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    text: "󰅖"
                                    color: Colors.text
                                    font.pixelSize: 11
                                }
                            }
                            
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                enabled: quickSettings.hasBtAdapter && !quickSettings.btChanging
                                onClicked: {
                                    Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled;
                                }
                            }
                        }
                        
                        Rectangle {
                            width: 1
                            Layout.fillHeight: true
                            Layout.topMargin: 8
                            Layout.bottomMargin: 8
                            color: quickSettings.btOn ? Colors.background : Colors.border
                            opacity: 0.4
                        }
                        
                        Item {
                            Layout.preferredWidth: 25
                            Layout.fillHeight: true
                            
                            Text { 
                                anchors.centerIn: parent
                                text: root.showBluetoothMenu ? "" : ""
                                color: quickSettings.btOn ? Colors.background : Colors.text
                                opacity: 0.9; font.pixelSize: 14 
                            }
                            
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    // 💡 Toggle self and close the other if opening
                                    root.showBluetoothMenu = !root.showBluetoothMenu;
                                    if (root.showBluetoothMenu) {
                                        root.showNetworkMenu = false;
                                        root.showNightLightMenu = false;
                                    }
                                }
                            }
                        }
                    }
                }
                
                Rectangle { 
                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 12
                    color: quickSettings.caffeineOn ? Colors.workspaceactive : "transparent"
                    border.color: quickSettings.caffeineOn ? "transparent" : Colors.border; border.width: quickSettings.caffeineOn ? 0 : 2
                    
                    Text { anchors.centerIn: parent; text: "󰅶"; color: quickSettings.caffeineOn ? Colors.background : Colors.text; opacity: quickSettings.caffeineOn ? 1.0 : 0.7; font.pixelSize: 20 }
                    
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            quickSettings.caffeineOn = !quickSettings.caffeineOn;
                            let cmd = quickSettings.caffeineOn ? "pkill -x hypridle || pkill -x swayidle" : "nohup hypridle >/dev/null 2>&1 & disown";
                            Quickshell.execDetached({ command: ["bash", "-c", cmd] });
                        }
                    }
                }
                // 💡 Night Light Toggle with Split Button & Arrow
                Rectangle { 
                    enabled: SettingsService.enableNightLight
                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 12
                    color: quickSettings.nlOn ? Colors.workspaceactive : "transparent"
                    border.color: quickSettings.nlOn ? "transparent" : Colors.border; border.width: quickSettings.nlOn ? 0 : 2
                    clip: true
                    
                    RowLayout {
                        anchors.fill: parent
                        spacing: 0
                        
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            
                            Text { 
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.horizontalCenterOffset: 4 
                                text: quickSettings.nlOn ? "󰖔" : "󰖔" 
                                color: quickSettings.nlOn ? Colors.background : Colors.text
                                opacity: quickSettings.nlOn ? 1.0 : 0.7
                                font.pixelSize: 20 
                            }
                            
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    quickSettings.nlOn = !quickSettings.nlOn;
                                    if (quickSettings.nlOn) {
                                        NightLightService.applyNightLight(false); // force apply
                                    } else {
                                        NightLightService.stopNightLight();
                                    }
                                }
                            }
                        }
                        
                        Rectangle {
                            width: 1
                            Layout.fillHeight: true
                            Layout.topMargin: 8
                            Layout.bottomMargin: 8
                            color: quickSettings.nlOn ? Colors.background : Colors.border
                            opacity: 0.4
                        }
                        
                        Item {
                            Layout.preferredWidth: 25
                            Layout.fillHeight: true
                            
                            Text { 
                                anchors.centerIn: parent
                                text: root.showNightLightMenu ? "" : ""
                                color: quickSettings.nlOn ? Colors.background : Colors.text
                                opacity: 0.9; font.pixelSize: 14 
                            }
                            
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.showNightLightMenu = !root.showNightLightMenu;
                                    if (root.showNightLightMenu) {
                                        root.showBluetoothMenu = false;
                                        root.showNetworkMenu = false;
                                    }
                                }
                            }
                        }
                    }
                }
                Rectangle { 
                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 12
                    color: GameModeService.active ? Colors.workspaceactive : "transparent"
                    border.color: GameModeService.active ? "transparent" : Colors.border
                    border.width: GameModeService.active ? 0 : 2
                    
                    Text { anchors.centerIn: parent; text: "󰊴"; color: GameModeService.active ? Colors.background : Colors.text; opacity: GameModeService.active ? 1.0 : 0.7; font.pixelSize: 20 }
                    
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        enabled: !GameModeService.busy
                        onClicked: GameModeService.toggle()
                    }
                }
            }

            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: SettingsService.enableDashboardCalendar && !root.showBluetoothMenu && !root.showNetworkMenu && !root.showNightLightMenu
                visible: SettingsService.enableDashboardCalendar && status === Loader.Ready
                
                sourceComponent: Component {
                    DashboardCalendar {}
                }
            }

            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: root.showBluetoothMenu && root.enableBluetooth
                visible: status === Loader.Ready
                
                sourceComponent: Component {
                    BluetoothMenu {
                        onCloseRequested: root.showBluetoothMenu = false
                    }
                }
            }

            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: root.showNetworkMenu
                visible: status === Loader.Ready
                
                sourceComponent: Component {
                    NetworkMenu {
                        onCloseRequested: root.showNetworkMenu = false
                    }
                }
            }
            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: root.showNightLightMenu && SettingsService.enableNightLight
                visible: SettingsService.enableNightLight && status === Loader.Ready
                
                sourceComponent: Component {
                    NightLightMenu {
                        onCloseRequested: root.showNightLightMenu = false
                    }
                }
            }
        }
 
        // --- COLUMN 4: SYSTEM STATS & NETWORK ---
        ColumnLayout {
            Layout.preferredWidth: 260
            Layout.fillHeight: true
            visible: root.showSystemStats || root.showNetworkMonitor
            spacing: 15

            Rectangle {
                visible: root.showSystemStats
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: "transparent"
                border.color: Colors.border
                border.width: 2
                radius: 20
                
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 15
                    spacing: 12
                    
                    Text {
                        Layout.fillWidth: true
                        text: "System Stats"
                        color: Colors.text
                        font.pixelSize: 15
                        horizontalAlignment: Text.AlignHCenter
                    }

                    // CPU Row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text { text: "󰍛"; color: Colors.workspaceactive; font.pixelSize: 18 }
                        Rectangle {
                            Layout.fillWidth: true; height: 18; radius: 9; color: Colors.border
                            Rectangle { width: parent.width * (root.cpuUsage / 100); height: parent.height; radius: 9; color: Colors.workspaceactive }
                            Text { anchors.centerIn: parent; text: "CPU"; color: Colors.background; font.pixelSize: 10; font.weight: Font.Bold }
                        }
                        Text { text: root.cpuUsage + "%"; color: Colors.text; opacity: 0.8; font.pixelSize: 12; Layout.preferredWidth: 35 }
                    }

                    // GPU Row (RX 6600)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text { text: "󰢮"; color: Colors.workspaceactive; font.pixelSize: 18 }
                        Rectangle {
                            Layout.fillWidth: true; height: 18; radius: 9; color: Colors.border
                            Rectangle { width: parent.width * (root.gpuUsage / 100); height: parent.height; radius: 9; color: Colors.workspaceactive }
                            Text { anchors.centerIn: parent; text: "GPU"; color: Colors.background; font.pixelSize: 10; font.weight: Font.Bold }
                        }
                        Text { text: root.gpuUsage + "%"; color: Colors.text; opacity: 0.8; font.pixelSize: 12; Layout.preferredWidth: 35 }
                    }

                    // RAM Row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text { text: "󰘚"; color: Colors.workspaceactive; font.pixelSize: 18 }
                        Rectangle {
                            Layout.fillWidth: true; height: 18; radius: 9; color: Colors.border
                            Rectangle { width: parent.width * (root.ramUsage / 100); height: parent.height; radius: 9; color: Colors.workspaceactive }
                            Text { anchors.centerIn: parent; text: "RAM"; color: Colors.background; font.pixelSize: 10; font.weight: Font.Bold }
                        }
                        Text { text: root.ramUsage + "%"; color: Colors.text; opacity: 0.8; font.pixelSize: 12; Layout.preferredWidth: 35 }
                    }

                    // Disk Row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text { text: "󰋊"; color: Colors.workspaceactive; font.pixelSize: 18 }
                        Rectangle {
                            Layout.fillWidth: true; height: 18; radius: 9; color: Colors.border
                            Rectangle { width: parent.width * (root.diskUsage / 100); height: parent.height; radius: 9; color: Colors.workspaceactive }
                            Text { anchors.centerIn: parent; text: "Disk"; color: Colors.background; font.pixelSize: 10; font.weight: Font.Bold }
                        }
                        Text { text: root.diskUsage + "%"; color: Colors.text; opacity: 0.8; font.pixelSize: 12; Layout.preferredWidth: 35 }
                    }
                }
            }

            // Network Monitor Card
            Rectangle {
                id: netCard
                visible: root.showNetworkMonitor
                Layout.fillWidth: true
                Layout.preferredHeight: 130
                color: "transparent"
                border.color: Colors.border
                border.width: 2
                radius: 20
                
                property real upSpeed: 0
                property real downSpeed: 0
                property var lastBytes: [0, 0, Date.now()]
                property var history: [0, 0, 0, 0, 0, 0, 0, 0]

                Process {
                    id: netProc
                    command: ["sh", "-c", "
                        awk -F ': *' '
                            NR > 2 {
                                name = $1
                                gsub(/^ +| +$/, \"\", name)
                                if (name == \"lo\" || name ~ /^(docker|veth|br-)/) next
                                stateFile = \"/sys/class/net/\" name \"/operstate\"
                                getline state < stateFile
                                close(stateFile)
                                if (state != \"up\") next
                                data = $2
                                gsub(/^ +/, \"\", data)
                                split(data, values, /[[:space:]]+/)
                                if (length(values) >= 9) {
                                    print values[1], values[9]
                                    exit
                                }
                            }
                        ' /proc/net/dev
                    "]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            let parts = text.trim().split(/\s+/);
                            if (parts.length === 2) {
                                let rx = parseInt(parts[0]) || 0;
                                let tx = parseInt(parts[1]) || 0;
                                let now = Date.now();
                                
                                let prevRx = netCard.lastBytes[0];
                                let prevTx = netCard.lastBytes[1];
                                let prevTime = netCard.lastBytes[2];
                                
                                if (prevRx > 0 && prevTime > 0) {
                                    let dt = (now - prevTime) / 1000.0;
                                    if (dt > 0) {
                                        let rxDiff = Math.max(0, rx - prevRx) * 8;
                                        let txDiff = Math.max(0, tx - prevTx) * 8;
                                        
                                        netCard.downSpeed = (rxDiff / dt) / 1000000; 
                                        netCard.upSpeed = (txDiff / dt) / 1000000;   
                                        
                                        let h = netCard.history;
                                        h.shift();
                                        h.push(netCard.downSpeed);
                                        netCard.history = h;
                                        netCanvas.requestPaint();
                                    }
                                }
                                netCard.lastBytes = [rx, tx, now];
                            }
                        }
                    }
                }

                Timer {
                    interval: SettingsService.networkInterval
                    running: root.isOpen && root.showNetworkMonitor
                    repeat: true
                    triggeredOnStart: true
                    onTriggered: {
                        netProc.running = false;
                        Qt.callLater(() => {
                            if (root.isOpen && root.showNetworkMonitor) netProc.running = true;
                        });
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 15
                    spacing: 5
                    
                    Text {
                        Layout.fillWidth: true
                        text: "Network Monitor"
                        color: Colors.text
                        font.pixelSize: 14
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Canvas {
                            id: netCanvas
                            anchors.fill: parent
                            property color graphLine: Colors.workspaceactive
                            property color graphFill: Qt.rgba(Colors.workspaceactive.r, Colors.workspaceactive.g, Colors.workspaceactive.b, 0.2)
                            
                            onPaint: {
                                var ctx = getContext("2d");
                                ctx.clearRect(0, 0, width, height);
                                
                                let h = netCard.history;
                                if (!h || h.length === 0) return;
                                
                                let maxVal = Math.max(...h, 0.5); 
                                let stepX = width / Math.max(1, h.length - 1);
                                
                                ctx.beginPath();
                                ctx.moveTo(0, height);
                                for (let i = 0; i < h.length; i++) {
                                    let x = i * stepX;
                                    let y = height - (h[i] / maxVal) * (height - 5);
                                    if (i === 0) ctx.lineTo(x, y);
                                    else ctx.lineTo(x, y);
                                }
                                ctx.lineTo(width, height);
                                ctx.fillStyle = graphFill;
                                ctx.fill();
                                
                                ctx.beginPath();
                                for (let i = 0; i < h.length; i++) {
                                    let x = i * stepX;
                                    let y = height - (h[i] / maxVal) * (height - 5);
                                    if (i === 0) ctx.moveTo(x, y);
                                    else ctx.lineTo(x, y);
                                }
                                ctx.strokeStyle = graphLine;
                                ctx.lineWidth = 2;
                                ctx.stroke();
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "UP: " + (netCard.upSpeed < 1 ? Math.round(netCard.upSpeed * 1000) + " Kbps" : netCard.upSpeed.toFixed(1) + " Mbps"); color: Colors.text; opacity: 0.7; font.pixelSize: 11 }
                        Item { Layout.fillWidth: true }
                        Text { text: "DOWN: " + (netCard.downSpeed < 1 ? Math.round(netCard.downSpeed * 1000) + " Kbps" : netCard.downSpeed.toFixed(1) + " Mbps"); color: Colors.text; opacity: 0.7; font.pixelSize: 11 }
                    }
                }
            }
        }

        // --- COLUMN 5: DUAL CAPSULE PODS WITH BACKGROUND FILL & ARC AUDIO ---
        ColumnLayout {
            Layout.preferredWidth: 64
            Layout.fillHeight: true
            spacing: 12

            // 1. Brightness Capsule Pod
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.preferredHeight: 180
                radius: 22
                color: "transparent"
                border.color: Colors.border
                border.width: 2

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.margins: 2
                    width: parent.width - 4
                    height: (parent.height - 4) * (bSlider.value / 100)
                    radius: 20
                    color: Qt.rgba(Colors.workspaceactive.r, Colors.workspaceactive.g, Colors.workspaceactive.b, 0.15)
                    Behavior on height { enabled: !GameModeService.active; NumberAnimation { duration: 100 } }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 10

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 44; height: 44; radius: 22
                        color: Colors.workspaceactive
                        Text { anchors.centerIn: parent; text: "󰃠"; color: Colors.background; font.pixelSize: 20 }
                    }

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Slider {
                            id: bSlider
                            width: parent.height * 0.8
                            height: 12
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.verticalCenter: parent.verticalCenter
                            rotation: -90 
                            
                            from: 0; to: 100; stepSize: 1
                            
                            onMoved: {
                                root.setMonitorBrightness(value);
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                onWheel: (wheel) => {
                                    let delta = wheel.angleDelta.y > 0 ? 5 : -5;
                                    bSlider.value = Math.min(100, Math.max(0, bSlider.value + delta));
                                    root.setMonitorBrightness(bSlider.value);
                                    wheel.accepted = true;
                                }
                            }
                            
                            background: Rectangle {
                                x: bSlider.leftPadding; y: bSlider.topPadding + bSlider.availableHeight / 2 - height / 2
                                width: bSlider.availableWidth; height: 4; radius: 2; color: Colors.border 
                                Rectangle {
                                    width: bSlider.visualPosition * parent.width; height: parent.height
                                    color: Colors.workspaceactive; radius: 2
                                }
                            }
                            handle: Rectangle {
                                x: bSlider.leftPadding + bSlider.visualPosition * (bSlider.availableWidth - width)
                                y: bSlider.topPadding + bSlider.availableHeight / 2 - height / 2
                                width: 12; height: 12; radius: 6; color: Colors.background
                                border.color: Colors.workspaceactive; border.width: 2
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Math.round(bSlider.value) + "%"
                        color: Colors.text
                        opacity: 0.7
                        font.pixelSize: 10
                        font.weight: Font.Bold
                    }
                }
            }

            // 2. Audio & Mic Capsule Pod
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 22
                color: "transparent"
                border.color: Colors.border
                border.width: 2

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.margins: 2
                    width: parent.width - 4
                    height: (parent.height - 4) * ((AudioService.sink?.audio?.muted ? 0 : (AudioService.sink?.audio?.volume ?? 0)))
                    radius: 20
                    color: Qt.rgba(Colors.workspaceactive.r, Colors.workspaceactive.g, Colors.workspaceactive.b, 0.15)
                    Behavior on height { enabled: !GameModeService.active; NumberAnimation { duration: 100 } }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    Item { Layout.fillHeight: true }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 2

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            width: 44; height: 44

                            Rectangle {
                                anchors.centerIn: parent
                                width: 38; height: 38; radius: 19
                                color: AudioService.sink?.audio?.muted ? "transparent" : Qt.rgba(Colors.workspaceactive.r, Colors.workspaceactive.g, Colors.workspaceactive.b, 0.2)
                                
                                Text {
                                    anchors.centerIn: parent
                                    text: AudioService.sink?.audio?.muted ? "󰝟" : "󰕾"
                                    color: Colors.text
                                    font.pixelSize: 18
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: AudioService.toggleMute()
                                    onWheel: (wheel) => {
                                        if (!AudioService.sink?.audio) return;
                                        let currentVol = AudioService.sink.audio.volume;
                                        let delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                                        AudioService.sink.audio.volume = Math.min(1.0, Math.max(0.0, currentVol + delta));
                                        wheel.accepted = true;
                                    }
                                }
                            }

                            Canvas {
                                id: volArcCanvas
                                anchors.fill: parent
                                property color trackColor: Colors.border
                                property color progressColor: Colors.workspaceactive
                                property real progress: AudioService.sink?.audio?.volume ?? 0

                                onPaint: {
                                    var ctx = getContext("2d");
                                    ctx.clearRect(0, 0, width, height);
                                    if (AudioService.sink?.audio?.muted) return;

                                    let cx = width / 2;
                                    let cy = height / 2;
                                    let r = width / 2 - 2;

                                    ctx.beginPath();
                                    ctx.arc(cx, cy, r, Math.PI * 0.75, Math.PI * 0.25);
                                    ctx.strokeStyle = trackColor;
                                    ctx.lineWidth = 3;
                                    ctx.lineCap = "round";
                                    ctx.stroke();

                                    ctx.beginPath();
                                    ctx.arc(cx, cy, r, Math.PI * 0.75, Math.PI * 0.75 + (progress * Math.PI * 1.5));
                                    ctx.strokeStyle = progressColor;
                                    ctx.lineWidth = 3;
                                    ctx.lineCap = "round";
                                    ctx.stroke();
                                }
                                Connections {
                                    target: AudioService.sink?.audio
                                    function onVolumeChanged() { volArcCanvas.requestPaint() }
                                    function onMutedChanged() { volArcCanvas.requestPaint() }
                                }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Math.round((AudioService.sink?.audio?.volume ?? 0) * 100) + "%"
                            color: Colors.text
                            opacity: 0.7
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 2

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            width: 44; height: 44

                            Rectangle {
                                anchors.centerIn: parent
                                width: 38; height: 38; radius: 19
                                color: AudioService.source?.audio?.muted ? "transparent" : Qt.rgba(Colors.workspaceactive.r, Colors.workspaceactive.g, Colors.workspaceactive.b, 0.2)
                                
                                Text {
                                    anchors.centerIn: parent
                                    text: AudioService.source?.audio?.muted ? "󰍭" : "󰍬"
                                    color: Colors.text
                                    font.pixelSize: 18
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: AudioService.toggleMicMute()
                                    onWheel: (wheel) => {
                                        if (!AudioService.source?.audio) return;
                                        let currentVol = AudioService.source.audio.volume;
                                        let delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                                        AudioService.source.audio.volume = Math.min(1.0, Math.max(0.0, currentVol + delta));
                                        wheel.accepted = true;
                                    }
                                }
                            }

                            Canvas {
                                id: micArcCanvas
                                anchors.fill: parent
                                property color trackColor: Colors.border
                                property color progressColor: Colors.workspaceactive
                                property real progress: AudioService.source?.audio?.volume ?? 0

                                onPaint: {
                                    var ctx = getContext("2d");
                                    ctx.clearRect(0, 0, width, height);
                                    if (AudioService.source?.audio?.muted) return;

                                    let cx = width / 2;
                                    let cy = height / 2;
                                    let r = width / 2 - 2;

                                    ctx.beginPath();
                                    ctx.arc(cx, cy, r, Math.PI * 0.75, Math.PI * 0.25);
                                    ctx.strokeStyle = trackColor;
                                    ctx.lineWidth = 3;
                                    ctx.lineCap = "round";
                                    ctx.stroke();

                                    ctx.beginPath();
                                    ctx.arc(cx, cy, r, Math.PI * 0.75, Math.PI * 0.75 + (progress * Math.PI * 1.5));
                                    ctx.strokeStyle = progressColor;
                                    ctx.lineWidth = 3;
                                    ctx.lineCap = "round";
                                    ctx.stroke();
                                }
                                Connections {
                                    target: AudioService.source?.audio
                                    function onVolumeChanged() { micArcCanvas.requestPaint() }
                                    function onMutedChanged() { micArcCanvas.requestPaint() }
                                }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: Math.round((AudioService.source?.audio?.volume ?? 0) * 100) + "%"
                            color: Colors.text
                            opacity: 0.7
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
            }
        }
    }

    Process {
        id: detectBrightnessDisplays
        command: ["ddcutil", "detect", "--verbose"]
        stdout: StdioCollector {
            onStreamFinished: {
                let screenName = root.targetScreen?.name ?? "";
                let displays = text.split(/\n(?=Display \d+)/);
                root.brightnessBus = "";

                for (let display of displays) {
                    let connectorMatch = display.match(/DRM_connector:\s+card\d+-(\S+)/);
                    let busMatch = display.match(/I2C bus:\s+\/dev\/i2c-(\d+)/);
                    if (connectorMatch && busMatch && connectorMatch[1] === screenName) {
                        root.brightnessBus = busMatch[1];
                        break;
                    }
                }

                if (root.brightnessBus !== "") {
                    getBrightness.command = ["ddcutil", "-b", root.brightnessBus, "getvcp", "10", "--brief"];
                    getBrightness.running = true;
                }
            }
        }
    }

    Process {
        id: getBrightness
        stdout: StdioCollector {
            onStreamFinished: {
                let parts = text.trim().split(/\s+/);
                let val = parseInt(parts[3]);
                if (!isNaN(val)) bSlider.value = val;
            }
        }
    }

    Process {
        id: setBrightness
    }
}