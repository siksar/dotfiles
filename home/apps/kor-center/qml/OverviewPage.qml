// Genel Bakış: sistemin anlık durumu, bekleyen değişiklikler, hızlı eylemler, flake ve git.
import QtQuick
import "Env.js" as Env

Flickable {
    id: ov
    property var page: null
    signal go(string p, string k)
    signal openDiff()
    contentHeight: col.implicitHeight + 120
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    readonly property var s: Backend.sys
    Timer { interval: 5000; repeat: true; running: true; triggeredOnStart: true; onTriggered: Backend.refreshSys() }

    function greet() {
        var h = new Date().getHours();
        return h < 5 ? "İyi geceler" : h < 11 ? "Günaydın" : h < 17 ? "İyi günler" : h < 22 ? "İyi akşamlar" : "İyi geceler";
    }
    function dur(sec) {
        var d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60);
        return (d ? d + " gün " : "") + (h ? h + " sa " : "") + m + " dk";
    }
    function ago(ts) {
        if (!ts) return "";
        var s = Math.max(0, Date.now() / 1000 - ts);
        return s < 60 ? "az önce" : s < 3600 ? Math.floor(s / 60) + " dk önce" : s < 86400 ? Math.floor(s / 3600) + " sa önce" : Math.floor(s / 86400) + " gün önce";
    }
    function fanLabel(m) {
        return m === "quiet" ? "Sessiz"
            : m === "balanced" ? "Dengeli"
            : m === "responsive" ? "Duyarlı"
            : m === "gaming" ? "Oyun"
            : m === "turbo" ? "Turbo"
            : (m || "Dengeli");
    }
    function profileLabel(p) {
        return p === "balanced" ? "dengeli"
            : p === "power-saver" ? "tasarruf"
            : p === "performance" ? "performans"
            : (p || "—");
    }
    function batterySub() {
        if (!ov.s) return "";
        if (ov.s.battery && (ov.s.battery.chargeLimit || ov.s.battery.healthPct)) {
            if (Theme.macos) {
                return ov.s.battery.chargeLimit ? ("%" + ov.s.battery.chargeLimit + " sınır") : ov.profileLabel(ov.s.profile);
            }
            var lim = ov.s.battery.chargeLimit ? "Limit %" + ov.s.battery.chargeLimit : "";
            var hlt = ov.s.battery.healthPct ? " · Sağlık %" + ov.s.battery.healthPct : "";
            return (lim + hlt).replace(/^ · /, "");
        }
        return ov.profileLabel(ov.s.profile);
    }

    // istatistik kutusu
    component Stat: Rectangle {
        id: st
        property string icon: ""
        property string label: ""
        property string value: ""
        property string sub: ""
        property color tone: Theme.accent
        height: 104
        radius: Theme.rLarge
        color: Theme.surface
        border.width: 1; border.color: Theme.hairline
        Rectangle {
            x: 16; y: 16
            width: 36; height: 36; radius: 11
            color: Theme.alpha(st.tone, 0.15)
            Icon { anchors.centerIn: parent; text: st.icon; size: 20; color: st.tone; fill: 1 }
        }
        Column {
            x: 16; y: 60
            width: st.width - 32
            Txt { text: st.value; size: 16; strong: true; elide: Text.ElideRight; width: parent.width }
            Txt { text: st.label + (st.sub ? " · " + st.sub : ""); size: 11; color: Theme.dim; elide: Text.ElideRight; width: parent.width }
        }
    }

    // hızlı eylem karosu
    component Quick: Rectangle {
        id: q
        property string icon: ""
        property string label: ""
        property string sub: ""
        property bool on: false
        property bool busy: false
        signal clicked()
        height: 72
        radius: 14
        color: q.on ? Theme.alpha(Theme.accent, 0.16) : qa.containsMouse ? Theme.surface2 : Theme.sunken
        border.width: 1; border.color: q.on ? Theme.alpha(Theme.accent, 0.5) : Theme.hairline
        Behavior on color { ColorAnimation { duration: Theme.med } }
        Row {
            x: 14
            width: q.width - 28
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            Rectangle {
                width: 40; height: 40; radius: 12
                color: q.on ? Theme.accent : Theme.surface3
                Behavior on color { ColorAnimation { duration: Theme.med } }
                Icon { anchors.centerIn: parent; visible: !q.busy; text: q.icon; size: 20; color: q.on ? Theme.onAccent : Theme.ink; fill: q.on ? 1 : 0 }
                Spinner { anchors.centerIn: parent; visible: q.busy; size: 18 }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 52
                Txt { text: q.label; strong: true; elide: Text.ElideRight; width: parent.width }
                Txt { text: q.sub; size: 11; color: Theme.dim; elide: Text.ElideRight; width: parent.width }
            }
        }
        MouseArea { id: qa; anchors.fill: parent; hoverEnabled: true; cursorShape: q.busy ? Qt.ArrowCursor : Qt.PointingHandCursor; onClicked: if (!q.busy) q.clicked() }
    }

    Column {
        id: col
        x: 36
        width: ov.width - 72
        topPadding: 30
        spacing: 18

        // ── selam ──────────────────────────────────────────────────────────
        Item {
            width: parent.width
            height: 84
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Txt { text: ov.greet() + ", " + (Env.user === "abla" ? "Abla" : (Env.user || "zixar")); size: 30; strong: true }
                Txt {
                    text: !ov.s ? "Sistem bilgisi okunuyor…"
                        : Theme.plasma ? ("NixOS " + ov.s.nixos + " · " + ov.dur(ov.s.uptime) + " açık")
                        : ("NixOS " + ov.s.nixos + " · çekirdek " + ov.s.kernel + " · " + ov.dur(ov.s.uptime) + " açık")
                    color: Theme.dim; size: 13
                }
            }
            Row {
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Chip { visible: !Theme.plasma && !!(ov.s && ov.s.rebootNeeded); kind: "warn"; icon: "restart_alt"; text: "yeniden başlatma bekliyor" }
                Chip { visible: !Theme.plasma && Backend.bootstrap; kind: "info"; icon: "bolt"; text: "canlı katman ilk inşadan sonra" }
            }
        }

        // ── istatistikler ──────────────────────────────────────────────────
        Grid {
            width: parent.width
            columns: 4
            spacing: 12
            readonly property real w: (width - 3 * spacing) / 4
            Stat {
                width: parent.w
                icon: "layers"; label: "Etkin nesil"; tone: Theme.accent
                value: ov.s && ov.s.generation ? "#" + ov.s.generation : "—"
                sub: ov.s ? ov.s.generations + " nesil kayıtlı" : ""
            }
            Stat {
                width: parent.w
                icon: ov.s && ov.s.ac ? "power" : "battery_full"; label: ov.s && ov.s.ac ? "Fişte" : "Pilde"; tone: Theme.success
                value: ov.s && ov.s.battery ? ov.s.battery.pct + "%" : "—"
                sub: ov.batterySub()
            }
            Stat {
                width: parent.w
                icon: "device_thermostat"; label: "Sıcaklık"; tone: Theme.warn
                value: ov.s && ov.s.temps.length ? ov.s.temps.map(function (t) { return t.c + "°"; }).slice(0, 3).join(" · ") : "—"
                sub: ov.s && ov.s.temps.length ? ov.s.temps.map(function (t) { return t.name; }).slice(0, 3).join(" · ") : ""
            }
            Stat {
                width: parent.w
                icon: "hard_drive"; label: "Bellek / disk"; tone: Theme.info
                value: ov.s ? Math.round((ov.s.mem.totalMiB - ov.s.mem.availMiB) / 1024) + " / " + Math.round(ov.s.mem.totalMiB / 1024) + " GiB" : "—"
                sub: ov.s ? ov.s.disk.freeGiB + " GiB boş" : ""
            }
        }

        // ── hızlı eylemler ─────────────────────────────────────────────────
        Card {
            title: "Hızlı eylemler"
            icon: "bolt"
            Grid {
                x: 12
                width: parent.width - 24
                columns: Theme.plasma ? 3 : 4
                spacing: 10
                bottomPadding: 12
                readonly property real w: (width - (columns - 1) * spacing) / columns
                Quick {
                    id: awakeQ
                    width: parent.w
                    icon: "coffee"; label: "Uyanık kal"
                    sub: on ? "Uyku ve kapak kilitli" : "Laptop normal uyur"
                    on: !!(ov.s && ov.s.awake)
                    onClicked: { busy = true; Backend.call(["awake", on ? "off" : "on"], function (r) { awakeQ.busy = false; if (!r.ok) Backend.toast(r.error || "uyanık kal başarısız", "error"); Backend.refreshSys(); }); }
                }
                Quick {
                    id: nightQ
                    visible: !Theme.plasma
                    width: parent.w
                    icon: "bedtime"; label: "Gece kipi"
                    on: !!(ov.s && ov.s.night && ov.s.night.active)
                    sub: on ? "Işıklar sönük · bitir" : "Şimdi başlat (" + Backend.value("night.start") + "–" + Backend.value("night.end") + ")"
                    onClicked: { busy = true; Backend.call(["night", on ? "off" : "on"], function (r) { nightQ.busy = false; if (!r.ok) Backend.toast(r.error || "gece kipi", "error"); Backend.refreshSys(); }); }
                }
                Quick {
                    id: travelQ
                    width: parent.w
                    icon: "flight_takeoff"; label: "Seyahat kipi"
                    on: !!(ov.s && ov.s.battery && ov.s.battery.travelMode)
                    sub: on ? "%100 tam şarj açık · kapat" : "Günlük sınır (%" + (ov.s && ov.s.battery && ov.s.battery.defaultChargeLimit ? ov.s.battery.defaultChargeLimit : 80) + ")"
                    onClicked: { busy = true; Backend.call(["travel", on ? "off" : "on"], function (r) { travelQ.busy = false; if (!r.ok) Backend.toast(r.error || "seyahat kipi başarısız", "error"); Backend.refreshSys(); }); }
                }
                Quick {
                    id: fanQ
                    visible: Theme.plasma
                    width: parent.w
                    icon: "mode_fan"; label: "Fan modu"
                    on: !!(ov.s && ov.s.fanMode && ov.s.fanMode !== "balanced" && ov.s.fanMode !== "quiet")
                    sub: "Şu an: " + ov.fanLabel(ov.s ? ov.s.fanMode : "") + " · sıradakine geç"
                    onClicked: { busy = true; Backend.call(["fan", "cycle"], function (r) { fanQ.busy = false; if (!r.ok) Backend.toast(r.error || "fan modu değiştirilemedi", "error"); Backend.refreshSys(); }); }
                }
                Quick {
                    visible: !Theme.plasma
                    width: parent.w
                    icon: "construction"; label: "İnşa ve test"
                    sub: Backend.running ? Backend.running.label + "…" : "Doğrula, inşa et, uygula"
                    busy: Backend.running !== null
                    onClicked: ov.go("build", "")
                }
            }
        }

        // ── pil ve fan yönetimi (Plasma kipi) ──────────────────────────────
        Card {
            visible: Theme.plasma
            title: "Pil ve fan yönetimi"
            icon: "tune"
            subtitle: "Donanım fan eğrisi ve batarya sağlık özeti"
            Column {
                x: 18
                width: parent.width - 36
                bottomPadding: 14
                spacing: 12
                Row {
                    width: parent.width
                    spacing: 12
                    Txt { text: "Fan profili"; anchors.verticalCenter: parent.verticalCenter; strong: true }
                    Segmented {
                        anchors.verticalCenter: parent.verticalCenter
                        options: [
                            { value: "quiet", label: "Sessiz" },
                            { value: "balanced", label: "Dengeli" },
                            { value: "responsive", label: "Duyarlı" },
                            { value: "gaming", label: "Oyun" },
                            { value: "turbo", label: "Turbo" }
                        ]
                        current: ov.s && ov.s.fanMode ? ov.s.fanMode : "balanced"
                        onPicked: v => Backend.call(["fan", "set", v], function (r) {
                            if (!r.ok) Backend.toast(r.error || "fan modu ayarlanamadı", "error");
                            Backend.refreshSys();
                        })
                    }
                }
                Txt {
                    width: parent.width
                    size: 12; color: Theme.dim
                    text: "Pil sağlığı: " + (ov.s && ov.s.battery && ov.s.battery.healthPct ? "%" + ov.s.battery.healthPct : "—")
                        + "  ·  Şarj döngüsü: " + (ov.s && ov.s.battery && ov.s.battery.cycles !== null && ov.s.battery.cycles !== undefined ? ov.s.battery.cycles : "—")
                        + "  ·  Güç profili: " + (ov.s ? ov.profileLabel(ov.s.profile) : "—")
                        + "  ·  Şarj limiti: " + (ov.s && ov.s.battery && ov.s.battery.chargeLimit ? "%" + ov.s.battery.chargeLimit : "—")
                }
            }
        }

        Row {
            visible: !Theme.plasma
            width: parent.width
            spacing: 18

            // ── bekleyen değişiklikler ─────────────────────────────────────
            Card {
                width: (parent.width - 18) * 0.56
                title: "Bekleyen değişiklikler"
                icon: "pending_actions"
                subtitle: Backend.pending.length ? Backend.pending.length + " ayar sisteme işlenmedi" : "Sistem ayarlarla aynı"
                header: [
                    Btn { visible: Backend.pending.length > 0; small: true; kind: "ghost"; icon: "difference"; text: "Tümü"; onClicked: ov.openDiff() }
                ]
                Column {
                    x: 10
                    width: parent.width - 20
                    bottomPadding: 12
                    spacing: 4
                    Txt { visible: Backend.pending.length === 0; text: "Her şey güncel. Bir ayar değiştirince burada görünür."; color: Theme.dim; size: 12; leftPadding: 8; topPadding: 4; bottomPadding: 8 }
                    Repeater {
                        model: Backend.pending.slice(0, 7)
                        Rectangle {
                            id: pr
                            required property string modelData
                            readonly property var f: Backend.field(pr.modelData)
                            width: parent.width; height: 40; radius: 10
                            color: pa.containsMouse ? Theme.hover : "transparent"
                            Row {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10
                                Icon { text: pr.f && pr.f.live ? "bolt" : "construction"; size: 16; color: pr.f && pr.f.live ? Theme.accent : Theme.warn; anchors.verticalCenter: parent.verticalCenter }
                                Txt { text: pr.f ? pr.f.label : pr.modelData; anchors.verticalCenter: parent.verticalCenter }
                                Txt { text: pr.f ? pr.f.group : ""; size: 11; color: Theme.faint; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea { id: pa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ov.go(Backend.pageOf(pr.modelData), pr.modelData) }
                            IconBtn { anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter; size: 28; icon: "undo"; tip: "Geri al"; onClicked: Backend.revert(pr.modelData) }
                        }
                    }
                    Txt { visible: Backend.pending.length > 7; text: "+" + (Backend.pending.length - 7) + " daha"; size: 12; color: Theme.dim; leftPadding: 10 }
                    Row {
                        visible: Backend.pending.length > 0
                        spacing: 8
                        topPadding: 6
                        Btn { kind: "soft"; small: true; icon: "science"; text: "Test et"; enabled: !Backend.running; onClicked: { Backend.startOp("test"); ov.go("build", ""); } }
                        Btn { kind: "primary"; small: true; icon: "rocket_launch"; text: "İnşa et ve uygula"; enabled: !Backend.running; onClicked: { Backend.startOp("switch"); ov.go("build", ""); } }
                    }
                }
            }

            // ── son iş + gece ──────────────────────────────────────────────
            Column {
                width: (parent.width - 18) * 0.44
                spacing: 18
                Card {
                    id: lastCard
                    title: "Son iş"
                    icon: "history"
                    readonly property var last: Backend.opsState ? Backend.opsState.last : null
                    Item {
                        width: parent.width; height: 70
                        Row {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12
                            Rectangle {
                                readonly property var l: lastCard.last
                                width: 40; height: 40; radius: 12
                                color: !l ? Theme.surface3 : l.ok ? Theme.alpha(Theme.success, 0.18) : Theme.alpha(Theme.error, 0.18)
                                Icon { anchors.centerIn: parent; text: !lastCard.last ? "hourglass_empty" : lastCard.last.ok ? "task_alt" : "error"; color: !lastCard.last ? Theme.dim : lastCard.last.ok ? Theme.success : Theme.error; fill: 1 }
                            }
                            Column {
                                readonly property var l: lastCard.last
                                anchors.verticalCenter: parent.verticalCenter
                                Txt { text: parent.l ? (parent.l.label || parent.l.name) + (parent.l.ok ? " başarılı" : " başarısız") : "Henüz iş çalıştırılmadı"; strong: true }
                                Txt { text: parent.l ? ov.ago(parent.l.finished) + (parent.l.build && parent.l.build.diff ? " · " + parent.l.build.diff.changes + " paket değişti" : "") : "İnşa ve test sayfasından başlat"; size: 11; color: Theme.dim }
                            }
                        }
                    }
                }
                Card {
                    title: "Gece kipi"
                    icon: "nightlight"
                    subtitle: Backend.value("night.enabled") ? Backend.value("night.start") + " → " + Backend.value("night.end") : "takvim kapalı"
                    header: [
                        Btn { small: true; kind: "ghost"; icon: "tune"; text: "Ayarla"; onClicked: ov.go("power", "night.enabled") }
                    ]
                    Column {
                        x: 18
                        width: parent.width - 36
                        bottomPadding: 14
                        spacing: 4
                        Repeater {
                            model: ov.s && ov.s.night ? ov.s.night.timers : []
                            Txt {
                                required property var modelData
                                text: (modelData.unit.indexOf("start") >= 0 ? "Söndür: " : "Yak: ") + modelData.next
                                size: 12; color: Theme.dim
                            }
                        }
                        Txt { visible: !(ov.s && ov.s.night && ov.s.night.timers.length); text: "Zamanlayıcı yok"; size: 12; color: Theme.faint }
                    }
                }
            }
        }

        Row {
            visible: !Theme.plasma
            width: parent.width
            spacing: 18

            // ── flake girdileri ────────────────────────────────────────────
            Card {
                width: (parent.width - 18) / 2
                title: "Flake girdileri"
                icon: "deployed_code"
                subtitle: "Kilitli sürümler ve yaşları"
                header: [
                    Btn { small: true; kind: "ghost"; icon: "update"; text: "Güncelle"; enabled: !Backend.running; onClicked: { Backend.startOp("update"); ov.go("build", ""); } }
                ]
                Column {
                    x: 12
                    width: parent.width - 24
                    bottomPadding: 12
                    spacing: 2
                    Repeater {
                        model: ov.s ? ov.s.inputs : []
                        Item {
                            id: inp
                            required property var modelData
                            width: parent.width; height: 32
                            readonly property real age: inp.modelData.ageDays || 0
                            Txt { x: 8; anchors.verticalCenter: parent.verticalCenter; text: inp.modelData.name }
                            Txt { anchors.right: ageChip.left; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: inp.modelData.rev || inp.modelData.type; font.family: Theme.mono; size: 11; color: Theme.faint }
                            Chip {
                                id: ageChip
                                anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                                text: inp.modelData.ageDays === null ? "yerel" : Math.round(inp.age) + " gün"
                                kind: inp.modelData.ageDays === null ? "muted" : inp.age > 30 ? "warn" : inp.age > 10 ? "info" : "ok"
                            }
                        }
                    }
                }
            }

            // ── git ────────────────────────────────────────────────────────
            Card {
                id: gitCard
                width: (parent.width - 18) / 2
                title: "Git"
                icon: "commit"
                subtitle: ov.s ? ov.s.git.branch + " · " + ov.s.git.dirty + " değişmiş dosya" : ""
                property string mode: "settings"
                Column {
                    x: 18
                    width: parent.width - 36
                    bottomPadding: 16
                    spacing: 10
                    Txt { text: ov.s ? ov.s.git.head : ""; size: 12; color: Theme.dim; elide: Text.ElideRight; width: parent.width; font.family: Theme.mono }
                    Segmented {
                        options: [{ value: "settings", label: "Yalnız Kor ayarları" }, { value: "all", label: "Tüm değişiklikler" }]
                        current: gitCard.mode
                        onPicked: v => gitCard.mode = v
                    }
                    Row {
                        spacing: 8
                        width: parent.width
                        TextBox { id: msg; width: parent.width - commitBtn.width - 8; placeholder: "Commit mesajı (Türkçe)…" }
                        Btn {
                            id: commitBtn
                            kind: "soft"; icon: "check"; text: "Commit"
                            onClicked: {
                                var m = msg.input.text.trim();
                                if (!m) { Backend.toast("Commit mesajı boş", "warn"); return; }
                                var args = ["git", "commit", "-m", m];
                                if (gitCard.mode === "all") args.push("--all");
                                Backend.call(args, function (r) {
                                    if (r.ok) { msg.input.text = ""; Backend.toast("Commit oluşturuldu", "success"); Backend.refreshSys(); }
                                    else Backend.toast((r.output || r.error || "commit başarısız").split("\n").slice(-2).join(" "), "error");
                                });
                            }
                        }
                    }
                }
            }
        }
    }
}
