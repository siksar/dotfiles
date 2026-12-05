// Kurallar ve açılış: oturum açılışında çalışacak komutlar + kullanıcı pencere kuralları.
// Kural düzenleme yerel kopyada yapılır, 700 ms sessizlikten sonra tek seferde yazılır (reload).
import QtQuick

Item {
    id: rp
    property var page: null
    property var rules: (Backend.value("rules.custom") || []).slice()
    property int open: -1
    property var clients: []
    property bool picking: false
    Timer { id: commit; interval: 700; onTriggered: Backend.set("rules.custom", rp.rules, true) }
    // Sayfa 700 ms dolmadan kapanırsa (başka sayfa, Ctrl+Q) son düzenleme kaybolmasın.
    Component.onDestruction: if (commit.running) { commit.stop(); Backend.set("rules.custom", rp.rules, true); }
    function change(i, k, v) {
        var l = rp.rules.slice();
        var r = Object.assign({}, l[i]);
        if (v === "" || v === false || v === null) delete r[k]; else r[k] = v;
        if (k === "enabled") r.enabled = v;
        l[i] = r;
        rp.rules = l;
        commit.restart();
    }
    function add(r) { var l = rp.rules.slice(); l.push(r); rp.rules = l; rp.open = l.length - 1; commit.restart(); }
    function remove(i) { var l = rp.rules.slice(); l.splice(i, 1); rp.rules = l; rp.open = -1; commit.restart(); }
    // Geri al gibi dışarıdan değişimde yerel kopya yeniden eşitlenir; bekleyen/uçuştaki düzenleme ezilmez.
    Connections {
        target: Backend
        function onValuesChanged() {
            if (commit.running || Backend.inflight["rules.custom"] || Backend.queued["rules.custom"]) return;
            var l = (Backend.value("rules.custom") || []).slice();
            if (JSON.stringify(l) !== JSON.stringify(rp.rules)) rp.rules = l;
        }
    }
    function esc(s) { return String(s).replace(/[.*+?^${}()|[\]\\]/g, "\\$&"); }

    Flickable {
        anchors.fill: parent
        contentHeight: col.implicitHeight + 120
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 36
            width: rp.width - 72
            topPadding: 28
            spacing: 18

            PageHeader { page: rp.page }

            Card {
                title: "Oturum açılışı"
                icon: "start"
                subtitle: "Hyprland açılınca bir kez çalışır (yeniden yüklemede tekrarlanmaz)"
                FieldRow { key: "autostart"; width: parent.width }
            }

            Card {
                title: "Pencere kuralları"
                icon: "rule"
                subtitle: rp.rules.length ? rp.rules.length + " kural · sınıf/başlık düzenli ifadedir" : "Henüz kural yok"
                header: [
                    Btn {
                        small: true; kind: "ghost"; icon: "select_window"; text: "Açık pencereden"
                        onClicked: { rp.picking = !rp.picking; if (rp.picking) Backend.call(["clients"], function (r) { if (r.ok) rp.clients = r.clients.filter(function (c) { return c.workspace.indexOf("special:") !== 0; }); }); }
                    },
                    Btn { small: true; kind: "primary"; icon: "add"; text: "Yeni kural"; onClicked: rp.add({ name: "kural-" + (rp.rules.length + 1), "class": "", enabled: true, "float": true }) }
                ]

                // açık pencere seçici
                Flow {
                    visible: rp.picking
                    x: 18
                    width: parent.width - 36
                    spacing: 8
                    bottomPadding: 12
                    Txt { visible: rp.clients.length === 0; text: "Pencereler okunuyor…"; size: 12; color: Theme.dim }
                    Repeater {
                        model: rp.clients
                        Rectangle {
                            id: cc
                            required property var modelData
                            height: 44; radius: 10
                            width: Math.min(320, ccCol.implicitWidth + 24)
                            color: cca.containsMouse ? Theme.alpha(Theme.accent, 0.14) : Theme.surface2
                            Column {
                                id: ccCol
                                x: 12; anchors.verticalCenter: parent.verticalCenter
                                Txt { text: cc.modelData["class"]; strong: true; size: 12 }
                                Txt { text: cc.modelData.title; size: 11; color: Theme.dim; elide: Text.ElideRight; width: Math.min(implicitWidth, 290) }
                            }
                            MouseArea {
                                id: cca; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { rp.picking = false; rp.add({ name: cc.modelData["class"].replace(/[^A-Za-z0-9]+/g, "-").toLowerCase(), "class": "^(" + rp.esc(cc.modelData["class"]) + ")$", enabled: true, "float": true, center: true }); }
                            }
                        }
                    }
                }

                Column {
                    x: 10
                    width: parent.width - 20
                    spacing: 6
                    bottomPadding: 12
                    Repeater {
                        model: rp.rules.length
                        Rectangle {
                            id: rc
                            required property int index
                            readonly property var rule: rp.rules[rc.index] || ({})
                            readonly property bool expanded: rp.open === rc.index
                            width: parent.width
                            height: rcHead.height + (rc.expanded ? rcBody.implicitHeight + 8 : 0)
                            radius: 12
                            color: Theme.sunken
                            border.width: 1; border.color: rc.expanded ? Theme.alpha(Theme.accent, 0.4) : Theme.hairline
                            clip: true
                            Behavior on height { NumberAnimation { duration: Theme.med; easing.type: Theme.easeMove } }
                            Item {
                                id: rcHead
                                width: parent.width; height: 52
                                Row {
                                    x: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 12
                                    Icon { text: "expand_more"; size: 18; color: Theme.dim; rotation: rc.expanded ? 0 : -90; Behavior on rotation { NumberAnimation { duration: Theme.med } } anchors.verticalCenter: parent.verticalCenter }
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        Txt { text: rc.rule.name || ("kural " + (rc.index + 1)); strong: true }
                                        Txt {
                                            size: 11; color: Theme.dim
                                            text: [rc.rule["class"] ? "sınıf " + rc.rule["class"] : "", rc.rule.title ? "başlık " + rc.rule.title : ""].filter(function (x) { return x; }).join(" · ") || "eşleşme yok — sınıf ya da başlık gir"
                                        }
                                    }
                                }
                                Row {
                                    anchors.right: parent.right; anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8
                                    Repeater {
                                        model: ["float", "center", "pin", "fullscreen", "no_blur"].filter(function (k) { return rc.rule[k]; })
                                        Chip { required property string modelData; text: ({ float: "yüzer", center: "ortada", pin: "sabit", fullscreen: "tam ekran", no_blur: "bulanıksız" })[modelData]; kind: "accent" }
                                    }
                                    Toggle { checked: rc.rule.enabled !== false; onToggled: v => rp.change(rc.index, "enabled", v) }
                                }
                                MouseArea { anchors.fill: parent; anchors.rightMargin: 70; cursorShape: Qt.PointingHandCursor; onClicked: rp.open = rc.expanded ? -1 : rc.index }
                            }
                            Column {
                                id: rcBody
                                y: rcHead.height
                                x: 16
                                width: parent.width - 32
                                spacing: 12
                                opacity: rc.expanded ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: Theme.med } }
                                Grid {
                                    width: parent.width
                                    columns: 2
                                    columnSpacing: 14; rowSpacing: 10
                                    readonly property real w: (width - 14) / 2
                                    Repeater {
                                        model: [
                                            { k: "name", l: "Ad", p: "kural-adi" },
                                            { k: "class", l: "Sınıf (regex)", p: "^(org\\.gnome\\.Calculator)$" },
                                            { k: "title", l: "Başlık (regex)", p: "^(Picture-in-Picture)$" },
                                            { k: "workspace", l: "Çalışma alanı", p: "3 · special:scratch silent" },
                                            { k: "size", l: "Boyut", p: "monitor_w*0.5 monitor_h*0.6" },
                                            { k: "move", l: "Konum", p: "monitor_w-600 60" },
                                            { k: "opacity", l: "Saydamlık", p: "1.0 override 1.0 override" }
                                        ]
                                        Column {
                                            id: fcol
                                            required property var modelData
                                            width: parent.w
                                            spacing: 4
                                            Txt { text: fcol.modelData.l; size: 11; color: Theme.dim }
                                            TextBox { width: parent.width; mono: fcol.modelData.k !== "name"; text: rc.rule[fcol.modelData.k] || ""; placeholder: fcol.modelData.p; onCommitted: t => rp.change(rc.index, fcol.modelData.k, t.trim()) }
                                        }
                                    }
                                }
                                Flow {
                                    width: parent.width
                                    spacing: 18
                                    Repeater {
                                        model: [{ k: "float", l: "Yüzer" }, { k: "center", l: "Ortala" }, { k: "pin", l: "Her alanda" }, { k: "fullscreen", l: "Tam ekran" },
                                                { k: "no_blur", l: "Bulanıklık yok" }, { k: "no_shadow", l: "Gölge yok" }, { k: "no_anim", l: "Animasyon yok" }]
                                        Row {
                                            id: tg
                                            required property var modelData
                                            spacing: 8
                                            Toggle { checked: !!rc.rule[tg.modelData.k]; onToggled: v => rp.change(rc.index, tg.modelData.k, v) }
                                            Txt { text: tg.modelData.l; anchors.verticalCenter: parent.verticalCenter }
                                        }
                                    }
                                }
                                Row {
                                    spacing: 8
                                    bottomPadding: 12
                                    Btn { small: true; kind: "danger"; icon: "delete"; text: "Kuralı sil"; onClicked: rp.remove(rc.index) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
