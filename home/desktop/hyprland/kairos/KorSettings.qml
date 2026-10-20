// Kor Merkezi ayarları (18 Eki 2026): inşa edilen değerler (Paths.js korBuilt, lib/kor'dan) +
// canlı katman (~/.local/state/kor/live.json, korctl yazar). Damga etkin nesille tutarsa canlı
// değerler kazanır — Kor Merkezi'nde kaydırılan her şey adaya anında gelir; yeni nesle geçince
// eski katman kendiliğinden düşer. Değer yoksa çağıranın varsayılanı (get(yol, varsayılan)).

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "Paths.js" as P

Scope {
    id: ks

    property var built: ({})
    property string builtStamp: ""
    property var live: null
    property real liveWritten: 0 // µs (korctl): int 32 bit taşar

    readonly property bool liveActive: ks.live !== null && ks.builtStamp !== "" && ks.live.stamp === ks.builtStamp
    readonly property var v: ks.liveActive && ks.live.values ? ks.live.values : ks.built

    // get("bar.height", 36): iç içe yol; tip tutmazsa varsayılan.
    function get(path, def) {
        var cur = ks.v;
        var parts = path.split(".");
        for (var i = 0; i < parts.length; i++) {
            if (cur === null || cur === undefined || typeof cur !== "object" || !(parts[i] in cur))
                return def;
            cur = cur[parts[i]];
        }
        if (def !== undefined && cur !== null && typeof def !== typeof cur)
            return def;
        return cur;
    }

    readonly property string livePath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/kor/live.json"

    FileView {
        id: builtFile
        path: P.korBuilt || ""
        printErrors: false
        onLoaded: {
            try {
                var b = JSON.parse(builtFile.text());
                ks.built = b.values || {};
                ks.builtStamp = b.stamp || "";
            } catch (e) {}
        }
    }

    FileView {
        id: liveFile
        path: ks.livePath
        watchChanges: true
        printErrors: false
        onFileChanged: liveFile.reload()
        onLoaded: ks.parseLive()
        onLoadFailed: ks.live = null
    }

    function parseLive() {
        try {
            var l = JSON.parse(liveFile.text());
            if (l && l.written !== ks.liveWritten) {
                ks.liveWritten = l.written || 0;
                ks.live = l;
            }
        } catch (e) {}
    }

    // korctl dosyayı rename ile değiştirir; izleyici bunu kaçırırsa diye seyrek yoklama.
    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: liveFile.reload()
    }
}
