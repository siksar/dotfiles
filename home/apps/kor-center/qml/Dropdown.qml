// Açılır liste: seçenekler kartın altında süzülerek açılır; renk örneği (swatch) gösterebilir.
import QtQuick

Item {
    id: dd
    property var options: []      // [{ value, label, swatch? }]
    property var current
    property string placeholder: "Seç…"
    signal picked(var value)
    implicitWidth: 240
    implicitHeight: 36

    function eq(a, c) { return typeof a === "number" && typeof c === "number" ? Math.abs(a - c) < 1e-6 : a === c; }
    readonly property var cur: {
        for (var i = 0; i < dd.options.length; i++) if (dd.eq(dd.options[i].value, dd.current)) return dd.options[i];
        return null;
    }
    function lbl(o) { return o ? (o.label !== undefined ? o.label : String(o.value)) : dd.placeholder; }
    property bool open: false
    // Konum açılış anında ölçülür: mapToItem bağlamaya duyarlı değil, sayfa kaydıkça eskir.
    property point at: Qt.point(0, 0)
    onOpenChanged: if (open) dd.at = dd.mapToItem(popupHost, 0, 0)
    // Bağlı olduğu alan kayarsa (sayfa kaydırma) liste asılı kalmasın: kapan.
    FrameAnimation {
        running: dd.open
        onTriggered: { var p = dd.mapToItem(popupHost, 0, 0); if (Math.abs(p.x - dd.at.x) + Math.abs(p.y - dd.at.y) > 1) dd.open = false; }
    }

    Rectangle {
        id: head
        anchors.fill: parent
        radius: 10
        color: dd.open ? Theme.surface3 : ha.containsMouse ? Theme.surface2 : Theme.sunken
        border.width: 1
        border.color: dd.open ? Theme.alpha(Theme.accent, 0.6) : Theme.hairline
        Behavior on color { ColorAnimation { duration: Theme.quick } }
        Row {
            anchors.left: parent.left; anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Swatch { visible: !!(dd.cur && dd.cur.swatch); colors: dd.cur && dd.cur.swatch ? dd.cur.swatch : []; anchors.verticalCenter: parent.verticalCenter }
            Txt { text: dd.lbl(dd.cur); size: 13; elide: Text.ElideRight; width: Math.min(implicitWidth, dd.width - 60); anchors.verticalCenter: parent.verticalCenter }
        }
        Icon {
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: "expand_more"; size: 18; color: Theme.dim
            rotation: dd.open ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: Theme.med; easing.type: Theme.easeMove } }
        }
        MouseArea { id: ha; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: dd.open = !dd.open }
    }

    // liste: üst katmanda (Overlay'e taşınır), dışına tık kapatır
    Item {
        id: popupHost
        parent: dd.Window.contentItem
        visible: dd.open || list.opacity > 0.01
        anchors.fill: parent
        z: 1000
        MouseArea { anchors.fill: parent; onClicked: dd.open = false }
        Rectangle {
            id: list
            readonly property point pos: dd.at
            readonly property bool up: pos.y + dd.height + height + 12 > popupHost.height
            x: Math.min(pos.x, popupHost.width - width - 12)
            y: up ? pos.y - height - 6 : pos.y + dd.height + 6
            width: Math.max(dd.width, 200)
            height: Math.min(col.implicitHeight + 12, 360)
            radius: 12
            color: Theme.surface2
            border.width: 1; border.color: Theme.hairline
            opacity: dd.open ? 1 : 0
            scale: dd.open ? 1 : 0.96
            transformOrigin: up ? Item.Bottom : Item.Top
            Behavior on opacity { NumberAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
            Behavior on scale { NumberAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
            clip: true
            Flickable {
                anchors.fill: parent; anchors.margins: 6
                contentHeight: col.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: col
                    width: parent.width
                    spacing: 2
                    Repeater {
                        model: dd.options
                        Rectangle {
                            id: row
                            required property var modelData
                            readonly property bool on: dd.eq(row.modelData.value, dd.current)
                            width: col.width; height: 34; radius: 8
                            color: row.on ? Theme.alpha(Theme.accent, 0.16) : ra.containsMouse ? Theme.hover : "transparent"
                            Row {
                                anchors.left: parent.left; anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8
                                Swatch { visible: !!row.modelData.swatch; colors: row.modelData.swatch || []; anchors.verticalCenter: parent.verticalCenter }
                                Txt { text: dd.lbl(row.modelData); color: row.on ? Theme.accent : Theme.ink; anchors.verticalCenter: parent.verticalCenter }
                            }
                            Icon { visible: row.on; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: "check"; size: 16; color: Theme.accent }
                            MouseArea { id: ra; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { dd.open = false; dd.picked(row.modelData.value); } }
                        }
                    }
                }
            }
        }
    }
}
