import Quickshell
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Pam

Scope {
    id: root
    
    required property string wallpaperSource
    property bool isLocked: false
    property bool unlockInProgress: false
    property bool isUnlocking: false 
    property string currentPassword: ""
    property int shakeTrigger: 0
    readonly property bool animate: !GameModeService.active

    // 💡 NEW: Signal to tell shell.qml to destroy this component from memory
    signal unlocked()

    // ==========================================
    // 💡 NATIVE PAM AUTHENTICATION
    // ==========================================
    PamContext {
        id: pam
        config: "su"
        
        onPamMessage: {
            if (this.responseRequired) {
                this.respond(root.currentPassword);
            }
        }

        onCompleted: result => {
            if (result == PamResult.Success) {
                root.currentPassword = "";
                root.isUnlocking = true; 
                unlockTimer.start(); 
            } else {
                root.currentPassword = "";
                root.shakeTrigger += 1; 
                root.unlockInProgress = false;
            }
        }
    }

    Timer {
        id: unlockTimer
        interval: root.animate ? 1200 : 0
        onTriggered: {
            root.isLocked = false;
            root.isUnlocking = false;
            root.unlockInProgress = false;
            Quickshell.execDetached({ command: ["rm", "-f", "/tmp/qs_is_locked", "/tmp/qs_locked"] });
            
            // 💡 NEW: Tell the Loader in shell.qml to deactivate and garbage collect
            root.unlocked();
        }
    }

    // ==========================================
    // 💡 TRUE WAYLAND SESSION LOCK
    // ==========================================
    WlSessionLock {
        id: sessionLock
        locked: root.isLocked
        
        WlSessionLockSurface {
            id: lockSurfaceRoot

            Rectangle {
                anchors.fill: parent
                color: "white"
            }

            Item {
                id: screenRoot
                anchors.fill: parent

                readonly property real pixelRatio: lockSurfaceRoot.screen?.devicePixelRatio ?? 1
                property real revealProgress: 0.0 

                // ==========================================
                // 💡 THE REVEALED LOCKSCREEN CONTENT
                // ==========================================
                Item {
                    id: maskedContent
                    anchors.fill: parent
                    opacity: screenRoot.revealProgress

                    Rectangle {
                        anchors.fill: parent
                        color: root.animate ? Qt.rgba(0, 0, 0, 0.4) : Colors.background
                        
                        Image {
                            anchors.fill: parent
                            Binding on source {
                                delayed: true
                                value: root.animate && screenRoot.width > 0 && screenRoot.height > 0
                                    ? root.wallpaperSource : ""
                            }
                            sourceSize: Qt.size(
                                Math.ceil(screenRoot.width * screenRoot.pixelRatio),
                                Math.ceil(screenRoot.height * screenRoot.pixelRatio))
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            z: -1 
                        }

                        Item {
                            id: uiContainer
                            anchors.fill: parent
                            opacity: 0 
                            scale: 1.1

                            MouseArea {
                                anchors.fill: parent
                                onClicked: passwordField.forceActiveFocus()
                            }

                            // ==========================================
                            // CENTER CONSOLE: CLOCK, PROFILE & AUTH
                            // ==========================================
                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 40

                                ColumnLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 5

                                    SystemClock {
                                        id: lockClock
                                        precision: SystemClock.Minutes
                                    }
                                    
                                    Text {
                                        id: timeText
                                        Layout.alignment: Qt.AlignHCenter
                                        text: Qt.formatTime(lockClock.date, "HH:mm")
                                        color: "white"
                                        font.pixelSize: 100 
                                        font.weight: Font.Bold
                                        
                                        layer.enabled: root.animate
                                        layer.effect: MultiEffect {
                                            shadowEnabled: true
                                            shadowColor: Qt.rgba(0, 0, 0, 0.5)
                                            shadowBlur: 0.5
                                            shadowVerticalOffset: 4
                                        }
                                    }
                                    
                                    Text {
                                        id: dateText
                                        Layout.alignment: Qt.AlignHCenter
                                        text: Qt.formatDate(lockClock.date, "dddd, d MMMM")
                                        color: "white"
                                        font.pixelSize: 18 
                                        font.weight: Font.Medium
                                        opacity: 0.8
                                    }
                                    
                                }

                                ColumnLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 15

                                    Item {
                                        Layout.alignment: Qt.AlignHCenter
                                        width: 180 
                                        height: 180
                                        
                                        ClippingRectangle {
                                            anchors.fill: parent
                                            radius: 90
                                            color: "transparent"

                                            Image {
                                                id: profilePic
                                                anchors.fill: parent
                                                Binding on source {
                                                    delayed: true
                                                    value: profilePic.width > 0 && profilePic.height > 0
                                                        ? "file:///home/" + (Quickshell.env("USER") || "duarte") + "/.face.icon"
                                                        : ""
                                                }
                                                sourceSize: Qt.size(
                                                    Math.ceil(width * screenRoot.pixelRatio),
                                                    Math.ceil(height * screenRoot.pixelRatio))
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                            }
                                        }

                                        Rectangle {
                                            anchors.fill: parent; radius: 90; color: "transparent"
                                            border.color: Qt.rgba(255, 255, 255, 0.15); border.width: 2
                                        }

                                        Text {
                                            anchors.centerIn: parent; text: ""; color: "white"; font.pixelSize: 80 
                                            opacity: 0.8; visible: profilePic.status !== Image.Ready
                                        }
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: Quickshell.env("USER") || "duarte"
                                        color: "white"; font.pixelSize: 20; font.weight: Font.DemiBold
                                    }
                                }

                                ColumnLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 10

                                    Rectangle {
                                        id: inputContainer
                                        Layout.preferredWidth: 320
                                        Layout.preferredHeight: 52
                                        radius: 26
                                        color: Qt.rgba(0, 0, 0, 0.4)
                                        border.color: root.isUnlocking ? Colors.workspaceactive : (passwordField.activeFocus ? Colors.workspaceactive : Qt.rgba(255, 255, 255, 0.15))
                                        border.width: 2
                                        
                                        Behavior on x { enabled: !GameModeService.active; NumberAnimation { duration: 100; easing.type: Easing.OutBounce } }
                                        Behavior on border.color { enabled: !GameModeService.active; ColorAnimation { duration: 150 } }

                                        Connections {
                                            target: root
                                            function onShakeTriggerChanged() {
                                                passwordField.text = "";
                                                passwordField.forceActiveFocus();
                                                errorLabel.opacity = 1;
                                            }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 6
                                            spacing: 5

                                            Item {
                                                width: 40; height: 40
                                                Text { 
                                                    anchors.centerIn: parent
                                                    text: root.isUnlocking ? "󰈈" : "" 
                                                    color: root.isUnlocking ? Colors.workspaceactive : "white"
                                                    opacity: root.isUnlocking ? 1.0 : 0.5
                                                    font.pixelSize: 16 
                                                    Behavior on color { enabled: !GameModeService.active; ColorAnimation { duration: 150 } }
                                                }
                                            }

                                            TextInput {
                                                id: passwordField
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                verticalAlignment: TextInput.AlignVCenter
                                                color: "white"
                                                font.pixelSize: 20
                                                echoMode: TextInput.Password
                                                passwordCharacter: "•"
                                                clip: true
                                                focus: true 
                                                enabled: !root.isUnlocking

                                                onTextChanged: {
                                                    errorLabel.opacity = 0;
                                                    root.currentPassword = text;
                                                }

                                                onAccepted: {
                                                    if (text.length > 0 && !root.unlockInProgress) {
                                                        root.unlockInProgress = true;
                                                        pam.start();
                                                    }
                                                }
                                            }

                                            Rectangle {
                                                width: 40; height: 40; radius: 20
                                                color: root.isUnlocking ? Colors.workspaceactive : (passwordField.text.length > 0 ? Colors.workspaceactive : Qt.rgba(255, 255, 255, 0.1))
                                                Behavior on color { enabled: !GameModeService.active; ColorAnimation { duration: 150 } }
                                                
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: root.isUnlocking ? "󰈈" : (root.unlockInProgress ? "󰔟" : "") 
                                                    color: root.isUnlocking ? "black" : "white"
                                                    font.pixelSize: 18
                                                    opacity: passwordField.text.length > 0 ? 1.0 : 0.4
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    enabled: passwordField.text.length > 0 && !root.unlockInProgress && !root.isUnlocking
                                                    onClicked: {
                                                        root.unlockInProgress = true;
                                                        pam.start();
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        id: errorLabel
                                        Layout.alignment: Qt.AlignHCenter
                                        text: "Incorrect password"
                                        color: "#ff5555"
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        opacity: 0
                                        Behavior on opacity { enabled: !GameModeService.active; NumberAnimation { duration: 200 } }
                                    }
                                }
                            } 

                            // ==========================================
                            // BOTTOM LEFT: MEDIA PLAYER
                            // ==========================================
                            Rectangle {
                                anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.margins: 40
                                width: 360; height: 74; radius: 37
                                color: Qt.rgba(0, 0, 0, 0.4); border.color: Qt.rgba(255, 255, 255, 0.1); border.width: 1
                                
                                property var player: root.animate ? MediaService.player : null
                                opacity: player ? 1 : 0; visible: opacity > 0
                                Behavior on opacity { enabled: !GameModeService.active; NumberAnimation { duration: 300 } }

                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 15

                                    Item {
                                        Layout.preferredWidth: 54; Layout.preferredHeight: 54
                                        ClippingRectangle {
                                            anchors.fill: parent
                                            radius: 27
                                            color: "transparent"

                                            Image {
                                                anchors.fill: parent
                                                source: parent.parent.parent.player ? parent.parent.parent.player.trackArtUrl : ""
                                                fillMode: Image.PreserveAspectCrop
                                            }
                                        }
                                        Rectangle { anchors.fill: parent; radius: 27; color: "transparent"; border.color: Qt.rgba(255,255,255,0.1); border.width: 1 }
                                        Text { anchors.centerIn: parent; text: "󰝚"; color: "white"; font.pixelSize: 20; opacity: 0.5; visible: parent.children[1].status !== Image.Ready }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter; spacing: 2
                                        Text {
                                            Layout.fillWidth: true; text: parent.parent.parent.player ? parent.parent.parent.player.trackTitle : "No Media"
                                            color: "white"; font.pixelSize: 14; font.weight: Font.Bold; elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true; text: parent.parent.parent.player ? parent.parent.parent.player.trackArtist : "Unknown Artist"
                                            color: "white"; opacity: 0.6; font.pixelSize: 12; elide: Text.ElideRight
                                        }
                                    }

                                    RowLayout {
                                        spacing: 8
                                        Text { text: "󰒮"; color: "white"; opacity: 0.8; font.pixelSize: 20; MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.parent.parent.parent.player?.previous() } }
                                        Rectangle {
                                            width: 40; height: 40; radius: 20; color: Colors.workspaceactive
                                            Text { anchors.centerIn: parent; text: (parent.parent.parent.parent.player && parent.parent.parent.parent.player.playbackState === 1) ? "󰏤" : "󰐊"; color: Colors.background; font.pixelSize: 20 }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.parent.parent.parent.player?.togglePlaying() }
                                        }
                                        Text { text: "󰒭"; color: "white"; opacity: 0.8; font.pixelSize: 20; MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.parent.parent.parent.player?.next() } }
                                    }
                                }
                            }

                            // ==========================================
                            // BOTTOM RIGHT: POWER ACTIONS
                            // ==========================================
                            Rectangle {
                                anchors.bottom: parent.bottom; anchors.right: parent.right; anchors.margins: 40
                                width: 240; height: 60; radius: 30 
                                color: Qt.rgba(0, 0, 0, 0.4); border.color: Qt.rgba(255, 255, 255, 0.1); border.width: 1

                                RowLayout {
                                    anchors.fill: parent; anchors.margins: 8; spacing: 8

                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 22; color: "transparent"
                                        Text { anchors.centerIn: parent; text: "󰤄"; color: "white"; opacity: 0.8; font.pixelSize: 20 }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true; 
                                            onEntered: parent.color = Qt.rgba(255,255,255,0.1); 
                                            onExited: parent.color = "transparent"; 
                                            onClicked: Quickshell.execDetached({ command: ["loginctl", "suspend"] }) 
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 22; color: "transparent"
                                        Text { anchors.centerIn: parent; text: "󰍃"; color: "white"; opacity: 0.8; font.pixelSize: 20 }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true; 
                                            onEntered: parent.color = Qt.rgba(255,255,255,0.1); 
                                            onExited: parent.color = "transparent"; 
                                            onClicked: Quickshell.execDetached({ command: ["hyprctl", "dispatch", "exit"] }) 
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 22; color: "transparent"
                                        Text { anchors.centerIn: parent; text: "󰜉"; color: "white"; opacity: 0.8; font.pixelSize: 20 }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true; 
                                            onEntered: parent.color = Qt.rgba(255,255,255,0.1); 
                                            onExited: parent.color = "transparent"; 
                                            onClicked: Quickshell.execDetached({ command: ["loginctl", "reboot"] }) 
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 22; color: "#ff5555"
                                        Text { anchors.centerIn: parent; text: "󰐥"; color: "white"; font.pixelSize: 20 }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; hoverEnabled: true; 
                                            onEntered: parent.color = "#ff7777"; 
                                            onExited: parent.color = "#ff5555"; 
                                            onClicked: Quickshell.execDetached({ command: ["loginctl", "poweroff"] }) 
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                
                // ==========================================
                // 💡 LELOUCH'S GEASS (Zero-Lag SVG Implementation)
                // ==========================================
                Item {
                    id: geassVisuals
                    anchors.fill: parent
                    z: 100 
                    visible: root.animate
                    
                    Rectangle {
                        id: geassTint
                        anchors.fill: parent
                        color: Colors.workspaceactive
                        opacity: 0
                    }

                    Rectangle {
                        id: geassRing1
                        anchors.centerIn: parent
                        width: 100; height: 100
                        radius: 50
                        color: "transparent"
                        border.color: Colors.workspaceactive
                        border.width: 6
                        opacity: 0
                    }

                    Item {
                        id: geassSigilContainer
                        anchors.centerIn: parent
                        width: 400
                        height: 400
                        opacity: 0
                        scale: 0.1
                        rotation: -90
                        
                        Image {
                            id: rawGeassSvg
                            anchors.fill: parent
                            sourceSize.width: 400
                            sourceSize.height: 400
                            visible: false 
                            source: root.animate ? "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 400 400'><path d='M 200 360 C 50 200, 20 80, 200 40 C 380 80, 350 200, 200 360' fill='none' stroke='white' stroke-width='12' stroke-linecap='round'/><path d='M 200 300 C 100 180, 80 100, 200 80 C 320 100, 300 180, 200 300' fill='none' stroke='white' stroke-width='8' stroke-linecap='round'/><path d='M 200 150 L 230 200 L 200 250 L 170 200 Z' fill='white'/></svg>" : ""
                        }
                        
                        MultiEffect {
                            anchors.fill: rawGeassSvg
                            source: rawGeassSvg
                            colorization: 1.0
                            colorizationColor: Colors.workspaceactive
                        }
                        
                        layer.enabled: root.animate
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: Colors.workspaceactive
                            shadowBlur: 0.8
                            shadowOpacity: 1.0
                        }
                    }
                }

                // ==========================================
                // 💡 DRAMATIC, SLOWED-DOWN ANIMATIONS
                // ==========================================
                
                function showImmediately() {
                    revealProgress = 1;
                    uiContainer.opacity = 1;
                    uiContainer.scale = 1;
                    uiContainer.y = 0;
                    geassTint.opacity = 0;
                    geassSigilContainer.opacity = 0;
                    geassRing1.opacity = 0;
                }

                Component.onCompleted: {
                    if (root.animate) introAnim.start();
                    else showImmediately();
                }

                ParallelAnimation {
                    id: introAnim
                    
                    // Reveal takes a bit longer to look like a curtain opening
                    NumberAnimation { target: screenRoot; property: "revealProgress"; from: 0.0; to: 1.0; duration: 400; easing.type: Easing.OutExpo }
                    
                    // The UI drops in slowly over nearly a second
                    NumberAnimation { target: uiContainer; property: "opacity"; from: 0; to: 1; duration: 800; easing.type: Easing.OutCubic }
                    NumberAnimation { target: uiContainer; property: "scale"; from: 0.90; to: 1; duration: 1000; easing.type: Easing.OutBack }
                    NumberAnimation { target: uiContainer; property: "y"; from: 40; to: 0; duration: 1000; easing.type: Easing.OutBack }

                    // The Geass tint fades slowly
                    NumberAnimation { target: geassTint; property: "opacity"; from: 0.7; to: 0.0; duration: 1000; easing.type: Easing.OutSine }
                    
                    // The Geass sigil slams in powerfully and takes its time fading out
                    NumberAnimation { target: geassSigilContainer; property: "scale"; from: 8.0; to: 1.0; duration: 800; easing.type: Easing.OutExpo }
                    NumberAnimation { target: geassSigilContainer; property: "opacity"; from: 1.0; to: 0.0; duration: 900; easing.type: Easing.OutExpo }
                    NumberAnimation { target: geassSigilContainer; property: "rotation"; from: 90; to: 0; duration: 900; easing.type: Easing.OutBack }
                }

                ParallelAnimation {
                    id: outroAnim
                    
                    
                    // The UI gets sucked back in smoothly
                    NumberAnimation { target: uiContainer; property: "opacity"; to: 0; duration: 600; easing.type: Easing.InCubic }
                    NumberAnimation { target: uiContainer; property: "scale"; to: 1.10; duration: 800; easing.type: Easing.InBack }
                    NumberAnimation { target: uiContainer; property: "y"; to: -50; duration: 800; easing.type: Easing.InBack }

                    // The Geass activation effect - takes a full second to expand towards the camera
                    NumberAnimation { target: geassTint; property: "opacity"; to: 1.0; duration: 800; easing.type: Easing.InExpo }
                    NumberAnimation { target: geassSigilContainer; property: "opacity"; to: 1.0; duration: 300 }
                    NumberAnimation { target: geassSigilContainer; property: "scale"; from: 0.1; to: 25.0; duration: 1000; easing.type: Easing.InExpo }
                    NumberAnimation { target: geassSigilContainer; property: "rotation"; from: -90; to: 0; duration: 1000; easing.type: Easing.OutBack }
                    
                    // Shockwave ring effect
                    NumberAnimation { target: geassRing1; property: "opacity"; from: 1; to: 0; duration: 1000 }
                    NumberAnimation { target: geassRing1; property: "scale"; from: 1; to: 35; duration: 1000; easing.type: Easing.OutExpo }
                }

                Connections {
                    target: root
                    function onAnimateChanged() {
                        if (!root.animate) {
                            introAnim.stop();
                            outroAnim.stop();
                            screenRoot.showImmediately();
                        }
                    }

                    function onIsUnlockingChanged() {
                        if (root.isUnlocking && root.animate) {
                            outroAnim.start()
                        }
                    }
                }
            }
        }
    }
}