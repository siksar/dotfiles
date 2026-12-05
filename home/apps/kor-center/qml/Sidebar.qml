// Kenar çubuğu: marka, arama (tüm alanlarda), sayfalar, altta durum.
import QtQuick
import "Env.js" as Env
import "Fold.js" as Fold

Rectangle {
    id: sb
    property string current: "overview"
    signal navigate(string page, string key)
    width: Theme.macos ? 228 : 264
    color: Theme.macos ? Theme.sunken : Theme.alpha(Theme.sunken, 0.92)

    // ── marka ──────────────────────────────────────────────────────────────
    Row {
        id: brand
        x: 20; y: 22
        spacing: 12
        // Marka: turuncu NixOS kar tanesi (icon.nix); üstüne gelince yavaşça döner.
        Image {
            id: logo
            width: 38; height: 38
            source: Env.icon ? "file://" + Env.icon : ""
            sourceSize.width: 96; sourceSize.height: 96
            smooth: true
            mipmap: true
            rotation: logoHover.hovered ? 60 : 0
            Behavior on rotation { NumberAnimation { duration: 900; easing.type: Easing.InOutCubic } }
            HoverHandler { id: logoHover }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            Txt { text: "Kor Merkezi"; size: 17; strong: true }
            Txt { text: Backend.sys ? (Backend.sys.host + " · nesil " + (Backend.sys.generation || "?")) : "yükleniyor…"; size: 11; color: Theme.dim }
        }
    }

    // ── arama ──────────────────────────────────────────────────────────────
    TextBox {
        id: search
        x: 16; y: 80
        width: sb.width - 32
        placeholder: "Ayar ara…  (Ctrl+F)"
        // Esc metni programatik siler (edited tetiklenmez); sorgu text'i izler.
        Connections {
            target: search.input
            function onTextChanged() { sb.query = search.input.text; }
        }
        Icon { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: "search"; size: 18; color: Theme.faint }
    }
    function focusSearch() { search.input.forceActiveFocus(); search.input.selectAll(); }
    property string query: ""
    function fold(s) { return Fold.fold(s); }
    readonly property var results: {
        var q = sb.fold(sb.query.trim());
        if (q.length < 2) return [];
        var out = [];
        Object.keys(Backend.fields).forEach(function (k) {
            var f = Backend.fields[k];
            var hay = sb.fold(f.label + " " + (f.help || "") + " " + f.group + " " + k);
            var i = hay.indexOf(q);
            if (i >= 0) out.push({ key: k, label: f.label, group: f.group, page: f.page, score: (sb.fold(f.label).indexOf(q) === 0 ? 0 : 1) + i / 1000 });
        });
        Backend.pages.forEach(function (p) {
            if (sb.fold(p.title + " " + (p.subtitle || "")).indexOf(q) >= 0) out.push({ key: "", label: p.title, group: "Sayfa", page: p.id, score: -1 });
        });
        return out.sort(function (a, b) { return a.score - b.score; }).slice(0, 12);
    }

    // ── sayfalar / sonuçlar ────────────────────────────────────────────────
    Flickable {
        id: navFlick
        x: 10
        y: 128
        width: sb.width - 20
        height: Theme.plasma ? (sb.height - y - 14) : (status.y - y - 10)
        contentHeight: sb.results.length > 0 ? resCol.implicitHeight : navCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // Seçili sayfa vurgusu: öğeler arasında kayar (her öğede ayrı belirmek yerine).
        Rectangle {
            id: navHl
            visible: sb.results.length === 0 && navTarget !== null
            readonly property Item navTarget: {
                if (navRep.count === 0) return null;
                for (var i = 0; i < Backend.pages.length; i++) if (Backend.pages[i].id === sb.current) return navRep.itemAt(i);
                return null;
            }
            x: 0
            y: navTarget ? navTarget.y : 0
            width: navCol.width; height: Theme.macos ? 32 : 36; radius: Theme.macos ? 8 : 10
            color: Theme.macos ? Theme.accent : Theme.alpha(Theme.accent, 0.15)
            Behavior on y { NumberAnimation { duration: Theme.med; easing.type: Theme.easeMove } }
            Rectangle {
                visible: !Theme.macos
                width: 3; height: 18; radius: 2
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.accent
            }
        }
        Column {
            id: navCol
            width: parent.width
            spacing: 2
            visible: sb.results.length === 0
            Repeater {
                id: navRep
                model: Backend.pages
                Rectangle {
                    id: nav
                    required property var modelData
                    readonly property bool on: sb.current === nav.modelData.id
                    readonly property int dirty: {
                        var n = 0, id = nav.modelData.id;
                        Backend.pending.forEach(function (k) { if (Backend.pageOf(k) === id) n++; });
                        return n;
                    }
                    width: navCol.width; height: Theme.macos ? 32 : 36; radius: Theme.macos ? 8 : 10
                    color: !nav.on && na.containsMouse ? Theme.hover : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.quick } }
                    Row {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        Icon { text: nav.modelData.icon; size: 19; fill: nav.on ? 1 : 0; color: nav.on && Theme.macos ? Theme.onAccent : (nav.on ? Theme.accent : Theme.dim); anchors.verticalCenter: parent.verticalCenter }
                        Txt { text: nav.modelData.title; color: nav.on && Theme.macos ? Theme.onAccent : (nav.on ? Theme.ink : Theme.dim); strong: nav.on; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Rectangle {
                        visible: nav.dirty > 0
                        anchors.right: parent.right; anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(20, dn.implicitWidth + 10); height: 20; radius: 10
                        color: Theme.alpha(Theme.warn, 0.18)
                        Txt { id: dn; anchors.centerIn: parent; text: nav.dirty; size: 11; strong: true; color: Theme.warn }
                    }
                    MouseArea { id: na; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sb.navigate(nav.modelData.id, "") }
                }
            }
        }
        Column {
            id: resCol
            width: parent.width
            spacing: 2
            visible: sb.results.length > 0
            Repeater {
                model: sb.results
                Rectangle {
                    id: res
                    required property var modelData
                    width: navCol.width; height: 48; radius: 11
                    color: ra.containsMouse ? Theme.hover : "transparent"
                    Column {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 28
                        Txt { text: res.modelData.label; elide: Text.ElideRight; width: parent.width }
                        Txt { text: res.modelData.group; size: 11; color: Theme.dim; elide: Text.ElideRight; width: parent.width }
                    }
                    MouseArea {
                        id: ra; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { sb.navigate(res.modelData.page, res.modelData.key); search.input.text = ""; sb.query = ""; }
                    }
                }
            }
        }
    }

    // ── durum ──────────────────────────────────────────────────────────────
    Rectangle {
        id: status
        visible: !Theme.plasma
        x: 12
        width: sb.width - 24
        anchors.bottom: parent.bottom; anchors.bottomMargin: 14
        height: stCol.implicitHeight + 24
        radius: 14
        color: Theme.surface
        border.width: 1; border.color: Theme.hairline
        Column {
            id: stCol
            x: 14; y: 12
            width: parent.width - 28
            spacing: 6
            Row {
                spacing: 8
                Rectangle {
                    width: 8; height: 8; radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    color: Backend.running ? Theme.accent : Backend.pending.length ? Theme.warn : Theme.success
                    SequentialAnimation on opacity { running: Backend.running !== null; loops: Animation.Infinite; NumberAnimation { to: 0.3; duration: 700 } NumberAnimation { to: 1; duration: 700 } }
                }
                Txt {
                    text: Backend.running ? Backend.running.label + "…" : Backend.pending.length ? Backend.pending.length + " değişiklik inşa bekliyor" : "Sistem ayarlarla aynı"
                    size: 12; strong: true
                }
            }
            Txt {
                width: parent.width
                wrapMode: Text.WordWrap
                size: 11; color: Theme.dim
                text: Backend.bootstrap ? "İlk Kor Merkezi inşası bekleniyor: Hyprland ve kitty canlı katmanı switch sonrası açılır."
                    : Backend.liveActive ? "Canlı katman etkin: değişiklikler anında görünüyor."
                    : "Canlı katman boşta."
            }
        }
    }
}
