// korctl köprüsü: GUI'nin tek veri kaynağı. Her çağrı ayrı süreç (JSON döner); ayar
// değişiklikleri anahtar başına kısılır — yoldayken gelen yeni değer kuyrukta bekler, böylece
// kaydırıcı sürüklemesi canlı kalır ama süreç yağmuru olmaz. "reload" türü (hyprctl reload)
// yalnız bırakınca gönderilir.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "Env.js" as Env

Singleton {
    id: b

    // ── şema ve değerler ────────────────────────────────────────────────────
    property var pages: []
    property var fields: ({})
    property var values: ({})
    property var built: ({})
    property var overrides: ({})
    property var pending: []
    property var pendingSystem: []
    property bool bootstrap: true
    property bool liveActive: false
    property bool loaded: false
    property string loadError: ""
    property var draft: ({})

    // ── sistem ve işler ─────────────────────────────────────────────────────
    property var sys: null
    property var opsState: null
    property var running: null
    property var logLines: []
    property var progress: null
    property string step: ""
    property var lastDone: null

    signal toast(string text, string kind)
    signal opFinished(var rec)

    function patch(obj, k, v) { var o = Object.assign({}, obj); if (v === undefined) delete o[k]; else o[k] = v; return o; }

    function same(a, c) {
        if (typeof a === "number" && typeof c === "number") return Math.abs(a - c) < 1e-9;
        return JSON.stringify(a) === JSON.stringify(c);
    }
    function value(key) { return (key in b.draft) ? b.draft[key] : b.values[key]; }
    function field(key) { return b.fields[key] || null; }
    function isDefault(key) { var f = b.fields[key]; return !f || b.same(b.value(key), f["default"]); }
    function isPending(key) { return b.pending.indexOf(key) >= 0; }
    function isLive(key) { var f = b.fields[key]; return !!(f && f.live); }
    function visible(key) {
        var f = b.fields[key];
        if (!f || !f.requires) return true;
        return !!b.value(f.requires);
    }
    function pageOf(key) { var f = b.fields[key]; return f ? f.page : ""; }

    // ── süreç ───────────────────────────────────────────────────────────────
    Component {
        id: procComp
        Process {
            id: p
            property var done: null
            property bool fired: false
            stdout: StdioCollector {
                onStreamFinished: {
                    if (p.fired) return;
                    p.fired = true;
                    var txt = this.text;
                    var obj = null;
                    try {
                        var lines = txt.trim().split("\n");
                        obj = JSON.parse(lines[lines.length - 1] || "null");
                    } catch (e) {
                        obj = { ok: false, error: "korctl çıktısı okunamadı", raw: txt.slice(-400) };
                    }
                    if (p.done) {
                        try { p.done(obj || { ok: false, error: "boş yanıt" }); }
                        catch (e2) { console.warn("korctl geri çağrı:", e2); }
                    }
                    p.destroy(50);
                }
            }
        }
    }
    function call(args, done) {
        var p = procComp.createObject(b, { command: Env.korctl.concat(args), done: done || null });
        p.running = true;
        return p;
    }

    // ── yükleme ─────────────────────────────────────────────────────────────
    function refresh() {
        b.call(["schema"], function (s) {
            if (!s || !s.pages) { b.loadError = "Şema okunamadı"; return; }
            var f = {};
            s.pages.forEach(function (pg) {
                (pg.groups || []).forEach(function (g) {
                    g.fields.forEach(function (fd) { f[fd.key] = Object.assign({ page: pg.id, group: g.title }, fd); });
                });
            });
            b.fields = f;
            b.pages = s.pages;
            b.refreshState();
        });
    }
    function refreshState() {
        b.call(["state"], function (st) {
            if (!st.ok) { b.loadError = st.error || "Durum okunamadı"; return; }
            b.values = st.values;
            b.built = st.built;
            b.overrides = st.overrides;
            b.pending = st.pending;
            b.pendingSystem = st.pendingSystem;
            b.bootstrap = st.bootstrap;
            b.liveActive = st.liveActive;
            b.loaded = true;
            if (st.problems && st.problems.length)
                b.toast(st.problems.length + " ayar şemaya uymuyor, varsayılan kullanılıyor", "warn");
        });
    }
    function refreshSys() { b.call(["sys"], function (r) { if (r.ok) b.sys = r; }); }

    // ── ayar yazma ──────────────────────────────────────────────────────────
    property var inflight: ({})
    property var queued: ({})
    function set(key, v, final) {
        var f = b.fields[key];
        if (!f) return;
        b.draft = b.patch(b.draft, key, v);
        if (f.live === "reload" && final === false) return;
        if (b.inflight[key]) { b.queued = b.patch(b.queued, key, { v: v }); return; }
        b.send(key, v);
    }
    function send(key, v) {
        b.inflight = b.patch(b.inflight, key, true);
        b.call(["set", key, JSON.stringify(v)], function (r) {
            b.inflight = b.patch(b.inflight, key, undefined);
            if (r.ok) {
                var nv = (r.values && key in r.values) ? r.values[key] : v;
                b.values = b.patch(b.values, key, nv);
                b.pending = r.pending || b.pending;
                b.pendingSystem = r.pendingSystem || b.pendingSystem;
                b.liveActive = !b.bootstrap;
                (r.applied || []).forEach(function (a) { if (a.note && a.applied === "none") b.toast(a.note, "info"); });
            } else {
                var err = (r.errors && r.errors.length) ? r.errors[0].error : (r.error || "yazılamadı");
                b.toast(b.labelOf(key) + ": " + err, "error");
            }
            if (b.queued[key]) {
                var q = b.queued[key];
                b.queued = b.patch(b.queued, key, undefined);
                b.send(key, q.v);
            } else if (key in b.draft && b.same(b.draft[key], v)) {
                // Yanıt beklerken yeniden sürüklenmişse (reload türü, final=false) taslak yenidir: silme.
                b.draft = b.patch(b.draft, key, undefined);
            }
        });
    }
    function setMany(obj, done) {
        b.call(["set-many", JSON.stringify(obj)], function (r) {
            // Kısmi başarı: geçerli anahtarlar yazıldı (r.values), geçersizler r.errors'ta.
            b.values = Object.assign({}, b.values, r.values || {});
            if (r.pending) b.pending = r.pending;
            if (r.pendingSystem) b.pendingSystem = r.pendingSystem;
            var d = Object.assign({}, b.draft);
            Object.keys(r.values || {}).forEach(function (k) { delete d[k]; });
            b.draft = d;
            if (!r.ok) {
                var e = r.errors && r.errors.length ? b.labelOf(r.errors[0].key) + ": " + r.errors[0].error : (r.error || "yazılamadı");
                b.toast(e + (r.errors && r.errors.length > 1 ? " (+" + (r.errors.length - 1) + ")" : ""), "error");
            }
            if (done) done(r);
        });
    }
    function reset(key) { b.set(key, b.fields[key]["default"], true); }
    function resetPage(page) {
        var obj = {};
        Object.keys(b.fields).forEach(function (k) { if (b.fields[k].page === page) obj[k] = b.fields[k]["default"]; });
        b.setMany(obj, function () { b.toast("Sayfa varsayılanlara döndü", "info"); });
    }
    function revert(key) { b.set(key, b.built[key], true); }
    function revertAll() {
        var obj = {};
        b.pending.forEach(function (k) { obj[k] = b.built[k]; });
        b.setMany(obj, function () { b.toast("Bekleyen değişiklikler geri alındı", "info"); });
    }
    function labelOf(key) { var f = b.fields[key]; return f ? f.label : key; }

    // ── işler (ops) ─────────────────────────────────────────────────────────
    function startOp(name) {
        b.call(["ops", "start", name], function (r) {
            if (!r.ok) { b.toast(r.error || "başlatılamadı", "error"); return; }
            b.running = r.running;
            b.logLines = [];
            b.progress = null;
            b.step = "";
            b.tail(r.running.log);
        });
    }
    function cancelOp() { b.call(["ops", "cancel"], function () { b.pollOps(); }); }
    function pollOps() {
        b.call(["ops", "status"], function (r) {
            if (!r.ok) return;
            var wasRunning = b.running !== null;
            b.opsState = r;
            b.running = r.running;
            if (r.running && (!b.tailer || b.tailPath !== r.running.log)) b.tail(r.running.log);
            if (wasRunning && !r.running) {
                b.lastDone = r.last;
                tailStop.restart();
                b.refreshState();
                b.refreshSys();
                b.opFinished(r.last);
                if (r.last) b.toast((r.last.label || r.last.name) + (r.last.ok ? " tamamlandı" : " başarısız"), r.last.ok ? "success" : "error");
            }
        });
    }
    Timer { interval: 1500; repeat: true; running: b.running !== null; onTriggered: b.pollOps() }
    Timer { id: tailStop; interval: 1200; onTriggered: b.stopTail() }

    // Günlük izleyici: her dosya için yeni `tail -F` süreci (aynı süreci kapat-aç yapmak başlatmıyor).
    property string tailPath: ""
    property var tailer: null
    function stopTail() {
        if (b.tailer) { b.tailer.running = false; b.tailer.destroy(100); b.tailer = null; }
    }
    function tail(path) {
        tailStop.stop(); // önceki işin "durdur" zamanlayıcısı yeni izleyiciyi öldürmesin
        b.stopTail();
        b.tailPath = path;
        b.lineBuf = [];
        b.logLines = [];
        b.tailer = tailComp.createObject(b, { command: ["tail", "-n", "+1", "-F", path] });
        b.tailer.running = true;
    }
    // Satırlar tampona birikir, 120 ms'de bir yeni dizi olarak yayınlanır: aynı diziyi geri
    // atamak QML'de değişiklik sayılmıyor, satır başına kopya da hızlı derleme günlüğünde pahalı.
    property var lineBuf: []
    function pushLine(line) {
        if (line.indexOf("@@PROG ") === 0) { try { b.progress = JSON.parse(line.slice(7)); } catch (e) {} return; }
        if (line.indexOf("@@STEP ") === 0) { b.step = line.slice(7); line = "▶ " + b.step; }
        else if (line.indexOf("@@DONE") === 0) { try { b.lastDone = JSON.parse(line.slice(7)); } catch (e) {} return; }
        b.lineBuf.push(line);
        if (!flush.running) flush.start();
    }
    Timer {
        id: flush
        interval: 120
        onTriggered: {
            if (!b.lineBuf.length) return;
            var l = b.logLines.concat(b.lineBuf);
            b.lineBuf = [];
            if (l.length > 4000) l = l.slice(l.length - 3000);
            b.logLines = l;
        }
    }
    Component {
        id: tailComp
        Process { stdout: SplitParser { onRead: data => b.pushLine(data) } }
    }
    function loadLastLog(name) {
        var dir = b.opsState && b.opsState.logDir ? b.opsState.logDir : Quickshell.env("HOME") + "/.local/state/kor/ops";
        b.tail(dir + "/" + name + ".log");
        tailStop.restart();
    }

    Component.onCompleted: { b.refresh(); b.refreshSys(); b.pollOps(); }
}
