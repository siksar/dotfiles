// Aç/kapa anahtarı: 44×24, açıkken turuncu; topuz yumuşakça kayar.
import QtQuick

Rectangle {
    id: sw
    property bool checked: false
    signal toggled(bool value)
    width: 44; height: 24; radius: 12
    color: sw.checked ? Theme.accent : (area.containsMouse ? Theme.surface3 : Theme.line)
    Behavior on color { ColorAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
    Rectangle {
        width: 18; height: 18; radius: 9
        y: 3
        x: sw.checked ? sw.width - width - 3 : 3
        color: sw.checked ? Theme.onAccent : Theme.dim
        Behavior on x { NumberAnimation { duration: Theme.med; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
        Behavior on color { ColorAnimation { duration: Theme.med } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: sw.toggled(!sw.checked)
    }
}
