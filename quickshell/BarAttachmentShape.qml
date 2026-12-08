import QtQuick
import QtQuick.Shapes

Shape {
    id: attachedOutline
    property int strokeWidth: 2
    property real shoulderRadius: 16
    property real shoulderDepth: shoulderRadius
    property real bottomRadius: 12
    property bool joinsLeftCorner: false
    property bool joinsRightCorner: false
    readonly property real outlineHeight: Math.max(0, height - strokeWidth)
    readonly property real shoulder: Math.min(shoulderRadius, width / 5, outlineHeight / 3)
    readonly property real curveDepth: Math.min(shoulderDepth, shoulder)
    readonly property real leftShoulder: joinsLeftCorner ? 0 : shoulder
    readonly property real rightShoulder: joinsRightCorner ? 0 : shoulder

    preferredRendererType: Shape.CurveRenderer

    readonly property real joinY: attachedOutline.strokeWidth / 2
    readonly property real leftEdge: Math.max(joinY, leftShoulder)
    readonly property real rightEdge: width - Math.max(joinY, rightShoulder)
    readonly property real bottomEdge: Math.max(joinY, height - joinY)
    readonly property real corner: Math.min(bottomRadius, outlineHeight / 3, width / 5)
    readonly property real leftFillEdge: joinsLeftCorner ? strokeWidth : 0
    readonly property real rightFillEdge: width - (joinsRightCorner ? strokeWidth : 0)

    ShapePath {
        strokeColor: "transparent"
        fillColor: Colors.background
        startX: attachedOutline.leftFillEdge
        startY: 0
        // Cover the bottom stroke while keeping any joined side stroke intact.
        PathLine { x: attachedOutline.rightFillEdge; y: 0 }
        PathLine { x: attachedOutline.rightFillEdge; y: attachedOutline.joinY }
        PathLine { x: attachedOutline.leftFillEdge; y: attachedOutline.joinY }
        PathLine { x: attachedOutline.leftFillEdge; y: 0 }
    }

    ShapePath {
        strokeColor: Colors.border
        strokeWidth: attachedOutline.strokeWidth
        capStyle: ShapePath.FlatCap
        fillColor: Colors.background
        startX: attachedOutline.joinsLeftCorner ? attachedOutline.leftEdge : 0
        startY: attachedOutline.joinY

        PathQuad {
            controlX: attachedOutline.leftEdge
            controlY: attachedOutline.joinY
            x: attachedOutline.leftEdge
            y: attachedOutline.joinY + (attachedOutline.joinsLeftCorner ? 0 : attachedOutline.curveDepth)
        }
        PathLine { x: attachedOutline.leftEdge; y: attachedOutline.bottomEdge - attachedOutline.corner }
        PathQuad {
            controlX: attachedOutline.leftEdge
            controlY: attachedOutline.bottomEdge
            x: attachedOutline.leftEdge + attachedOutline.corner
            y: attachedOutline.bottomEdge
        }
        PathLine { x: attachedOutline.rightEdge - attachedOutline.corner; y: attachedOutline.bottomEdge }
        PathQuad {
            controlX: attachedOutline.rightEdge
            controlY: attachedOutline.bottomEdge
            x: attachedOutline.rightEdge
            y: attachedOutline.bottomEdge - attachedOutline.corner
        }
        PathLine {
            x: attachedOutline.rightEdge
            y: attachedOutline.joinY + (attachedOutline.joinsRightCorner ? 0 : attachedOutline.curveDepth)
        }
        PathQuad {
            controlX: attachedOutline.rightEdge
            controlY: attachedOutline.joinY
            x: attachedOutline.joinsRightCorner ? attachedOutline.rightEdge : attachedOutline.width
            y: attachedOutline.joinY
        }
    }
}
