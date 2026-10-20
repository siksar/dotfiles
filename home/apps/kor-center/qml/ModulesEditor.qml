// Sıralı bölüm listesi (bar bölümleri, güç menüsü): etkinler üstte, tutamaktan sürükle-sırala;
// kapalılar altta, + ile eklenir. Sıra değişince komşular yumuşakça kayar.
import QtQuick

Column {
    id: me
    property var options: []      // [{ value, label, icon }]
    property var current: []
    signal edited(var list)
    spacing: 10

    readonly property int rowH: 44
    function meta(v) { for (var i = 0; i < me.options.length; i++) if (me.options[i].value === v) return me.options[i]; return { value: v, label: v, icon: "widgets" }; }
    property bool dragging: false
    onCurrentChanged: if (!me.dragging) me.sync()
    Component.onCompleted: me.sync()
    function sync() {
        lm.clear();
        (me.current || []).forEach(function (v) { lm.append({ v: v }); });
    }
    function listNow() { var out = []; for (var i = 0; i < lm.count; i++) out.push(lm.get(i).v); return out; }
    readonly property var off: me.options.filter(function (o) { return (me.current || []).indexOf(o.value) < 0; })

    ListModel { id: lm }

    Rectangle {
        width: parent.width
        height: Math.max(1, lm.count) * me.rowH + 12
        radius: 12
        color: Theme.sunken
        border.width: 1; border.color: Theme.hairline
        Txt { visible: lm.count === 0; anchors.centerIn: parent; text: "Hiç bölüm yok"; color: Theme.faint }
        ListView {
            id: view
            x: 6; y: 6
            width: parent.width - 12
            height: lm.count * me.rowH
            model: lm
            interactive: false
            spacing: 4 // satır 40 + 4 = rowH: sürükleme hedefi (floor(y / rowH)) satırlarla hizalı
            moveDisplaced: Transition { NumberAnimation { properties: "y"; duration: Theme.med; easing.type: Theme.easeMove } }
            displaced: Transition { NumberAnimation { properties: "y"; duration: Theme.med; easing.type: Theme.easeMove } }
            delegate: Rectangle {
                id: it
                required property string v
                required property int index
                readonly property var m: me.meta(it.v)
                width: view.width; height: me.rowH - 4
                radius: 9
                color: handle.pressed ? Theme.surface3 : ia.hovered ? Theme.surface2 : "transparent"
                z: handle.pressed ? 10 : 1
                scale: handle.pressed ? 1.015 : 1
                Behavior on color { ColorAnimation { duration: Theme.quick } }
                Behavior on scale { NumberAnimation { duration: Theme.quick } }
                HoverHandler { id: ia }
                Row {
                    anchors.left: parent.left; anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "drag_indicator"; size: 18; color: handle.containsMouse || handle.pressed ? Theme.ink : Theme.faint
                        MouseArea {
                            id: handle
                            anchors.fill: parent; anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            preventStealing: true
                            onPressed: me.dragging = true
                            onPositionChanged: m => {
                                if (!pressed) return;
                                var p = mapToItem(view, m.x, m.y);
                                var to = Math.max(0, Math.min(lm.count - 1, Math.floor(p.y / me.rowH)));
                                if (to !== it.index) lm.move(it.index, to, 1);
                            }
                            onReleased: { me.dragging = false; me.edited(me.listNow()); }
                        }
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28; height: 28; radius: 8
                        color: Theme.alpha(Theme.accent, 0.14)
                        Icon { anchors.centerIn: parent; text: it.m.icon || "widgets"; size: 16; color: Theme.accent }
                    }
                    Txt { anchors.verticalCenter: parent.verticalCenter; text: it.m.label || it.v }
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    opacity: ia.hovered ? 1 : 0.0
                    Behavior on opacity { NumberAnimation { duration: Theme.quick } }
                    IconBtn { size: 28; icon: "arrow_upward"; tip: "Yukarı"; visible: it.index > 0; onClicked: { lm.move(it.index, it.index - 1, 1); me.edited(me.listNow()); } }
                    IconBtn { size: 28; icon: "arrow_downward"; tip: "Aşağı"; visible: it.index < lm.count - 1; onClicked: { lm.move(it.index, it.index + 1, 1); me.edited(me.listNow()); } }
                    IconBtn { size: 28; icon: "visibility_off"; tip: "Gizle"; onClicked: { lm.remove(it.index, 1); me.edited(me.listNow()); } }
                }
            }
        }
    }

    Flow {
        width: parent.width
        spacing: 8
        visible: me.off.length > 0
        Txt { text: "Ekle:"; color: Theme.dim; size: 12; height: 30; verticalAlignment: Text.AlignVCenter }
        Repeater {
            model: me.off
            Rectangle {
                id: addc
                required property var modelData
                height: 30; radius: 15
                width: addRow.implicitWidth + 20
                color: aa.containsMouse ? Theme.alpha(Theme.accent, 0.16) : Theme.surface2
                Behavior on color { ColorAnimation { duration: Theme.quick } }
                Row {
                    id: addRow
                    anchors.centerIn: parent
                    spacing: 6
                    Icon { text: "add"; size: 15; color: aa.containsMouse ? Theme.accent : Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                    Icon { text: addc.modelData.icon || "widgets"; size: 15; color: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                    Txt { text: addc.modelData.label; size: 12; anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea { id: aa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: me.edited(me.listNow().concat([addc.modelData.value])) }
            }
        }
    }
}
