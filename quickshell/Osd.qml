import QtQuick
import Quickshell
import Quickshell.Wayland
import "AudioService.qml"

PanelWindow {
    id: osdWindow
    property var modelData
    mask: Region { }
    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    
    anchors { bottom: !SettingsService.osdAtTop; top: SettingsService.osdAtTop }
    margins { bottom: 120; top: 64 }
    
    implicitWidth: 240
    implicitHeight: 46
    color: "transparent"

    // 💡 THE FIX: Keep the window permanently mapped to bypass Hyprland buffer delays
    visible: true

    property bool isMicEvent: displayMicMuted
    property bool timerActive: false
    property bool osdReady: false   

    property bool showOSD: (SettingsService.osdPersistentMic && displayMicMuted) || timerActive
    property real presentationOpacity: showOSD ? (displayMicMuted ? 0.8 : 0.9) : 0.0

    Behavior on presentationOpacity {
        enabled: !GameModeService.active
        NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
    }

    property real displayVolume: AudioService.sink?.audio?.volume ?? 0
    property bool displayMuted: AudioService.sink?.audio?.muted ?? false
    property bool displayMicMuted: AudioService.source?.audio?.muted ?? false

    readonly property color colorMutedBorder: Qt.rgba(Colors.border.r, Colors.border.g, Colors.border.b, 0.3)

    onDisplayVolumeChanged: {
        if (!osdReady) return
        osdWindow.isMicEvent = false
        osdWindow.triggerOSD()
    }

    onDisplayMutedChanged: {
        if (!osdReady) return
        osdWindow.isMicEvent = false
        osdWindow.triggerOSD()
    }

    onDisplayMicMutedChanged: {
        if (!osdReady) return
        osdWindow.isMicEvent = true
        osdWindow.triggerOSD()
    }

    Component.onCompleted: readyTimer.start()

    Timer {
        id: readyTimer
        interval: 800   
        repeat: false
        onTriggered: osdWindow.osdReady = true
    }

    function triggerOSD() {
        timerActive = true
        osdTimer.restart()
    }

    Timer {
        id: osdTimer
        interval: SettingsService.osdDuration 
        onTriggered: {
            timerActive = false
            if (osdWindow.displayMicMuted) {
                osdWindow.isMicEvent = true
            }
        }
    }

    Loader {
        anchors.centerIn: parent
        // Warm the graphics during the existing startup delay so the first press stays responsive.
        active: !osdWindow.osdReady || osdWindow.showOSD || osdWindow.presentationOpacity > 0
        sourceComponent: Rectangle {

            width: osdWindow.isMicEvent ? 46 : 240
            height: 46

            Behavior on width {
                enabled: !GameModeService.active
                NumberAnimation { duration: 150; easing.type: Easing.OutExpo }
            }

            color: '#040e0d'

            opacity: osdWindow.presentationOpacity

            border.color: osdWindow.displayMicMuted ? osdWindow.colorMutedBorder : Colors.border
            border.width: GameModeService.active ? 1 : 2
            radius: GameModeService.active ? 0 : 6
            clip: true

            // --- Speaker UI ---
            Item {
                width: 240
                height: 46
                anchors.centerIn: parent
                opacity: !osdWindow.isMicEvent ? 1.0 : 0.0
                visible: opacity > 0
                Behavior on opacity { enabled: !GameModeService.active; NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }

                Text {
                    id: speakerIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: osdWindow.displayMuted ? "󰝟" : "󰕾"
                    color: osdWindow.displayMuted ? Colors.workspaceurgent : Colors.text
                    font.pixelSize: 16
                }

                Rectangle {
                    anchors.left: speakerIcon.right
                    anchors.leftMargin: 12
                    anchors.right: percentText.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    height: 8
                    radius: GameModeService.active ? 0 : 4
                    color: Colors.background

                    Rectangle {
                        width: osdWindow.displayMuted ? 0 : (parent.width * osdWindow.displayVolume)
                        height: parent.height
                        radius: GameModeService.active ? 0 : 4
                        color: Colors.border
                        Behavior on width { enabled: !GameModeService.active; NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                    }
                }

                Text {
                    id: percentText
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(osdWindow.displayVolume * 100) + "%"
                    color: Colors.text
                    font.pixelSize: 12
                    width: 35
                    horizontalAlignment: Text.AlignRight
                }
            }

            // --- Mic UI ---
            Text {
                anchors.centerIn: parent
                opacity: osdWindow.isMicEvent ? (osdWindow.displayMicMuted ? 0.7 : 1.0) : 0.0
                visible: opacity > 0
                text: osdWindow.displayMicMuted ? "" : ""
                color: Colors.text
                font.pixelSize: 22
                Behavior on opacity { enabled: !GameModeService.active; NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
            }
        }
    }
}
