// Kor adası (17 Eki 2026, claude.ai "Zixar Hyprland" tuvali): tek hap, bölüm başına panel.
//
//   ● ━ ● ●  │  21:14  Cum 17 Eki  │  ⌔  ◖  ▮ 78%
//      alanlar    takvim paneli       ağ  ses  pil panelleri
//
// Bölüme tık, hapın altında o bölümün cam panelini açar (aynı bölüme tık ya da Esc
// kapatır, işaretçi hap+panelden çıkınca kısa payla kapanır). Panel değişince yükseklik
// yumuşakça akar. Medya bu barda yok: Super+M kartında (lyrics.nix).
// Renkler R.Theme'den: Kor rolleri (kor.nix).

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import shell.services as R
import shell.barkit as Pill

Item {
    id: kor

    required property var sys
    // Kor Merkezi ayarları (KorSettings.qml); yoksa aşağıdaki varsayılanlar (17 Eki tasarımı).
    property var cfg: null
    property var window: null
    property bool suspended: false
    signal powerRequested()
    signal launcherRequested()

    function c(path, def) { return kor.cfg ? kor.cfg.get(path, def) : def; }

    // ── ölçüler (Kor Merkezi → Bar) ─────────────────────────────────────────
    readonly property bool atBottom: kor.c("bar.position", "top") === "bottom"
    readonly property string align: kor.c("bar.align", "center")
    readonly property real topGap: kor.c("bar.margin", 8)
    readonly property real sideGap: kor.c("bar.sideMargin", 12)
    readonly property real restHeight: kor.c("bar.height", 36)
    readonly property real fontSize: kor.c("bar.fontSize", 13)
    readonly property real band: kor.c("bar.reserve", true) ? kor.topGap + kor.restHeight : 0
    readonly property real restWidth: Math.round(pillRow.implicitWidth + 12)
    readonly property real cardGap: 8
    readonly property real cardWidth: kor.c("bar.cardWidth", 360)
    readonly property real pad: 16
    readonly property real reach: kor.restHeight + kor.cardGap + 560 + 48

    // Hareket: Ryoku süreleri × Kor Merkezi çarpanı (Animasyon → bar ve başlatıcı).
    readonly property real motion: kor.c("shell.motion", 1)
    function dur(ms) { return R.Motion.reduce ? 0 : Math.round(ms * kor.motion); }

    // ── bölümler ────────────────────────────────────────────────────────────
    readonly property var statusGroup: ["net", "bluetooth", "audio", "battery", "awake"]
    function isStatus(m) { return kor.statusGroup.indexOf(m) >= 0; }
    readonly property var player: {
        var all = Mpris.players ? Mpris.players.values : [];
        var playing = all.filter(function (p) { return p && p.isPlaying; });
        return playing.length ? playing[0] : (all.length ? all[0] : null);
    }
    readonly property string windowTitle: Hyprland.activeToplevel ? (Hyprland.activeToplevel.title || "") : ""
    readonly property var modules: kor.c("bar.modules", ["workspaces", "clock", "net", "audio", "battery"]).filter(function (m) {
        if (m === "battery") return kor.sys.hasBattery;
        if (m === "media") return kor.player !== null && (kor.player.trackTitle || "") !== "";
        if (m === "window") return kor.windowTitle !== "";
        return true;
    })
    Binding { target: kor.sys; property: "statsWanted"; value: kor.modules.indexOf("stats") >= 0 }

    // ── renkler (Kor) ───────────────────────────────────────────────────────
    readonly property color fill: R.Theme.surfaceContainer
    readonly property color glass: Qt.rgba(fill.r, fill.g, fill.b, kor.c("bar.glass", 0.78))
    readonly property color cardFill: Qt.rgba(fill.r, fill.g, fill.b, kor.c("bar.cardOpacity", 0.86))
    readonly property color ink: R.Theme.onSurface
    readonly property color dim: R.Theme.onSurfaceVariant
    readonly property color faint: R.Theme.outline
    readonly property color accent: R.Theme.primary
    readonly property color onAccent: R.Theme.onPrimary
    readonly property color line: R.Theme.outlineVariant
    readonly property color raised: R.Theme.surfaceContainerHigh
    readonly property color base: R.Theme.surface
    readonly property color hairline: Qt.rgba(ink.r, ink.g, ink.b, 0.08)
    readonly property string face: "Lexend"

    // ── panel durumu ────────────────────────────────────────────────────────
    // "" | "calendar" | "net" | "audio" | "battery" | "system"
    property string panel: ""
    // Kapanırken içerik son panelde kalsın (soluklaşırken boşalmasın).
    property string shown: "calendar"
    onPanelChanged: {
        if (kor.panel !== "") kor.shown = kor.panel;
        armed = false;
        if (kor.panel !== "") {
            armTimer.restart();
            Qt.callLater(function () { card.forceActiveFocus(); });
            if (kor.panel === "net") kor.sys.scanWifi(false);
            if (kor.panel === "calendar") cal.monthOffset = 0;
        }
    }
    onSuspendedChanged: if (kor.suspended) kor.panel = ""
    function toggle(name) { kor.panel = kor.panel === name ? "" : name; }

    property real progress: kor.panel !== "" && !kor.suspended ? 1 : 0
    Behavior on progress {
        enabled: !R.Motion.reduce
        NumberAnimation { duration: kor.dur(R.Motion.morph); easing.type: R.Motion.easeStandard }
    }
    readonly property bool engaged: kor.panel !== ""
    onEngagedChanged: kor.sys.engaged += kor.engaged ? 1 : -1
    Component.onDestruction: if (kor.engaged) kor.sys.engaged -= 1

    property bool armed: false
    Timer { id: armTimer; interval: 450; onTriggered: kor.armed = true }
    property bool pillHovered: false
    property bool cardHovered: false
    readonly property bool anyHovered: kor.pillHovered || kor.cardHovered
    onAnyHoveredChanged: {
        if (kor.anyHovered) leaveTimer.stop();
        else if (kor.panel !== "") leaveTimer.restart();
    }
    // 0 = imleç çıkınca kapanmaz (yalnız tık/Esc).
    readonly property int closeDelay: kor.c("bar.closeDelay", 420)
    Timer { id: leaveTimer; interval: Math.max(1, kor.closeDelay); onTriggered: if (kor.closeDelay > 0 && kor.armed && !kor.anyHovered) kor.panel = "" }

    // ── çalışma alanları ────────────────────────────────────────────────────
    readonly property var wsIds: {
        var set = {};
        for (var n = 1; n <= kor.c("bar.workspaces.min", 4); n++) set[n] = true;
        var all = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        for (var i = 0; i < all.length; i++)
            if (all[i] && all[i].id > 0) set[all[i].id] = true;
        return Object.keys(set).map(Number).sort(function (a, b) { return a - b; });
    }
    readonly property int activeWs: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
    function busy(id) {
        var all = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        for (var i = 0; i < all.length; i++) {
            var w = all[i];
            if (!w || w.id !== id) continue;
            if (w.toplevels) return w.toplevels.values.length > 0;
            return (w.lastIpcObject && w.lastIpcObject.windows > 0) === true;
        }
        return false;
    }
    function goTo(sel) { Hyprland.dispatch("hl.dsp.focus({ workspace = " + JSON.stringify(sel) + " })"); }

    // ── saat ────────────────────────────────────────────────────────────────
    SystemClock { id: clock; precision: SystemClock.Seconds }
    readonly property var tr: Qt.locale("tr_TR")

    // ── simgeler ────────────────────────────────────────────────────────────
    function wifiGlyph(sig) { return sig > 66 ? "wifi" : sig > 33 ? "wifi_2_bar" : "wifi_1_bar"; }
    readonly property string netIcon: kor.sys.netKind === "ethernet" ? "lan"
        : !kor.sys.wifiOn || kor.sys.netKind === "none" ? "wifi_off" : kor.wifiGlyph(kor.sys.netSignal)
    readonly property string volIcon: kor.sys.muted ? "volume_off"
        : kor.sys.volume < 0.01 ? "volume_mute" : kor.sys.volume < 0.5 ? "volume_down" : "volume_up"
    readonly property string batIcon: kor.sys.charging ? "battery_charging_full"
        : kor.sys.batPct >= 95 ? "battery_full"
        : "battery_" + Math.max(0, Math.min(6, Math.floor(kor.sys.batPct / 14.3))) + "_bar"
    readonly property bool lowBattery: kor.sys.hasBattery && !kor.sys.charging && kor.sys.batPct <= kor.c("bar.battery.warn", 20)

    function duration(sec) {
        if (!sec || sec <= 0) return "—";
        var total = Math.round(sec / 60), h = Math.floor(total / 60), m = total % 60; // 3599 sn → "1 sa 0 dk"
        return h > 0 ? h + " sa " + m + " dk" : m + " dk";
    }

    // Pencere boyunca uzanır; hap ve panel hizaya göre yerleşir (Bar.qml tam genişlik verir).
    width: kor.window ? kor.window.width : Math.max(kor.restWidth, kor.cardWidth) + 80
    height: kor.reach

    readonly property real cardX: Math.round(Math.max(kor.sideGap, Math.min(kor.width - kor.sideGap - kor.cardWidth,
        pill.x + pill.width / 2 - kor.cardWidth / 2)))

    // Giriş maskesi (Bar.qml): hap + açıkken panel.
    readonly property alias pillItem: pill
    readonly property alias cardItem: cardHit

    // ════════════════════════════════════════════════════════════════════════
    // Ortak parçalar
    // ════════════════════════════════════════════════════════════════════════

    // Hap bölümü: üstüne gelince hafif aydınlanır, seçiliyken turuncuya döner.
    component Segment: Rectangle {
        id: seg
        property string name: ""
        // Panel yerine doğrudan eylem (başlatıcı, güç, uyanık düğmeleri).
        property var action: null
        default property alias content: segRow.data
        readonly property bool active: seg.name !== "" && kor.panel === seg.name
        width: segRow.implicitWidth + 20
        height: 28
        radius: 14
        color: seg.active ? Qt.rgba(kor.accent.r, kor.accent.g, kor.accent.b, 0.16)
            : Qt.rgba(kor.ink.r, kor.ink.g, kor.ink.b, segHover.hovered ? 0.07 : 0)
        Behavior on color {
            enabled: !R.Motion.reduce
            ColorAnimation { duration: kor.dur(R.Motion.fast); easing.type: R.Motion.easeStandard }
        }
        Row { id: segRow; anchors.centerIn: parent; spacing: 8 }
        HoverHandler {
            id: segHover
            onHoveredChanged: if (segHover.hovered && seg.name !== "" && !seg.action && kor.c("bar.hoverOpen", false)) hoverOpen.restart()
                              else hoverOpen.stop()
        }
        Timer { id: hoverOpen; interval: 160; onTriggered: if (segHover.hovered) kor.panel = seg.name }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: seg.action ? seg.action() : kor.toggle(seg.name)
        }
    }

    component Icon: Pill.MaterialIcon {
        color: kor.ink
        font.pixelSize: 16
    }

    component Label: Text {
        color: kor.ink
        font.family: kor.face
        font.pixelSize: 13
    }

    // Aç/kapa anahtarı: 40×22, açıkken turuncu.
    component Switch: Rectangle {
        id: sw
        property bool on: false
        signal toggled()
        width: 40; height: 22; radius: 11
        color: sw.on ? kor.accent : kor.line
        Behavior on color { enabled: !R.Motion.reduce; ColorAnimation { duration: kor.dur(R.Motion.fast) } }
        Rectangle {
            width: 16; height: 16; radius: 8
            y: 3
            x: sw.on ? sw.width - width - 3 : 3
            color: sw.on ? kor.onAccent : kor.dim
            Behavior on x { enabled: !R.Motion.reduce; NumberAnimation { duration: kor.dur(R.Motion.fast); easing.type: Easing.OutCubic } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sw.toggled() }
    }

    // Kaydırıcı: 6 px iz, turuncu dolgu, sürüklenebilir tutamak.
    component Slider: Item {
        id: sl
        property real value: 0
        property color tint: kor.accent
        signal moved(real v)
        height: 22
        Rectangle {
            id: track
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width; height: 6; radius: 3
            color: kor.line
            Rectangle {
                width: Math.max(height, parent.width * Math.max(0, Math.min(1, sl.value)))
                height: parent.height; radius: 3
                color: sl.tint
            }
        }
        Rectangle {
            width: 16; height: 16; radius: 8
            anchors.verticalCenter: parent.verticalCenter
            x: (sl.width - width) * Math.max(0, Math.min(1, sl.value))
            color: kor.ink
            scale: slArea.pressed ? 1.15 : 1
            Behavior on scale { NumberAnimation { duration: 120 } }
        }
        MouseArea {
            id: slArea
            anchors.fill: parent
            anchors.topMargin: -6; anchors.bottomMargin: -6
            cursorShape: Qt.PointingHandCursor
            function emitAt(x) { sl.moved(Math.max(0, Math.min(1, x / sl.width))); }
            onPressed: e => emitAt(e.x)
            onPositionChanged: e => { if (pressed) emitAt(e.x); }
        }
        WheelHandler {
            onWheel: e => sl.moved(Math.max(0, Math.min(1, sl.value + (e.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
    }

    // Kare kutucuk (aç/kapa): yuzey-2, açıkken turuncu.
    component Tile: Rectangle {
        id: tile
        property string icon: ""
        property string label: ""
        property bool on: false
        signal clicked()
        height: 44; radius: 12
        color: tile.on ? kor.accent : kor.raised
        Behavior on color { enabled: !R.Motion.reduce; ColorAnimation { duration: kor.dur(R.Motion.standard) } }
        Row {
            anchors.centerIn: parent
            spacing: 6
            Pill.MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                text: tile.icon; font.pixelSize: 16
                color: tile.on ? kor.onAccent : kor.ink
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: tile.label
                color: tile.on ? kor.onAccent : kor.ink
                font.family: kor.face; font.pixelSize: 12
                font.weight: tile.on ? Font.DemiBold : Font.Medium
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tile.clicked() }
    }

    // Düz düğme (alt satırdaki "… ayarları" bağlantıları).
    component Ghost: Rectangle {
        id: gb
        property string icon: ""
        property string label: ""
        signal clicked()
        height: 32; radius: 8
        width: gbRow.implicitWidth + 20
        color: Qt.rgba(kor.ink.r, kor.ink.g, kor.ink.b, gbHover.hovered ? 0.08 : 0.04)
        Row {
            id: gbRow
            anchors.centerIn: parent
            spacing: 6
            Pill.MaterialIcon { anchors.verticalCenter: parent.verticalCenter; text: gb.icon; color: kor.dim; font.pixelSize: 15; visible: gb.icon.length > 0 }
            Text { anchors.verticalCenter: parent.verticalCenter; text: gb.label; color: kor.dim; font.family: kor.face; font.pixelSize: 12 }
        }
        HoverHandler { id: gbHover }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: gb.clicked() }
    }

    component Divider: Rectangle { height: 1; color: kor.hairline }

    // ════════════════════════════════════════════════════════════════════════
    // Hap
    // ════════════════════════════════════════════════════════════════════════
    Rectangle {
        id: pill
        x: kor.align === "left" ? kor.sideGap
            : kor.align === "right" ? kor.width - kor.sideGap - pill.width
            : Math.round((kor.width - pill.width) / 2)
        y: kor.atBottom ? kor.height - kor.restHeight : 0
        width: kor.restWidth
        height: kor.restHeight
        radius: kor.restHeight / 2
        color: kor.glass
        border.width: kor.lowBattery ? 2 : (kor.c("bar.border", true) ? 1 : 0)
        border.color: kor.lowBattery ? R.Theme.error : kor.hairline
        opacity: kor.suspended ? 0 : 1
        Behavior on opacity { enabled: !R.Motion.reduce; NumberAnimation { duration: kor.dur(R.Motion.fast) } }
        Behavior on width { enabled: !R.Motion.reduce; NumberAnimation { duration: kor.dur(R.Motion.morph); easing.type: R.Motion.easeStandard } }

        HoverHandler { onHoveredChanged: kor.pillHovered = hovered }
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            enabled: kor.c("bar.scrollWorkspaces", true)
            onWheel: e => kor.goTo(e.angleDelta.y > 0 ? "e-1" : "e+1")
        }
        focus: kor.panel !== ""

        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 6

            Repeater {
                model: kor.modules
                Row {
                    id: modWrap
                    required property string modelData
                    required property int index
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    // Ayırıcı: durum simgeleri (ağ/BT/ses/pil/uyanık) kendi aralarında bitişik.
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: modWrap.index > 0 && !(kor.isStatus(modWrap.modelData) && kor.isStatus(kor.modules[modWrap.index - 1]))
                        width: 1; height: 16
                        color: Qt.rgba(kor.ink.r, kor.ink.g, kor.ink.b, 0.12)
                    }
                    Loader {
                        anchors.verticalCenter: parent.verticalCenter
                        sourceComponent: ({
                            launcher: launcherMod, workspaces: wsMod, window: windowMod, media: mediaMod,
                            clock: clockMod, stats: statsMod, net: netMod, bluetooth: btMod, audio: audioMod,
                            battery: batteryMod, awake: awakeMod, power: powerMod
                        })[modWrap.modelData] || null
                    }
                }
            }
            Item { width: 2; height: 1 }
        }
    }

    // ── hap bölümleri ───────────────────────────────────────────────────────
    Component {
        id: wsMod
        Row {
            spacing: 2
            leftPadding: 4
            readonly property bool numbers: kor.c("bar.workspaces.style", "dots") === "numbers"
            Repeater {
                model: kor.wsIds
                Item {
                    id: dot
                    required property int modelData
                    readonly property bool active: dot.modelData === kor.activeWs
                    readonly property bool numbers: parent.numbers
                    width: dotShape.width + (dot.numbers ? 4 : 8)
                    height: 28
                    Rectangle {
                        id: dotShape
                        anchors.centerIn: parent
                        width: dot.numbers ? (dot.active ? 30 : 22) : (dot.active ? 22 : 8)
                        height: dot.numbers ? 22 : 8
                        radius: height / 2
                        color: dot.numbers ? (dot.active ? kor.accent : "transparent")
                            : dot.active ? kor.accent : kor.busy(dot.modelData) ? kor.dim : kor.line
                        Behavior on width { enabled: !R.Motion.reduce; NumberAnimation { duration: kor.dur(R.Motion.morph); easing.type: R.Motion.easeStandard } }
                        Behavior on color { enabled: !R.Motion.reduce; ColorAnimation { duration: kor.dur(R.Motion.standard) } }
                        Text {
                            anchors.centerIn: parent
                            visible: dot.numbers
                            text: dot.modelData
                            font.family: kor.face; font.pixelSize: kor.fontSize - 1
                            font.weight: dot.active ? Font.DemiBold : Font.Medium
                            font.features: { "tnum": 1 }
                            color: dot.active ? kor.onAccent : kor.busy(dot.modelData) ? kor.ink : kor.faint
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: kor.goTo(dot.modelData) }
                }
            }
        }
    }

    Component {
        id: clockMod
        Segment {
            id: clockSeg
            name: "calendar"
            readonly property string dateFmt: kor.c("bar.clock.date", "ddd d MMM")
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatTime(clock.date, kor.c("bar.clock.seconds", false) ? "HH:mm:ss" : "HH:mm")
                font.pixelSize: kor.fontSize + 1; font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: clockSeg.dateFmt !== ""
                text: kor.tr.toString(clock.date, clockSeg.dateFmt || "d")
                color: kor.dim
                font.pixelSize: kor.fontSize
            }
        }
    }

    Component {
        id: netMod
        Segment { name: "net"; Icon { anchors.verticalCenter: parent.verticalCenter; text: kor.netIcon; font.pixelSize: kor.fontSize + 3 } }
    }
    Component {
        id: btMod
        Segment {
            name: "net"
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: !kor.sys.btOn ? "bluetooth_disabled" : kor.sys.btConnected.length ? "bluetooth_connected" : "bluetooth"
                color: kor.sys.btOn ? kor.ink : kor.faint
                font.pixelSize: kor.fontSize + 3
            }
        }
    }
    Component {
        id: audioMod
        Segment { name: "audio"; Icon { anchors.verticalCenter: parent.verticalCenter; text: kor.volIcon; font.pixelSize: kor.fontSize + 3 } }
    }
    Component {
        id: batteryMod
        Segment {
            name: "battery"
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: kor.batIcon; rotation: 90
                font.pixelSize: kor.fontSize + 3
                color: kor.lowBattery ? R.Theme.error : kor.ink
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: kor.c("bar.battery.percent", true)
                text: kor.sys.batPct + "%"
                font.pixelSize: kor.fontSize - 1; font.features: { "tnum": 1 }
            }
        }
    }
    Component {
        id: awakeMod
        Segment {
            action: function () { kor.sys.awake = !kor.sys.awake; }
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: "coffee"
                fill: kor.sys.awake ? 1 : 0
                color: kor.sys.awake ? kor.accent : kor.dim
                font.pixelSize: kor.fontSize + 3
            }
        }
    }
    Component {
        id: launcherMod
        Segment {
            action: function () { kor.launcherRequested(); }
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "apps"; font.pixelSize: kor.fontSize + 3 }
        }
    }
    Component {
        id: powerMod
        Segment {
            action: function () { kor.powerRequested(); }
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "power_settings_new"; color: kor.dim; font.pixelSize: kor.fontSize + 3 }
        }
    }
    Component {
        id: windowMod
        Segment {
            action: function () {}
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "web_asset"; color: kor.dim; font.pixelSize: kor.fontSize + 2 }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 240)
                elide: Text.ElideRight
                text: kor.windowTitle
                font.pixelSize: kor.fontSize
            }
        }
    }
    Component {
        id: mediaMod
        Segment {
            // Tık: Kor müzik kartı + sözler (lyrics.nix, Super+M).
            action: function () { Hyprland.dispatch('hl.dsp.global("hypr-lyrics:toggle")'); }
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                text: kor.player && kor.player.isPlaying ? "graphic_eq" : "music_note"
                color: kor.accent
                font.pixelSize: kor.fontSize + 3
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 220)
                elide: Text.ElideRight
                text: kor.player ? ((kor.player.trackArtist ? kor.player.trackArtist + " — " : "") + (kor.player.trackTitle || "")) : ""
                font.pixelSize: kor.fontSize
            }
            WheelHandler {
                onWheel: e => { if (kor.player) { if (e.angleDelta.y > 0) kor.player.previous(); else kor.player.next(); } }
            }
        }
    }
    Component {
        id: statsMod
        Segment {
            name: "system"
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "memory"; color: kor.dim; font.pixelSize: kor.fontSize + 2 }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: kor.sys.cpu + "%"
                font.pixelSize: kor.fontSize - 1; font.features: { "tnum": 1 }
            }
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "memory_alt"; color: kor.dim; font.pixelSize: kor.fontSize + 2 }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: kor.sys.mem + "%"
                font.pixelSize: kor.fontSize - 1; font.features: { "tnum": 1 }
            }
        }
    }

    // ════════════════════════════════════════════════════════════════════════
    // Panel
    // ════════════════════════════════════════════════════════════════════════
    Item {
        id: cardHit
        x: card.x
        y: card.y
        width: kor.progress > 0.01 ? card.width : 0
        height: kor.progress > 0.01 ? card.height : 0
    }

    RectangularShadow {
        anchors.fill: card
        radius: card.radius
        blur: 32; spread: 0
        offset: Qt.vector2d(0, 12)
        color: Qt.rgba(0, 0, 0, 0.45)
        opacity: card.opacity
        scale: card.scale
        transformOrigin: kor.atBottom ? Item.Bottom : Item.Top
    }

    Rectangle {
        id: card
        x: kor.cardX
        // Üst barda hapın altında, alt barda üstünde açılır.
        y: kor.atBottom ? pill.y - kor.cardGap - card.height + 10 * (1 - kor.progress)
                      : kor.restHeight + kor.cardGap - 10 * (1 - kor.progress)
        width: kor.cardWidth
        height: content.height + 2 * kor.pad
        radius: kor.c("bar.cardRadius", 20)
        color: kor.cardFill
        border.width: 1
        border.color: kor.hairline
        opacity: kor.progress
        scale: 0.97 + 0.03 * kor.progress
        transformOrigin: kor.atBottom ? Item.Bottom : Item.Top
        visible: opacity > 0.005
        enabled: kor.progress > 0.9
        clip: true
        Behavior on height { enabled: !R.Motion.reduce && kor.progress > 0.99; NumberAnimation { duration: kor.dur(R.Motion.morph); easing.type: R.Motion.easeStandard } }

        HoverHandler { onHoveredChanged: kor.cardHovered = hovered }
        Keys.onPressed: function (e) { if (e.key === Qt.Key_Escape) { kor.panel = ""; e.accepted = true; } }

        Item {
            id: content
            x: kor.pad; y: kor.pad
            width: kor.cardWidth - 2 * kor.pad
            height: kor.shown === "calendar" ? cal.implicitHeight
                : kor.shown === "net" ? net.implicitHeight
                : kor.shown === "audio" ? audio.implicitHeight
                : kor.shown === "system" ? system.implicitHeight : battery.implicitHeight

            // ── takvim ──────────────────────────────────────────────────────
            Column {
                id: cal
                visible: kor.shown === "calendar"
                width: parent.width
                spacing: 14
                property int monthOffset: 0
                readonly property date view: {
                    var d = new Date(clock.date.getFullYear(), clock.date.getMonth() + cal.monthOffset, 1);
                    return d;
                }
                readonly property var cells: {
                    var first = cal.view, y = first.getFullYear(), m = first.getMonth();
                    var lead = (first.getDay() + 6) % 7; // pazartesi başı
                    var out = [], today = clock.date;
                    for (var i = 0; i < 42; i++) {
                        var d = new Date(y, m, 1 - lead + i);
                        out.push({ day: d.getDate(), inMonth: d.getMonth() === m,
                                   today: d.getFullYear() === today.getFullYear() && d.getMonth() === today.getMonth() && d.getDate() === today.getDate(),
                                   weekend: (d.getDay() + 6) % 7 >= 5 });
                    }
                    return out;
                }

                Column {
                    spacing: 2
                    Label {
                        text: Qt.formatTime(clock.date, "HH:mm:ss")
                        font.pixelSize: 32; font.weight: Font.Light
                        font.features: { "tnum": 1 }
                    }
                    Label { text: kor.tr.toString(clock.date, "dddd, d MMMM yyyy"); color: kor.dim }
                }

                Divider { width: parent.width }

                Item {
                    width: parent.width; height: 28
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: kor.tr.toString(cal.view, "MMMM yyyy")
                        font.pixelSize: 14; font.weight: Font.DemiBold
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Repeater {
                            model: [{ g: "chevron_left", d: -1 }, { g: "today", d: 0 }, { g: "chevron_right", d: 1 }]
                            Rectangle {
                                id: nav
                                required property var modelData
                                width: 28; height: 28; radius: 14
                                color: Qt.rgba(kor.ink.r, kor.ink.g, kor.ink.b, navHover.hovered ? 0.08 : 0)
                                Icon { anchors.centerIn: parent; text: nav.modelData.g; color: kor.dim; font.pixelSize: 18 }
                                HoverHandler { id: navHover }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: cal.monthOffset = nav.modelData.d === 0 ? 0 : cal.monthOffset + nav.modelData.d
                                }
                            }
                        }
                    }
                }

                Grid {
                    columns: 7
                    width: parent.width
                    readonly property real cell: width / 7
                    Repeater {
                        model: ["Pt", "Sa", "Ça", "Pe", "Cu", "Ct", "Pz"]
                        Item {
                            required property string modelData
                            required property int index
                            width: parent.cell; height: 24
                            Label {
                                anchors.centerIn: parent
                                text: parent.modelData
                                color: parent.index >= 5 ? kor.faint : kor.dim
                                font.pixelSize: 11; font.weight: Font.Medium
                            }
                        }
                    }
                    Repeater {
                        model: cal.cells
                        Item {
                            id: dayCell
                            required property var modelData
                            width: parent.cell; height: 36
                            Rectangle {
                                anchors.centerIn: parent
                                width: 32; height: 32; radius: 16
                                color: dayCell.modelData.today ? kor.accent : "transparent"
                            }
                            Label {
                                anchors.centerIn: parent
                                text: dayCell.modelData.day
                                font.features: { "tnum": 1 }
                                font.weight: dayCell.modelData.today ? Font.DemiBold : Font.Normal
                                color: dayCell.modelData.today ? kor.onAccent
                                    : !dayCell.modelData.inMonth ? kor.line
                                    : dayCell.modelData.weekend ? kor.dim : kor.ink
                            }
                        }
                    }
                }

                Divider { width: parent.width }

                Row {
                    width: parent.width
                    spacing: 8
                    Tile {
                        width: (parent.width - 8) / 2
                        icon: "do_not_disturb_on"; label: "Rahatsız etme"
                        on: kor.sys.dnd
                        onClicked: kor.sys.toggleDnd()
                    }
                    Tile {
                        width: (parent.width - 8) / 2
                        icon: "clear_all"; label: "Bildirimleri temizle"
                        onClicked: kor.sys.clearNotifications()
                    }
                }
            }

            // ── ağ ──────────────────────────────────────────────────────────
            Column {
                id: net
                visible: kor.shown === "net"
                width: parent.width
                spacing: 12

                Item {
                    width: parent.width; height: 26
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Icon { anchors.verticalCenter: parent.verticalCenter; text: kor.sys.wifiOn ? "wifi" : "wifi_off"; font.pixelSize: 20 }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "Wi‑Fi"; font.pixelSize: 15; font.weight: Font.DemiBold }
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Rectangle {
                            id: rescan
                            anchors.verticalCenter: parent.verticalCenter
                            width: 28; height: 28; radius: 14
                            visible: kor.sys.wifiOn
                            color: Qt.rgba(kor.ink.r, kor.ink.g, kor.ink.b, rsHover.hovered ? 0.08 : 0)
                            Icon {
                                anchors.centerIn: parent; text: "refresh"; color: kor.dim; font.pixelSize: 18
                                RotationAnimation on rotation { running: kor.sys.scanning; loops: Animation.Infinite; from: 0; to: 360; duration: 900 }
                            }
                            HoverHandler { id: rsHover }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: kor.sys.scanWifi(true) }
                        }
                        Switch { anchors.verticalCenter: parent.verticalCenter; on: kor.sys.wifiOn; onToggled: kor.sys.toggleWifi() }
                    }
                }

                Label {
                    width: parent.width
                    elide: Text.ElideRight
                    color: kor.dim; font.pixelSize: 12
                    text: kor.sys.netKind === "ethernet" ? "Kablolu bağlantı · " + kor.sys.netName
                        : kor.sys.netKind === "wifi" ? "Bağlı · " + kor.sys.netName + " · %" + kor.sys.netSignal
                        : kor.sys.wifiOn ? "Bağlı değil" : "Wi‑Fi kapalı"
                }

                // ağ listesi
                Column {
                    width: parent.width
                    spacing: 2
                    visible: kor.sys.wifiOn
                    Repeater {
                        model: kor.sys.networks.slice(0, 6)
                        Rectangle {
                            id: nw
                            required property var modelData
                            width: net.width; height: 40; radius: 10
                            color: nw.modelData.active ? Qt.rgba(kor.accent.r, kor.accent.g, kor.accent.b, 0.14)
                                : Qt.rgba(kor.ink.r, kor.ink.g, kor.ink.b, nwHover.hovered ? 0.06 : 0)
                            Row {
                                anchors.left: parent.left; anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10
                                Icon { anchors.verticalCenter: parent.verticalCenter; text: kor.wifiGlyph(nw.modelData.signal); color: nw.modelData.active ? kor.accent : kor.dim }
                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: net.width - 110
                                    elide: Text.ElideRight
                                    text: nw.modelData.ssid
                                    font.weight: nw.modelData.active ? Font.DemiBold : Font.Normal
                                }
                            }
                            Row {
                                anchors.right: parent.right; anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Icon { anchors.verticalCenter: parent.verticalCenter; visible: nw.modelData.secure; text: "lock"; color: kor.faint; font.pixelSize: 14 }
                                Icon { anchors.verticalCenter: parent.verticalCenter; visible: nw.modelData.active; text: "check"; color: kor.accent; font.pixelSize: 16 }
                            }
                            HoverHandler { id: nwHover }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                enabled: !nw.modelData.active
                                onClicked: kor.sys.connectWifi(nw.modelData.ssid)
                            }
                        }
                    }
                    Label {
                        visible: kor.sys.networks.length === 0
                        text: kor.sys.scanning ? "Ağlar aranıyor…" : "Ağ bulunamadı"
                        color: kor.faint; font.pixelSize: 12
                        topPadding: 6; bottomPadding: 6
                    }
                }

                Divider { width: parent.width }

                Item {
                    width: parent.width; height: 26
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Icon { anchors.verticalCenter: parent.verticalCenter; text: kor.sys.btConnected.length ? "bluetooth_connected" : "bluetooth"; font.pixelSize: 20 }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Label { text: "Bluetooth"; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Label {
                                visible: kor.sys.btOn
                                text: kor.sys.btConnected.length ? kor.sys.btConnected.map(function (d) { return d.name; }).join(", ") : "Bağlı aygıt yok"
                                color: kor.dim; font.pixelSize: 11
                            }
                        }
                    }
                    Switch { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; on: kor.sys.btOn; onToggled: kor.sys.toggleBt() }
                }

                Row {
                    spacing: 8
                    Ghost { icon: "settings"; label: "Ağ ayarları"; onClicked: { kor.panel = ""; kor.sys.wifiSettings(); } }
                    Ghost { icon: "bluetooth"; label: "Bluetooth aygıtları"; onClicked: { kor.panel = ""; kor.sys.btSettings(); } }
                }
            }

            // ── ses ─────────────────────────────────────────────────────────
            Column {
                id: audio
                visible: kor.shown === "audio"
                width: parent.width
                spacing: 14

                Label { text: "Ses"; font.pixelSize: 15; font.weight: Font.DemiBold }

                // çıkış seviyesi
                Item {
                    width: parent.width; height: 34
                    Rectangle {
                        id: muteBtn
                        width: 34; height: 34; radius: 17
                        color: kor.sys.muted ? kor.raised : Qt.rgba(kor.accent.r, kor.accent.g, kor.accent.b, 0.16)
                        Icon { anchors.centerIn: parent; text: kor.volIcon; color: kor.sys.muted ? kor.dim : kor.accent; font.pixelSize: 18 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: kor.sys.toggleMute() }
                    }
                    Slider {
                        anchors.left: muteBtn.right; anchors.leftMargin: 12
                        anchors.right: volPct.left; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        value: kor.sys.muted ? 0 : kor.sys.volume
                        onMoved: v => kor.sys.setVolume(v)
                    }
                    Label {
                        id: volPct
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: 36; horizontalAlignment: Text.AlignRight
                        text: Math.round(kor.sys.volume * 100)
                        font.features: { "tnum": 1 }
                    }
                }

                // mikrofon
                Item {
                    width: parent.width; height: 34
                    visible: kor.sys.source !== null
                    Rectangle {
                        id: micBtn
                        width: 34; height: 34; radius: 17
                        color: kor.sys.micMuted ? kor.raised : Qt.rgba(kor.ink.r, kor.ink.g, kor.ink.b, 0.07)
                        Icon { anchors.centerIn: parent; text: kor.sys.micMuted ? "mic_off" : "mic"; color: kor.sys.micMuted ? R.Theme.error : kor.ink; font.pixelSize: 18 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: kor.sys.toggleMicMute() }
                    }
                    Slider {
                        anchors.left: micBtn.right; anchors.leftMargin: 12
                        anchors.right: micPct.left; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        tint: kor.dim
                        value: kor.sys.micMuted ? 0 : kor.sys.micVolume
                        onMoved: v => kor.sys.setMic(v)
                    }
                    Label {
                        id: micPct
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: 44; horizontalAlignment: Text.AlignRight
                        text: kor.sys.micMuted ? "Kapalı" : Math.round(kor.sys.micVolume * 100)
                        color: kor.dim
                        font.features: { "tnum": 1 }
                    }
                }

                Divider { width: parent.width }

                Label { text: "Çıkış aygıtı"; color: kor.dim; font.pixelSize: 12 }
                Column {
                    width: parent.width
                    spacing: 2
                    Repeater {
                        model: kor.sys.sinks
                        Rectangle {
                            id: sk
                            required property var modelData
                            readonly property bool current: kor.sys.sink === sk.modelData
                            width: audio.width; height: 40; radius: 10
                            color: sk.current ? Qt.rgba(kor.accent.r, kor.accent.g, kor.accent.b, 0.14)
                                : Qt.rgba(kor.ink.r, kor.ink.g, kor.ink.b, skHover.hovered ? 0.06 : 0)
                            Row {
                                anchors.left: parent.left; anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10
                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    readonly property string n: String(sk.modelData.description || sk.modelData.name || "").toLowerCase()
                                    text: n.indexOf("hdmi") >= 0 ? "tv" : (n.indexOf("headphone") >= 0 || n.indexOf("kulak") >= 0 || n.indexOf("usb") >= 0) ? "headphones" : "speaker"
                                    color: sk.current ? kor.accent : kor.dim
                                }
                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: audio.width - 80
                                    elide: Text.ElideRight
                                    text: sk.modelData.description || sk.modelData.nickname || sk.modelData.name
                                    font.weight: sk.current ? Font.DemiBold : Font.Normal
                                }
                            }
                            Icon {
                                anchors.right: parent.right; anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                visible: sk.current; text: "check"; color: kor.accent
                            }
                            HoverHandler { id: skHover }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: kor.sys.setSink(sk.modelData) }
                        }
                    }
                }

                Ghost { icon: "tune"; label: "Ses mikseri"; onClicked: { kor.panel = ""; kor.sys.mixer(); } }
            }

            // ── sistem ──────────────────────────────────────────────────────
            Column {
                id: system
                visible: kor.shown === "system"
                width: parent.width
                spacing: 14

                Label { text: "Sistem"; font.pixelSize: 15; font.weight: Font.DemiBold }

                Repeater {
                    // Sabit model, değerler satırda hesaplanır: dizi her 3 sn'de yeniden kurulsa
                    // satırlar da yeniden doğar, çubuk animasyonu sıfırlanırdı.
                    model: ["cpu", "mem", "temp"]
                    Column {
                        id: statRow
                        required property string modelData
                        readonly property var row: statRow.modelData === "cpu"
                            ? { g: "memory", l: "İşlemci", v: kor.sys.cpu / 100, t: kor.sys.cpu + "%" }
                            : statRow.modelData === "mem"
                            ? { g: "memory_alt", l: "Bellek", v: kor.sys.mem / 100, t: kor.sys.memUsedGiB.toFixed(1) + " / " + kor.sys.memTotalGiB.toFixed(0) + " GiB" }
                            : { g: "device_thermostat", l: "Sıcaklık", v: Math.min(1, kor.sys.temp / 100), t: kor.sys.temp + " °C" }
                        width: system.width
                        spacing: 6
                        Item {
                            width: parent.width; height: 20
                            Row {
                                spacing: 8
                                anchors.verticalCenter: parent.verticalCenter
                                Icon { anchors.verticalCenter: parent.verticalCenter; text: statRow.row.g; color: kor.dim; font.pixelSize: 16 }
                                Label { anchors.verticalCenter: parent.verticalCenter; text: statRow.row.l }
                            }
                            Label {
                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                text: statRow.row.t; color: kor.dim; font.pixelSize: 12
                                font.features: { "tnum": 1 }
                            }
                        }
                        Rectangle {
                            width: parent.width; height: 6; radius: 3
                            color: kor.line
                            Rectangle {
                                width: Math.max(6, parent.width * Math.max(0, Math.min(1, statRow.row.v)))
                                height: parent.height; radius: 3
                                color: statRow.row.v > 0.85 ? R.Theme.error : kor.accent
                                Behavior on width { NumberAnimation { duration: kor.dur(R.Motion.morph); easing.type: R.Motion.easeStandard } }
                            }
                        }
                    }
                }

                Label {
                    visible: kor.sys.fanLabel !== ""
                    text: "Fan · " + kor.sys.fanLabel + (kor.sys.dgpuAwake ? " · dGPU uyanık" : " · dGPU uykuda")
                    color: kor.dim; font.pixelSize: 12
                }

                Divider { width: parent.width }

                Row {
                    spacing: 8
                    Ghost { icon: "tune"; label: "Kor Merkezi"; onClicked: { kor.panel = ""; kor.sys.openCenter(""); } }
                    Ghost { icon: "construction"; label: "İnşa ve test"; onClicked: { kor.panel = ""; kor.sys.openCenter("build"); } }
                }
            }

            // ── pil ─────────────────────────────────────────────────────────
            Column {
                id: battery
                visible: kor.shown === "battery"
                width: parent.width
                spacing: 14

                Item {
                    width: parent.width; height: 48
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Label {
                            anchors.bottom: parent.bottom
                            text: kor.sys.batPct
                            font.pixelSize: 40; font.weight: Font.Light
                            font.features: { "tnum": 1 }
                            color: kor.lowBattery ? R.Theme.error : kor.ink
                        }
                        Label { anchors.bottom: parent.bottom; bottomPadding: 7; text: "%"; font.pixelSize: 18; color: kor.dim }
                    }
                    Column {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Label {
                            anchors.right: parent.right
                            text: kor.sys.charging ? (kor.sys.batPct >= 99 ? "Dolu" : "Şarj oluyor") : "Pilde"
                            color: kor.sys.charging ? "#8f9e5e" : kor.ink
                            font.weight: Font.Medium
                        }
                        Label {
                            anchors.right: parent.right
                            visible: kor.sys.batSeconds > 0
                            text: (kor.sys.charging ? "Dolmasına " : "Kalan ") + kor.duration(kor.sys.batSeconds)
                            color: kor.dim; font.pixelSize: 12
                        }
                    }
                }

                // seviye çubuğu
                Rectangle {
                    width: parent.width; height: 8; radius: 4
                    color: kor.line
                    Rectangle {
                        width: parent.width * kor.sys.batPct / 100
                        height: parent.height; radius: 4
                        color: kor.lowBattery ? R.Theme.error : kor.sys.charging ? "#8f9e5e" : kor.accent
                        Behavior on width { NumberAnimation { duration: kor.dur(R.Motion.morph); easing.type: R.Motion.easeStandard } }
                    }
                }
                Label {
                    text: kor.sys.batWatts > 0.1 ? (kor.sys.charging ? "Şarj gücü " : "Tüketim ") + kor.sys.batWatts.toFixed(1) + " W" : ""
                    visible: text.length > 0
                    color: kor.dim; font.pixelSize: 12
                }

                Divider { width: parent.width }

                Label { text: "Güç profili"; color: kor.dim; font.pixelSize: 12 }
                Row {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: [
                            { p: PowerProfile.PowerSaver, g: "eco", l: "Tasarruf" },
                            { p: PowerProfile.Balanced, g: "balance", l: "Dengeli" },
                            { p: PowerProfile.Performance, g: "speed", l: "Performans" }
                        ].filter(function (x) { return x.p !== PowerProfile.Performance || kor.sys.hasPerformance; })
                        Tile {
                            required property var modelData
                            width: (battery.width - 12) / 3
                            icon: modelData.g; label: modelData.l
                            on: kor.sys.profile === modelData.p
                            onClicked: kor.sys.setProfile(modelData.p)
                        }
                    }
                }

                Label { text: "Parlaklık"; color: kor.dim; font.pixelSize: 12 }
                Item {
                    width: parent.width; height: 34
                    Icon { id: sunIcon; anchors.verticalCenter: parent.verticalCenter; text: "light_mode"; color: kor.dim; font.pixelSize: 18 }
                    Slider {
                        anchors.left: sunIcon.right; anchors.leftMargin: 12
                        anchors.right: brPct.left; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        value: kor.sys.brightness
                        onMoved: v => kor.sys.setBrightness(v)
                    }
                    Label {
                        id: brPct
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: 36; horizontalAlignment: Text.AlignRight
                        text: Math.round(kor.sys.brightness * 100)
                        font.features: { "tnum": 1 }
                    }
                }

                Tile {
                    width: parent.width
                    icon: "nightlight"; label: "Gece ışığı"
                    on: kor.sys.night
                    onClicked: kor.sys.toggleNight()
                }
            }
        }
    }
}
