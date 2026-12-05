// claude-ses kartı (Copilot tuşu): ekranın alt ortasında süzülen Kor kartı.
// Veri `claude-ses watch` olay akışından (ses.py → Bus); kart yalnız gösterir,
// kararlar servisin. Odak almaz (klavye alttaki pencerede kalır); girdi yalnız
// kartın üstünde (mask). Konuşma kapalıyken Claude hâlâ çalışıyorsa küçük hap
// kalır; tur bitince yanıt birkaç saniye görünüp söner.
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

ShellRoot {
    id: root

    // ── Kor paleti (lyrics/KorCard.qml ile aynı) ──────────────────────────
    readonly property color kBg: "#16120f"
    readonly property color kSurface: "#221c17"
    readonly property color kSurface2: "#2c241e"
    readonly property color kLine: "#3a3029"
    readonly property color kText: "#efe4d6"
    readonly property color kTextSoft: "#a8998a"
    readonly property color kTextFaint: "#76685c"
    readonly property color kAccent: "#d9823f"
    readonly property color kRose: "#b4778d"
    readonly property color kSage: "#8fa37a"
    readonly property string fontSans: "Lexend"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    // ── servis durumu ──────────────────────────────────────────────────────
    property string sesState: "idle"     // idle | listening | hearing | transcribing | thinking | speaking
    property bool active: false
    property string remoteUrl: ""
    property string bridge: "off"
    property string model: ""
    property string userText: ""
    property string userOrigin: "voice"
    property string answer: ""
    property var tools: []               // [{label, detail}] son üç
    property real level: 0
    property string error: ""
    property bool showQr: false
    property bool linger: false          // tur bitti, konuşma kapalı: yanıt kısa süre kalsın

    readonly property bool busyPill: !root.active && (root.sesState === "thinking" || root.sesState === "speaking")
    readonly property bool shown: root.active || root.busyPill || root.linger

    function icon(cp) { return String.fromCodePoint(cp); }

    function stateLabel() {
        switch (root.sesState) {
        case "listening": return "Dinliyorum";
        case "hearing": return "Dinliyorum…";
        case "transcribing": return "Anlıyorum…";
        case "thinking": return root.tools.length ? root.tools[root.tools.length - 1].label + "…" : "Düşünüyor…";
        case "speaking": return "Konuşuyor";
        default: return "Claude";
        }
    }

    function handle(o) {
        switch (o.ev) {
        case "hello":
            if (o.state) root.sesState = o.state;
            root.active = !!o.active;
            root.remoteUrl = o.remote || "";
            root.model = o.model || "";
            root.bridge = o.bridge || root.bridge;
            break;
        case "state":
            root.sesState = o.state;
            if (o.active && !root.active) { root.answer = ""; root.userText = ""; root.tools = []; root.showQr = false; }
            root.active = o.active;
            if (o.state === "listening") root.error = "";
            break;
        case "level":
            root.level = o.v;
            break;
        case "user":
            root.userText = o.text;
            root.userOrigin = o.origin;
            root.answer = "";
            root.tools = [];
            root.error = "";
            break;
        case "delta":
            root.answer += o.text;
            break;
        case "block_end":
            if (root.answer.length && !root.answer.endsWith("\n")) root.answer += "\n\n";
            break;
        case "tool": {
            const t = root.tools.slice();
            if (o.detail && t.length && t[t.length - 1].name === o.name && !t[t.length - 1].detail)
                t[t.length - 1] = { name: o.name, label: o.label, detail: o.detail };
            else
                t.push({ name: o.name, label: o.label, detail: o.detail || "" });
            root.tools = t.slice(-3);
            break;
        }
        case "turn_end":
            if (!root.active && root.answer.trim().length) { root.linger = true; lingerTimer.restart(); }
            break;
        case "remote":
            root.remoteUrl = o.url || "";
            root.bridge = o.state || root.bridge;
            break;
        case "showqr":
            root.showQr = true;
            break;
        case "error":
            root.error = o.text;
            break;
        case "reset":
            root.answer = ""; root.userText = ""; root.tools = [];
            break;
        }
    }

    Timer { id: lingerTimer; interval: 7000; onTriggered: root.linger = false }

    // Seviye yavaşça söner (olaylar ~20 Hz).
    Timer {
        interval: 33; running: root.shown; repeat: true
        onTriggered: root.level = root.level * 0.86
    }

    Process {
        id: watch
        command: ["claude-ses", "watch"]
        running: true
        stdout: SplitParser {
            onRead: data => { try { root.handle(JSON.parse(data)); } catch (e) {} }
        }
        onExited: { root.active = false; root.sesState = "idle"; rewatch.restart(); }
    }
    Timer { id: rewatch; interval: 1500; onTriggered: watch.running = true }

    function run(args) { Quickshell.execDetached(["claude-ses"].concat(args)); }

    // Elle: qs -p … ipc call claude-ses toggle
    IpcHandler {
        target: "claude-ses"
        function toggle(): void { root.run(["toggle"]); }
        function qr(): void { root.showQr = !root.showQr; }
    }

    PanelWindow {
        id: win
        screen: {
            const m = Hyprland.focusedMonitor;
            for (const s of Quickshell.screens) if (m && s.name === m.name) return s;
            return Quickshell.screens[0];
        }
        visible: root.shown || hold.running
        WlrLayershell.namespace: "claude-ses"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        anchors.bottom: true
        margins.bottom: 0
        implicitWidth: 720
        implicitHeight: 720
        color: "transparent"
        mask: Region { item: card }

        // Kapanış hareketi bitene dek yüzey kalsın.
        Timer { id: hold; interval: 520 }
        Connections {
            target: root
            function onShownChanged() { if (!root.shown) hold.restart(); }
        }

        Item {
            id: frame
            readonly property int pad: 40
            width: card.width + 2 * pad
            height: card.height + 2 * pad
            x: Math.round((win.width - width) / 2)
            y: win.height - height - 56

            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.96
            transformOrigin: Item.Bottom
            transform: Translate {
                y: root.shown ? 0 : 22
                Behavior on y { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }
            }
            Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#000000"
                shadowOpacity: 0.5
                shadowBlur: 0.7
                shadowVerticalOffset: 14
            }

            Rectangle {
                id: card
                x: frame.pad
                y: frame.pad
                readonly property bool compact: root.busyPill && !root.linger
                width: compact ? Math.min(460, pillRow.implicitWidth + 32) : 600
                height: compact ? 56 : body.implicitHeight + 32
                radius: compact ? 28 : 26
                color: Qt.rgba(0x22 / 255, 0x1c / 255, 0x17 / 255, 0.92)
                border.width: 1
                border.color: Qt.rgba(0xef / 255, 0xe4 / 255, 0xd6 / 255, 0.08)
                antialiasing: true
                clip: true
                Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
                Behavior on radius { NumberAnimation { duration: 420 } }

                // ── küçük hap: konuşma kapalı, Claude çalışıyor ──────────────
                RowLayout {
                    id: pillRow
                    visible: card.compact
                    anchors.centerIn: parent
                    spacing: 10
                    Orb { size: 28; mode: root.sesState; level: root.level }
                    Text {
                        text: root.stateLabel()
                        color: root.kText
                        font { family: root.fontSans; pixelSize: 14; weight: Font.Medium }
                    }
                    Text {
                        readonly property var last: root.tools.length ? root.tools[root.tools.length - 1] : null
                        visible: !!last && !!last.detail
                        text: last ? last.detail : ""
                        color: root.kTextSoft
                        elide: Text.ElideRight
                        Layout.maximumWidth: 260
                        font { family: root.fontMono; pixelSize: 12 }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    visible: card.compact
                    onClicked: root.run(["toggle"])
                }

                // ── tam kart ────────────────────────────────────────────────
                ColumnLayout {
                    id: body
                    visible: !card.compact
                    x: 20
                    y: 16
                    width: card.width - 40
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Orb {
                            size: 46
                            mode: root.sesState
                            level: root.level
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.run(["toggle"]) }
                        }
                        ColumnLayout {
                            spacing: 1
                            Text {
                                text: root.stateLabel()
                                color: root.kText
                                font { family: root.fontSans; pixelSize: 16; weight: Font.Medium }
                            }
                            Text {
                                text: root.error !== "" ? root.error
                                    : root.sesState === "listening" ? "Konuş; bitince kendim anlarım"
                                    : root.sesState === "hearing" ? "Duraklayınca gönderirim"
                                    : root.sesState === "speaking" ? "Sözü kesmek için Copilot tuşu"
                                    : "Claude" + (root.model ? " · " + root.model : "")
                                color: root.error !== "" ? root.kRose : root.kTextFaint
                                font { family: root.fontSans; pixelSize: 12 }
                            }
                        }
                        Item { Layout.fillWidth: true }

                        // Remote Control rozeti: tık → karekod
                        Rectangle {
                            visible: root.remoteUrl !== ""
                            implicitWidth: rcRow.implicitWidth + 20
                            implicitHeight: 30
                            radius: 15
                            color: rcMouse.containsMouse ? root.kSurface2 : "transparent"
                            border.width: 1
                            border.color: root.kLine
                            RowLayout {
                                id: rcRow
                                anchors.centerIn: parent
                                spacing: 6
                                Rectangle {
                                    implicitWidth: 7; implicitHeight: 7; radius: 3.5
                                    color: root.bridge === "connected" ? root.kSage : root.bridge === "ready" ? root.kAccent : root.kTextFaint
                                }
                                Text {
                                    text: root.icon(0xF011C) + "  Uzaktan"
                                    color: root.kTextSoft
                                    font { family: root.fontMono; pixelSize: 12 }
                                }
                            }
                            MouseArea { id: rcMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.showQr = !root.showQr }
                        }
                        // Kapat: Claude'un turunu da keser
                        Rectangle {
                            implicitWidth: 30; implicitHeight: 30; radius: 15
                            color: xMouse.containsMouse ? root.kSurface2 : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: root.icon(0xF0156)
                                color: root.kTextSoft
                                font { family: root.fontMono; pixelSize: 15 }
                            }
                            MouseArea { id: xMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.run(["cancel"]) }
                        }
                    }

                    // Kullanıcının sözü
                    Text {
                        visible: root.userText !== ""
                        Layout.fillWidth: true
                        text: (root.userOrigin === "remote" ? root.icon(0xF011C) + "  " : "“") + root.userText + (root.userOrigin === "remote" ? "" : "”")
                        color: root.kTextSoft
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        font { family: root.fontSans; pixelSize: 14; italic: root.userOrigin !== "remote" }
                    }

                    // Claude'un yanıtı (akar; uzun olursa sona kayar)
                    Flickable {
                        id: ans
                        visible: root.answer.trim() !== ""
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(answerText.implicitHeight, 280)
                        contentHeight: answerText.implicitHeight
                        clip: true
                        interactive: contentHeight > height
                        onContentHeightChanged: if (!dragging) contentY = Math.max(0, contentHeight - height)
                        Behavior on Layout.preferredHeight { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                        Text {
                            id: answerText
                            width: ans.width
                            text: root.answer.trim()
                            textFormat: Text.MarkdownText
                            wrapMode: Text.Wrap
                            color: root.kText
                            linkColor: root.kAccent
                            lineHeight: 1.18
                            font { family: root.fontSans; pixelSize: 15 }
                            onLinkActivated: link => Qt.openUrlExternally(link)
                        }
                    }

                    // Araç çipleri
                    Flow {
                        visible: root.tools.length > 0
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: root.tools
                            Rectangle {
                                required property var modelData
                                required property int index
                                readonly property bool live: index === root.tools.length - 1 && root.sesState === "thinking"
                                implicitWidth: Math.min(chip.implicitWidth + 18, body.width)
                                implicitHeight: 26
                                radius: 13
                                color: root.kSurface2
                                border.width: 1
                                border.color: live ? Qt.rgba(0xd9 / 255, 0x82 / 255, 0x3f / 255, 0.55) : root.kLine
                                Text {
                                    id: chip
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 9
                                    width: parent.width - 18
                                    elide: Text.ElideRight
                                    text: root.icon(0xF0493) + "  " + parent.modelData.label + (parent.modelData.detail ? " · " + parent.modelData.detail : "")
                                    color: parent.live ? root.kText : root.kTextSoft
                                    font { family: root.fontMono; pixelSize: 11 }
                                }
                            }
                        }
                    }

                    // Remote Control karekodu
                    RowLayout {
                        visible: root.showQr && root.remoteUrl !== ""
                        Layout.fillWidth: true
                        spacing: 14
                        Rectangle {
                            implicitWidth: 132; implicitHeight: 132; radius: 12
                            color: root.kBg
                            Image {
                                anchors.centerIn: parent
                                width: 120; height: 120
                                source: root.showQr ? "file://" + Quickshell.env("XDG_RUNTIME_DIR") + "/claude-ses-qr.png?" + root.remoteUrl : ""
                                cache: false
                                smooth: false
                                fillMode: Image.PreserveAspectFit
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                text: "Bu sohbet telefonda da açık"
                                color: root.kText
                                font { family: root.fontSans; pixelSize: 14; weight: Font.Medium }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "Claude uygulamasıyla okut ya da claude.ai/code'da “Ses” oturumunu seç. Aynı oturum, aynı araçlar."
                                wrapMode: Text.Wrap
                                color: root.kTextSoft
                                font { family: root.fontSans; pixelSize: 12 }
                            }
                            Text {
                                text: "<a href=\"" + root.remoteUrl + "\">Tarayıcıda aç</a>"
                                textFormat: Text.StyledText
                                linkColor: root.kAccent
                                font { family: root.fontSans; pixelSize: 12 }
                                onLinkActivated: link => Qt.openUrlExternally(link)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Küre: durumla nefes alır, sesle titreşir ────────────────────────────
    component Orb: Item {
        id: orb
        property int size: 44
        property string mode: "idle"
        property real level: 0
        implicitWidth: size
        implicitHeight: size

        readonly property color tint: orb.mode === "speaking" ? root.kRose : root.kAccent
        property real phase: 0
        NumberAnimation on phase { from: 0; to: Math.PI * 2; duration: 2600; loops: Animation.Infinite; running: root.shown }
        property real spin: 0
        NumberAnimation on spin { from: 0; to: 360; duration: 1400; loops: Animation.Infinite; running: root.shown && (orb.mode === "thinking" || orb.mode === "transcribing") }

        // hale
        Rectangle {
            anchors.centerIn: parent
            readonly property real k: orb.mode === "hearing" || orb.mode === "speaking" ? orb.level : 0.12 + 0.08 * Math.sin(orb.phase)
            width: orb.size * (0.78 + 0.42 * k)
            height: width
            radius: width / 2
            color: orb.tint
            opacity: 0.18 + 0.25 * k
            Behavior on width { NumberAnimation { duration: 90 } }
        }
        // çekirdek
        Rectangle {
            anchors.centerIn: parent
            width: orb.size * 0.62
            height: width
            radius: width / 2
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(orb.tint, 1.25) }
                GradientStop { position: 1; color: Qt.darker(orb.tint, 1.35) }
            }
        }
        // düşünürken dönen yay
        Canvas {
            anchors.fill: parent
            visible: orb.mode === "thinking" || orb.mode === "transcribing"
            rotation: orb.spin
            onPaint: {
                const c = getContext("2d");
                c.reset();
                c.strokeStyle = root.kText;
                c.globalAlpha = 0.7;
                c.lineWidth = 2;
                c.lineCap = "round";
                c.beginPath();
                c.arc(width / 2, height / 2, width / 2 - 2, 0, Math.PI * 0.6);
                c.stroke();
            }
        }
    }
}
