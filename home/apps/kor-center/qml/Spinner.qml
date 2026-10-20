// Dönen yay: iş sürerken.
import QtQuick
import QtQuick.Shapes

Item {
    id: sp
    property real size: 18
    property color color: Theme.accent
    width: size; height: size
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: sp.color; strokeWidth: Math.max(2, sp.size / 8); fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: sp.size / 2; centerY: sp.size / 2; radiusX: sp.size / 2 - 2; radiusY: sp.size / 2 - 2; startAngle: 0; sweepAngle: 270 }
        }
        RotationAnimation on rotation { running: sp.visible; loops: Animation.Infinite; from: 0; to: 360; duration: 900 }
    }
}
