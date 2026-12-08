import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import "./notification_utils.js" as NotificationUtils

Item {
    id: popupWindow

    required property ShellScreen targetScreen
    property string position: "top-right"
    property Item attachmentSurface: null
    property int dropdownOffset: 0
    property bool allowKeyboardFocus: true
    property bool readyForPopups: false

    Component.onCompleted: Qt.callLater(() => {
        if (popupWindow) popupWindow.readyForPopups = true;
    })

    readonly property bool attached: attachmentSurface !== null
    readonly property bool bottomAligned: position.startsWith("bottom")
    readonly property bool leftAligned: position.endsWith("left")
    readonly property bool rightAligned: position.endsWith("right")
    readonly property real preferredWidth: Math.min(348, Math.max(0, (targetScreen?.width ?? 0) - 16))
    readonly property real edgeInset: attachmentSurface?.edgeInset ?? 0
    readonly property int strokeWidth: GameModeService.active ? 1 : 2
    readonly property int shoulderSize: GameModeService.active ? 0 : 8
    readonly property int shoulderDepth: GameModeService.active ? 0 : 8
    readonly property int shoulderCount: leftAligned || rightAligned ? 1 : 2
    readonly property real attachedWidth: preferredWidth + shoulderCount * shoulderSize
    readonly property real attachedInsets: shoulderCount * edgeInset
    readonly property bool hasNotifications: NotificationManager.popupList.length > 0
    readonly property Item inputItem: attached && visualBox.visible ? popupHitArea : null
    readonly property real attachmentBarWidth: attached
        ? attachmentSurface.restingWidth + Math.max(0, attachedWidth + attachedInsets - attachmentSurface.restingWidth) * revealProgress
        : 0
    property real fullHeight: 120
    property real revealProgress: hasNotifications && popupListView.contentHeight > 0 ? 1 : 0

    Behavior on revealProgress {
        enabled: !GameModeService.active
        NumberAnimation { duration: 200; easing.type: Easing.OutQuart }
    }

    Binding on fullHeight {
        value: popupListView.contentHeight + popupListView.y + 10
        when: popupWindow.hasNotifications && popupListView.contentHeight > 0
        restoreMode: Binding.RestoreNone
    }

    PanelWindow {
        id: detachedWindow
        screen: popupWindow.targetScreen
        visible: !popupWindow.attached && popupWindow.revealProgress > 0
        exclusionMode: ExclusionMode.Normal
        anchors {
            top: !popupWindow.bottomAligned
            bottom: popupWindow.bottomAligned
            left: popupWindow.leftAligned
            right: popupWindow.rightAligned
        }
        margins {
            top: 8 + popupWindow.dropdownOffset
            bottom: 8
            left: 8
            right: 8
        }
        implicitWidth: popupWindow.preferredWidth
        implicitHeight: Math.ceil(visualBox.height)
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "popups"
        WlrLayershell.keyboardFocus: popupWindow.allowKeyboardFocus && popupHover.hovered
            ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        Behavior on margins.top {
            enabled: !GameModeService.active && detachedWindow.visible
            NumberAnimation { duration: 300; easing.type: Easing.OutQuart }
        }
    }

    // --- Image Resolver ---
    function resolveImage(imageStr, iconStr) {
        let src = imageStr ? imageStr.toString() : (iconStr ? iconStr.toString() : "");
        if (src === "") return "";
        if (src.startsWith("file://") || src.startsWith("http://") || src.startsWith("https://") || src.startsWith("image://")) return src;
        if (src.startsWith("/")) return "file://" + src;
        return "image://theme/" + src;
    }

    Item {
        id: visualBox

        readonly property bool joinsLeftCorner: popupWindow.attached && popupWindow.leftAligned
        readonly property bool joinsRightCorner: popupWindow.attached && popupWindow.rightAligned
        readonly property real leftContentInset: popupWindow.attached && !joinsLeftCorner
            ? Math.min(popupWindow.shoulderSize + 10, width / 4) : 10
        readonly property real rightContentInset: popupWindow.attached && !joinsRightCorner
            ? Math.min(popupWindow.shoulderSize + 10, width / 4) : 10

        parent: popupWindow.attachmentSurface ?? detachedWindow.contentItem
        width: popupWindow.attached ? Math.min(popupWindow.attachedWidth, Math.max(0, parent.width - popupWindow.attachedInsets))
            : popupWindow.preferredWidth
        x: !popupWindow.attached || joinsLeftCorner ? 0
            : joinsRightCorner ? parent.width - width
            : (parent.width - width) / 2
        y: popupWindow.attached ? -popupWindow.strokeWidth : 0
        height: popupWindow.fullHeight * popupWindow.revealProgress
        visible: height > 0
        clip: true

        HoverHandler { id: popupHover }

        Item {
            id: popupHitArea
            x: attachedOutline.leftShoulder
            width: parent.width - x - attachedOutline.rightShoulder
            height: parent.height
        }

        Rectangle {
            anchors.fill: parent
            visible: !popupWindow.attached
            color: Colors.background
            border.color: Colors.border
            border.width: popupWindow.strokeWidth
            radius: GameModeService.active ? 0 : Math.min(12, parent.height / 2)
        }

        BarAttachmentShape {
            id: attachedOutline
            anchors.fill: parent
            visible: popupWindow.attached
            strokeWidth: popupWindow.strokeWidth
            shoulderRadius: popupWindow.shoulderSize
            shoulderDepth: popupWindow.shoulderDepth
            bottomRadius: GameModeService.active ? 0 : 12
            joinsLeftCorner: visualBox.joinsLeftCorner
            joinsRightCorner: visualBox.joinsRightCorner
        }

        ListView {
            id: popupListView
            x: visualBox.leftContentInset
            y: popupWindow.attached ? popupWindow.shoulderDepth + 6 : 10
            width: Math.max(0, parent.width - x - visualBox.rightContentInset)
            height: Math.max(0, popupWindow.fullHeight - y - 10)
            spacing: 5
            
            interactive: false 
            model: popupWindow.readyForPopups ? NotificationManager.popupList : []
            verticalLayoutDirection: ListView.BottomToTop
            
            displaced: Transition {
                enabled: !GameModeService.active
                NumberAnimation { properties: "y"; duration: 200; easing.type: Easing.OutQuart }
            }
            
            // Fast slide-down effect on the items instead of animating the box
            add: Transition {
                enabled: !GameModeService.active
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 }
                    NumberAnimation { property: "y"; from: -20; duration: 250; easing.type: Easing.OutQuart }
                }
            }
            
            remove: Transition {
                enabled: !GameModeService.active
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; to: 0; duration: 150 }
                    NumberAnimation { property: "scale"; to: 0.95; duration: 150 }
                }
            }

            delegate: Item {
                
                id: notifDelegate
                width: ListView.view.width
                height: contentCol.height + 20 

                property var currentNotif: modelData 
                
                property var defaultAction: {
                    if (!currentNotif.actions) return null;
                    for (let i = 0; i < currentNotif.actions.length; i++) {
                        let id = currentNotif.actions[i].identifier;
                        if (id === "default" || id === "view") return currentNotif.actions[i];
                    }
                    return null;
                }

                property var customActions: {
                    let arr = [];
                    if (!currentNotif.actions) return arr;
                    for (let i = 0; i < currentNotif.actions.length; i++) {
                        let id = currentNotif.actions[i].identifier;
                        if (id !== "default" && id !== "view") arr.push(currentNotif.actions[i]);
                    }
                    return arr;
                }

                HoverHandler {
                    id: delegateHover
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: NotificationManager.setPopupHovered(notifDelegate.currentNotif, hovered)
                }
                Component.onDestruction: NotificationManager.setPopupHovered(currentNotif, false)

                Rectangle {
                    id: notifCard
                    anchors.fill: parent
                    color: delegateHover.hovered ? Qt.rgba(Colors.text.r, Colors.text.g, Colors.text.b, 0.05) : "transparent"
                    radius: 8
                    Behavior on color { enabled: !GameModeService.active; ColorAnimation { duration: 100 } }

                    MouseArea {
                        id: mouseArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            NotificationManager.focusNotificationApp(notifDelegate.currentNotif.appName);

                            if (notifDelegate.defaultAction) {
                                NotificationManager.attemptInvokeAction(notifDelegate.currentNotif.id, notifDelegate.defaultAction.identifier);
                            } else {
                                NotificationManager.attemptInvokeAction(notifDelegate.currentNotif.id, "default");
                            }
                        }
                    }

                    Column {
                        id: contentCol
                        anchors {
                            top: parent.top; left: parent.left; right: parent.right
                            margins: 10
                        }
                        spacing: 10

                        Row {
                            width: parent.width
                            spacing: 12
                            
                            Rectangle {
                                property string imageSource: resolveImage(notifDelegate.currentNotif.cachedImage || notifDelegate.currentNotif.image, notifDelegate.currentNotif.cachedAppIcon || notifDelegate.currentNotif.appIcon)
                                visible: imageSource !== ""
                                width: visible ? 48 : 0  
                                height: visible ? 48 : 0
                                radius: 8
                                color: "transparent"
                                clip: true
                                
                                Image {
                                    anchors.fill: parent
                                    source: parent.imageSource
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    sourceSize.width: 128
                                    sourceSize.height: 128
                                    onStatusChanged: if (status === Image.Error) parent.visible = false 
                                }
                            }

                            Column {
                                width: parent.width - (parent.children[0].visible ? 60 : 0)
                                spacing: 4

                                Item {
                                    width: parent.width
                                    height: 20
                                    
                                    Text {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: notifDelegate.currentNotif.appName || "System"
                                        color: Colors.text
                                        opacity: 0.6
                                        font.pixelSize: 11
                                        font.capitalization: Font.AllUppercase
                                    }
                                    
                                    Text {
                                        anchors.right: closeBtn.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: NotificationUtils.getFriendlyNotifTimeString(notifDelegate.currentNotif.time)
                                        color: Colors.text
                                        opacity: 0.4
                                        font.pixelSize: 11
                                    }

                                    Rectangle {
                                        id: closeBtn
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 20
                                        height: 20
                                        radius: 4
                                        color: closeMouseArea.containsMouse ? Colors.text : "transparent"
                                        Behavior on color { enabled: !GameModeService.active; ColorAnimation { duration: 100 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "✕"
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: closeMouseArea.containsMouse ? Colors.background : Colors.text
                                            opacity: closeMouseArea.containsMouse ? 1.0 : 0.4
                                        }

                                        MouseArea {
                                            id: closeMouseArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                NotificationManager.discardNotification(notifDelegate.currentNotif.id)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: notifDelegate.currentNotif.summary || ""
                                    color: Colors.text
                                    font.pixelSize: 14
                                    font.bold: true
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: NotificationUtils.processNotificationBody(notifDelegate.currentNotif.body, notifDelegate.currentNotif.appName)
                                    color: Colors.text
                                    opacity: 0.8
                                    font.pixelSize: 13
                                    wrapMode: Text.Wrap
                                    visible: text !== "" 
                                    textFormat: Text.StyledText
                                    maximumLineCount: 6
                                    elide: Text.ElideRight
                                    onLinkActivated: (link) => Qt.openUrlExternally(link)
                                    
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        cursorShape: Qt.PointingHandCursor 
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 32
                            visible: notifDelegate.currentNotif.notification && notifDelegate.currentNotif.notification.hasInlineReply
                            color: "transparent"
                            border.color: Colors.border
                            border.width: 1
                            radius: 6

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.IBeamCursor
                                onClicked: {
                                    replyInput.forceActiveFocus();
                                    mouse.accepted = true; 
                                }
                            }

                            TextInput {
                                id: replyInput
                                anchors.fill: parent
                                anchors.margins: 8
                                verticalAlignment: TextInput.AlignVCenter
                                color: Colors.text
                                font.pixelSize: 12
                                clip: true
                                selectByMouse: true 
                                
                                Text {
                                    anchors.fill: parent
                                    text: notifDelegate.currentNotif.notification ? (notifDelegate.currentNotif.notification.inlineReplyPlaceholder || "Reply...") : "Reply..."
                                    color: Colors.text
                                    opacity: 0.5
                                    font.pixelSize: 12
                                    verticalAlignment: Text.AlignVCenter
                                    visible: !replyInput.text && !replyInput.activeFocus
                                }

                                onAccepted: {
                                    if (text.trim() !== "") {
                                        NotificationManager.sendInlineReply(notifDelegate.currentNotif.id, text);
                                        replyInput.text = "";
                                        NotificationManager.discardNotification(notifDelegate.currentNotif.id);
                                    }
                                }
                            }
                        }
                        
                        Row {
                            spacing: 8
                            width: parent.width
                            visible: notifDelegate.customActions.length > 0 
                            
                            Repeater {
                                id: actionRepeater
                                model: notifDelegate.customActions
                                
                                delegate: Rectangle {
                                    required property var modelData 
                                    
                                    width: (parent.width - (parent.spacing * (notifDelegate.customActions.length - 1))) / notifDelegate.customActions.length
                                    height: 28
                                    
                                    color: actionMouseArea.containsMouse ? Colors.text : "transparent"
                                    border.color: Colors.border
                                    border.width: 1
                                    radius: 6
                                    Behavior on color { enabled: !GameModeService.active; ColorAnimation { duration: 100 } }

                                    Row {
                                        spacing: 6
                                        anchors.centerIn: parent

                                        Image {
                                            visible: notifDelegate.currentNotif.notification && notifDelegate.currentNotif.notification.hasActionIcons && modelData.identifier !== ""
                                            source: visible ? resolveImage(modelData.identifier, "") : ""
                                            width: visible ? 14 : 0
                                            height: visible ? 14 : 0
                                            sourceSize.width: 14
                                            sourceSize.height: 14
                                            fillMode: Image.PreserveAspectFit
                                        }

                                        Text {
                                            text: modelData.text 
                                            color: actionMouseArea.containsMouse ? Colors.background : Colors.text
                                            font.pixelSize: 12
                                            font.bold: true
                                            Behavior on color { enabled: !GameModeService.active; ColorAnimation { duration: 100 } }
                                        }
                                    }
                                    
                                    MouseArea {
                                        id: actionMouseArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            NotificationManager.attemptInvokeAction(notifDelegate.currentNotif.id, modelData.identifier);
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width * 0.85
                        height: 1
                        color: Colors.text
                        opacity: 0.1
                        visible: index < popupListView.count - 1 
                    }
                }
            }
        }
    }
}
