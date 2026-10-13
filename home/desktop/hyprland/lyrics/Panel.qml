import QtQuick
import Ryoku.PluginKit.Singletons

// Bar paneli: kapak + şarkı bilgisi, ilerleme çubuğu, senkron kayan sözler ve
// oynatma tuşları. Panelde eylem yalnız açık tıkla olur (satıra tık = oraya
// atla, tuşlar = önceki / oynat-duraklat / sonraki).
Item {
    id: root

    property var pluginApi
    property string density: "full"
    property real s: 1
    property real widthBudget: 420
    property bool active: false

    readonly property var service: pluginApi ? pluginApi.mainInstance : null
    readonly property color ink: service ? service.ink : "#ff8a3d"
    readonly property color inkSoft: Qt.rgba(ink.r, ink.g, ink.b, 0.16)
    readonly property bool present: service ? service.present : false
    readonly property string status: service ? service.status : "idle"

    implicitWidth: root.widthBudget
    implicitHeight: col.implicitHeight + 28 * root.s

    Column {
        id: col
        x: 14 * root.s
        y: 14 * root.s
        width: root.width - 28 * root.s
        spacing: 12 * root.s

        // ── başlık ─────────────────────────────────────────────────────────
        Row {
            width: parent.width
            spacing: 12 * root.s

            Rectangle {
                id: cover
                width: 58 * root.s
                height: width
                radius: Theme.radius
                color: root.inkSoft
                border.width: 1
                border.color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.55)
                clip: true

                Image {
                    anchors.fill: parent
                    anchors.margins: 1
                    source: root.service ? root.service.artUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 128
                    sourceSize.height: 128
                    visible: status === Image.Ready
                }
                Text {
                    anchors.centerIn: parent
                    visible: !root.service || root.service.artUrl.length === 0
                    text: ""
                    color: root.ink
                    font.family: Theme.mono
                    font.pixelSize: 22 * root.s
                }
            }

            Column {
                width: parent.width - cover.width - parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3 * root.s

                Text {
                    width: parent.width
                    text: root.present ? root.service.title : "Çalan bir şey yok"
                    color: root.ink
                    font.family: Theme.display
                    font.pixelSize: 17 * root.s
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    visible: root.present
                    text: root.present
                          ? root.service.artist + (root.service.album ? "  ·  " + root.service.album : "")
                          : ""
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 12 * root.s
                    elide: Text.ElideRight
                }
            }
        }

        // ── ilerleme ───────────────────────────────────────────────────────
        Column {
            width: parent.width
            spacing: 4 * root.s
            visible: root.present && root.service.length > 0

            Item {
                width: parent.width
                height: 10 * root.s

                Rectangle {
                    id: rail
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 3 * root.s
                    color: root.inkSoft
                    radius: height / 2

                    Rectangle {
                        height: parent.height
                        radius: parent.radius
                        color: root.ink
                        width: root.service && root.service.length > 0
                               ? parent.width * Math.min(1, root.service.elapsed / root.service.length) : 0
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (root.service && root.service.length > 0)
                            root.service.seek(root.service.length * mouse.x / width);
                    }
                }
            }
            Item {
                width: parent.width
                height: tLeft.implicitHeight
                Text {
                    id: tLeft
                    text: root.service ? root.service.stamp(root.service.elapsed) : ""
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: 10 * root.s
                }
                Text {
                    anchors.right: parent.right
                    text: root.service ? root.service.stamp(root.service.length) : ""
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: 10 * root.s
                }
            }
        }

        // ── sözler ─────────────────────────────────────────────────────────
        Item {
            width: parent.width
            height: 300 * root.s
            visible: root.present

            Text {
                anchors.centerIn: parent
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: root.status !== "ok" && root.status !== "plain"
                text: {
                    switch (root.status) {
                    case "loading":      return "Sözler aranıyor…";
                    case "instrumental": return "♪  Enstrümantal  ♪";
                    case "none":         return "Bu şarkı için söz bulunamadı";
                    default:             return "";
                    }
                }
                color: root.status === "instrumental" ? root.ink : Theme.dim
                font.family: Theme.font
                font.pixelSize: 13 * root.s
            }

            ListView {
                id: list
                anchors.fill: parent
                clip: true
                spacing: 6 * root.s
                visible: root.status === "ok" || root.status === "plain"
                readonly property bool synced: root.status === "ok"
                model: root.service ? (synced ? root.service.lines : root.service.plain) : []
                boundsBehavior: Flickable.StopAtBounds

                // Etkin satırı ortada tut; kayma yavaş ve yumuşak.
                currentIndex: synced && root.service ? Math.max(0, root.service.index) : -1
                highlightRangeMode: synced ? ListView.ApplyRange : ListView.NoHighlightRange
                preferredHighlightBegin: height / 2 - 24 * root.s
                preferredHighlightEnd: height / 2 + 24 * root.s
                highlightMoveDuration: 650
                highlightMoveVelocity: -1
                highlightFollowsCurrentItem: true
                header: Item { width: 1; height: list.synced ? list.height / 2 - 24 * root.s : 0 }
                footer: Item { width: 1; height: list.synced ? list.height / 2 : 0 }

                delegate: Text {
                    id: d
                    required property var modelData
                    required property int index
                    readonly property int cur: root.service ? root.service.index : -1
                    readonly property bool isCur: list.synced && d.index === d.cur
                    readonly property bool past: list.synced && d.index < d.cur

                    // Etkin satır 1.04 büyür; genişlik o payı bırakır, taşmasın.
                    width: list.width / 1.04
                    wrapMode: Text.WordWrap
                    text: list.synced ? d.modelData.text : (String(d.modelData).length > 0 ? d.modelData : " ")
                    color: d.isCur ? root.ink : Theme.bright
                    opacity: !list.synced ? 0.8 : (d.isCur ? 1 : (d.past ? 0.35 : 0.55))
                    font.family: Theme.font
                    font.pixelSize: 15 * root.s
                    font.weight: d.isCur ? Font.DemiBold : Font.Normal
                    scale: d.isCur ? 1.04 : 1
                    transformOrigin: Item.Left

                    Behavior on color   { ColorAnimation  { duration: 380; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                    Behavior on scale   { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

                    MouseArea {
                        anchors.fill: parent
                        enabled: list.synced
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.service.seek(d.modelData.t)
                    }
                }
            }
        }

        // ── tuşlar ─────────────────────────────────────────────────────────
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 22 * root.s
            visible: root.present

            Repeater {
                model: [
                    { glyph: "", act: "prev" },
                    { glyph: root.service && root.service.playing ? "" : "", act: "toggle" },
                    { glyph: "", act: "next" }
                ]
                delegate: Rectangle {
                    id: b
                    required property var modelData
                    width: 34 * root.s
                    height: width
                    radius: width / 2
                    color: area.containsMouse ? root.inkSoft : "transparent"
                    border.width: b.modelData.act === "toggle" ? 1 : 0
                    border.color: root.ink
                    Behavior on color { ColorAnimation { duration: 220 } }

                    Text {
                        anchors.centerIn: parent
                        text: b.modelData.glyph
                        color: root.ink
                        font.family: Theme.mono
                        font.pixelSize: 13 * root.s
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.service)
                                return;
                            if (b.modelData.act === "prev") root.service.prev();
                            else if (b.modelData.act === "next") root.service.next();
                            else root.service.toggle();
                        }
                    }
                }
            }
        }
    }
}
