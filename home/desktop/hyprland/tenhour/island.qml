// 10Hour dinamik adası (tenhour.nix, 25 Eki 2026). Ekranın üst kenarına yapışık siyah çentik:
// dinlenikken yalnız saat; üstüne gelince aşağı ve yanlara büyüyüp karta döner (saat + tarih,
// çalışma alanları, çalan şarkı, pil/ses/parlaklık/DND/kilit/güç). Yer ayırma yalnız dinlenik
// yükseklik kadar: açılan kart pencerelerin üstüne düşer, yerleşim oynamaz.
//
// Komutlar ortamdan (systemd birimi, tenhour.nix): TENHOUR_POWER, TENHOUR_DND, BRIGHTNESSCTL,
// MAKOCTL, LOGINCTL, TENHOUR_FONT. Ekransız deneme: TENHOUR_ISLAND_OPEN / TENHOUR_ISLAND_DEMO.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire

ShellRoot {
    id: root

    readonly property string font: Quickshell.env("TENHOUR_FONT") || "sans-serif"
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    // Ekransız deneme: OPEN=1 açık tutar; DEMO=1 her 1.6 s'de açar/kapar (animasyon kaydı).
    property bool forceOpen: Quickshell.env("TENHOUR_ISLAND_OPEN") === "1"
    Timer {
        running: Quickshell.env("TENHOUR_ISLAND_DEMO") === "1"
        interval: 1600; repeat: true; triggeredOnStart: false
        onTriggered: root.forceOpen = !root.forceOpen
    }

    readonly property color ink: "#000000"
    readonly property color fg: "#f2f2f2"
    readonly property color dim: "#8a8a8a"
    readonly property color chip: "#161616"
    readonly property color chipHi: "#232323"

    // ── durum ──────────────────────────────────────────────────────────────
    SystemClock { id: clock; precision: SystemClock.Seconds }

    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : false

    readonly property var bat: UPower.displayDevice
    readonly property bool hasBat: bat && bat.isLaptopBattery
    readonly property int batPct: hasBat ? Math.round(bat.percentage * 100) : 0
    readonly property bool chargeLimited: hasBat && (bat.state === UPowerDeviceState.FullyCharged || (bat.state === UPowerDeviceState.Charging && Math.abs(bat.changeRate) < 0.05 && batPct >= 75))
    readonly property bool charging: hasBat && bat.state === UPowerDeviceState.Charging && !chargeLimited

    readonly property var player: {
        var all = Mpris.players ? Mpris.players.values : [];
        var playing = all.filter(function (p) { return p && p.isPlaying; });
        return playing.length ? playing[0] : (all.length ? all[0] : null);
    }

    property int bright: 0
    property bool dnd: false

    function sh(cmd) { Quickshell.execDetached(cmd); }

    Process {
        id: brightGet
        command: [Quickshell.env("BRIGHTNESSCTL") || "brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                var f = text.trim().split(",");
                if (f.length > 3) root.bright = parseInt(f[3]);
            }
        }
    }
    Process {
        id: dndGet
        command: [Quickshell.env("MAKOCTL") || "makoctl", "mode"]
        stdout: StdioCollector {
            onStreamFinished: root.dnd = text.split("\n").indexOf("do-not-disturb") >= 0
        }
    }
    function refresh() { brightGet.running = true; dndGet.running = true; }
    function setBright(delta) {
        sh([Quickshell.env("BRIGHTNESSCTL") || "brightnessctl", "-q", "set",
            Math.abs(delta) + "%" + (delta > 0 ? "+" : "-")]);
        refreshSoon.restart();
    }
    function setVolume(v) {
        if (sink && sink.audio) sink.audio.volume = Math.max(0, Math.min(1.0, v));
    }
    Timer { id: refreshSoon; interval: 120; onTriggered: root.refresh() }

    // ── ada ────────────────────────────────────────────────────────────────
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            anchors.top: true
            implicitWidth: 760
            implicitHeight: 300
            color: "transparent"
            exclusiveZone: island.restH
            WlrLayershell.namespace: "tenhour-island"
            WlrLayershell.layer: WlrLayer.Top
            // Tıklama yalnız ada + kulaklarda; gerisi alttaki pencerelere geçer.
            mask: Region { item: hit }

            // Niyet: imleç adanın üstünden geçerken açılmaz (üst kenara doğal savrulmalar, sekmelere
            // gidiş — 25 Eki 2026 canlıda "iğrenç" bulundu). Ada üstünde yavaşlayıp ~80 ms kalırsa ya
            // da tıklanırsa açılır; çıkınca kısa gecikmeyle kapanır, kapanırken geri girilirse hemen döner.
            property bool engaged: false
            readonly property bool open: root.forceOpen || engaged || closeDelay.running

            Timer { id: closeDelay; interval: 160 }
            Timer { id: intent; interval: 80; onTriggered: win.engaged = true }
            onOpenChanged: if (open) root.refresh()

            // Fare/tıklama alanı HEDEF geometride (animasyonu beklemez): animasyonlu ada boyuna
            // bağlıyken açılış sırasında imleç alanın dışında kalıp ada kapanmaya çalışıyordu.
            Item {
                id: hit
                readonly property int w: (win.open ? island.openW : island.restW) + 2 * ear.size
                readonly property int h: win.open ? island.openH : island.restH
                x: Math.round((win.width - w) / 2)
                y: 0
                width: w
                height: h

                HoverHandler {
                    id: hov
                    property point lastPos
                    property real lastT: 0
                    onHoveredChanged: {
                        if (hovered) {
                            closeDelay.stop();
                            if (island.p > 0.1) win.engaged = true;   // kapanırken geri geldi
                            else intent.restart();
                        } else {
                            intent.stop();
                            if (win.engaged) { win.engaged = false; closeDelay.restart(); }
                        }
                    }
                    // Hızla geçen imleç (> 0.5 px/ms) sayacı sıfırlar: yalnız yavaşlayan imleç açar.
                    onPointChanged: {
                        if (!hovered || win.engaged) return;
                        var now = Date.now(), dt = now - lastT;
                        var d = Math.hypot(point.position.x - lastPos.x, point.position.y - lastPos.y);
                        lastPos = point.position; lastT = now;
                        if (dt > 0 && dt < 200 && d / dt > 0.5) intent.restart();
                    }
                }
                TapHandler {
                    enabled: !win.engaged
                    onTapped: { intent.stop(); win.engaged = true; }
                }

                // Ada ve kulaklar bu alanın ÇOCUĞU: çipe basınca MouseArea imleci yakalıyor, kardeş
                // öğedeki HoverHandler bunu "çıktı" sayıp adayı kapatıyordu (25 Eki canlıda).
                // Ata öğede hover yakalamaya rağmen sürer.
            // Kulaklar: üst kenara içbükey kavis (ada rengi).
            QtObject { id: ear; readonly property int size: 14 }
            Canvas {
                x: island.x - ear.size; y: 0
                width: ear.size; height: ear.size
                onPaint: {
                    var c = getContext("2d"); c.reset(); c.fillStyle = root.ink;
                    c.beginPath(); c.moveTo(0, 0); c.lineTo(width, 0); c.lineTo(width, height);
                    c.arc(0, height, width, 0, -Math.PI / 2, true); c.closePath(); c.fill();
                }
            }
            Canvas {
                x: island.x + island.width; y: 0
                width: ear.size; height: ear.size
                onPaint: {
                    var c = getContext("2d"); c.reset(); c.fillStyle = root.ink;
                    c.beginPath(); c.moveTo(width, 0); c.lineTo(0, 0); c.lineTo(0, height);
                    c.arc(width, height, width, Math.PI, Math.PI * 1.5, false); c.closePath(); c.fill();
                }
            }

            Item {
                id: island
                readonly property int restW: restClock.implicitWidth + 40
                readonly property int restH: 32
                readonly property int openW: 540
                readonly property int openH: card.implicitHeight + 34

                // Tek sürücü: 0 = çentik, 1 = kart. Boy, köşe ve içerik geçişi hepsi bundan.
                // Esnemesiz: yay (aşmalı) imleçle sallantılı hissettirdi → sakin yavaşlayan eğri;
                // açılış 340 ms hızlı başlayıp yumuşak oturur (480 ms gecikmeli hissettirdi), kapanış 240.
                property real p: win.open ? 1 : 0
                Behavior on p {
                    NumberAnimation {
                        duration: win.open ? 340 : 240
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: win.open ? [0.16, 1.0, 0.3, 1.0, 1, 1] : [0.4, 0.0, 0.2, 1.0, 1, 1]
                    }
                }
                readonly property real q: Math.max(0, Math.min(1, p))   // aşmasız (opaklık için)

                x: Math.round((hit.width - width) / 2)
                y: 0
                width: Math.round(restW + (openW - restW) * p)
                height: Math.max(restH, Math.round(restH + (openH - restH) * p))
                clip: true

                readonly property real radius: 16 + 14 * q

                // Gövde: üst köşeler düz (kenara yapışık), alt köşeler yuvarlak. Üst örtü yalnız
                // köşe yarıçapı kadar: eskiden çentiğin tüm boyunu örtüp alt köşeleri sivriltiyordu.
                Rectangle {
                    anchors.fill: parent
                    color: root.ink
                    radius: island.radius
                    antialiasing: true
                }
                Rectangle { width: parent.width; height: island.radius; color: root.ink }

                // Dinlenik: saat.
                Text {
                    renderType: Text.CurveRendering
                    id: restClock
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -1
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                    color: root.fg
                    font.family: root.font
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.5
                    opacity: Math.max(0, 1 - island.q * 4)
                    visible: opacity > 0
                }

                // Açık: kart.
                ColumnLayout {
                    id: card
                    // Ortalı: ada daralırken içerik iki yandan simetrik kırpılır.
                    x: Math.round((island.width - width) / 2)
                    y: 18
                    width: island.openW - 44
                    spacing: 14
                    opacity: Math.max(0, Math.min(1, (island.q - 0.25) / 0.6))
                    visible: opacity > 0
                    scale: 0.94 + 0.06 * island.q
                    transformOrigin: Item.Top

                    // 1) saat + tarih + çalışma alanları, ortada (kullanıcı isteği, 25 Eki).
                    // Genişlik açık: fillWidth iç ColumnLayout'u kart boyuna yaymıyordu.
                    ColumnLayout {
                        Layout.preferredWidth: card.width
                        Layout.maximumWidth: card.width
                        spacing: 0
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            renderType: Text.CurveRendering
                            text: Qt.formatDateTime(clock.date, "HH:mm")
                            color: root.fg
                            font.family: root.font
                            font.pixelSize: 38
                            font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            renderType: Text.CurveRendering
                            text: Qt.locale("tr_TR").toString(clock.date, "dddd, d MMMM")
                            color: root.dim
                            font.family: root.font
                            font.pixelSize: 13
                        }
                        Row {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 10
                            spacing: 6
                            Repeater {
                                model: {
                                    var all = Hyprland.workspaces ? Hyprland.workspaces.values : [];
                                    return all.filter(function (w) { return w.id > 0; })
                                              .sort(function (a, b) { return a.id - b.id; });
                                }
                                Rectangle {
                                    required property var modelData
                                    readonly property bool active: Hyprland.focusedWorkspace
                                                                   && Hyprland.focusedWorkspace.id === modelData.id
                                    width: active ? 26 : 9
                                    height: 9
                                    radius: 4.5
                                    color: active ? root.fg : (wsMouse.containsMouse ? "#6a6a6a" : "#3c3c3c")
                                    Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                                    Behavior on color { ColorAnimation { duration: 200 } }
                                    MouseArea {
                                        id: wsMouse
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Hyprland.dispatch("hl.dsp.focus({ workspace = " + parent.modelData.id + " })")
                                    }
                                }
                            }
                        }
                    }

                    // 2) çalan şarkı
                    RowLayout {
                        Layout.fillWidth: true
                        visible: root.player !== null
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 46
                            Layout.preferredHeight: 46
                            radius: 10
                            color: root.chip
                            clip: true
                            Image {
                                anchors.fill: parent
                                source: root.player ? (root.player.trackArtUrl || "") : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: status === Image.Ready
                            }
                            Text {
                                renderType: Text.CurveRendering
                                anchors.centerIn: parent
                                visible: !root.player || !root.player.trackArtUrl
                                text: "󰝚"
                                color: root.dim
                                font.family: root.iconFont
                                font.pixelSize: 20
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                renderType: Text.CurveRendering
                                Layout.fillWidth: true
                                text: root.player ? (root.player.trackTitle || "—") : ""
                                color: root.fg
                                elide: Text.ElideRight
                                font.family: root.font
                                font.pixelSize: 14
                                font.weight: Font.Medium
                            }
                            Text {
                                renderType: Text.CurveRendering
                                Layout.fillWidth: true
                                text: root.player ? (root.player.trackArtist || root.player.identity || "") : ""
                                color: root.dim
                                elide: Text.ElideRight
                                font.family: root.font
                                font.pixelSize: 12
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                height: 3
                                radius: 1.5
                                color: "#2a2a2a"
                                visible: root.player && root.player.lengthSupported && root.player.length > 0
                                Rectangle {
                                    height: parent.height
                                    radius: 1.5
                                    color: root.fg
                                    width: root.player && root.player.length > 0
                                           ? parent.width * Math.min(1, root.player.position / root.player.length) : 0
                                }
                            }
                        }
                        Row {
                            spacing: 4
                            Repeater {
                                model: [
                                    { g: "󰒮", f: function () { root.player.previous(); } },
                                    { g: root.player && root.player.isPlaying ? "󰏤" : "󰐊",
                                      f: function () { root.player.togglePlaying(); } },
                                    { g: "󰒭", f: function () { root.player.next(); } }
                                ]
                                Rectangle {
                                    required property var modelData
                                    width: 34; height: 34; radius: 17
                                    color: ctl.containsMouse ? root.chipHi : "transparent"
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Text {
                                        renderType: Text.CurveRendering
                                        anchors.centerIn: parent
                                        text: parent.modelData.g
                                        color: root.fg
                                        font.family: root.iconFont
                                        font.pixelSize: 18
                                    }
                                    MouseArea {
                                        id: ctl
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (root.player) parent.modelData.f()
                                    }
                                }
                            }
                        }
                        // İlerleme çubuğu: Mpris konumu kendiliğinden yenilenmez.
                        Timer {
                            running: win.open && root.player && root.player.isPlaying
                            interval: 1000; repeat: true
                            onTriggered: root.player.positionChanged()
                        }
                    }

                    // 3) hızlı ayarlar
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Chip {
                            visible: root.hasBat
                            icon: root.chargeLimited ? "󰚥" : root.charging ? "󰂄" : ["󰁺", "󰁼", "󰁾", "󰂀", "󰁹"][Math.min(4, Math.floor(root.batPct / 20))]
                            label: root.batPct + "%"
                            accent: root.batPct <= 15 && !root.charging && !root.chargeLimited ? "#e0705a" : root.fg
                        }
                        Chip {
                            icon: root.muted ? "󰝟" : (root.volume < 0.34 ? "󰕿" : root.volume < 0.67 ? "󰖀" : "󰕾")
                            label: Math.round(root.volume * 100) + "%"
                            onClicked: if (root.sink && root.sink.audio) root.sink.audio.muted = !root.muted
                            wheelFn: function (up) { root.setVolume(root.volume + (up ? 0.05 : -0.05)); }
                        }
                        Chip {
                            icon: "󰃠"
                            label: root.bright + "%"
                            wheelFn: function (up) { root.setBright(up ? 5 : -5); }
                        }
                        Item { Layout.fillWidth: true }
                        Chip {
                            icon: root.dnd ? "󰂛" : "󰂚"
                            highlighted: root.dnd
                            onClicked: { root.sh([Quickshell.env("TENHOUR_DND"), "toggle"]); refreshSoon.restart(); }
                        }
                        Chip {
                            icon: "󰌾"
                            onClicked: root.sh([Quickshell.env("LOGINCTL") || "loginctl", "lock-session"])
                        }
                        Chip {
                            icon: "󰐥"
                            onClicked: root.sh([Quickshell.env("TENHOUR_POWER")])
                        }
                    }
                }
            }
            }

        }
    }

    component Chip: Rectangle {
        id: chipRoot
        property string icon: ""
        property string label: ""
        property color accent: root.fg
        property bool highlighted: false
        signal clicked()
        property var wheelFn: null

        implicitHeight: 36
        implicitWidth: row.implicitWidth + 26
        radius: 18
        color: highlighted ? "#3a3a3a" : (ma.containsMouse ? root.chipHi : root.chip)
        Behavior on color { ColorAnimation { duration: 150 } }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 7
            Text {
                renderType: Text.CurveRendering
                text: chipRoot.icon
                color: chipRoot.accent
                font.family: root.iconFont
                font.pixelSize: 16
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                renderType: Text.CurveRendering
                visible: chipRoot.label !== ""
                text: chipRoot.label
                color: chipRoot.accent
                font.family: root.font
                font.pixelSize: 13
                font.weight: Font.Medium
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chipRoot.clicked()
            // Fiziksel yön: doğal kaydırmada (inverted) delta ters gelir; parmak yukarı = artır.
            onWheel: function (w) { if (chipRoot.wheelFn) chipRoot.wheelFn((w.angleDelta.y > 0) !== w.inverted); }
        }
    }
}
