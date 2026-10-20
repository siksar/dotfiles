// Başlatıcı (Super+Space, Super+Esc güç kipi). Görünüm: Kor tuvalinin "Başlatıcı"
// artboard'u (17 Eki 2026) — ekranın üst-ortasında 560 px cam kart, arama satırı,
// kare simgeli satırlar, turuncu seçim, altta tuş ipuçları; açılışta hafif büyüyüp
// belirir. Kairos'un adadan büyüyen hapının yerine. İçerik eski
// hypr-launcher'ın: sıklık sıralaması (aynı durum dosyası), açık pencereler,
// komutlar, `=` hesap, `>` terminal komutu, Tab ile uygulama eylemleri, web araması.
//
// Pencere çıkışı kaplar ve hiç yeniden boyutlanmaz; açıkken hapın dışına tık
// başlatıcıyı kapatır, kapanırken giriş hapın dinlenme boyutuna iner.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import shell.services as R
import shell.barkit as Pill
import "../modules/bar/barstyles/kairos/IslandMetrics.js" as M
import "../modules/bar/barstyles/kairos/components" as K
import "lib.js" as L
import "Paths.js" as P

PanelWindow {
    id: root

    // Kor Merkezi ayarları (KorSettings.qml); yoksa varsayılanlar (17 Eki tasarımı).
    property var cfg: null
    function c(path, def) { return root.cfg ? root.cfg.get(path, def) : def; }
    readonly property real motion: root.c("shell.motion", 1)
    function dur(ms) { return R.Motion.reduce ? 0 : Math.round(ms * root.motion); }

    // Bar'dan: saat hapının dinlenme ölçüleri (hap tam oradan büyür).
    property real restWidth: 80
    property real topGap: M.topGap
    property real restHeight: M.restHeight

    // ── başlatıcı sözleşmesi ────────────────────────────────────────────────
    property bool openRequested: false
    property string mode: "apps"
    readonly property bool shown: root.openRequested || closeSettler.running
    Timer { id: closeSettler; interval: Math.max(1, root.dur(R.Motion.morph)) }

    function show(m) {
        closeSettler.stop();
        root.mode = m;
        root.stack = [];
        root.query = "";
        root.sel = 0;
        if (m === "apps")
            Hyprland.refreshToplevels();
        root.openRequested = true;
        field.text = "";
        field.forceActiveFocus();
    }
    function hide() {
        if (!root.openRequested)
            return;
        closeSettler.restart();
        root.openRequested = false;
    }
    // Aynı kip açıkken kapatır, başka kip açıkken ona geçer.
    function request(m) {
        if (root.openRequested && root.mode === m) root.hide();
        else root.show(m);
    }

    // ── pencere ─────────────────────────────────────────────────────────────
    visible: root.shown || root.p > 0.001
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "hypr-island-launcher"
    WlrLayershell.keyboardFocus: root.openRequested ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    anchors { top: true; bottom: true; left: true; right: true }

    // Büyüme yalnız yüzey ekrana çıkınca başlar: durum değişiminde başlayan bir
    // Behavior pencere eşlenirken biter, başlatıcı açılmış hâlde belirirdi.
    readonly property bool armed: root.openRequested && root.backingWindowVisible
    property real p: root.armed ? 1 : 0
    Behavior on p {
        enabled: !R.Motion.reduce
        NumberAnimation { duration: root.dur(R.Motion.morph); easing.type: R.Motion.easeStandard }
    }

    mask: Region {
        x: root.openRequested ? 0 : pill.x
        y: root.openRequested ? 0 : pill.y
        width: root.openRequested ? root.width : 0
        height: root.openRequested ? root.height : 0
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.openRequested
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: root.hide()
    }

    // ── geometri (tuval: 560 px kart, 48 px arama, 52 px satır; Kor Merkezi → Başlatıcı) ──
    readonly property int panelW: root.c("launcher.width", 560)
    readonly property int pad: 12
    readonly property int searchH: 48
    readonly property int rowH: root.c("launcher.rowHeight", 52)
    readonly property int visibleRows: root.mode === "power" ? Math.min(6, Math.max(1, root.powerItems().length)) : root.c("launcher.rows", 7)
    readonly property int listH: root.visibleRows * (root.rowH + 2)
    readonly property bool hints: root.c("launcher.hints", true)
    readonly property int footerH: root.hints ? 28 : 0
    property int panelH: root.pad + root.searchH + 8 + root.listH + (root.hints ? 8 + 1 + root.footerH : 0) + root.pad - 4
    Behavior on panelH {
        enabled: !R.Motion.reduce && root.p > 0.99
        NumberAnimation { duration: root.dur(R.Motion.morph); easing.type: R.Motion.easeStandard }
    }

    readonly property color fill: R.Theme.surfaceContainer      // yuzey
    readonly property color ink: R.Theme.onSurface              // metin
    readonly property color dim: R.Theme.onSurfaceVariant       // metin-soluk
    readonly property color faint: R.Theme.outline              // metin-silik
    readonly property color raised: R.Theme.surfaceContainerHigh // yuzey-2
    readonly property color base: R.Theme.surface               // zemin
    readonly property color line: R.Theme.outlineVariant        // cizgi
    readonly property color accent: R.Theme.primary             // turuncu-parlak
    readonly property string face: "Lexend"
    function tone(t) {
        return t === "red" ? R.Theme.error : (t === "warm" ? R.Theme.tertiary : root.accent);
    }

    function revealed(from, to, progress) {
        return Math.max(0, Math.min(1, (progress - from) / (to - from)));
    }

    // ── sıklık: eski başlatıcının dosyası, 14 gün yarı ömür ─────────────────
    readonly property real halfLife: root.c("launcher.halfLife", 14) * 86400
    readonly property bool frecency: root.c("launcher.frecency", true)
    property var freq: ({})
    FileView {
        id: freqFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/hypr-launcher/frecency.json"
        printErrors: false
        atomicWrites: true
        onLoaded: { try { root.freq = JSON.parse(freqFile.text()); } catch (e) { root.freq = {}; } }
    }
    function rank(key) {
        if (!root.frecency) return 0;
        var e = root.freq[key];
        return e ? e.r * Math.pow(0.5, (Date.now() / 1000 - e.t) / root.halfLife) : 0;
    }
    function bonus(key) {
        var r = root.rank(key);
        return r ? Math.min(14, 6 * Math.log2(1 + r)) : 0;
    }
    function bump(key) {
        var d = root.freq;
        d[key] = { r: root.rank(key) + 1, t: Date.now() / 1000 };
        var keys = Object.keys(d);
        if (keys.length > 400) {
            keys.sort(function (a, b) { return root.rank(a) - root.rank(b); });
            for (var i = 0; i < 100; i++) delete d[keys[i]];
        }
        root.freq = d;
        Quickshell.execDetached(["mkdir", "-p", freqFile.path.replace(/\/[^/]*$/, "")]);
        freqFile.setText(JSON.stringify(d));
    }

    // ── eylemler ────────────────────────────────────────────────────────────
    function spawn(argv) { Quickshell.execDetached({ command: argv, workingDirectory: Quickshell.env("HOME") }); }
    function launch(entry, action) {
        var id = String(entry.id || "").replace(/\.desktop$/, "") + ".desktop";
        if (entry.runInTerminal && !action) {
            // uwsm'in -T yolu xdg-terminal-exec istiyor (kurulu değil): komut doğrudan kitty'ye.
            var cmd = (entry.command || []).filter(function (t) { return t.indexOf("%") !== 0; });
            root.spawn([P.uwsmApp, "--", root.terminal].concat(cmd));
        } else {
            root.spawn([P.uwsmApp, "--", id + (action ? ":" + action : "")]);
        }
    }
    readonly property string terminal: root.c("launcher.terminal", "kitty") || "kitty"
    readonly property string browser: root.c("launcher.browser", "zen-beta") || "zen-beta"
    function copy(text) { root.spawn(["sh", "-c", "printf '%s' \"$1\" | " + P.wlCopy, "_", String(text)]); }
    function hypr(cmd) { Hyprland.dispatch(cmd); }

    // ── sonuçlar ────────────────────────────────────────────────────────────
    property string query: ""
    property int sel: 0
    // Tab ile açılan alt listeler: [{ items, caption }]
    property var stack: []
    property bool settling: false
    Timer { id: settleDelay; interval: 90; onTriggered: root.settling = false }
    onQueryChanged: { root.settling = true; settleDelay.restart(); root.sel = 0; }

    readonly property var apps: {
        var all = DesktopEntries.applications.values.filter(function (a) { return a && !a.noDisplay; });
        return all.map(function (a) {
            var id = String(a.id || "");
            var exe = String((a.command && a.command[0]) || "").replace(/^.*\//, "");
            var stem = id.replace(/\.desktop$/, "").split(".").pop();
            return {
                entry: a,
                key: "app:" + id.replace(/\.desktop$/, "") + ".desktop",
                name: a.name || id,
                sub: a.comment || a.genericName || "",
                fields: [[L.fold(a.name), 1.0, true], [L.fold(a.genericName), 0.82, true],
                         [L.fold((a.keywords || []).join(" ")), 0.78, false], [L.fold(exe), 0.72, true],
                         [L.fold(stem), 0.7, false], [L.fold(a.comment), 0.5, false]]
            };
        }).sort(function (x, y) { return L.fold(x.name).localeCompare(L.fold(y.name)); });
    }
    function appScore(a, q) {
        var best = 0;
        for (var i = 0; i < a.fields.length; i++) {
            var f = a.fields[i];
            if (!f[0]) continue;
            var s = (f[2] || q.length >= 3) ? L.match(q, f[0]) : 0;
            // Açıklama/anahtar kelimede yalnız kelime başı: "eam" "streaming"i bulmasın.
            if (!f[2] && s < 80) s = 0;
            best = Math.max(best, s * f[1]);
        }
        return best;
    }
    function appItem(a) {
        var acts = (a.entry.actions || []).map(function (act) {
            return { title: act.name, sub: a.name, icon: act.icon || a.entry.icon, hint: "Aç",
                     run: function () { root.launch(a.entry, act.id); } };
        });
        var sub = a.sub;
        if (acts.length)
            sub = (sub ? sub + " · " : "") + acts.length + " eylem";
        return { title: a.name, sub: sub, icon: a.entry.icon || "application-x-executable",
                 key: a.key, actions: acts.length ? acts : null, hint: "Aç",
                 run: function () { root.launch(a.entry); } };
    }

    function powerItems() {
        var sc = P.systemctl;
        var shown = root.c("launcher.power", ["lock", "suspend", "logout", "reboot", "poweroff"]);
        return [
            { id: "lock", title: "Kilitle", sub: "hyprlock · SUPER+L", glyph: "lock", key: ["lock", "kilit"], hint: "Kilitle", delay: true,
              run: function () { root.spawn([P.loginctl, "lock-session"]); } },
            { id: "suspend", title: "Uyku", sub: "Bellekte askıya al", glyph: "bedtime", key: ["suspend", "sleep", "askiya"], hint: "Uyut", delay: true,
              run: function () { root.spawn([sc, "suspend"]); } },
            { id: "logout", title: "Oturumu kapat", sub: "Hyprland oturumu sonlanır", glyph: "logout", tone: "warm", key: ["logout", "cikis"], hint: "Çık", delay: true,
              run: function () { root.spawn([P.uwsm, "stop"]); } },
            { id: "reboot", title: "Yeniden başlat", sub: "Sistem yeniden açılır", glyph: "restart_alt", tone: "warm", key: ["reboot", "restart"], hint: "Başlat", delay: true,
              run: function () { root.spawn([sc, "reboot"]); } },
            { id: "poweroff", title: "Kapat", sub: "Bilgisayarı kapat", glyph: "power_settings_new", tone: "red", key: ["shutdown", "poweroff", "kapat"], hint: "Kapat", delay: true,
              run: function () { root.spawn([sc, "poweroff"]); } },
            { id: "firmware", title: "UEFI ayarlarına yeniden başlat", sub: "Açılışta firmware kurulumuna gir", glyph: "settings_applications", tone: "warm",
              key: ["uefi", "bios", "firmware"], hint: "Başlat", delay: true,
              run: function () { root.spawn([sc, "reboot", "--firmware-setup"]); } }
        ].filter(function (it) { return shown.indexOf(it.id) >= 0; });
    }
    function commands() {
        return [
            { title: "Pano geçmişi", sub: "Kopyalananlar · SUPER+V", glyph: "content_paste", key: ["pano", "clipboard", "kopyala"], hint: "Aç", delay: true,
              run: function () { root.hypr('hl.dsp.global("ryoku-clip:toggle")'); } },
            { title: "Güç menüsü", sub: "Kilitle, uyku, yeniden başlat · SUPER+Esc", glyph: "power_settings_new", tone: "red", key: ["guc", "power"], hint: "Aç", keep: true,
              run: function () { root.show("power"); } },
            { title: "Duvar kağıdı", sub: "Ryoku seçicisi · SUPER+W", glyph: "wallpaper", key: ["wallpaper", "duvar", "tema"], hint: "Aç", delay: true,
              run: function () { root.spawn(P.ryogami.split(" ").concat(["wallpaper", "ui"])); } },
            { title: "Rahatsız etme", sub: "Bildirimleri sustur / aç · SUPER+N", glyph: "notifications_off", key: ["dnd", "bildirim", "sessiz"], hint: "Değiştir",
              run: function () { root.spawn([P.dnd, "toggle"]); } },
            { title: "Bildirimleri temizle", sub: "Ekrandakileri kapat", glyph: "clear_all", key: ["notification", "clear"], hint: "Temizle",
              run: function () { root.spawn([P.makoctl, "dismiss", "--all"]); } },
            { title: "Gece ışığı", sub: "Aç / kapat · SUPER+Shift+N", glyph: "nightlight", key: ["night", "sicaklik", "mavi isik"], hint: "Değiştir",
              run: function () { root.spawn([P.nightLight]); } },
            { title: "Ekran görüntüsü", sub: "Bölge seç · panoya ve ~/Pictures/Screenshots", glyph: "screenshot_region", key: ["screenshot", "goruntu", "ss"], hint: "Çek", delay: true,
              run: function () { root.spawn([P.screenshot, "area"]); } },
            { title: "Ekran görüntüsü · tüm ekran", sub: "Panoya ve ~/Pictures/Screenshots", glyph: "screenshot_monitor", key: ["screenshot", "tam ekran"], hint: "Çek", delay: true,
              run: function () { root.spawn([P.screenshot, "screen"]); } },
            { title: "Ekran görüntüsü · işaretle", sub: "Bölge seç, satty ile düzenle", glyph: "edit", key: ["screenshot", "satty", "duzenle"], hint: "Çek", delay: true,
              run: function () { root.spawn([P.screenshot, "edit"]); } },
            { title: "Renk seçici", sub: "Ekrandan renk al → pano (hex)", glyph: "colorize", key: ["color", "renk", "hex", "picker"], hint: "Seç", delay: true,
              run: function () { root.spawn(P.colorPicker); } },
            { title: "Kor Merkezi", sub: "Bar, başlatıcı, Hyprland ve Nix ayarları · inşa et / test et", icon: "kor-center",
              key: ["kor", "ayar", "settings", "merkez", "nix"], hint: "Aç", delay: true,
              run: function () { root.spawn([P.korCenter]); } },
            { title: "Kor Merkezi · İnşa ve test", sub: "Sistemi inşa et, test et, uygula", glyph: "construction",
              key: ["insa", "build", "rebuild", "test", "switch"], hint: "Aç", delay: true,
              run: function () { root.spawn([P.korCenter, "build"]); } }
        ].concat(root.powerItems());
    }
    function keyedScore(it, q) {
        var s = L.match(q, L.fold(it.title));
        for (var i = 0; i < (it.key || []).length; i++)
            s = Math.max(s, L.match(q, it.key[i]) * 0.9);
        return s;
    }

    function windowsList() {
        var out = [];
        var all = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (var i = 0; i < all.length; i++) {
            var t = all[i], o = t.lastIpcObject || {};
            var ws = (o.workspace && o.workspace.name) || "";
            if (o.mapped === false || o.hidden || (ws.indexOf("special:") === 0 && ws !== "special:scratch"))
                continue;
            out.push({ title: t.title || o.title || "", cls: o["class"] || "", ws: ws,
                       addr: "0x" + String(t.address).replace(/^0x/, ""), order: o.focusHistoryID === undefined ? 99 : o.focusHistoryID });
        }
        return out.sort(function (a, b) { return a.order - b.order; });
    }

    // { items, caption }
    readonly property var results: {
        if (root.stack.length) {
            var top = root.stack[root.stack.length - 1];
            var qq = L.fold(root.query.trim());
            return { items: qq ? top.items.filter(function (it) { return L.match(qq, L.fold(it.title)) > 0; }) : top.items,
                     caption: top.caption };
        }
        var raw = root.query, q = L.fold(raw.trim());
        if (root.mode === "power") {
            var pw = root.powerItems();
            if (!q) return { items: pw.slice(0, root.visibleRows), caption: "Güç" };
            var keyed = pw.map(function (it) { it.score = root.keyedScore(it, q); return it; })
                .filter(function (it) { return it.score > 0; })
                .sort(function (a, b) { return b.score - a.score; });
            return { items: keyed, caption: "Güç" };
        }
        if (root.c("launcher.shell", true) && raw.indexOf(">") === 0) {
            var cmd = raw.slice(1).trim();
            return { items: [{ title: cmd || "Komut yaz…", sub: "Terminalde çalıştır · " + root.terminal, glyph: "terminal", hint: "Çalıştır",
                               run: cmd ? function () { root.spawn([P.uwsmApp, "--", root.terminal, "sh", "-c", cmd]); } : null }],
                     caption: "Komut" };
        }
        if (!q) {
            var ranked = root.apps.slice().sort(function (a, b) { return root.rank(b.key) - root.rank(a.key); });
            var recent = ranked.filter(function (a) { return root.rank(a.key) > 0.05; }).slice(0, 7);
            var rest = root.apps.filter(function (a) { return recent.indexOf(a) < 0; });
            return { items: recent.concat(rest).map(root.appItem), caption: recent.length ? "Sık kullanılanlar" : "Uygulamalar" };
        }

        var out = [];
        var calc = root.c("launcher.calculator", true) ? L.calculate(raw) : null;
        if (calc)
            out.push({ title: calc.shown, sub: raw.trim().replace(/^=+/, "").trim() + " · Enter: panoya kopyala",
                       glyph: "calculate", score: 1000, hint: "Kopyala", run: function () { root.copy(calc.value); } });

        root.apps.forEach(function (a) {
            var s = root.appScore(a, q);
            if (s) { var it = root.appItem(a); it.score = s + root.bonus(a.key); out.push(it); }
        });

        (root.c("launcher.windows", true) ? root.windowsList() : []).forEach(function (w) {
            var s = Math.max(L.match(q, L.fold(w.title)), L.match(q, L.fold(w.cls)) * 0.9);
            if (!s) return;
            var e = DesktopEntries.heuristicLookup(w.cls);
            out.push({ title: w.title || w.cls, sub: "Açık pencere · " + (e ? e.name : w.cls) + " · alan " + w.ws.replace("special:", ""),
                       icon: e ? e.icon : "", glyph: e ? "" : "select_window", score: s * 0.92 - 2, hint: "Geç",
                       run: function () { root.hypr('hl.dsp.focus({ window = "address:' + w.addr + '" })'); } });
        });

        (root.c("launcher.commands", true) ? root.commands() : root.powerItems()).forEach(function (c) {
            var s = root.keyedScore(c, q);
            if (s) { c.score = s * 0.9; out.push(c); }
        });

        out.sort(function (a, b) { return b.score - a.score; });
        var n = out.length - (calc ? 1 : 0);
        if (root.c("launcher.web", true))
            out.push({ title: "Web'de ara: “" + raw.trim() + "”", sub: "Varsayılan arama motoru · " + root.browser, glyph: "travel_explore", hint: "Ara",
                       run: function () { root.spawn([P.uwsmApp, "--", root.browser, "--search", raw.trim()]); } });
        return { items: out, caption: n ? n + " sonuç" : (calc ? "Hesap" : "Eşleşen sonuç yok") };
    }
    readonly property var rows: root.results.items

    function step(d) {
        if (root.rows.length)
            root.sel = Math.max(0, Math.min(root.rows.length - 1, root.sel + d));
    }
    // Komut kapanış hareketi bitince çalışır (ekran görüntüsü başlatıcıyı çekmesin).
    property var pending: null
    Timer { id: pendingRun; interval: root.dur(R.Motion.morph) + 60; onTriggered: { if (root.pending) root.pending(); root.pending = null; } }
    function activate() {
        var it = root.rows[Math.min(root.sel, root.rows.length - 1)];
        if (!it || !it.run)
            return;
        if (typeof it.key === "string")
            root.bump(it.key);
        if (it.keep) { it.run(); return; }
        root.hide();
        if (it.delay) { root.pending = it.run; pendingRun.restart(); }
        else it.run();
    }
    function enterActions() {
        var it = root.rows[root.sel];
        if (!it || !it.actions)
            return;
        root.stack = root.stack.concat([{ items: it.actions, caption: it.title + " · eylemler" }]);
        field.text = "";
        root.sel = 0;
    }
    function back() {
        if (root.stack.length) { root.stack = root.stack.slice(0, -1); field.text = ""; root.sel = 0; return true; }
        return false;
    }

    // ── görünüm ─────────────────────────────────────────────────────────────
    // Hafif karartma: kart öne çıksın.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, root.c("launcher.dim", 0.22) * root.p)
    }

    RectangularShadow {
        anchors.fill: pill
        radius: pill.radius
        blur: 32
        spread: 0
        offset: Qt.vector2d(0, 12)
        color: Qt.rgba(0, 0, 0, 0.45)
        opacity: root.p
        scale: pill.scale
    }

    Rectangle {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        // Kor Merkezi → Başlatıcı → Konum: üst (ekranın %20'si) ya da tam orta.
        y: Math.round((root.c("launcher.position", "top") === "center" ? (root.height - root.panelH) / 2 : root.height * 0.2) - 12 * (1 - root.p))
        width: root.panelW
        height: root.panelH
        radius: 16
        color: Qt.rgba(root.fill.r, root.fill.g, root.fill.b, root.c("launcher.opacity", 0.82)) // yuzey-cam
        border.width: 1
        border.color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.08) // cizgi-cam
        opacity: root.p
        scale: 0.96 + 0.04 * root.p
        clip: true

        // Kart içine tık dışarı tıkı sayılmasın.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        // arama satırı
        Rectangle {
            id: searchRow
            x: root.pad
            y: root.pad
            width: root.panelW - 2 * root.pad
            height: root.searchH
            radius: 10
            color: root.raised

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                Pill.MaterialIcon {
                    text: root.mode === "power" ? "power_settings_new" : (root.query.indexOf(">") === 0 ? "terminal" : "search")
                    color: root.dim
                    font.pixelSize: 19
                }
                TextInput {
                    id: field
                    Layout.fillWidth: true
                    color: root.ink
                    selectionColor: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35)
                    cursorDelegate: Rectangle { width: 2; color: root.accent }
                    font.family: root.face
                    font.pixelSize: 16
                    selectByMouse: true
                    clip: true
                    onTextChanged: if (text !== root.query) root.query = text
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: field.text.length === 0
                        text: root.stack.length ? "Eylem ara…"
                            : (root.mode === "power" ? "Güç…" : "Uygulama, pencere ya da komut ara…")
                        color: root.faint
                        font: field.font
                    }
                    Keys.onPressed: e => {
                        var k = e.key;
                        if (k === Qt.Key_Escape) { if (!root.back()) root.hide(); }
                        else if (k === Qt.Key_Return || k === Qt.Key_Enter) root.activate();
                        else if (k === Qt.Key_Down) root.step(1);
                        else if (k === Qt.Key_Up) root.step(-1);
                        else if (k === Qt.Key_PageDown) root.step(root.visibleRows);
                        else if (k === Qt.Key_PageUp) root.step(-root.visibleRows);
                        else if (k === Qt.Key_Tab) root.enterActions();
                        else if (k === Qt.Key_Backspace && field.text.length === 0 && root.back()) {}
                        else return;
                        e.accepted = true;
                    }
                }
                // sağda bağlam: "Sık kullanılanlar", "12 sonuç", "Güç"…
                Text {
                    text: root.results.caption
                    color: root.faint
                    font.family: root.face
                    font.pixelSize: 11
                }
            }
        }

        // liste
        ListView {
            id: list
            x: root.pad
            y: root.pad + root.searchH + 8
            width: root.panelW - 2 * root.pad
            height: root.listH
            spacing: 2
            clip: true
            model: ScriptModel { values: root.rows }
            // Seçim root.sel; ListView'in kendi currentIndex'i model değişince
            // yeniden yazılır ve Enter başka satırı açardı (Kairos'taki ders).
            currentIndex: -1
            highlightFollowsCurrentItem: false
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: root.rowH * 8

            Connections {
                target: root
                function onSelChanged() { list.positionViewAtIndex(root.sel, ListView.Contain); }
            }
            // seçim: turuncu %14 dolgu, yumuşak kayar
            highlight: Rectangle {
                y: root.sel * (root.rowH + 2)
                width: list.width
                height: root.rowH
                radius: 10
                color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.14)
                Behavior on y {
                    enabled: !root.settling && !R.Motion.reduce
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
            }

            delegate: Item {
                id: rowItem
                required property int index
                required property var modelData
                width: ListView.view.width
                height: root.rowH
                readonly property bool on: rowItem.index === root.sel
                readonly property color badge: root.tone(rowItem.modelData.tone)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    // 32 px kare simge kutusu (seçiliyken zemin + cizgi kenarı)
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 8
                        color: rowItem.on ? root.base : root.raised
                        border.width: rowItem.on ? 1 : 0
                        border.color: root.line
                        IconImage {
                            anchors.centerIn: parent
                            visible: !rowItem.modelData.glyph
                            implicitSize: 22
                            source: rowItem.modelData.glyph ? ""
                                : Quickshell.iconPath(rowItem.modelData.icon || "application-x-executable", "application-x-executable")
                        }
                        Pill.MaterialIcon {
                            anchors.centerIn: parent
                            visible: !!rowItem.modelData.glyph
                            text: rowItem.modelData.glyph || ""
                            color: rowItem.badge
                            font.pixelSize: 17
                        }
                    }
                    Column {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            width: parent.width
                            text: rowItem.modelData.title || ""
                            color: root.ink
                            font.family: root.face
                            font.pixelSize: 14
                            font.weight: rowItem.on ? Font.DemiBold : Font.Medium
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            visible: text.length > 0
                            text: rowItem.modelData.sub || ""
                            color: root.dim
                            font.family: root.face
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                    Text {
                        visible: rowItem.on && !!rowItem.modelData.run
                        text: "Enter · " + (rowItem.modelData.hint || "Aç")
                        color: root.accent
                        font.family: root.face
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.sel = rowItem.index
                    onClicked: { root.sel = rowItem.index; root.activate(); }
                }
            }
        }

        // ayırıcı + tuş ipuçları (Kor Merkezi → Başlatıcı → Alt satırda tuş ipuçları)
        Rectangle {
            visible: root.hints
            x: root.pad
            y: list.y + list.height + 8
            width: root.panelW - 2 * root.pad
            height: 1
            color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.06)
        }
        Row {
            visible: root.hints
            x: root.pad + 6
            y: list.y + list.height + 9 + (root.footerH - height) / 2
            spacing: 16
            Repeater {
                model: root.mode === "power"
                    ? [["↑↓", "seç"], ["Enter", "uygula"]]
                    : [["↑↓", "seç"], ["Tab", "eylemler"], ["=", "hesap"], [">", "komut"]]
                Text {
                    required property var modelData
                    textFormat: Text.StyledText
                    text: "<font color=\"" + root.ink + "\">" + modelData[0] + "</font>  " + modelData[1]
                    color: root.dim
                    font.family: root.face
                    font.pixelSize: 11
                }
            }
        }
        Text {
            visible: root.hints
            anchors.right: parent.right
            anchors.rightMargin: root.pad + 6
            y: list.y + list.height + 9 + (root.footerH - height) / 2
            textFormat: Text.StyledText
            text: "<font color=\"" + root.ink + "\">Esc</font>  kapat"
            color: root.dim
            font.family: root.face
            font.pixelSize: 11
        }
    }
}
