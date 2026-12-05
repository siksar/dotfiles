// Kaydırıcı: turuncu iz, sürüklenir/tekerlekle adımlanır; değer etiketine tık → elle yaz
// (Enter, dışarı tık ya da odak kaybı uygular; Esc iptal).
// moved(v, final): sürüklerken final=false, bırakınca/tekerlek/yazınca true.
import QtQuick

Item {
    id: sl
    property real from: 0
    property real to: 1
    property real step: 0.01
    property real value: 0
    property string unit: ""
    property bool integer: false
    signal moved(real v, bool final)

    implicitWidth: 300
    implicitHeight: 32

    readonly property int decimals: sl.integer ? 0 : (sl.step >= 1 ? 0 : sl.step >= 0.1 ? 1 : sl.step >= 0.01 ? 2 : 3)
    function snap(v) {
        var s = Math.round((v - sl.from) / sl.step) * sl.step + sl.from;
        s = Math.max(sl.from, Math.min(sl.to, s));
        return sl.integer ? Math.round(s) : Number(s.toFixed(sl.decimals));
    }
    readonly property real frac: sl.to > sl.from ? (Math.max(sl.from, Math.min(sl.to, sl.value)) - sl.from) / (sl.to - sl.from) : 0
    function fmt(v) { return Number(v).toFixed(sl.decimals).replace(".", ","); }

    Item {
        id: track
        anchors.left: parent.left
        anchors.right: valueBox.left
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        height: 22
        Rectangle {
            id: rail
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width; height: 6; radius: 3
            color: Theme.line
            Rectangle {
                width: Math.max(rail.height, rail.width * sl.frac)
                height: parent.height; radius: 3
                color: Theme.accent
                Behavior on width { enabled: !drag.pressed; NumberAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
            }
        }
        Rectangle {
            id: knob
            width: 18; height: 18; radius: 9
            anchors.verticalCenter: parent.verticalCenter
            x: (track.width - width) * sl.frac
            color: Theme.ink
            border.width: drag.pressed || drag.containsMouse ? 4 : 0
            border.color: Theme.alpha(Theme.accent, 0.45)
            scale: drag.pressed ? 1.12 : 1
            Behavior on x { enabled: !drag.pressed; NumberAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
            Behavior on scale { NumberAnimation { duration: 140 } }
            Behavior on border.width { NumberAnimation { duration: Theme.quick } }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            anchors.topMargin: -6; anchors.bottomMargin: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            property real last: NaN
            function at(x) { return sl.snap(sl.from + Math.max(0, Math.min(1, x / track.width)) * (sl.to - sl.from)); }
            onPressed: e => { var v = at(e.x); last = v; sl.moved(v, false); }
            onPositionChanged: e => { if (!pressed) return; var v = at(e.x); if (v !== last) { last = v; sl.moved(v, false); } }
            onReleased: e => { sl.moved(at(e.x), true); last = NaN; }
            onWheel: w => { sl.moved(sl.snap(sl.value + (w.angleDelta.y > 0 ? sl.step : -sl.step)), true); }
        }
    }

    // Düzenleme oturumu: kutu odak alınca açılır; uygulama ya da iptalle kapanır. Enter,
    // dışarı tık ve odak kaybı aynı yoldan geçer, oturum bir kez uygulanır (TextBox'taki
    // `sent` kalıbının karşılığı); Esc oturumu uygulamadan kapatır.
    property bool editing: false
    function commitEdit() {
        if (!sl.editing) return;
        sl.editing = false;
        var v = parseFloat(input.text.replace(",", "."));
        if (!isNaN(v)) sl.moved(sl.snap(v), true);
    }

    // Düzenleme açıkken pencerede başka yere basılırsa kutu odağı bırakır (odak kaybı uygular).
    // Tık engellenmez: basış alttaki öğeye de geçer.
    MouseArea {
        id: outside
        parent: sl.Window.contentItem
        anchors.fill: parent
        z: 100000
        enabled: input.activeFocus
        onPressed: m => {
            if (!valueBox.contains(valueBox.mapFromItem(outside, m.x, m.y))) {
                sl.commitEdit();
                input.focus = false;
            }
            m.accepted = false;
        }
    }

    // değer kutusu: tıkla, yaz; Enter / dışarı tık / odak kaybı uygular, Esc iptal eder
    Rectangle {
        id: valueBox
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(64, valueText.implicitWidth + 22)
        height: 30; radius: 8
        color: input.activeFocus ? Theme.surface3 : vbArea.containsMouse ? Theme.surface2 : Theme.alpha(Theme.ink, 0.04)
        border.width: input.activeFocus ? 1 : 0
        border.color: Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.quick } }
        Txt {
            id: valueText
            anchors.centerIn: parent
            visible: !input.activeFocus
            text: sl.fmt(sl.value) + (sl.unit ? " " + sl.unit : "")
            font.features: { "tnum": 1 }
            size: 12
        }
        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 8; anchors.rightMargin: 8
            visible: activeFocus
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            color: Theme.ink
            font.family: Theme.face; font.pixelSize: 12
            selectByMouse: true
            selectionColor: Theme.alpha(Theme.accent, 0.4)
            onAccepted: { sl.commitEdit(); focus = false; }
            onActiveFocusChanged: { if (activeFocus) sl.editing = true; else sl.commitEdit(); }
            Keys.onEscapePressed: { sl.editing = false; focus = false; }
        }
        MouseArea {
            id: vbArea
            anchors.fill: parent
            hoverEnabled: true
            visible: !input.activeFocus
            cursorShape: Qt.IBeamCursor
            onClicked: { input.text = sl.fmt(sl.value); input.forceActiveFocus(); input.selectAll(); }
        }
    }
}
