// Saat: SS ve DD ayrı; tekerlek ve oklarla adımlanır (dakika 5'er).
import QtQuick

Row {
    id: tm
    property string value: "00:00"
    signal changed2(string v)
    spacing: 4
    readonly property int hh: parseInt(tm.value.split(":")[0]) || 0
    readonly property int mm: parseInt(tm.value.split(":")[1]) || 0
    function pad(n) { return (n < 10 ? "0" : "") + n; }
    function emit(h, m) { h = (h + 24) % 24; m = (m + 60) % 60; tm.changed2(tm.pad(h) + ":" + tm.pad(m)); }
    component Part: Rectangle {
        id: part
        property int v: 0
        property int stepBy: 1
        signal bump(int d)
        width: 52; height: 36; radius: 10
        color: hv.hovered ? Theme.surface2 : Theme.sunken
        border.width: 1; border.color: Theme.hairline
        HoverHandler { id: hv }
        MouseArea {
            anchors.fill: parent
            onWheel: w => part.bump(w.angleDelta.y > 0 ? part.stepBy : -part.stepBy)
        }
        Txt { anchors.centerIn: parent; text: tm.pad(part.v); size: 15; strong: true; font.features: { "tnum": 1 } }
        Column {
            anchors.right: parent.right; anchors.rightMargin: 2
            anchors.verticalCenter: parent.verticalCenter
            opacity: hv.hovered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.quick } }
            Icon { text: "keyboard_arrow_up"; size: 14; color: Theme.dim; MouseArea { anchors.fill: parent; onClicked: part.bump(part.stepBy) } }
            Icon { text: "keyboard_arrow_down"; size: 14; color: Theme.dim; MouseArea { anchors.fill: parent; onClicked: part.bump(-part.stepBy) } }
        }
    }
    Part { v: tm.hh; onBump: d => tm.emit(tm.hh + d, tm.mm) }
    Txt { text: ":"; size: 16; strong: true; anchors.verticalCenter: parent.verticalCenter; color: Theme.dim }
    Part { v: tm.mm; stepBy: 5; onBump: d => tm.emit(tm.hh, tm.mm + d) }
}
