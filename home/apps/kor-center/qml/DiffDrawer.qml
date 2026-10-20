// Bekleyen değişiklikler: etkin nesildeki değer → yeni değer; satır başına geri al.
import QtQuick

Item {
    id: dd
    property bool open: false
    anchors.fill: parent
    visible: open || panel.x < dd.width - 1
    z: 50

    function show(v) {
        if (v === undefined || v === null) return "—";
        if (typeof v === "boolean") return v ? "açık" : "kapalı";
        if (Array.isArray(v)) return v.length === 0 ? "boş" : (typeof v[0] === "object" ? v.length + " öğe" : v.join(", "));
        if (typeof v === "object") return JSON.stringify(v);
        return String(v);
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, dd.open ? 0.35 : 0)
        Behavior on color { ColorAnimation { duration: Theme.slow } }
        MouseArea { anchors.fill: parent; enabled: dd.open; onClicked: dd.open = false }
    }
    Rectangle {
        id: panel
        width: Math.min(520, dd.width * 0.5)
        height: dd.height
        x: dd.open ? dd.width - width : dd.width
        Behavior on x { NumberAnimation { duration: Theme.slow; easing.type: Theme.easeIn } }
        color: Theme.surface
        border.width: 1; border.color: Theme.hairline
        MouseArea { anchors.fill: parent }
        Column {
            id: head
            x: 24; y: 24
            width: panel.width - 48
            spacing: 6
            Row {
                spacing: 10
                Icon { text: "difference"; color: Theme.accent; size: 22; anchors.verticalCenter: parent.verticalCenter }
                Txt { text: "Bekleyen değişiklikler"; size: 18; strong: true; anchors.verticalCenter: parent.verticalCenter }
            }
            Txt { text: "Etkin nesil → kaydedilen değer. Kalıcı olması için inşa et ve uygula."; size: 12; color: Theme.dim; width: parent.width; wrapMode: Text.WordWrap }
        }
        IconBtn { anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 18; icon: "close"; onClicked: dd.open = false }
        Flickable {
            x: 16
            y: head.y + head.height + 18
            width: panel.width - 32
            height: panel.height - y - 84
            contentHeight: list.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: list
                width: parent.width
                spacing: 6
                Txt { visible: Backend.pending.length === 0; text: "Bekleyen değişiklik yok — sistem ayarlarla aynı."; color: Theme.dim; topPadding: 20; x: 8 }
                Repeater {
                    model: Backend.pending
                    Rectangle {
                        id: pr
                        required property string modelData
                        readonly property var f: Backend.field(pr.modelData)
                        width: list.width
                        height: prCol.implicitHeight + 20
                        radius: 12
                        color: ph.hovered ? Theme.surface2 : Theme.sunken
                        HoverHandler { id: ph }
                        Column {
                            id: prCol
                            x: 12; y: 10
                            width: parent.width - 64
                            spacing: 4
                            Row {
                                spacing: 8
                                Txt { text: pr.f ? pr.f.label : pr.modelData; strong: true }
                                Chip { text: pr.f && pr.f.live ? "canlı" : "inşa"; kind: pr.f && pr.f.live ? "accent" : "warn" }
                            }
                            Txt { text: pr.f ? (Backend.pages.filter(function (p) { return p.id === pr.f.page; })[0] || { title: "" }).title + " · " + pr.f.group : ""; size: 11; color: Theme.faint }
                            Row {
                                spacing: 6
                                width: parent.width
                                Txt { text: dd.show(Backend.built[pr.modelData]); size: 12; color: Theme.dim; font.strikeout: true; elide: Text.ElideRight; width: Math.min(implicitWidth, (parent.width - 30) / 2) }
                                Icon { text: "arrow_forward"; size: 14; color: Theme.faint }
                                Txt { text: dd.show(Backend.value(pr.modelData)); size: 12; color: Theme.accent; elide: Text.ElideRight; width: Math.min(implicitWidth, (parent.width - 30) / 2) }
                            }
                        }
                        IconBtn { anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; icon: "undo"; tip: "Etkin değere dön"; onClicked: Backend.revert(pr.modelData) }
                    }
                }
            }
        }
        Row {
            anchors.bottom: parent.bottom; anchors.bottomMargin: 20
            anchors.right: parent.right; anchors.rightMargin: 20
            spacing: 8
            Btn { kind: "ghost"; icon: "undo"; text: "Hepsini geri al"; enabled: Backend.pending.length > 0; onClicked: Backend.revertAll() }
            Btn { kind: "primary"; icon: "rocket_launch"; text: "İnşa et ve uygula"; enabled: Backend.pending.length > 0 && !Backend.running; onClicked: { dd.open = false; Backend.startOp("switch"); dd.goBuild(); } }
        }
    }
    signal goBuild()
}
