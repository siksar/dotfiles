// Ses / parlaklık satırı: simge düğmesi, sürüklenebilir iz, yüzde. Sürükleme
// sırasında iz kalınlaşır ve topuz büyür (Kairos'un ilerleme çubuğu gibi);
// tekerlek %5 adımlar.

import QtQuick
import shell.services as R
import shell.barkit as Pill

Item {
    id: row

    property string icon: ""
    property real value: 0
    property bool dim: false
    property color ink: "#ffffff"
    property color accent: "#7fd4d4"
    property string label: Math.round(row.value * 100) + "%"

    signal moved(real v)
    signal iconClicked()
    signal iconRightClicked()

    property bool dragging: false
    property real dragValue: 0
    readonly property real shown: row.dragging ? row.dragValue : row.value

    height: 40

    Rectangle {
        id: btn
        anchors.verticalCenter: parent.verticalCenter
        width: 34
        height: 34
        radius: 17
        color: Qt.rgba(row.ink.r, row.ink.g, row.ink.b, btnHover.hovered ? 0.14 : 0.07)
        Pill.MaterialIcon {
            anchors.centerIn: parent
            text: row.icon
            color: row.ink
            opacity: row.dim ? 0.45 : 0.9
            font.pixelSize: 18
        }
        HoverHandler { id: btnHover }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: e => e.button === Qt.RightButton ? row.iconRightClicked() : row.iconClicked()
        }
    }

    Item {
        id: bar
        anchors.left: btn.right
        anchors.leftMargin: 14
        anchors.right: pct.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        height: 24

        Rectangle {
            id: track
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: row.dragging ? 8 : 6
            radius: height / 2
            color: Qt.rgba(row.ink.r, row.ink.g, row.ink.b, 0.18)
            Behavior on height {
                enabled: !R.Motion.reduce
                NumberAnimation { duration: R.Motion.fast; easing.type: R.Motion.easeStandard }
            }
            Rectangle {
                id: fill
                width: Math.max(track.height, track.width * row.shown)
                height: parent.height
                radius: parent.radius
                color: row.dim ? Qt.rgba(row.ink.r, row.ink.g, row.ink.b, 0.4) : row.accent
                Behavior on width {
                    enabled: !row.dragging && !R.Motion.reduce
                    NumberAnimation { duration: R.Motion.standard; easing.type: R.Motion.easeStandard }
                }
            }
            Rectangle {
                width: 14
                height: 14
                radius: 7
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(-4, Math.min(track.width - 10, fill.width - 7))
                color: fill.color
                border.width: 2
                border.color: R.Theme.shadow
                scale: row.dragging ? 1.3 : 1
                Behavior on scale {
                    enabled: !R.Motion.reduce
                    NumberAnimation { duration: R.Motion.fast; easing.type: R.Motion.easeStandard }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.topMargin: -6
            anchors.bottomMargin: -6
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            function at(x) { return Math.max(0, Math.min(1, x / bar.width)); }
            onPressed: m => { row.dragging = true; row.dragValue = at(m.x); row.moved(row.dragValue); }
            onPositionChanged: m => { if (row.dragging) { row.dragValue = at(m.x); row.moved(row.dragValue); } }
            onReleased: row.dragging = false
            onCanceled: row.dragging = false
            onWheel: w => row.moved(Math.max(0, Math.min(1, row.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
    }

    Text {
        id: pct
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 40
        horizontalAlignment: Text.AlignRight
        text: row.label
        color: Qt.rgba(row.ink.r, row.ink.g, row.ink.b, 0.75)
        font.family: R.Theme.mono
        font.pixelSize: 12
    }
}
