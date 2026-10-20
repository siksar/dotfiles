// Yuvarlak simge düğmesi (araç çubukları, satır eylemleri).
import QtQuick

Rectangle {
    id: ib
    property string icon: ""
    property string tip: ""
    property real size: 32
    property color tint: Theme.dim
    property bool active: false
    signal clicked()
    width: size; height: size; radius: size / 2
    color: ib.active ? Theme.alpha(Theme.accent, 0.16) : area.containsMouse ? Theme.hover : "transparent"
    Behavior on color { ColorAnimation { duration: Theme.quick } }
    Icon {
        anchors.centerIn: parent
        text: ib.icon
        size: Math.round(ib.size * 0.56)
        color: ib.active ? Theme.accent : area.containsMouse ? Theme.ink : ib.tint
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ib.clicked()
    }
    Tip { show: area.containsMouse && ib.tip !== ""; text: ib.tip }
}
