// Renk: örnek kare + hex kutusu; kareye tık → ton çubuğu + doygunluk/parlaklık karesi + hazır renkler.
// alpha: #rrggbbaa (cam tonu gibi). picked(hex, final).
import QtQuick

Item {
    id: cf
    property string value: "#d9823f"
    property bool alpha: false
    // Şemadaki "presets" yoksa Kor paletinin renkleri.
    property var extraPresets: []
    readonly property var presets: cf.extraPresets.length ? cf.extraPresets
        : ["#d9823f", "#7a4319", "#c8553d", "#d9a441", "#8f9e5e", "#76a69c", "#7493a8", "#b4778d", "#efe4d6", "#3a3029"]
    signal picked(string hex, bool final)
    implicitWidth: 260
    implicitHeight: 36

    function toColor(h) {
        h = String(h || "#000000").replace("#", "");
        if (h.length === 8) return Qt.rgba(parseInt(h.substr(0, 2), 16) / 255, parseInt(h.substr(2, 2), 16) / 255, parseInt(h.substr(4, 2), 16) / 255, parseInt(h.substr(6, 2), 16) / 255);
        return "#" + h;
    }
    function hex2(n) { var s = Math.round(Math.max(0, Math.min(1, n)) * 255).toString(16); return s.length < 2 ? "0" + s : s; }
    function fromColor(c, a) { return "#" + hex2(c.r) + hex2(c.g) + hex2(c.b) + (cf.alpha ? hex2(a) : ""); }
    readonly property color col: cf.toColor(cf.value)
    property bool open: false
    property point at: Qt.point(0, 0)
    onOpenChanged: if (open) cf.at = cf.mapToItem(host, 0, 0)
    FrameAnimation {
        running: cf.open
        onTriggered: { var p = cf.mapToItem(host, 0, 0); if (Math.abs(p.x - cf.at.x) + Math.abs(p.y - cf.at.y) > 1) cf.open = false; }
    }
    // düzenleme durumu
    property real hh: 0
    property real ss: 0
    property real vv: 0
    property real aa: 1
    function load() { var c = cf.col; cf.hh = Math.max(0, c.hsvHue); cf.ss = c.hsvSaturation; cf.vv = c.hsvValue; cf.aa = c.a; }
    function emitHsv(final) { cf.picked(cf.fromColor(Qt.hsva(cf.hh, cf.ss, cf.vv, 1), cf.aa), final); }

    Row {
        spacing: 8
        anchors.verticalCenter: parent.verticalCenter
        Rectangle {
            id: sw
            width: 36; height: 36; radius: 10
            color: Theme.sunken
            border.width: 1; border.color: cf.open ? Theme.accent : Theme.hairline
            Rectangle { anchors.fill: parent; anchors.margins: 5; radius: 6; color: cf.col }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { cf.load(); cf.open = !cf.open; } }
        }
        TextBox {
            width: cf.alpha ? 128 : 110
            mono: true
            text: cf.value
            onCommitted: t => {
                var v = t.trim(); if (v[0] !== "#") v = "#" + v;
                if (/^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(v)) cf.picked(v.toLowerCase(), true);
            }
        }
    }

    Item {
        id: host
        parent: cf.Window.contentItem
        anchors.fill: parent
        visible: cf.open || pop.opacity > 0.01
        z: 1000
        MouseArea { anchors.fill: parent; onClicked: cf.open = false }
        Rectangle {
            id: pop
            readonly property point pos: cf.at
            readonly property bool up: pos.y + cf.height + height + 12 > host.height
            x: Math.min(pos.x, host.width - width - 12)
            y: up ? pos.y - height - 6 : pos.y + cf.height + 6
            width: 280
            height: popCol.implicitHeight + 28
            radius: 14
            color: Theme.surface2
            border.width: 1; border.color: Theme.hairline
            opacity: cf.open ? 1 : 0
            scale: cf.open ? 1 : 0.96
            transformOrigin: up ? Item.Bottom : Item.Top
            Behavior on opacity { NumberAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
            Behavior on scale { NumberAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
            MouseArea { anchors.fill: parent }   // içine tık kapatmasın
            Column {
                id: popCol
                x: 14; y: 14
                width: pop.width - 28
                spacing: 12
                // doygunluk × parlaklık
                Rectangle {
                    id: sv
                    width: parent.width; height: 150; radius: 8
                    color: Qt.hsva(cf.hh, 1, 1, 1)
                    Rectangle { anchors.fill: parent; radius: 8; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "white" } GradientStop { position: 1; color: "transparent" } } }
                    Rectangle { anchors.fill: parent; radius: 8; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: "black" } } }
                    Rectangle {
                        x: cf.ss * sv.width - 8; y: (1 - cf.vv) * sv.height - 8
                        width: 16; height: 16; radius: 8
                        color: "transparent"; border.width: 2; border.color: "white"
                    }
                    MouseArea {
                        anchors.fill: parent
                        preventStealing: true
                        function at(e, final) { cf.ss = Math.max(0, Math.min(1, e.x / sv.width)); cf.vv = 1 - Math.max(0, Math.min(1, e.y / sv.height)); cf.emitHsv(final); }
                        onPressed: e => at(e, false)
                        onPositionChanged: e => { if (pressed) at(e, false); }
                        onReleased: e => at(e, true)
                    }
                }
                // ton
                Rectangle {
                    id: hue
                    width: parent.width; height: 14; radius: 7
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#ff0000" } GradientStop { position: 0.167; color: "#ffff00" }
                        GradientStop { position: 0.333; color: "#00ff00" } GradientStop { position: 0.5; color: "#00ffff" }
                        GradientStop { position: 0.667; color: "#0000ff" } GradientStop { position: 0.833; color: "#ff00ff" }
                        GradientStop { position: 1.0; color: "#ff0000" }
                    }
                    Rectangle { x: cf.hh * hue.width - 8; y: -2; width: 16; height: 18; radius: 8; color: "transparent"; border.width: 2; border.color: "white" }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -6
                        preventStealing: true
                        function at(e, final) { cf.hh = Math.max(0, Math.min(0.999, (e.x - 6) / hue.width)); cf.emitHsv(final); }
                        onPressed: e => at(e, false)
                        onPositionChanged: e => { if (pressed) at(e, false); }
                        onReleased: e => at(e, true)
                    }
                }
                // saydamlık (yalnız alpha)
                KSlider {
                    visible: cf.alpha
                    width: parent.width
                    from: 0; to: 1; step: 0.01
                    value: cf.aa
                    onMoved: (v, final) => { cf.aa = v; cf.emitHsv(final); }
                }
                // hazır renkler
                Flow {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: cf.presets
                        Rectangle {
                            required property string modelData
                            width: 22; height: 22; radius: 11
                            color: modelData
                            border.width: cf.value.slice(0, 7).toLowerCase() === modelData.toLowerCase() ? 2 : 1
                            border.color: cf.value.slice(0, 7).toLowerCase() === modelData.toLowerCase() ? Theme.ink : Theme.hairline
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { cf.picked(modelData.toLowerCase() + (cf.alpha ? cf.hex2(cf.aa) : ""), true); cf.load(); }
                            }
                        }
                    }
                }
            }
        }
    }
}
