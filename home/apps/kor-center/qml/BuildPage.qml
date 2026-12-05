// İnşa ve test: doğrula → inşa et → test et → uygula; canlı günlük, ilerleme, kapanış farkı,
// nesiller ve iş geçmişi. Yetki isteyen işler (test/uygula/geri al/çöp) parola penceresi açar.
import QtQuick

Item {
    id: bp
    property var page: null

    Timer { interval: 4000; repeat: true; running: Backend.running === null; triggeredOnStart: true; onTriggered: Backend.pollOps() }
    // Görünen günlüğün iş adı (geçmişten açılan başka iş olabilir); bilinmiyorsa boş.
    function logName() { return Backend.tailPath ? Backend.tailPath.split("/").pop().replace(/\.log$/, "") : ""; }
    property var gens: []
    function loadGens() { Backend.call(["gens"], function (r) { if (r.ok) bp.gens = r.generations; }); }
    Component.onCompleted: { loadGens(); syncLog(); }
    // Sayfa açılınca: iş yoksa son işin günlüğünü göster (boş konsol yerine).
    property bool autoLoaded: false
    Connections {
        target: Backend
        function onOpsStateChanged() {
            if (bp.autoLoaded || !Backend.opsState) return;
            bp.autoLoaded = true;
            if (!Backend.running && Backend.logLines.length === 0 && Backend.opsState.last)
                Backend.loadLastLog(Backend.opsState.last.name);
        }
    }
    Connections { target: Backend; function onOpFinished(rec) { bp.loadGens(); } }

    // Günlük görünümü: Backend her flush'ta yeni dizi atar; ListView'a doğrudan bağlamak modeli
    // sıfırlayıp kaydırmayı başa atar. Yerel ListModel'e yalnız eklenen satırlar yazılır.
    ListModel { id: logModel }
    property var shown: []   // modele yansıyan son dizi (Backend dizileri yerinde değişmez)
    function syncLog() {
        var n = Backend.logLines, p = bp.shown, c = p.length;
        bp.shown = n;
        if (n.length === 0) { if (c > 0) logModel.clear(); return; }
        var k = -1, i, m;
        if (c > 0) {
            // 4000 aşılınca Backend baştan kırpar: eski dizinin k'dan sonrası yeni dizinin başıdır
            // (tekrarlı satırlar uçları eşleştirebilir; adayın tamamı doğrulanır).
            for (i = 0; i < c && c - i <= n.length; i++) {
                if (p[i] !== n[0]) continue;
                for (m = 1; m < c - i && p[i + m] === n[m]; m++);
                if (m >= c - i) { k = i; break; }
            }
        } else k = 0;
        if (k < 0) { logModel.clear(); k = 0; c = 0; }
        else if (k > 0) { logModel.remove(0, k); c -= k; }
        var add = [];
        for (i = c; i < n.length; i++) add.push({ line: n[i] });
        if (add.length) logModel.append(add);
    }
    Connections { target: Backend; function onLogLinesChanged() { bp.syncLog(); } }

    readonly property var ops: [
        { id: "eval", icon: "fact_check", title: "Doğrula", sub: "Sistem + Home Manager eval", priv: false },
        { id: "lint", icon: "spellcheck", title: "Lint", sub: "statix + deadnix", priv: false },
        { id: "verify", icon: "verified", title: "Tam doğrulama", sub: "verify-context.sh", priv: false },
        { id: "build", icon: "construction", title: "İnşa et", sub: "Yeni nesli derle, etkinleştirme", priv: false, main: true },
        { id: "test", icon: "science", title: "Test et", sub: "Geçici etkinleştir; açılışta eskiye döner", priv: true, main: true },
        { id: "switch", icon: "rocket_launch", title: "Uygula", sub: "İnşa et + kalıcı etkinleştir", priv: true, main: true, primary: true },
        { id: "boot", icon: "restart_alt", title: "Sonraki açılışta", sub: "Önyükleme girdisi, şimdi değil", priv: true },
        { id: "rollback", icon: "undo", title: "Geri al", sub: "Önceki nesle dön", priv: true, danger: true },
        { id: "update", icon: "update", title: "Güncelle", sub: "nix flake update (flake.lock)", priv: false },
        { id: "gc", icon: "delete_sweep", title: "Çöp topla", sub: "Eski nesiller ve depo", priv: true }
    ]
    property string confirm: ""

    component OpTile: Rectangle {
        id: tile
        required property var modelData
        readonly property bool isRunning: Backend.running !== null && Backend.running.name === tile.modelData.id
        readonly property bool locked: Backend.running !== null && !tile.isRunning
        readonly property bool asking: bp.confirm === tile.modelData.id
        height: 86
        radius: 16
        color: tile.isRunning ? Theme.alpha(Theme.accent, 0.16)
            : tile.modelData.primary ? (ta.containsMouse && !tile.locked ? Qt.lighter(Theme.accent, 1.06) : Theme.accent)
            : ta.containsMouse && !tile.locked ? Theme.surface2 : Theme.surface
        border.width: 1
        border.color: tile.isRunning ? Theme.alpha(Theme.accent, 0.6) : tile.asking ? Theme.error : Theme.hairline
        opacity: tile.locked ? 0.45 : 1
        scale: ta.pressed && !tile.locked ? 0.98 : 1
        Behavior on color { ColorAnimation { duration: Theme.quick } }
        Behavior on opacity { NumberAnimation { duration: Theme.med } }
        Behavior on scale { NumberAnimation { duration: 140 } }
        readonly property color fg: tile.modelData.primary && !tile.isRunning ? Theme.onAccent : tile.modelData.danger ? Theme.error : Theme.ink
        Row {
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14
            Rectangle {
                width: 42; height: 42; radius: 13
                color: tile.modelData.primary && !tile.isRunning ? Theme.alpha(Theme.onAccent, 0.14) : Theme.alpha(tile.modelData.danger ? Theme.error : Theme.accent, 0.14)
                Icon { anchors.centerIn: parent; visible: !tile.isRunning; text: tile.modelData.icon; size: 22; color: tile.modelData.primary ? tile.fg : tile.modelData.danger ? Theme.error : Theme.accent; fill: 1 }
                Spinner { anchors.centerIn: parent; visible: tile.isRunning; size: 20 }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Row {
                    spacing: 6
                    Txt { text: tile.asking ? "Emin misin? Tekrar tıkla" : tile.modelData.title; strong: true; size: 14; color: tile.asking ? Theme.error : tile.fg }
                    Icon { visible: tile.modelData.priv; text: "lock"; size: 13; color: tile.modelData.primary ? tile.fg : Theme.faint; anchors.verticalCenter: parent.verticalCenter }
                }
                Txt { text: tile.isRunning ? (Backend.step || "çalışıyor…") : tile.modelData.sub; size: 11; color: tile.modelData.primary && !tile.isRunning ? Theme.alpha(Theme.onAccent, 0.75) : Theme.dim; width: tile.width - 90; elide: Text.ElideRight }
            }
        }
        MouseArea {
            id: ta
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: tile.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: {
                if (tile.locked) return;
                if (tile.isRunning) return;
                if (tile.modelData.danger || tile.modelData.id === "gc") {
                    if (bp.confirm !== tile.modelData.id) { bp.confirm = tile.modelData.id; confirmReset.restart(); return; }
                }
                bp.confirm = "";
                Backend.startOp(tile.modelData.id);
            }
        }
    }
    Timer { id: confirmReset; interval: 4000; onTriggered: bp.confirm = "" }

    Flickable {
        anchors.fill: parent
        contentHeight: col.implicitHeight + 60
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            x: 36
            width: bp.width - 72
            topPadding: 28
            spacing: 18

            PageHeader {
                page: bp.page
                Chip { visible: Backend.pending.length > 0; kind: "warn"; icon: "pending_actions"; text: Backend.pending.length + " değişiklik bekliyor" }
                Btn { visible: Backend.running !== null; kind: "danger"; small: true; icon: "stop_circle"; text: "İptal"; onClicked: Backend.cancelOp() }
            }

            // ── ana akış: inşa → test → uygula ─────────────────────────────
            Grid {
                width: parent.width
                columns: 3
                spacing: 12
                readonly property real w: (width - 2 * spacing) / 3
                Repeater {
                    model: bp.ops.filter(function (o) { return o.main; })
                    OpTile { width: parent.w }
                }
            }
            Grid {
                width: parent.width
                columns: 4
                spacing: 12
                readonly property real w: (width - 3 * spacing) / 4
                Repeater {
                    model: bp.ops.filter(function (o) { return !o.main; })
                    OpTile { width: parent.w; height: 72 }
                }
            }

            // Yedek yol: parola penceresi çıkmadıysa (polkit ajanı yok) aynı işi terminalde sudo ile.
            Rectangle {
                visible: !!(Backend.lastDone && !Backend.lastDone.ok && Backend.lastDone.auth) || (Backend.opsState && Backend.opsState.lastBuild && !Backend.running)
                width: parent.width; height: 52; radius: 14
                color: Theme.alpha(Theme.info, 0.08)
                border.width: 1; border.color: Theme.alpha(Theme.info, 0.25)
                Row {
                    x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    Icon { text: "key"; color: Theme.info; size: 18; anchors.verticalCenter: parent.verticalCenter }
                    Txt {
                        anchors.verticalCenter: parent.verticalCenter
                        size: 12; color: Theme.dim
                        text: Backend.lastDone && Backend.lastDone.auth ? "Parola penceresi açılmadı ya da kapatıldı. Son inşayı terminalde sudo ile etkinleştirebilirsin:"
                            : "Parola penceresi çıkmazsa son inşa terminalde sudo ile de etkinleştirilebilir:"
                    }
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                    Btn { small: true; kind: "ghost"; icon: "terminal"; text: "Test (sudo)"; onClicked: Backend.call(["terminal", "test"], function (r) { if (!r.ok) Backend.toast(r.error, "error"); }) }
                    Btn { small: true; kind: "ghost"; icon: "terminal"; text: "Uygula (sudo)"; onClicked: Backend.call(["terminal", "switch"], function (r) { if (!r.ok) Backend.toast(r.error, "error"); }) }
                }
            }

            // ── ilerleme + günlük ──────────────────────────────────────────
            Card {
                id: logCard
                title: Backend.running ? Backend.running.label : (Backend.lastDone ? (Backend.lastDone.label || Backend.lastDone.name) + (Backend.lastDone.ok ? " — tamamlandı" : " — başarısız") : "Günlük")
                icon: Backend.running ? "terminal" : Backend.lastDone ? (Backend.lastDone.ok ? "task_alt" : "error") : "terminal"
                subtitle: Backend.running ? (Backend.step || "başlıyor…") : (Backend.opsState && Backend.opsState.last ? "Son iş günlüğü" : "Bir iş başlatınca çıktısı burada akar")
                header: [
                    Btn { small: true; kind: "ghost"; icon: "content_copy"; text: "Kopyala"; visible: Backend.logLines.length > 0
                          onClicked: Backend.call(bp.logName() ? ["copy-log", bp.logName()] : ["copy-log"], function (r) { if (r.ok) Backend.toast("Günlük panoya kopyalandı", "success"); else Backend.toast(r.error || "kopyalanamadı", "error"); }) },
                    Btn { small: true; kind: "ghost"; icon: "history"; text: "Son günlük"; visible: Backend.running === null && Backend.opsState && Backend.opsState.last
                          onClicked: Backend.loadLastLog(Backend.opsState.last.name) }
                ]

                // ilerleme
                Item {
                    visible: Backend.running !== null
                    width: parent.width
                    height: 44
                    readonly property var p: Backend.progress
                    readonly property var b: p && p.builds ? p.builds : [0, 0, 0]
                    readonly property var d: p && p.downloads ? p.downloads : [0, 0, 0]
                    readonly property real frac: (b[1] + d[1]) > 0 ? (b[0] + d[0]) / (b[1] + d[1]) : 0
                    Rectangle {
                        x: 18; y: 8
                        width: parent.width - 36; height: 8; radius: 4
                        color: Theme.line
                        Rectangle {
                            width: Math.max(8, parent.width * parent.parent.frac)
                            height: parent.height; radius: 4
                            color: Theme.accent
                            Behavior on width { NumberAnimation { duration: Theme.slow; easing.type: Theme.easeIn } }
                        }
                        // belirsiz ilerleme: eval sırasında kayan parıltı
                        Rectangle {
                            visible: parent.parent.frac === 0
                            width: 80; height: parent.height; radius: 4
                            color: Theme.alpha(Theme.accent, 0.6)
                            SequentialAnimation on x {
                                running: parent.visible; loops: Animation.Infinite
                                NumberAnimation { from: 0; to: logCard.width - 116; duration: 1400; easing.type: Easing.InOutSine }
                                NumberAnimation { from: logCard.width - 116; to: 0; duration: 1400; easing.type: Easing.InOutSine }
                            }
                        }
                    }
                    Txt {
                        x: 18; y: 22
                        size: 11; color: Theme.dim
                        text: {
                            var s = [];
                            if (parent.b[1]) s.push("derleme " + parent.b[0] + "/" + parent.b[1] + (parent.b[2] ? " (" + parent.b[2] + " sürüyor)" : ""));
                            if (parent.d[1]) s.push("indirme " + parent.d[0] + "/" + parent.d[1]);
                            var cur = parent.p && parent.p.current ? String(parent.p.current) : "";
                            cur = cur.replace(/^building '\/nix\/store\/[a-z0-9]{32}-/, "").replace(/\.drv'.*$/, "").replace(/^copying path '\/nix\/store\/[a-z0-9]{32}-/, "↓ ").replace(/' from.*$/, "");
                            if (cur) s.push(cur);
                            return s.join(" · ") || "Nix değerlendiriyor…";
                        }
                        width: parent.width - 36
                        elide: Text.ElideRight
                    }
                }

                // konsol
                Rectangle {
                    x: 12
                    width: parent.width - 24
                    height: 380
                    radius: 12
                    color: Theme.alpha(Theme.bg, 0.9)
                    border.width: 1; border.color: Theme.hairline
                    clip: true
                    Txt {
                        anchors.centerIn: parent
                        visible: Backend.logLines.length === 0
                        text: "Henüz çıktı yok"
                        color: Theme.faint
                    }
                    ListView {
                        id: log
                        anchors.fill: parent
                        anchors.margins: 12
                        model: logModel
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        property bool follow: true
                        onMovementEnded: follow = atYEnd
                        onCountChanged: if (follow) Qt.callLater(positionViewAtEnd)
                        delegate: Text {
                            required property string line
                            width: log.width
                            text: line
                            wrapMode: Text.WrapAnywhere
                            textFormat: Text.PlainText
                            font.family: Theme.mono
                            font.pixelSize: 12
                            renderType: Text.NativeRendering
                            color: /error|HATA|failed|başarısız/i.test(line) ? Theme.error
                                : /^warning|uyarı/i.test(line) ? Theme.warn
                                : line.indexOf("▶") === 0 ? Theme.accent
                                : line.indexOf("$ ") === 0 || line.indexOf("──") === 0 ? Theme.faint
                                : line.indexOf("▸") === 0 ? Theme.info
                                : /^\s*[\w.+-]+: .*(→|∅|ε)/.test(line) ? Theme.success
                                : Theme.ink
                        }
                    }
                    IconBtn {
                        visible: !log.follow && Backend.logLines.length > 0
                        anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 10
                        icon: "vertical_align_bottom"; tip: "Sona git"; active: true
                        onClicked: { log.follow = true; log.positionViewAtEnd(); }
                    }
                }
                Item { width: 1; height: 12 }
            }

            Row {
                width: parent.width
                spacing: 18

                // ── son inşa ───────────────────────────────────────────────
                Card {
                    id: buildCard
                    width: (parent.width - 18) * 0.42
                    title: "Son inşa"
                    icon: "inventory"
                    readonly property var lb: Backend.opsState ? Backend.opsState.lastBuild : null
                    Column {
                        x: 18
                        width: parent.width - 36
                        bottomPadding: 16
                        spacing: 8
                        readonly property var lb: buildCard.lb
                        Txt { visible: !parent.lb; text: "Henüz inşa yok"; color: Theme.dim; size: 12 }
                        Row {
                            visible: !!parent.lb
                            spacing: 18
                            Column {
                                Txt { text: buildCard.lb ? buildCard.lb.diff.changes : ""; size: 22; strong: true }
                                Txt { text: "paket değişti"; size: 11; color: Theme.dim }
                            }
                            Column {
                                Txt { text: buildCard.lb ? (buildCard.lb.diff.deltaMiB > 0 ? "+" : "") + buildCard.lb.diff.deltaMiB + " MiB" : ""; size: 22; strong: true }
                                Txt { text: "kapanış boyutu"; size: 11; color: Theme.dim }
                            }
                        }
                        Txt {
                            visible: !!parent.lb
                            width: parent.width
                            text: parent.lb ? parent.lb.path : ""
                            font.family: Theme.mono; size: 11; color: Theme.faint
                            elide: Text.ElideMiddle
                        }
                        Chip { visible: !!(parent.lb && parent.lb.same); kind: "ok"; icon: "check"; text: "etkin nesille aynı" }
                    }
                }

                // ── nesiller ───────────────────────────────────────────────
                Card {
                    width: (parent.width - 18) * 0.58
                    title: "Nesiller"
                    icon: "layers"
                    subtitle: bp.gens.length + " sistem nesli"
                    Column {
                        x: 10
                        width: parent.width - 20
                        bottomPadding: 12
                        spacing: 2
                        Repeater {
                            model: bp.gens.slice(0, 8)
                            Rectangle {
                                id: gr
                                required property var modelData
                                width: parent.width; height: 36; radius: 9
                                color: gr.modelData.current ? Theme.alpha(Theme.accent, 0.1) : "transparent"
                                Row {
                                    x: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 12
                                    Txt { text: "#" + gr.modelData.n; strong: true; width: 44; font.features: { "tnum": 1 } }
                                    Txt { text: gr.modelData.date; size: 12; color: Theme.dim; width: 120 }
                                    Txt { text: gr.modelData.label; size: 11; color: Theme.faint; font.family: Theme.mono; width: 200; elide: Text.ElideRight }
                                }
                                Row {
                                    anchors.right: parent.right; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4
                                    Chip { visible: gr.modelData.current; kind: "accent"; text: "etkin" }
                                    Chip { visible: gr.modelData.booted; kind: "info"; text: "açılış" }
                                    Chip { visible: gr.modelData["default"] && !gr.modelData.current; kind: "warn"; text: "varsayılan" }
                                }
                            }
                        }
                    }
                }
            }

            // ── geçmiş ─────────────────────────────────────────────────────
            Card {
                title: "İş geçmişi"
                icon: "history"
                Column {
                    x: 10
                    width: parent.width - 20
                    bottomPadding: 12
                    spacing: 2
                    Txt { visible: !(Backend.opsState && Backend.opsState.history && Backend.opsState.history.length); text: "Henüz iş yok"; color: Theme.dim; size: 12; leftPadding: 8; bottomPadding: 6 }
                    Repeater {
                        model: Backend.opsState && Backend.opsState.history ? Backend.opsState.history.slice(0, 10) : []
                        Rectangle {
                            id: hr
                            required property var modelData
                            width: parent.width; height: 34; radius: 9
                            color: ha.containsMouse ? Theme.hover : "transparent"
                            Row {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12
                                Icon { text: hr.modelData.ok ? "check_circle" : (hr.modelData.cancelled ? "cancel" : "error"); size: 16; fill: 1; color: hr.modelData.ok ? Theme.success : Theme.error }
                                Txt { text: hr.modelData.label || hr.modelData.name; width: 220 }
                                Txt {
                                    text: {
                                        var d = new Date(hr.modelData.finished * 1000);
                                        var dur = hr.modelData.started ? Math.round(hr.modelData.finished - hr.modelData.started) : 0;
                                        return Qt.formatDateTime(d, "dd.MM HH:mm") + (dur ? " · " + (dur >= 60 ? Math.floor(dur / 60) + " dk " : "") + dur % 60 + " sn" : "");
                                    }
                                    size: 12; color: Theme.dim
                                }
                            }
                            MouseArea { id: ha; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Backend.loadLastLog(hr.modelData.name) }
                        }
                    }
                }
            }
        }
    }
}
