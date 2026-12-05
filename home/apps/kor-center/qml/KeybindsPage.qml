// Kısayollar: Hyprland'in tüm bağları (açıklamalı, aranır), tek tıkla kapat/aç; özel kısayol
// ekle/düzenle. Değişiklikler binds.custom / binds.disabled'a yazılır, hyprctl reload ile canlı.
import QtQuick
import "Fold.js" as Fold

Item {
    id: kp
    property var page: null
    property var binds: []
    property bool loading: true
    property string q: ""
    property bool unreachable: false
    function load() {
        Backend.call(["binds"], function (r) {
            kp.loading = false;
            kp.unreachable = !r.ok;
            if (r.ok) kp.binds = r.binds || [];   // hata: eski listeyi koru, uyarı göster
        });
    }
    Component.onCompleted: load()
    Timer { id: reloadSoon; interval: 900; onTriggered: kp.load() }

    readonly property var custom: Backend.value("binds.custom") || []
    readonly property var disabled: Backend.value("binds.disabled") || []
    function fold(s) { return Fold.fold(s); }
    readonly property var shown: {
        var q = kp.fold(kp.q.trim());
        var list = kp.binds.filter(function (b) { return !b.custom; });
        if (q) list = list.filter(function (b) { return kp.fold(b.combo + " " + b.desc + " " + b.arg).indexOf(q) >= 0; });
        return list;
    }
    function setDisabled(combo, off) {
        var l = kp.disabled.filter(function (c) { return c !== combo; });
        if (off) l.push(combo);
        Backend.set("binds.disabled", l, true);
        reloadSoon.restart();
    }
    function saveCustom(list) { Backend.set("binds.custom", list, true); reloadSoon.restart(); }

    // ── düzenleyici durumu ──────────────────────────────────────────────────
    property int editIndex: -2        // -2 kapalı, -1 yeni, ≥0 düzenlenen
    property var draft: ({})
    // Odaktaki kutu tb.text değişince kendini eşitlemez (TextBox.qml); taslak değişince elle eşitle.
    function syncBoxes() {
        argBox.input.focus = false; argBox.input.text = argBox.text;
        descBox.input.focus = false; descBox.input.text = descBox.text;
    }
    function openNew() { kp.draft = { mods: "SUPER", key: "", action: "exec", arg: "", desc: "", repeat: false, locked: false }; kp.editIndex = -1; kp.syncBoxes(); }
    function openEdit(i) { kp.draft = Object.assign({}, kp.custom[i]); kp.editIndex = i; kp.syncBoxes(); }
    function closeEditor() { kp.editIndex = -2; }
    function dset(k, v) { var d = Object.assign({}, kp.draft); d[k] = v; kp.draft = d; }
    function comboOf(d) { return d.mods ? d.mods + " + " + d.key : d.key; }
    readonly property var conflict: {
        if (kp.editIndex === -2 || !kp.draft.key) return null;
        var c = kp.comboOf(kp.draft);
        var hit = kp.binds.filter(function (b) { return b.combo === c && !b.custom && !b.disabled; })[0];
        return hit || null;
    }
    function toggleMod(m) {
        var order = ["SUPER", "CTRL", "ALT", "SHIFT"];
        var cur = kp.draft.mods ? kp.draft.mods.split(" + ") : [];
        var i = cur.indexOf(m);
        if (i >= 0) cur.splice(i, 1); else cur.push(m);
        cur.sort(function (a, b) { return order.indexOf(a) - order.indexOf(b); });
        kp.dset("mods", cur.join(" + "));
    }
    function keyName(e) {
        var k = e.key;
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k);
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(k);
        if (k >= Qt.Key_F1 && k <= Qt.Key_F35) return "F" + (k - Qt.Key_F1 + 1);
        var m = {};
        m[Qt.Key_Return] = "Return"; m[Qt.Key_Enter] = "KP_Enter"; m[Qt.Key_Space] = "space"; m[Qt.Key_Tab] = "Tab";
        m[Qt.Key_Backspace] = "BackSpace"; m[Qt.Key_Delete] = "Delete"; m[Qt.Key_Escape] = "Escape";
        m[Qt.Key_Left] = "left"; m[Qt.Key_Right] = "right"; m[Qt.Key_Up] = "up"; m[Qt.Key_Down] = "down";
        m[Qt.Key_Home] = "Home"; m[Qt.Key_End] = "End"; m[Qt.Key_PageUp] = "Prior"; m[Qt.Key_PageDown] = "Next";
        m[Qt.Key_Insert] = "Insert"; m[Qt.Key_Print] = "Print"; m[Qt.Key_Comma] = "comma"; m[Qt.Key_Period] = "period";
        m[Qt.Key_Slash] = "slash"; m[Qt.Key_Minus] = "minus"; m[Qt.Key_Equal] = "equal"; m[Qt.Key_BracketLeft] = "bracketleft";
        m[Qt.Key_BracketRight] = "bracketright"; m[Qt.Key_Semicolon] = "semicolon"; m[Qt.Key_Apostrophe] = "apostrophe";
        m[Qt.Key_QuoteLeft] = "grave"; m[Qt.Key_Backslash] = "backslash"; m[Qt.Key_Pause] = "Pause";
        m[Qt.Key_VolumeUp] = "XF86AudioRaiseVolume"; m[Qt.Key_VolumeDown] = "XF86AudioLowerVolume"; m[Qt.Key_VolumeMute] = "XF86AudioMute";
        m[Qt.Key_MediaPlay] = "XF86AudioPlay"; m[Qt.Key_MediaNext] = "XF86AudioNext"; m[Qt.Key_MediaPrevious] = "XF86AudioPrev";
        m[Qt.Key_MonBrightnessUp] = "XF86MonBrightnessUp"; m[Qt.Key_MonBrightnessDown] = "XF86MonBrightnessDown";
        return m[k] || "";
    }

    Flickable {
        anchors.fill: parent
        contentHeight: col.implicitHeight + 120
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 36
            width: kp.width - 72
            topPadding: 28
            spacing: 18

            PageHeader {
                page: kp.page
                Btn { kind: "ghost"; small: true; icon: "refresh"; text: "Yenile"; onClicked: kp.load() }
                Btn { kind: "primary"; small: true; icon: "add"; text: "Yeni kısayol"; onClicked: kp.openNew() }
            }

            Card {
                title: "Genel"
                FieldRow { key: "binds.mod"; width: parent.width }
            }

            // ── düzenleyici ────────────────────────────────────────────────
            Card {
                id: editor
                visible: kp.editIndex !== -2
                title: kp.editIndex === -1 ? "Yeni kısayol" : "Kısayolu düzenle"
                icon: "keyboard_command_key"
                opacity: visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.slow } }
                Column {
                    x: 18
                    width: parent.width - 36
                    spacing: 14
                    bottomPadding: 18
                    // değiştiriciler + tuş
                    Row {
                        spacing: 8
                        Repeater {
                            model: ["SUPER", "CTRL", "ALT", "SHIFT"]
                            Rectangle {
                                id: mc
                                required property string modelData
                                readonly property bool on: (kp.draft.mods || "").split(" + ").indexOf(mc.modelData) >= 0
                                width: mt.implicitWidth + 26; height: 36; radius: 10
                                color: mc.on ? Theme.accent : ma.containsMouse ? Theme.surface3 : Theme.surface2
                                Behavior on color { ColorAnimation { duration: Theme.quick } }
                                Txt { id: mt; anchors.centerIn: parent; text: mc.modelData === "SUPER" ? "Super" : mc.modelData === "CTRL" ? "Ctrl" : mc.modelData === "ALT" ? "Alt" : "Shift"; strong: true; color: mc.on ? Theme.onAccent : Theme.ink }
                                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: kp.toggleMod(mc.modelData) }
                            }
                        }
                        Txt { text: "+"; size: 18; color: Theme.faint; anchors.verticalCenter: parent.verticalCenter }
                        Rectangle {
                            id: capture
                            width: 180; height: 36; radius: 10
                            color: capture.activeFocus ? Theme.alpha(Theme.accent, 0.16) : Theme.sunken
                            border.width: 1; border.color: capture.activeFocus ? Theme.accent : Theme.hairline
                            Txt {
                                anchors.centerIn: parent
                                text: capture.activeFocus ? "Tuşa bas…" : (kp.draft.key ? kp.draft.key : "Tuş seç")
                                color: kp.draft.key || capture.activeFocus ? Theme.ink : Theme.faint
                                strong: !!kp.draft.key
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: capture.forceActiveFocus() }
                            Keys.onPressed: e => {
                                var n = kp.keyName(e);
                                if (!n) return;
                                if (e.key === Qt.Key_Escape && kp.draft.key) { capture.focus = false; e.accepted = true; return; }
                                kp.dset("key", n);
                                var mods = [];
                                if (kp.draft.mods.indexOf("SUPER") >= 0) mods.push("SUPER");
                                if (e.modifiers & Qt.ControlModifier) mods.push("CTRL");
                                else if (kp.draft.mods.indexOf("CTRL") >= 0) mods.push("CTRL");
                                if (e.modifiers & Qt.AltModifier) mods.push("ALT");
                                else if (kp.draft.mods.indexOf("ALT") >= 0) mods.push("ALT");
                                if (e.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
                                else if (kp.draft.mods.indexOf("SHIFT") >= 0) mods.push("SHIFT");
                                kp.dset("mods", mods.join(" + "));
                                capture.focus = false;
                                e.accepted = true;
                            }
                        }
                        Keycaps { anchors.verticalCenter: parent.verticalCenter; combo: kp.draft.key ? kp.comboOf(kp.draft) : "" }
                    }
                    Txt { text: "Super basılıyken tuşları Hyprland yakalar: Super'i çipten seç, sonra yalnız tuşa bas (Ctrl/Alt/Shift basılı tutulabilir)."; size: 11; color: Theme.dim; width: parent.width; wrapMode: Text.WordWrap }

                    Row {
                        spacing: 12
                        Segmented {
                            options: [{ value: "exec", label: "Komut" }, { value: "app", label: "Uygulama" }, { value: "global", label: "Global" }, { value: "lua", label: "Lua" }]
                            current: kp.draft.action || "exec"
                            onPicked: v => kp.dset("action", v)
                        }
                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            size: 11; color: Theme.dim
                            text: kp.draft.action === "app" ? "uwsm-app ile kendi scope'unda başlar (ör. zen-beta)"
                                : kp.draft.action === "global" ? "Global kısayol (ör. hypr-lyrics:toggle)"
                                : kp.draft.action === "lua" ? "Lua dağıtıcı ifadesi (ör. hl.dsp.window.close())"
                                : "Kabuk komutu (ör. notify-send merhaba)"
                        }
                    }
                    TextBox {
                        id: argBox
                        width: parent.width
                        mono: true
                        text: kp.draft.arg || ""
                        placeholder: kp.draft.action === "lua" ? "hl.dsp.window.float({ action = \"toggle\" })" : kp.draft.action === "global" ? "uygulama:eylem" : "komut"
                        onEdited: t => kp.dset("arg", t)
                    }
                    TextBox { id: descBox; width: parent.width; text: kp.draft.desc || ""; placeholder: "Açıklama (Kısayollar listesinde görünür)"; onEdited: t => kp.dset("desc", t) }
                    Row {
                        spacing: 24
                        Row { spacing: 10; Toggle { checked: !!kp.draft.repeat; onToggled: v => kp.dset("repeat", v) } Txt { text: "Basılı tutunca tekrarla"; anchors.verticalCenter: parent.verticalCenter } }
                        Row { spacing: 10; Toggle { checked: !!kp.draft.locked; onToggled: v => kp.dset("locked", v) } Txt { text: "Kilit ekranında da çalışsın"; anchors.verticalCenter: parent.verticalCenter } }
                    }
                    Rectangle {
                        visible: kp.conflict !== null
                        width: parent.width; height: 40; radius: 10
                        color: Theme.alpha(Theme.warn, 0.12)
                        Row {
                            x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                            Icon { text: "warning"; color: Theme.warn; size: 18 }
                            Txt { text: kp.conflict ? "Bu kombinasyon şu an kullanılıyor: " + (kp.conflict.desc || kp.conflict.dispatcher) + " — yeni kısayol onun yerini alır." : ""; size: 12; color: Theme.warn }
                        }
                    }
                    Row {
                        spacing: 8
                        Btn {
                            kind: "primary"; icon: "check"; text: "Kaydet"
                            enabled: !!kp.draft.key && !!(kp.draft.arg || "").trim()
                            onClicked: {
                                var l = kp.custom.slice();
                                var d = Object.assign({}, kp.draft);
                                if (kp.editIndex >= 0) l[kp.editIndex] = d; else l.push(d);
                                kp.saveCustom(l);
                                kp.closeEditor();
                            }
                        }
                        Btn { kind: "ghost"; text: "Vazgeç"; onClicked: kp.closeEditor() }
                        Btn {
                            visible: kp.editIndex >= 0
                            kind: "danger"; icon: "delete"; text: "Sil"
                            onClicked: { var l = kp.custom.slice(); l.splice(kp.editIndex, 1); kp.saveCustom(l); kp.closeEditor(); }
                        }
                    }
                }
            }

            // ── özel kısayollar ────────────────────────────────────────────
            Card {
                visible: kp.custom.length > 0
                title: "Özel kısayollar"
                icon: "star"
                subtitle: kp.custom.length + " kısayol · Kor Merkezi'nden eklendi"
                Column {
                    x: 10
                    width: parent.width - 20
                    bottomPadding: 10
                    spacing: 2
                    Repeater {
                        model: kp.custom
                        Rectangle {
                            id: cr
                            required property var modelData
                            required property int index
                            width: parent.width; height: 46; radius: 10
                            color: ca.containsMouse ? Theme.hover : "transparent"
                            Row {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 14
                                Keycaps { combo: kp.comboOf(cr.modelData); anchors.verticalCenter: parent.verticalCenter; width: 230 }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    Txt { text: cr.modelData.desc || cr.modelData.arg }
                                    Txt { text: cr.modelData.action + " · " + cr.modelData.arg; size: 11; color: Theme.faint; font.family: Theme.mono }
                                }
                            }
                            MouseArea { id: ca; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: kp.openEdit(cr.index) }
                            IconBtn { anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; icon: "edit"; tip: "Düzenle"; onClicked: kp.openEdit(cr.index) }
                        }
                    }
                }
            }

            // ── tüm kısayollar ─────────────────────────────────────────────
            Card {
                title: "Hyprland kısayolları"
                icon: "keyboard"
                subtitle: kp.loading ? "okunuyor…" : kp.shown.length + " kısayol · " + kp.disabled.length + " kapalı"
                header: [
                    TextBox { width: 260; placeholder: "Ara: tuş, açıklama…"; onEdited: t => kp.q = t }
                ]
                Column {
                    x: 10
                    width: parent.width - 20
                    bottomPadding: 10
                    spacing: 1
                    Txt { visible: !kp.loading && (kp.unreachable || kp.binds.length === 0); text: "Hyprland'e ulaşılamadı (hyprctl binds)" + (kp.binds.length ? " — son okunan liste gösteriliyor." : "."); color: Theme.warn; leftPadding: 8; bottomPadding: 8 }
                    Repeater {
                        model: kp.shown
                        Rectangle {
                            id: br
                            required property var modelData
                            width: parent.width; height: 42; radius: 9
                            color: bh.hovered ? Theme.hover : "transparent"
                            opacity: br.modelData.disabled ? 0.55 : 1
                            Behavior on opacity { NumberAnimation { duration: Theme.med } }
                            HoverHandler { id: bh }
                            Row {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 14
                                Keycaps { combo: br.modelData.combo; dim: br.modelData.disabled; anchors.verticalCenter: parent.verticalCenter; width: 230 }
                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: br.modelData.desc || (br.modelData.dispatcher === "__lua" ? "Lua işlevi · açıklama ilk inşadan sonra" : br.modelData.dispatcher + " " + br.modelData.arg)
                                    color: br.modelData.desc ? Theme.ink : Theme.dim
                                    font.strikeout: br.modelData.disabled
                                    elide: Text.ElideRight
                                    width: Math.min(implicitWidth, 420)
                                }
                                Chip { visible: br.modelData.locked; text: "kilitte de"; kind: "info"; anchors.verticalCenter: parent.verticalCenter }
                                Chip { visible: br.modelData.repeat; text: "tekrarlı"; kind: "muted"; anchors.verticalCenter: parent.verticalCenter }
                            }
                            Row {
                                anchors.right: parent.right; anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10
                                Txt { text: br.modelData.disabled ? "kapalı" : ""; size: 11; color: Theme.faint; anchors.verticalCenter: parent.verticalCenter }
                                Toggle { checked: !br.modelData.disabled; onToggled: v => kp.setDisabled(br.modelData.combo, !v) }
                            }
                        }
                    }
                }
            }
        }
    }
}
