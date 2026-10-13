// Kontrol panelinin istatistik şeridindeki hap: simge + eş aralıklı değer.

import QtQuick
import shell.services as R
import shell.barkit as Pill

Rectangle {
    id: chip

    property string icon: ""
    property string label: ""
    property bool warn: false
    property bool shown: true
    property color ink: "#ffffff"
    signal clicked()

    visible: chip.shown
    height: 30
    width: chipRow.width + 20
    radius: 15
    color: Qt.rgba(chip.ink.r, chip.ink.g, chip.ink.b, chipHover.hovered ? 0.12 : 0.06)

    HoverHandler { id: chipHover }

    Row {
        id: chipRow
        anchors.centerIn: parent
        spacing: 5
        Pill.MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            text: chip.icon
            color: chip.warn ? R.Theme.error : chip.ink
            opacity: 0.8
            font.pixelSize: 15
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: chip.label
            color: chip.warn ? R.Theme.error : chip.ink
            font.family: R.Theme.mono
            font.pixelSize: 11
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
}
