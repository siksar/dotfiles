// Ada: Ryoku Kairos'un hareketi, UWSM barının içeriğiyle. Üç gövde, tek eksen:
//
//   müzik balonu ◀ saat hapı ▶ çalışma alanı balonu
//
// Saat ekranın orta çizgisinde dinlenir ve orada simetrik büyür; iki balonu yana
// iter. Saatin üstüne gelmek bakışı açar (saat + tarih çarkı + pil + tepsi), bir
// tık ya da "tune" düğmesi kontrol paneline büyütür; işaretçi adadan çıkınca
// kapanır. Müzik balonu Kairos'unkinin kendisi (MusicSurface): üstüne gelince
// aktarım satırına kadar aralanır, tıklayınca bulanık kapaklı tam panele açılır.
// Hepsi tek eğri: Motion.morph (420 ms) OutCubic.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import shell.services as R
import shell.barkit as Pill
import "../modules/bar/barstyles/kairos/IslandMetrics.js" as M
import "../modules/bar/barstyles/kairos/components" as K
import "../modules/bar/barstyles/kairos/settings" as KS

Item {
    id: island

    required property var sys
    // Tepsi menüleri bu pencereye bağlanır.
    property var window: null
    // Başlatıcı bu çıkışta açıkken ada dinlenir; başlatıcının hapı saatin tam
    // boyutundan başlayıp onun üstünde büyür.
    property bool suspended: false
    signal powerRequested()

    // Kairos'un kendi ayarları (shell.json "kairos": ölçek, üst boşluk, 12 saat…)
    // Ryoku oturumuyla ortak; yazma yolu (ryoku-shell soketi) burada kullanılmaz.
    KS.IslandSettings { id: cfg }

    // Kor: yuzey (#221c17), siyah değil — cam sıcak kalsın (17 Eki 2026, Claude Design).
    readonly property color fill: R.Theme.surfaceContainer
    // Hap zemini: yuzey-cam %78, arkası Hyprland bulanıklığı (rules.lua hypr-island).
    // Kenar çizgisi yok; şekli gölge ve cam ayırır. Mürekkep opak fill'den hesaplanır.
    readonly property color glass: Qt.rgba(fill.r, fill.g, fill.b, 0.78)
    readonly property color ink: R.Theme.ink(fill, 7)
    readonly property color accent: R.Theme.primary

    readonly property real topGap: cfg.topGap
    readonly property real restHeight: cfg.restHeight
    readonly property real band: island.topGap + island.restHeight

    // ── kontrol paneli ──────────────────────────────────────────────────────
    property bool quickOpen: false
    onSuspendedChanged: if (island.suspended) { island.quickOpen = false; island.pinnedFull = false; }
    property real quickProgress: island.quickOpen ? 1 : 0
    Behavior on quickProgress {
        enabled: !R.Motion.reduce
        NumberAnimation { duration: R.Motion.morph; easing.type: R.Motion.easeStandard }
    }
    readonly property real quickWidth: 500
    readonly property real quickHeight: 54 + control.implicitHeight + 18

    // Pencere en büyük hâl kadar yüksek durur, hiç yeniden boyutlanmaz: büyüyen haptır.
    readonly property real reach: island.topGap
        + Math.max(cfg.hoverHeight + island.trayRowHeight, M.musicHeight, island.quickHeight)
        + M.shadowBleed

    // ── müzik adası (Kairos'unki) ───────────────────────────────────────────
    readonly property var player: R.Media.player
    readonly property bool hasTrack: R.Media.present
    property bool pinnedFull: false
    onHasTrackChanged: if (!island.hasTrack) island.pinnedFull = false
    readonly property bool musicScrubbing: music.scrubbing
    onMusicHoveredChanged: if (!island.musicHovered && !island.musicScrubbing) island.pinnedFull = false
    onMusicScrubbingChanged: if (!island.musicScrubbing && !island.musicHovered) island.pinnedFull = false

    readonly property bool full: island.pinnedFull && !island.suspended
    property real fullProgress: island.full ? 1 : 0
    property real peekProgress:
        (island.musicHovered && island.hasTrack && !island.full && !island.suspended) ? 1 : 0
    property real trackPresence: (island.hasTrack && cfg.music) ? 1 : 0
    Behavior on fullProgress {
        enabled: !R.Motion.reduce
        NumberAnimation { duration: R.Motion.morph; easing.type: R.Motion.easeStandard }
    }
    Behavior on peekProgress {
        enabled: !R.Motion.reduce
        NumberAnimation { duration: R.Motion.morph; easing.type: R.Motion.easeStandard }
    }
    Behavior on trackPresence {
        enabled: !R.Motion.reduce
        NumberAnimation { duration: R.Motion.fast; easing.type: R.Motion.easeStandard }
    }

    // ── saat adası ──────────────────────────────────────────────────────────
    property real clockProgress: ((island.clockHovered || island.quickOpen) && !island.suspended) ? 1 : 0
    Behavior on clockProgress {
        enabled: !R.Motion.reduce && !island.suspended
        NumberAnimation { duration: R.Motion.morph; easing.type: R.Motion.easeStandard }
    }
    // Panel açılışı oturana dek çıkış kapatmaz: açan tık onu hemen kapatamasın.
    property bool quickArmed: false
    onQuickOpenChanged: {
        island.quickArmed = false;
        if (island.quickOpen) {
            armTimer.restart();
            Qt.callLater(function () { clockPill.forceActiveFocus(); });
        }
    }
    Timer { id: armTimer; interval: 500; onTriggered: island.quickArmed = true }
    onClockHoveredChanged: if (!island.clockHovered && island.quickOpen && island.quickArmed) island.quickOpen = false

    // Durum yoklaması yalnız ada açıkken (Sys.live).
    readonly property bool engaged: island.clockProgress > 0
    onEngagedChanged: island.sys.engaged += island.engaged ? 1 : -1
    Component.onDestruction: if (island.engaged) island.sys.engaged -= 1

    // Üstüne gelme niyeti, gövde başına bir zamanlayıcı: iki gövde arasındaki
    // boşluğu geçen işaretçi bıraktığını yarı yolda kapatmasın.
    property bool musicHovered: false
    property bool clockHovered: false
    property bool wsHovered: false
    Timer { id: clockGrace; interval: 320; onTriggered: island.clockHovered = false }
    Timer { id: musicGrace; interval: 320; onTriggered: island.musicHovered = false }
    Timer { id: wsGrace; interval: 320; onTriggered: island.wsHovered = false }
    property real wsOpen: (island.wsHovered && !island.suspended && !island.quickOpen) ? 1 : 0
    Behavior on wsOpen {
        enabled: !R.Motion.reduce
        NumberAnimation { duration: R.Motion.morph; easing.type: R.Motion.easeStandard }
    }

    // ── geometri ────────────────────────────────────────────────────────────
    readonly property real restWidth: Math.round(metrics.implicitWidth + 2 * cfg.restPadX)
    readonly property real hoverWidth: Math.round(island.restWidth
        + (cfg.hoverWidth - island.restWidth) * island.clockProgress)
    // Tepsi, tarih çarkının altında bir satır daha açar (simge varsa).
    readonly property real trayRowHeight: SystemTray.items.values.length > 0 ? 36 : 0
    readonly property real hoverHeight: Math.round(island.restHeight
        + (cfg.hoverHeight + island.trayRowHeight - island.restHeight) * island.clockProgress)
    readonly property real baseRadius: cfg.restHeight / 2
        + (cfg.hoverRadius - cfg.restHeight / 2) * island.clockProgress
    readonly property real clockWidth: Math.round(island.hoverWidth
        + (island.quickWidth - island.hoverWidth) * island.quickProgress)
    readonly property real clockHeight: Math.round(island.hoverHeight
        + (island.quickHeight - island.hoverHeight) * island.quickProgress)
    readonly property real clockRadius: island.baseRadius + (40 - island.baseRadius) * island.quickProgress

    readonly property real musicExtent: (music.width + M.bubbleGap) * island.trackPresence
    readonly property real clockGrowMax: (Math.max(cfg.hoverWidth, island.quickWidth) - island.restWidth) / 2
    readonly property real clockRestLeft: Math.max(island.clockGrowMax, island.musicExtent)
    // Saatin dinlenme merkezi öğe koordinatında sabit; sahne onu ekranın orta
    // çizgisine oturtur, saat müzik açılırken kaymaz.
    readonly property real clockRestCentre: island.clockRestLeft + island.restWidth / 2

    width: Math.round(island.clockRestCentre + Math.max(island.clockWidth / 2 + M.bubbleGap + ws.width,
        island.clockGrowMax + island.restWidth / 2))
    height: Math.round(Math.max(island.hasTrack ? music.height : 0, island.clockHeight))

    // Giriş maskesi: yalnız üç gövde (Bar.qml).
    readonly property alias musicItem: music
    readonly property alias clockItem: clockPill
    readonly property alias wsItem: ws

    // ── müzik balonu ────────────────────────────────────────────────────────
    K.MusicSurface {
        id: music
        x: island.clockRestCentre - island.clockWidth / 2 - M.bubbleGap - width
        z: 0
        player: island.player
        peek: island.peekProgress
        peekHeight: cfg.musicPeek
        full: island.fullProgress
        ink: island.ink
        accent: island.accent
        visible: island.trackPresence > 0.001
        opacity: island.trackPresence * (1 - island.quickProgress)
        onActivated: island.pinnedFull = !island.pinnedFull

        HoverHandler {
            onHoveredChanged: {
                if (hovered) { musicGrace.stop(); island.musicHovered = true; }
                else musicGrace.restart();
            }
        }
    }

    // ── çalışma alanı balonu ────────────────────────────────────────────────
    Workspaces {
        id: ws
        x: island.clockRestCentre + island.clockWidth / 2 + M.bubbleGap
        z: 0
        restHeight: island.restHeight
        ink: island.ink
        accent: island.accent
        dnd: island.sys.dnd
        open: island.wsOpen
        opacity: 1 - island.quickProgress
        visible: opacity > 0.001

        HoverHandler {
            onHoveredChanged: {
                if (hovered) { wsGrace.stop(); island.wsHovered = true; }
                else wsGrace.restart();
            }
        }
    }

    // ── saat hapı ───────────────────────────────────────────────────────────
    Rectangle {
        id: clockPill
        x: island.clockRestCentre - island.clockWidth / 2
        y: 0
        z: 2
        width: island.clockWidth
        height: island.clockHeight
        radius: island.clockRadius
        color: island.glass
        clip: true

        HoverHandler {
            onHoveredChanged: {
                if (hovered) { clockGrace.stop(); island.clockHovered = true; }
                else clockGrace.restart();
            }
        }

        focus: island.quickOpen
        Keys.onPressed: function (e) {
            if (island.quickOpen && e.key === Qt.Key_Escape) {
                island.quickOpen = false;
                e.accepted = true;
            }
        }

        // Bakıştayken hapın boş yerine tık panele büyütür (çark ve düğmeler üstte).
        MouseArea {
            anchors.fill: parent
            enabled: !island.quickOpen && island.clockProgress > 0.6
            onClicked: island.quickOpen = true
        }

        K.Clock { id: clock }

        Text {
            id: metrics
            visible: false
            text: clock.time
            font.family: R.Theme.mono
            font.pixelSize: cfg.restFontSize
        }

        // Her adımda doğal boyutta tek metin: büyüme keskin kalır, gölgelenmez.
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(cfg.restHeight / 2
                + (cfg.hoverClockCentreY - cfg.restHeight / 2) * island.clockProgress
                - height / 2)
            text: clock.time
            color: island.ink
            font.family: R.Theme.mono
            font.pixelSize: Math.round(cfg.restFontSize
                + (cfg.hoverFontSize - cfg.restFontSize) * island.clockProgress)
            font.letterSpacing: 0.5 + 0.5 * island.clockProgress
        }

        K.DateWheel {
            id: wheel
            visible: cfg.dateWheel && island.clockProgress > 0.01 && island.quickProgress < 0.99
            anchors.horizontalCenter: parent.horizontalCenter
            y: cfg.wheelTop
            width: parent.width
            height: cfg.wheelHeight
            ink: island.ink
            accent: island.accent
            locale: R.Config.formatLoc
            reveal: Math.max(0, Math.min(1, (island.clockProgress - 0.3) / 0.55))
            opacity: wheel.reveal * (1 - island.quickProgress)
        }

        // Tepsi: çarkın altında bir satır. Sol tık etkinleştirir, sağ tık menü,
        // orta tık ikincil eylem.
        Row {
            id: tray
            anchors.horizontalCenter: parent.horizontalCenter
            y: cfg.hoverHeight - 2
            height: 30
            spacing: 4
            visible: island.trayRowHeight > 0 && island.clockProgress > 0.5 && island.quickProgress < 0.99
            opacity: Math.max(0, Math.min(1, (island.clockProgress - 0.5) / 0.4)) * (1 - island.quickProgress)
            enabled: island.clockProgress > 0.95 && !island.quickOpen

            Repeater {
                model: SystemTray.items

                Rectangle {
                    id: trayIcon
                    required property var modelData
                    width: 30
                    height: 30
                    radius: 15
                    color: Qt.rgba(island.ink.r, island.ink.g, island.ink.b, trayHover.hovered ? 0.14 : 0)
                    HoverHandler { id: trayHover }
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 18
                        source: trayIcon.modelData.icon
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: e => {
                            var it = trayIcon.modelData;
                            if (e.button === Qt.MiddleButton) { it.secondaryActivate(); return; }
                            if (e.button === Qt.RightButton || it.onlyMenu) {
                                if (it.hasMenu && island.window) {
                                    var p = trayIcon.mapToItem(null, 0, trayIcon.height + 4);
                                    it.display(island.window, p.x, p.y);
                                }
                                return;
                            }
                            it.activate();
                        }
                    }
                }
            }
        }

        // Kontrol paneli: aynı hapın içinde, ada tek gövde olarak açılır.
        ControlPanel {
            id: control
            sys: island.sys
            ink: island.ink
            accent: island.accent
            width: island.quickWidth - 32
            anchors.horizontalCenter: parent.horizontalCenter
            y: 54
            visible: island.quickProgress > 0.01
            opacity: Math.max(0, Math.min(1, (island.quickProgress - 0.35) / 0.5))
            enabled: island.quickProgress > 0.95
        }

        // Sol üst: pil (Kairos'un göstergesi); genişlemeyle belirir.
        K.BatteryIndicator {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.topMargin: 12
            anchors.leftMargin: 18
            ink: island.ink
            reveal: Math.max(0, Math.min(1, (island.clockProgress - 0.35) / 0.4))
        }

        // Sağ üst: kontrol paneli ve güç menüsü düğmeleri.
        Row {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 8
            anchors.rightMargin: 10
            spacing: 6
            visible: island.clockProgress > 0.01
            opacity: Math.max(0, Math.min(1, (island.clockProgress - 0.35) / 0.4))

            Repeater {
                model: [
                    { icon: island.quickOpen ? "close" : "tune", act: "quick" },
                    { icon: "power_settings_new", act: "power" }
                ]
                Item {
                    id: btn
                    required property var modelData
                    width: 32
                    height: 32
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: Qt.rgba(island.ink.r, island.ink.g, island.ink.b, btnHover.hovered ? 0.14 : 0)
                        Behavior on color {
                            enabled: !R.Motion.reduce
                            ColorAnimation { duration: R.Motion.fast; easing.type: R.Motion.easeStandard }
                        }
                    }
                    Pill.MaterialIcon {
                        anchors.centerIn: parent
                        text: btn.modelData.icon
                        color: island.ink
                        opacity: 0.75
                        font.pixelSize: 18
                    }
                    HoverHandler { id: btnHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (btn.modelData.act === "quick") island.quickOpen = !island.quickOpen;
                            else { island.quickOpen = false; island.powerRequested(); }
                        }
                    }
                }
            }
        }
    }

    // Pil %20 ve altında (şarjda değilken) ada hata kırmızısıyla yavaşça nabız atar.
    Rectangle {
        anchors.fill: clockPill
        anchors.margins: -5
        radius: clockPill.radius + 5
        color: "transparent"
        border.width: 2
        border.color: R.Theme.error
        readonly property bool low: island.sys.hasBattery && !island.sys.charging && island.sys.batPct <= 20
        visible: low
        z: 1
        SequentialAnimation on opacity {
            running: island.sys.hasBattery && !island.sys.charging && island.sys.batPct <= 20
            loops: Animation.Infinite
            NumberAnimation { from: 1; to: 0.35; duration: 1100; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.35; to: 1; duration: 1100; easing.type: Easing.InOutSine }
        }
    }

    // Gövde başına bir gölge: kökte tek gölge aradaki boşluğu da lekelerdi.
    RectangularShadow {
        anchors.fill: music
        radius: music.radius
        blur: 36
        spread: 0
        offset: Qt.vector2d(0, 6)
        color: Qt.rgba(0, 0, 0, 0.55)
        opacity: music.opacity
        visible: music.visible
        z: -1
    }
    RectangularShadow {
        anchors.fill: ws
        radius: ws.radius
        blur: 32
        spread: 0
        offset: Qt.vector2d(0, 5)
        color: Qt.rgba(0, 0, 0, 0.55)
        opacity: ws.opacity
        z: -1
    }
    RectangularShadow {
        anchors.fill: clockPill
        radius: clockPill.radius
        blur: 32
        spread: 0
        offset: Qt.vector2d(0, 5)
        color: Qt.rgba(0, 0, 0, 0.55)
        z: 1
    }
}
