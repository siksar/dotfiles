// Kontrol panelinin karosu: sol tık aç/kapa, sağ tık ayrıntı (ayar uygulaması).
// Açıkken palet vurgusuyla dolar; renk geçişi Kairos'un hızlı eğrisinde.

import QtQuick
import shell.services as R
import shell.barkit as Pill

Rectangle {
    id: tile

    property string icon: ""
    property string title: ""
    property string sub: ""
    property bool on: false
    property color ink: "#ffffff"
    property color accent: "#7fd4d4"

    signal toggled()
    signal secondary()

    radius: 18
    color: tile.on
        ? Qt.rgba(tile.accent.r, tile.accent.g, tile.accent.b, hover.hovered ? 0.36 : 0.26)
        : Qt.rgba(tile.ink.r, tile.ink.g, tile.ink.b, hover.hovered ? 0.12 : 0.07)
    Behavior on color {
        enabled: !R.Motion.reduce
        ColorAnimation { duration: R.Motion.standard; easing.type: R.Motion.easeStandard }
    }

    HoverHandler { id: hover }

    Rectangle {
        id: badge
        anchors.verticalCenter: parent.verticalCenter
        x: 10
        width: 34
        height: 34
        radius: 17
        color: tile.on ? tile.accent : Qt.rgba(tile.ink.r, tile.ink.g, tile.ink.b, 0.10)
        Behavior on color {
            enabled: !R.Motion.reduce
            ColorAnimation { duration: R.Motion.standard; easing.type: R.Motion.easeStandard }
        }
        Pill.MaterialIcon {
            anchors.centerIn: parent
            text: tile.icon
            fill: tile.on ? 1 : 0
            color: tile.on ? R.Theme.ink(tile.accent, 4.5) : tile.ink
            font.pixelSize: 18
        }
    }

    Column {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: badge.right
        anchors.leftMargin: 9
        anchors.right: parent.right
        anchors.rightMargin: 8
        spacing: 1
        Text {
            width: parent.width
            text: tile.title
            color: tile.ink
            font.family: R.Theme.fontPrimary
            font.pixelSize: 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: text.length > 0
            text: tile.sub
            color: Qt.rgba(tile.ink.r, tile.ink.g, tile.ink.b, 0.6)
            font.family: R.Theme.fontPrimary
            font.pixelSize: 10
            elide: Text.ElideRight
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: e => e.button === Qt.RightButton ? tile.secondary() : tile.toggled()
    }
}
