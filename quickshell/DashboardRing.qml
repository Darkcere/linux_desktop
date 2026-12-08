import QtQuick
import QtQuick.Shapes

Shape {
    id: ring
    required property real progress
    required property real lineWidth
    required property real inset

    readonly property real radius: Math.max(0, Math.min(width, height) / 2 - inset)
    readonly property real sweep: Math.max(0, Math.min(360, progress * 270))
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: "transparent"
        strokeColor: Colors.border
        strokeWidth: ring.lineWidth
        capStyle: ShapePath.RoundCap
        PathAngleArc {
            centerX: ring.width / 2
            centerY: ring.height / 2
            radiusX: ring.radius
            radiusY: ring.radius
            startAngle: 135
            sweepAngle: 270
        }
    }

    ShapePath {
        fillColor: "transparent"
        strokeColor: ring.sweep > 0 ? Colors.workspaceactive : "transparent"
        strokeWidth: ring.lineWidth
        capStyle: ShapePath.RoundCap
        PathAngleArc {
            centerX: ring.width / 2
            centerY: ring.height / 2
            radiusX: ring.radius
            radiusY: ring.radius
            startAngle: 135
            sweepAngle: ring.sweep
        }
    }
}
