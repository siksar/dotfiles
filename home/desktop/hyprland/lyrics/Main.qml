pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Mpris

// Lyrics servisi: çalan MPRIS oyuncusunu seçer, şarkının senkron sözlerini
// LRCLIB'den çeker ve çalma saatini tutar. Arayüz yok; KorCard `service`
// özelliğiyle bu örneği okur.
Item {
    id: svc

    // ── oyuncu seçimi ───────────────────────────────────────────────────────
    // Kabuğun Media seçimiyle aynı mantık: çalan oyuncuya yapışık kalır, video
    // duvar kağıdını (mpvpaper) müzik saymaz.
    function isWallpaper(p) {
        return /\.(mp4|webm|mkv|gif)$/i.test(p.trackTitle || "");
    }
    function pick(players, cur) {
        const list = players.filter(p => p && !svc.isWallpaper(p));
        if (list.length === 0)
            return null;
        const curOk = cur && list.indexOf(cur) !== -1;
        if (curOk && cur.isPlaying)
            return cur;
        for (const p of list)
            if (p.isPlaying)
                return p;
        if (curOk && (cur.trackTitle || "").length > 0)
            return cur;
        for (const p of list)
            if ((p.trackTitle || "").length > 0)
                return p;
        return curOk ? cur : list[0];
    }
    property var player: null
    function repick() {
        const next = svc.pick(Mpris.players ? Mpris.players.values : [], svc.player);
        if (next !== svc.player)
            svc.player = next;
    }
    readonly property var playerSet: Mpris.players ? Mpris.players.values : []
    onPlayerSetChanged: svc.repick()
    Timer { interval: 1000; repeat: true; running: true; onTriggered: svc.repick() }
    Component.onCompleted: svc.repick()

    // MPRIS trackArtists bazı oyuncularda JS dizisi, bazılarında (Spotify) düz dize gelir;
    // dizeye .join çağrısı bağlamayı öldürür. İkisini de ele alır, yoksa trackArtist'e düşer.
    function joinArtists(artists, single) {
        if (artists && typeof artists.join === "function" && artists.length > 0)
            return artists.join(", ");
        if (artists && String(artists).length > 0)
            return String(artists);
        return single ? String(single) : "";
    }

    readonly property bool playing: player !== null && player.isPlaying
    readonly property string title: player ? (player.trackTitle || "") : ""
    readonly property string artist: player ? svc.joinArtists(player.trackArtists, player.trackArtist) : ""
    readonly property string album: player ? (player.trackAlbum || "") : ""
    readonly property string artUrl: player ? (player.trackArtUrl || "") : ""
    // Uzunluk bildirmeyen oynatıcı (Zen/Firefox sekmeleri) geçersiz değer döndürür: yalnız lengthSupported iken.
    readonly property real length: player && player.lengthSupported && player.length > 0 ? player.length : 0
    readonly property bool present: title.length > 0

    function toggle() { if (player && player.canTogglePlaying) player.togglePlaying(); }
    function next()   { if (player && player.canGoNext) player.next(); }
    function prev()   { if (player && player.canGoPrevious) player.previous(); }

    // ── çalma saati ─────────────────────────────────────────────────────────
    // MPRIS konumu yalnız sorulunca verir: 250 ms'de bir sorulur, aradaki
    // zaman interpolasyonla yürür ki satır vurgusu kesik kesik ilerlemesin.
    property real anchor: 0
    property real anchorMs: 0
    property real elapsed: 0

    function reanchor(pos) {
        svc.anchor = Math.max(0, pos);
        svc.anchorMs = Date.now();
        svc.elapsed = svc.anchor;
    }
    function estimate() {
        return svc.playing ? svc.anchor + (Date.now() - svc.anchorMs) / 1000 : svc.anchor;
    }
    function seek(seconds) {
        if (!svc.player || !svc.player.canSeek)
            return;
        const target = Math.max(0, svc.length > 0 ? Math.min(seconds, svc.length) : seconds);
        svc.player.position = target;
        svc.reanchor(target);
    }
    function stamp(seconds) {
        const t = Math.max(0, Math.floor(seconds));
        const r = t % 60;
        return Math.floor(t / 60) + ":" + (r < 10 ? "0" : "") + r;
    }

    // Saati okuyan biri yoksa (hypr-lyrics paneli kapalı) zamanlayıcılar durur; açılışta
    // oyuncudan yeniden çapalanır. Varsayılan true (okuyan olmasa da çalışır).
    property bool needClock: true
    readonly property bool clockLive: svc.playing && svc.needClock
    onNeedClockChanged: if (svc.needClock && svc.player) {
        svc.player.positionChanged();
        svc.reanchor(svc.player.position);
    }

    // estimate() burada yanlış: playing yeni değerini almıştır; duraklatmada bayat
    // çapayı, devam ettirmede duraklama süresi eklenmiş konumu verir. Oyuncunun konumu da
    // burada okunamaz: Quickshell durum değişince DBus'tan yeniden alana dek eski tabanı
    // verir (ölçüm 9 Kas: gerçek 3.0 iken duraklatmada 0.1, devamda 6.9). Önce yerel
    // hesap (eski playing değerine göre), konumu oyuncudan kısa bir beklemeden sonra oku.
    onPlayingChanged: {
        if (svc.playing)
            svc.reanchor(svc.anchor);
        else
            svc.reanchor(svc.anchor + (Date.now() - svc.anchorMs) / 1000);
        if (svc.player) {
            svc.player.positionChanged();
            settle.restart();
        }
    }
    Timer {
        id: settle
        interval: 300
        onTriggered: if (svc.player)
            svc.reanchor(svc.player.position)
    }
    onPlayerChanged: {
        svc.metaChanged();
        // Başka oyuncuya geçiş şarkı başı değil: saati onun konumundan sür.
        svc.trackAt = 0;
        svc.reanchor(svc.player ? svc.player.position : 0);
    }

    Timer {
        interval: 250
        repeat: true
        running: svc.clockLive
        onTriggered: {
            svc.player.positionChanged();
            const reported = svc.player.position;
            // Geçişten sonraki ~2 sn bazı oyuncular (Deezer) hâlâ önceki şarkının
            // konumunu bildirir; o an ileri sıçrayış kabul edilmez.
            if (Date.now() - svc.trackAt < 2000 && reported > svc.estimate() + 3)
                return;
            if (Math.abs(reported - svc.estimate()) > 0.35 || reported === 0)
                svc.reanchor(reported);
        }
    }
    Timer {
        interval: 50
        repeat: true
        running: svc.clockLive
        onTriggered: svc.elapsed = svc.estimate()
    }

    Connections {
        target: svc.player
        ignoreUnknownSignals: true
        function onTrackTitleChanged()  { svc.metaChanged(); }
        function onTrackArtistChanged() { svc.metaChanged(); }
        function onLengthChanged()      { svc.metaChanged(); }
        function onPostTrackChanged()   { svc.metaChanged(); }
    }

    // ── sözler ──────────────────────────────────────────────────────────────
    // status: idle | loading | ok (senkron) | plain (zamansız) | instrumental | none
    property string status: "idle"
    property var lines: []      // [{ t: saniye, text }]
    property var plain: []      // [string]
    readonly property bool synced: status === "ok" && lines.length > 0

    readonly property int index: {
        if (!svc.synced)
            return -1;
        const t = svc.elapsed;
        let found = -1;
        for (let i = 0; i < svc.lines.length; i++) {
            if (svc.lines[i].t <= t)
                found = i;
            else
                break;
        }
        return found;
    }

    property var cache: ({})    // trackKey → { res, len }
    property string shownKey: ""  // ekrandaki sözlerin şarkısı
    property int gen: 0           // her yeni istekte artar; eski yanıtlar atılır
    property real trackAt: 0      // son şarkı değişiminin zamanı (ms)

    function trackKey() {
        return (svc.artist + "\u0001" + svc.title).toLowerCase();
    }

    // Meta veri değişti. Şarkı başkaysa eski sözler HEMEN gider (yeni şarkının
    // saatiyle akmasın), havadaki istek geçersizleşir; asıl istek meta veri
    // otursun diye kısa bir beklemeden sonra (başlık, sanatçı, süre ayrı gelir).
    function metaChanged() {
        svc.sync();
        debounce.restart();
    }
    // Ekrandaki sözleri şimdiki şarkıya eşitle. fetch() de çağırır: meta veri
    // bazen değişim sinyali olmadan dolar (oyuncu boşken bağlanınca).
    function sync() {
        const k = svc.trackKey();
        if (k === svc.shownKey)
            return;
        // Saat yalnız gerçek geçişte (önceden bir şarkı vardı) başa alınır; ilk
        // dolumda oyuncunun konumu doğrudur, yoklama onu zaten okur.
        const wasSong = svc.shownKey.replace("\u0001", "").length > 0;
        svc.gen += 1;
        svc.shownKey = k;
        if (wasSong) {
            svc.trackAt = Date.now();
            svc.reanchor(0);
        }
        svc.apply(svc.present ? { status: "loading", lines: [], plain: [] }
                              : { status: "idle", lines: [], plain: [] });
    }

    Timer {
        id: debounce
        interval: 700
        onTriggered: svc.fetch()
    }

    function cleanTitle(t) {
        return t.replace(/\s*[\(\[](feat\.?|ft\.?|with|from|remaster|live|explicit|radio edit)[^\)\]]*[\)\]]/ig, "")
                .replace(/\s+-\s+.*(remaster|version|edit|mix|live).*$/i, "")
                .trim();
    }
    function firstArtist(a) {
        return a.split(/,| & | feat\.? | ft\.? | x /i)[0].trim();
    }

    // Senkron sözün zamanlaması ancak sürüm aynıysa tutar: süre ±3 sn.
    function lenOk(d) {
        return svc.length <= 0 || !d || Math.abs(d - svc.length) <= 3;
    }

    function fetch() {
        svc.sync();
        if (!svc.present)
            return;
        const k = svc.trackKey();
        const len = Math.round(svc.length);
        const hit = svc.cache[k];
        // Önbellek ancak aynı süreyle çekildiyse geçerli (süre sonradan gelirse yeniden).
        if (hit && (len <= 0 || (hit.len > 0 && Math.abs(hit.len - len) <= 3))) {
            if (k === svc.shownKey && svc.status === "loading")
                svc.apply(hit.res);
            return;
        }
        svc.gen += 1;
        const g = svc.gen;
        const still = () => g === svc.gen && svc.trackKey() === k;
        // keep=false: ağ/sunucu hatası, sonuç önbelleğe yazılmaz (sonraki denemede yeniden sorulur).
        const done = (res, keep) => {
            if (keep !== false) {
                const c = svc.cache;
                c[k] = { res: res, len: len };
                svc.cache = c;
            }
            if (k === svc.shownKey)
                svc.apply(res);
        };

        const artist = encodeURIComponent(svc.firstArtist(svc.artist));
        const track = encodeURIComponent(svc.cleanTitle(svc.title));
        const q = "artist_name=" + artist + "&track_name=" + track
                + (svc.album ? "&album_name=" + encodeURIComponent(svc.album) : "")
                + (len > 0 ? "&duration=" + len : "");
        svc.request("https://lrclib.net/api/get?" + q, (code, body) => {
            if (!still())
                return;
            if (code === 200 && body && body.instrumental) {
                done(svc.parse(body));
                return;
            }
            if (code === 200 && body && body.syncedLyrics && svc.lenOk(body.duration)) {
                done(svc.parse(body));
                return;
            }
            // Tam eşleşme yok: ara. Süresi tutan senkron sonuç; yoksa düz söz —
            // yanlış zamanlı senkron sözden iyidir.
            svc.request("https://lrclib.net/api/search?track_name=" + track + "&artist_name=" + artist, (c2, list) => {
                if (!still())
                    return;
                const netFail = (code !== 200 && code !== 404) || (c2 !== 200 && c2 !== 404);
                list = (c2 === 200 && Array.isArray(list)) ? list : [];
                const synced = list.filter(r => r.syncedLyrics && svc.lenOk(r.duration));
                if (svc.length > 0)
                    synced.sort((a, b) => Math.abs((a.duration || 0) - svc.length) - Math.abs((b.duration || 0) - svc.length));
                if (synced.length > 0) {
                    done(svc.parse(synced[0]));
                    return;
                }
                const plain = (code === 200 && body && body.plainLyrics) ? body
                            : list.find(r => r.plainLyrics);
                done(plain ? { status: "plain", lines: [], plain: String(plain.plainLyrics).split("\n") }
                           : { status: "none", lines: [], plain: [] }, !netFail);
            });
        });
    }

    function request(url, done) {
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE)
                return;
            let body = null;
            try { body = JSON.parse(x.responseText); } catch (e) {}
            done(x.status, body);
        };
        x.open("GET", url);
        x.setRequestHeader("Lrclib-Client", "hypr-lyrics/0.1.0");
        x.send();
    }

    function parse(r) {
        if (r.instrumental)
            return { status: "instrumental", lines: [], plain: [] };
        if (r.syncedLyrics) {
            const out = [];
            const re = /\[(\d+):(\d+(?:[.:]\d+)?)\]/g;
            for (const raw of String(r.syncedLyrics).split("\n")) {
                const stamps = [];
                let m;
                re.lastIndex = 0;
                while ((m = re.exec(raw)) !== null)
                    stamps.push(parseInt(m[1]) * 60 + parseFloat(m[2].replace(":", ".")));
                const text = raw.replace(re, "").trim();
                for (const t of stamps)
                    out.push({ t: t, text: text.length > 0 ? text : "♪" });
            }
            out.sort((a, b) => a.t - b.t);
            if (out.length > 0)
                return { status: "ok", lines: out, plain: [] };
        }
        if (r.plainLyrics)
            return { status: "plain", lines: [], plain: String(r.plainLyrics).split("\n") };
        return { status: "none", lines: [], plain: [] };
    }

    function apply(res) {
        svc.lines = res.lines;
        svc.plain = res.plain;
        svc.status = res.status;
    }
}
