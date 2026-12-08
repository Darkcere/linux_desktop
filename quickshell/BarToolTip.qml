import QtQuick

Item {
    id: root

    property string text: ""
    property bool active: false
    property int delay: 300
    property Item targetItem: null

    readonly property Item barSurface: {
        for (let item = targetItem; item; item = item.parent) {
            if (item.barTooltipSurface) return item.barTooltipSurface;
        }
        return null;
    }
    readonly property bool tooltipAllowed: (barSurface?.visible ?? false) && !GameModeService.active
    readonly property bool tooltipRequested: tooltipAllowed && active && (targetItem?.visible ?? false) && text.length > 0
    readonly property real edgeInset: barSurface?.edgeInset ?? 0
    readonly property real availableWidth: barSurface?.width ?? 0
    readonly property real shoulderRadius: Math.min(10, width / 7)
    readonly property real preferredX: targetCenter - width / 2
    readonly property bool nearLeft: preferredX <= edgeInset + shoulderRadius
    readonly property bool nearRight: availableWidth - preferredX - width <= edgeInset + shoulderRadius
    readonly property bool joinsLeftCorner: nearLeft && (!nearRight || targetCenter < availableWidth / 2 - 20)
    readonly property bool joinsRightCorner: nearRight && (!nearLeft || targetCenter > availableWidth / 2 + 20)
    readonly property real leftContentInset: Math.min(12 + (joinsLeftCorner ? 0 : shoulderRadius), width / 3)
    readonly property real rightContentInset: Math.min(12 + (joinsRightCorner ? 0 : shoulderRadius), width / 3)
    readonly property real contentWidth: Math.max(0, width - leftContentInset - rightContentInset)
    readonly property real targetCenter: {
        if (!barSurface || !targetItem) return 0;

        let center = targetItem.width / 2;
        for (let item = targetItem; item && item !== barSurface.parent; item = item.parent) {
            center += item.x;
        }
        return center;
    }
    property real revealProgress: 0
    property bool visualLoaded: false

    parent: barSurface
    x: joinsLeftCorner ? 0 : joinsRightCorner ? availableWidth - width
        : Math.max(edgeInset, Math.min(preferredX, availableWidth - edgeInset - width))
    y: -(visuals.item?.strokeWidth ?? 0)
    width: visuals.item ? Math.min(visuals.item.labelWidth + 44, 360, Math.max(0, availableWidth - 2 * edgeInset)) : 0
    height: visuals.item ? (visuals.item.labelHeight + 16 + shoulderRadius) * revealProgress : 0
    visible: tooltipAllowed && height > 0
    clip: true

    function animateTo(progress) {
        revealAnimation.stop();
        revealAnimation.to = progress;
        revealAnimation.start();
    }

    onTooltipAllowedChanged: {
        if (!tooltipAllowed) {
            revealAnimation.stop();
            revealProgress = 0;
            visualLoaded = false;
        }
    }

    onTooltipRequestedChanged: {
        if (!tooltipRequested && tooltipAllowed && revealAnimation.to !== 0) {
            animateTo(0);
        }
    }

    Timer {
        interval: root.delay
        running: root.tooltipRequested
        onTriggered: {
            root.visualLoaded = true;
            root.animateTo(1);
        }
    }

    NumberAnimation {
        id: revealAnimation
        target: root
        property: "revealProgress"
        duration: 180
        easing.type: Easing.OutQuart
        onFinished: if (to === 0) root.visualLoaded = false
    }

    Loader {
        id: visuals
        anchors.fill: parent
        active: root.visualLoaded
        sourceComponent: Item {
            readonly property alias labelWidth: label.implicitWidth
            readonly property alias labelHeight: label.implicitHeight
            readonly property alias strokeWidth: outline.strokeWidth

            BarAttachmentShape {
                id: outline
                anchors.fill: parent
                shoulderRadius: root.shoulderRadius
                bottomRadius: 8
                joinsLeftCorner: root.joinsLeftCorner
                joinsRightCorner: root.joinsRightCorner
            }

            Text {
                id: label
                x: root.leftContentInset + (root.contentWidth - width) / 2
                y: 8 + root.shoulderRadius
                width: Math.max(1, Math.min(implicitWidth, root.contentWidth))
                text: root.text
                wrapMode: Text.Wrap
                color: Colors.text
                font.pixelSize: 11
                font.weight: Font.DemiBold
                lineHeight: 1.2
            }
        }
    }
}
