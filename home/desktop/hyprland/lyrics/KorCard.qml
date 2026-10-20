pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import Ryoku.PluginKit

// Kor müzik kartı (Super+M): kapak, parça bilgisi, ilerleme, oynatma tuşları,
// senkron şarkı sözleri (Main.qml'in verisi) ve varsayılan çıkış sesi. Renkler
// sabit Kor paleti; Ryoku temasına (colors.json, PluginKit Theme) bağlı değil.
// Gölge ve konum shell.qml'de; bu dosya yalnız kartın kendisi.
Rectangle {
    id: root

    // Müzik servisi (Main.qml örneği).
    required property var service

    readonly property real pad: 16

    // ── Kor paleti (sabit) ─────────────────────────────────────────────────
    readonly property color kBg: "#16120f"
    readonly property color kSurface: "#221c17"
    readonly property color kSurface2: "#2c241e"
    readonly property color kLine: "#3a3029"
    readonly property color kText: "#efe4d6"
    readonly property color kTextSoft: "#a8998a"
    readonly property color kTextFaint: "#76685c"
    readonly property color kAccent: "#d9823f"
    readonly property color kAccentOn: "#16120f"
    readonly property color kRose: "#b4778d"

    // ── servis durumu ──────────────────────────────────────────────────────
    readonly property bool present: root.service ? root.service.present : false
    readonly property string status: root.service ? root.service.status : "idle"
    readonly property bool synced: root.status === "ok"
    readonly property bool hasLines: root.synced || root.status === "plain"
    readonly property int cur: root.service ? root.service.index : -1
    readonly property bool canSeek: root.present && root.service.length > 0
                                    && !!root.service.player && root.service.player.canSeek
    readonly property bool canPrev: root.present && !!root.service.player && root.service.player.canGoPrevious
    readonly property bool canNext: root.present && !!root.service.player && root.service.player.canGoNext

    // Sürüklerken gösterilen kesir (-1: sürükleme yok, gerçek konum).
    property real dragFrac: -1
    readonly property real frac: root.dragFrac >= 0 ? root.dragFrac
        : (root.service && root.service.length > 0 ? Math.min(1, root.service.elapsed / root.service.length) : 0)

    function seekFrac(f) {
        if (!root.canSeek)
            return;
        const v = Math.max(0, Math.min(1, f));
        root.dragFrac = v;
        root.service.seek(v * root.service.length);
    }

    // ── varsayılan çıkış sesi (Pipewire) ───────────────────────────────────
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }
    readonly property real vol: root.sink && root.sink.audio ? Math.max(0, Math.min(1, root.sink.audio.volume)) : 0
    readonly property bool muted: root.sink && root.sink.audio ? root.sink.audio.muted : false
    function setVol(v) {
        if (!root.sink || !root.sink.audio)
            return;
        root.sink.audio.muted = false;
        root.sink.audio.volume = Math.max(0, Math.min(1, v));
    }

    width: 480
    implicitHeight: body.implicitHeight + 2 * root.pad
    height: implicitHeight
    radius: 24
    color: Qt.rgba(0x22 / 255, 0x1c / 255, 0x17 / 255, 0.86)
    border.width: 1
    border.color: Qt.rgba(0xef / 255, 0xe4 / 255, 0xd6 / 255, 0.08)
    antialiasing: true

    ColumnLayout {
        id: body
        x: root.pad
        y: root.pad
        width: root.width - 2 * root.pad
        spacing: 14

        // ── üst satır: kapak, bilgi, tuşlar ────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            Rectangle {
                id: cover
                Layout.preferredWidth: 56
                Layout.preferredHeight: 56
                Layout.alignment: Qt.AlignTop
                radius: 12
                color: root.kSurface2
                clip: true

                Image {
                    id: art
                    anchors.fill: parent
                    source: root.service ? root.service.artUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 128
                    sourceSize.height: 128
                }
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 26
                    height: 26
                    name: "music"
                    color: root.kRose
                    visible: art.status !== Image.Ready
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                spacing: 3

                Text {
                    Layout.fillWidth: true
                    text: root.present ? root.service.title : "Çalan bir şey yok"
                    color: root.kText
                    font.family: "Lexend"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible: root.present
                    text: root.present
                          ? root.service.artist + (root.service.album ? "  ·  " + root.service.album : "")
                          : ""
                    color: root.kTextSoft
                    font.family: "Lexend"
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }

                // ilerleme çubuğu: tık ve sürükleme ile konuma atla
                Item {
                    id: track
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    implicitHeight: 12
                    visible: root.present

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 4
                        radius: 2
                        color: root.kLine

                        Rectangle {
                            height: parent.height
                            radius: parent.radius
                            color: root.kAccent
                            width: parent.width * root.frac
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.canSeek
                        cursorShape: root.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onPressed: mouse => root.seekFrac(mouse.x / track.width)
                        onPositionChanged: mouse => {
                            if (pressed)
                                root.seekFrac(mouse.x / track.width);
                        }
                        onReleased: root.dragFrac = -1
                        onCanceled: root.dragFrac = -1
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: root.present

                    Text {
                        text: root.service ? root.service.stamp(root.service.elapsed) : ""
                        color: root.kTextSoft
                        font.family: "Lexend"
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.service && root.service.length > 0 ? root.service.stamp(root.service.length) : "--:--"
                        color: root.kTextSoft
                        font.family: "Lexend"
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                    }
                }
            }

            // tuşlar: önceki, oynat/duraklat, sonraki
            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6
                visible: root.present

                Repeater {
                    model: [
                        { act: "prev" },
                        { act: "toggle" },
                        { act: "next" }
                    ]
                    delegate: Rectangle {
                        id: btn
                        required property var modelData
                        readonly property bool main: btn.modelData.act === "toggle"
                        readonly property bool enabledBtn: btn.modelData.act === "prev" ? root.canPrev
                                                          : (btn.modelData.act === "next" ? root.canNext : true)
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        radius: 18
                        color: btn.main ? root.kAccent
                             : (ma.containsMouse && btn.enabledBtn ? root.kSurface2 : "transparent")
                        opacity: btn.enabledBtn ? 1 : 0.4
                        Behavior on color { ColorAnimation { duration: 220; easing.type: Easing.OutCubic } }

                        GlyphIcon {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            name: btn.modelData.act === "toggle"
                                  ? (root.service && root.service.playing ? "pause" : "play")
                                  : btn.modelData.act
                            color: btn.main ? root.kAccentOn : root.kText
                        }
                        MouseArea {
                            id: ma
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: btn.enabledBtn
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (btn.modelData.act === "prev") root.service.prev();
                                else if (btn.modelData.act === "next") root.service.next();
                                else root.service.toggle();
                            }
                        }
                    }
                }
            }
        }

        // ── ayırıcı ve şarkı sözleri ───────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: root.kLine
            visible: root.present
        }

        Item {
            id: lyricsBox
            Layout.fillWidth: true
            Layout.preferredHeight: 200
            visible: root.present
            clip: true

            Text {
                anchors.centerIn: parent
                width: parent.width - 32
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: !root.hasLines
                text: {
                    switch (root.status) {
                    case "loading":      return "Sözler aranıyor…";
                    case "instrumental": return "♪  Enstrümantal  ♪";
                    case "none":         return "Söz bulunamadı";
                    default:             return "";
                    }
                }
                color: root.status === "instrumental" ? root.kAccent : root.kTextSoft
                font.family: "Lexend"
                font.pixelSize: 13
            }

            ListView {
                id: list
                anchors.fill: parent
                clip: true
                spacing: 8
                visible: root.hasLines
                readonly property bool synced: root.synced
                model: root.service ? (list.synced ? root.service.lines : root.service.plain) : []
                boundsBehavior: Flickable.StopAtBounds

                // Etkin satırı ortada tut; kayma yavaş ve yumuşak.
                currentIndex: list.synced ? Math.max(0, root.cur) : -1
                highlightRangeMode: list.synced ? ListView.ApplyRange : ListView.NoHighlightRange
                preferredHighlightBegin: height / 2 - 20
                preferredHighlightEnd: height / 2 + 20
                highlightMoveDuration: 650
                highlightMoveVelocity: -1
                highlightFollowsCurrentItem: true
                header: Item { width: 1; height: list.synced ? list.height / 2 - 20 : 0 }
                footer: Item { width: 1; height: list.synced ? list.height / 2 : 0 }

                delegate: Text {
                    id: line
                    required property var modelData
                    required property int index
                    readonly property bool isCur: list.synced && line.index === root.cur

                    width: list.width
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignLeft
                    text: list.synced ? line.modelData.text
                                      : (String(line.modelData).length > 0 ? String(line.modelData) : " ")
                    color: line.isCur ? root.kAccent : root.kTextSoft
                    font.family: "Lexend"
                    font.pixelSize: 15
                    font.weight: line.isCur ? Font.DemiBold : Font.Normal
                    scale: line.isCur ? 1.05 : 1
                    transformOrigin: Item.Left

                    Behavior on color { ColorAnimation { duration: 380; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

                    MouseArea {
                        anchors.fill: parent
                        enabled: list.synced && root.canSeek
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.service.seek(line.modelData.t)
                    }
                }
            }

            // üst ve alt kenarda yumuşak solma
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 28
                visible: list.visible
                gradient: Gradient {
                    GradientStop { position: 0; color: root.color }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 28
                visible: list.visible
                gradient: Gradient {
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 1; color: root.color }
                }
            }
        }

        // ── ses: varsayılan çıkış ──────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            visible: root.sink !== null

            Item {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16

                GlyphIcon {
                    anchors.fill: parent
                    name: root.muted || root.vol === 0 ? "speaker-off" : "speaker"
                    color: root.kTextSoft
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.sink && root.sink.audio)
                            root.sink.audio.muted = !root.muted;
                    }
                }
            }

            Item {
                id: volTrack
                Layout.fillWidth: true
                Layout.preferredHeight: 16

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 4
                    radius: 2
                    color: root.kLine

                    Rectangle {
                        height: parent.height
                        radius: parent.radius
                        color: root.kAccent
                        width: parent.width * (root.muted ? 0 : root.vol)
                    }
                }
                Rectangle {
                    width: 12
                    height: 12
                    radius: 6
                    color: root.kText
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(volTrack.width - width, volTrack.width * (root.muted ? 0 : root.vol) - width / 2))
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onPressed: mouse => root.setVol(mouse.x / volTrack.width)
                    onPositionChanged: mouse => {
                        if (pressed)
                            root.setVol(mouse.x / volTrack.width);
                    }
                }
            }

            Text {
                Layout.preferredWidth: 36
                horizontalAlignment: Text.AlignRight
                text: Math.round(root.vol * 100) + "%"
                color: root.kTextSoft
                font.family: "Lexend"
                font.pixelSize: 11
                font.features: ({ "tnum": 1 })
            }
        }
    }
}
