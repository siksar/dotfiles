// Şema alanının satırı: etiket + açıklama + durum rozetleri solda, denetim sağda (geniş
// denetimler altta). Koşullu alanlar (requires) yumuşakça kapanıp açılır.
import QtQuick

Item {
    id: row
    required property string key
    property bool last: false
    readonly property var f: Backend.field(row.key)
    readonly property var val: Backend.value(row.key)
    readonly property bool shown: Backend.visible(row.key)
    readonly property bool wide: f !== null && ["modules", "list", "wallpaper", "binds", "rules", "packages"].indexOf(f.type) >= 0
    readonly property bool changed: !Backend.isDefault(row.key)
    readonly property bool pend: Backend.isPending(row.key)
    property bool flash: false

    width: parent ? parent.width : 600
    height: row.shown ? body.implicitHeight : 0
    opacity: row.shown ? 1 : 0
    clip: true
    Behavior on height { NumberAnimation { duration: Theme.med; easing.type: Theme.easeMove } }
    Behavior on opacity { NumberAnimation { duration: Theme.med } }

    function edit(v, final) { Backend.set(row.key, v, final === undefined ? true : final); }

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: row.flash ? Theme.alpha(Theme.accent, 0.12) : hover.hovered ? Theme.alpha(Theme.ink, 0.025) : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.slow } }
    }
    HoverHandler { id: hover }
    Timer { id: flashOff; interval: 1400; onTriggered: row.flash = false }
    function pulse() { row.flash = true; flashOff.restart(); }

    Column {
        id: body
        width: parent.width
        topPadding: 14
        bottomPadding: 14
        spacing: 12

        Item {
            width: parent.width
            height: Math.max(labelCol.implicitHeight, row.wide ? 0 : ctl.implicitHeight)

            Column {
                id: labelCol
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: row.wide ? parent.right : ctl.left
                anchors.rightMargin: 24
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Row {
                    spacing: 8
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: row.changed ? 6 : 0; height: 6; radius: 3
                        color: Theme.accent
                        Behavior on width { NumberAnimation { duration: Theme.med } }
                    }
                    Txt { text: row.f ? row.f.label : row.key; size: 14; anchors.verticalCenter: parent.verticalCenter }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.pend
                        kind: row.f && row.f.live && !Backend.bootstrap ? "accent" : "warn"
                        icon: row.f && row.f.live && !Backend.bootstrap ? "bolt" : "construction"
                        text: row.f && row.f.live && !Backend.bootstrap ? "canlı · inşada kalıcı" : "inşa gerekli"
                    }
                    IconBtn {
                        anchors.verticalCenter: parent.verticalCenter
                        size: 24
                        icon: "restart_alt"
                        tip: "Varsayılana dön"
                        visible: row.changed
                        opacity: hover.hovered ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.quick } }
                        onClicked: Backend.reset(row.key)
                    }
                }
                Txt {
                    visible: !!(row.f && row.f.help)
                    width: parent.width
                    text: row.f && row.f.help ? row.f.help : ""
                    size: 12
                    color: Theme.dim
                    wrapMode: Text.WordWrap
                    lineHeight: 1.15
                }
            }

            Loader {
                id: ctl
                visible: !row.wide
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: !row.f || row.wide ? null
                    : row.f.type === "bool" ? boolC
                    : (row.f.type === "int" || row.f.type === "float") ? numC
                    : row.f.type === "enum" ? (row.compactEnum ? segC : ddC)
                    : row.f.type === "color" ? colorC
                    : row.f.type === "time" ? timeC
                    : row.f.type === "monitorMode" ? monC
                    : textC
            }
        }

        Loader {
            visible: row.wide
            active: row.wide
            x: 14
            width: parent.width - 28
            sourceComponent: !row.f ? null
                : row.f.type === "modules" ? modC
                : row.f.type === "list" ? listC
                : row.f.type === "wallpaper" ? wallC
                : linkC
        }
    }

    readonly property bool compactEnum: {
        if (!f || !f.options || f.options.length > 4) return false;
        var n = 0;
        for (var i = 0; i < f.options.length; i++) n += String(f.options[i].label !== undefined ? f.options[i].label : f.options[i].value).length;
        return n <= 34 && !f.options.some(function (o) { return o.swatch; });
    }

    Component { id: boolC; Toggle { checked: !!row.val; onToggled: v => row.edit(v) } }
    Component {
        id: numC
        KSlider {
            width: Math.min(380, row.width * 0.42)
            from: row.f.min !== undefined ? row.f.min : 0
            to: row.f.max !== undefined ? row.f.max : 100
            integer: row.f.type === "int"
            step: row.f.step !== undefined ? row.f.step : (row.f.type === "int" ? 1 : 0.01)
            unit: row.f.unit || ""
            value: Number(row.val)
            onMoved: (v, final) => row.edit(v, final)
        }
    }
    Component { id: segC; Segmented { options: row.f.options; current: row.val; onPicked: v => row.edit(v) } }
    Component { id: ddC; Dropdown { width: Math.min(300, row.width * 0.4); options: row.f.options; current: row.val; onPicked: v => row.edit(v) } }
    Component {
        id: colorC
        ColorField {
            value: String(row.val)
            alpha: !!row.f.alpha
            extraPresets: row.f.presets || []
            onPicked: (hex, final) => row.edit(hex, final)
        }
    }
    Component { id: timeC; TimeBox { value: String(row.val); onChanged2: v => row.edit(v) } }
    Component { id: textC; TextBox { width: Math.min(360, row.width * 0.42); text: String(row.val); placeholder: row.f.placeholder || ""; onCommitted: t => row.edit(t) } }
    Component { id: monC; MonitorModeField { width: Math.min(300, row.width * 0.4); current: String(row.val); onPicked: v => row.edit(v) } }
    Component { id: modC; ModulesEditor { options: row.f.options; current: row.val || []; onEdited: v => row.edit(v) } }
    Component { id: listC; ListEditor { items: row.val || []; placeholder: row.f.placeholder || "Yeni öğe"; onEdited: v => row.edit(v) } }
    Component { id: wallC; WallpaperPicker { current: String(row.val); onPicked: v => row.edit(v) } }
    Component {
        id: linkC
        Txt { text: "Bu değer kendi sayfasında düzenlenir."; color: Theme.dim; size: 12 }
    }
}
