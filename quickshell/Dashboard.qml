import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Controls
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
    readonly property string brightnessBus: MonitorBrightness.buses?.[targetScreen?.name] ?? ""
    property bool showBluetoothMenu: false
    property bool showNetworkMenu: false
    property bool showNightLightMenu: false
    signal closeRequested()
    signal openSettingsRequested()

    function refreshBrightness() {
        if (!root.isOpen || !root.targetScreen) return;
        MonitorBrightness.ensureDetected();
        root.readBrightness();
    }

    function readBrightness() {
        if (!root.isOpen || root.brightnessBus === "" || getBrightness.running) return;
        getBrightness.bus = root.brightnessBus;
        getBrightness.mapping = MonitorBrightness.buses;
        getBrightness.running = true;
    }

    function setMonitorBrightness(value) {
        if (root.brightnessBus === "") return;
        setBrightness.command = ["ddcutil", "-b", root.brightnessBus, "--noverify", "setvcp", "10", Math.round(value).toString()];
        setBrightness.running = true;
    }

    onIsOpenChanged: if (isOpen) refreshBrightness()
    onTargetScreenChanged: refreshBrightness()
    onBrightnessBusChanged: readBrightness()

    Connections {
        target: MonitorBrightness
        function onTopologyChanged() { root.refreshBrightness(); }
    }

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
    property var prevCpu: null

    Timer {
        interval: SettingsService.statsInterval
        running: root.isOpen && root.showSystemStats
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            cpuStats.reload();
            ramStats.reload();
            if (gpuStats.path) gpuStats.reload();
        }
    }

    Timer {
        interval: 30000
        running: root.isOpen && root.showSystemStats
        repeat: true
        triggeredOnStart: true
        onTriggered: diskStats.running = true
    }

    FileView {
        id: cpuStats
        path: "/proc/stat"
        onLoaded: {
            const counters = text().split("\n", 1)[0].trim().split(/\s+/).slice(1, 9).map(Number);
            if (counters.length !== 8 || counters.some(counter => !Number.isFinite(counter))) return;
            const idle = counters[3] + counters[4];
            const total = counters.reduce((sum, counter) => sum + counter, 0);
            if (root.prevCpu && total > root.prevCpu.total) {
                const percent = 100 * (1 - (idle - root.prevCpu.idle) / (total - root.prevCpu.total));
                root.cpuUsage = Math.min(100, Math.max(0, Math.round(percent)));
            }
            root.prevCpu = { idle, total };
        }
    }

    FileView {
        id: ramStats
        path: "/proc/meminfo"
        onLoaded: {
            const contents = text();
            const total = Number(contents.match(/^MemTotal:\s+(\d+)/m)?.[1]);
            const available = Number(contents.match(/^MemAvailable:\s+(\d+)/m)?.[1]);
            if (total > 0 && Number.isFinite(available))
                root.ramUsage = Math.round(100 * (total - available) / total);
        }
    }

    Process {
        running: root.isOpen && root.showSystemStats
        command: ["sh", "-c", 'for path in /sys/class/drm/card*/device/gpu_busy_percent; do if [ -r "$path" ]; then printf "%s" "$path"; break; fi; done']
        stdout: StdioCollector { onStreamFinished: gpuStats.path = text }
    }

    FileView {
        id: gpuStats
        preload: path !== ""
        onLoaded: {
            const usage = Number(text().trim());
            if (Number.isFinite(usage)) root.gpuUsage = Math.min(100, Math.max(0, usage));
        }
    }

    Process {
        id: diskStats
        command: ["df", "-P", "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                const used = text.match(/\s(\d+)%\s+\/\s*$/);
                if (used) root.diskUsage = Number(used[1]);
            }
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

            readonly property var validPlayers: root.showMedia ? MediaService.players : []
            readonly property var player: root.showMedia
                ? validPlayers.find(player => player.dbusName === selectedPlayerName) ?? MediaService.player
                : null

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

            property real position: 0
            readonly property real duration: player?.length ?? 0
            readonly property real progress: duration > 0 ? Math.max(0, Math.min(1, position / duration)) : 0

            onPlayerChanged: updatePosition()

            function updatePosition() {
                position = player?.position ?? 0;
            }

            Connections {
                target: mediaCard.player
                function onPositionChanged() { mediaCard.updatePosition(); }
                function onTrackChanged() { mediaCard.updatePosition(); }
                function onIsPlayingChanged() { mediaCard.updatePosition(); }
            }

            function formatTime(seconds) {
                if (seconds === undefined || seconds === null || isNaN(seconds)) return "0:00";
                let totalSec = Math.floor(Number(seconds));
                if (totalSec <= 0) return "0:00";
                let m = Math.floor(totalSec / 60);
                let s = totalSec % 60;
                return m + ":" + (s < 10 ? "0" : "") + s;
            }

            Timer {
                interval: mediaCard.duration > 0 ? 500 : 1000
                running: root.isOpen && root.showMedia && (mediaCard.player?.isPlaying ?? false)
                repeat: true
                triggeredOnStart: true
                onTriggered: mediaCard.updatePosition()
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
                        
                        DashboardRing {
                            anchors.fill: parent
                            progress: mediaCard.progress
                            lineWidth: 6
                            inset: 4
                        }

                        Item {
                            id: artContainer
                            anchors.centerIn: parent
                            width: 110; height: 110
                            
                            rotation: GameModeService.active ? 0 : mediaCard.progress * 360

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
                                    Binding on source {
                                        delayed: true
                                        value: artContainer.width > 0 && artContainer.height > 0
                                            ? (mediaCard.player?.trackArtUrl ?? "") : ""
                                    }
                                    sourceSize: Qt.size(
                                        Math.ceil(artContainer.width * Screen.devicePixelRatio),
                                        Math.ceil(artContainer.height * Screen.devicePixelRatio))
                                    asynchronous: true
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
                                const player = mediaCard.player;
                                if (player?.canControl && player.shuffleSupported) player.shuffle = !player.shuffle;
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
                        readonly property int currentLoop: mediaCard.player?.loopState ?? MprisLoopState.None
                        text: currentLoop === MprisLoopState.Track ? "󰑘" : "󰑖"
                        color: currentLoop === MprisLoopState.None ? Colors.text : Colors.workspaceactive
                        opacity: currentLoop === MprisLoopState.None ? 0.5 : 1.0
                        font.pixelSize: 18 
                        
                        MouseArea { 
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor 
                            
                            onClicked: {
                                const player = mediaCard.player;
                                if (!player?.canControl || !player.loopSupported) return;
                                if (player.loopState === MprisLoopState.None) player.loopState = MprisLoopState.Playlist;
                                else if (player.loopState === MprisLoopState.Playlist) player.loopState = MprisLoopState.Track;
                                else player.loopState = MprisLoopState.None;
                            }
                        }
                    }
                }

                Text {
                    text: mediaCard.player
                        ? mediaCard.formatTime(mediaCard.position) + " / " + mediaCard.formatTime(mediaCard.duration)
                        : ""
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
                property var lastSample: null
                property var history: [0, 0, 0, 0, 0, 0, 0, 0]

                FileView {
                    id: netRoute
                    path: "/proc/net/route"
                    onLoaded: netStats.reload()
                }

                FileView {
                    id: netStats
                    path: "/proc/net/dev"
                    onLoaded: {
                        const device = Networking.devices.values.find(entry => entry.connected
                            && !/^(lo$|docker|veth|br-)/.test(entry.name));
                        const defaultRoute = device ? null : netRoute.text().split("\n").slice(1)
                            .map(line => line.trim().split(/\s+/))
                            .find(fields => fields[1] === "00000000" && (parseInt(fields[3], 16) & 1));
                        const interfaceName = device?.name ?? defaultRoute?.[0];
                        const line = interfaceName ? text().split("\n")
                            .find(line => line.split(":", 1)[0].trim() === interfaceName) : null;
                        if (!line) {
                            netCard.lastSample = null;
                            netCard.downSpeed = 0;
                            netCard.upSpeed = 0;
                            return;
                        }

                        const counters = line.slice(line.indexOf(":") + 1).trim().split(/\s+/).map(Number);
                        const sample = { device: interfaceName, rx: counters[0], tx: counters[8], time: Date.now() };
                        const previous = netCard.lastSample;
                        if (!Number.isFinite(sample.rx) || !Number.isFinite(sample.tx)) return;
                        netCard.lastSample = sample;
                        if (!previous || previous.device !== sample.device || previous.time >= sample.time) {
                            netCard.downSpeed = 0;
                            netCard.upSpeed = 0;
                            return;
                        }

                        const elapsed = (sample.time - previous.time) / 1000;
                        netCard.downSpeed = Math.max(0, sample.rx - previous.rx) * 8 / elapsed / 1000000;
                        netCard.upSpeed = Math.max(0, sample.tx - previous.tx) * 8 / elapsed / 1000000;
                        if (netCard.history.some(value => value !== netCard.downSpeed))
                            netCard.history = netCard.history.slice(1).concat(netCard.downSpeed);
                    }
                }

                Timer {
                    interval: SettingsService.networkInterval
                    running: root.isOpen && root.showNetworkMonitor
                    repeat: true
                    triggeredOnStart: true
                    onTriggered: netRoute.reload()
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
                        Shape {
                            id: networkGraph
                            anchors.fill: parent
                            clip: true

                            readonly property var points: {
                                const history = netCard.history;
                                const maxValue = Math.max(0.5, ...history);
                                const step = width / Math.max(1, history.length - 1);
                                return history.map((value, index) =>
                                    Qt.point(index * step, height - value / maxValue * (height - 5)));
                            }

                            ShapePath {
                                strokeColor: "transparent"
                                fillColor: Colors.alpha(Colors.workspaceactive, 0.2)
                                PathPolyline {
                                    path: [Qt.point(0, networkGraph.height), ...networkGraph.points,
                                        Qt.point(networkGraph.width, networkGraph.height),
                                        Qt.point(0, networkGraph.height)]
                                }
                            }

                            ShapePath {
                                strokeColor: Colors.workspaceactive
                                strokeWidth: 2
                                fillColor: "transparent"
                                PathPolyline { path: networkGraph.points }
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
            spacing: 8

            ToolButton {
                id: settingsButton
                Layout.alignment: Qt.AlignRight
                implicitWidth: 24
                implicitHeight: 24
                padding: 0
                hoverEnabled: true
                Accessible.name: "Open Settings"
                ToolTip.visible: hovered && !GameModeService.active
                ToolTip.delay: 500
                ToolTip.text: "Settings"
                onClicked: root.openSettingsRequested()
                anchors.horizontalCenter: parent.horizontalCenter

                contentItem: Text {
                    text: ""
                    color: Colors.text
                    font.pixelSize: 13
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    radius: 6
                    color: Colors.alpha(Colors.text, settingsButton.down ? 0.18
                        : settingsButton.hovered || settingsButton.activeFocus ? 0.10 : 0)
                }
            }

            // 1. Brightness Capsule Pod
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.preferredHeight: 160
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

                            DashboardRing {
                                anchors.fill: parent
                                visible: !(AudioService.sink?.audio?.muted ?? false)
                                progress: AudioService.sink?.audio?.volume ?? 0
                                lineWidth: 3
                                inset: 2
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

                            DashboardRing {
                                anchors.fill: parent
                                visible: !(AudioService.source?.audio?.muted ?? false)
                                progress: AudioService.source?.audio?.volume ?? 0
                                lineWidth: 3
                                inset: 2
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
        id: getBrightness
        property string bus: ""
        property var mapping: null
        command: ["ddcutil", "-b", bus, "getvcp", "10", "--brief"]
        stdout: StdioCollector { id: brightnessOutput }

        onExited: exitCode => {
            if (!root.isOpen) return;
            if (mapping !== MonitorBrightness.buses || bus !== root.brightnessBus) {
                Qt.callLater(root.readBrightness);
                return;
            }
            if (exitCode !== 0) {
                MonitorBrightness.forgetBus(root.targetScreen.name, bus);
                return;
            }

            const value = Number.parseInt(brightnessOutput.text.trim().split(/\s+/)[3]);
            if (Number.isFinite(value)) bSlider.value = value;
        }
    }

    Process {
        id: setBrightness
    }
}
