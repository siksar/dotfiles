// İpucu baloncuğu: üstüne gelince 500 ms sonra yumuşakça belirir.
import QtQuick

Item {
    id: tip
    property bool show: false
    property string text: ""
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.top
    anchors.bottomMargin: 6
    width: bubble.width; height: bubble.height
    z: 100
    property bool armed: false
    onShowChanged: { if (show) delay.restart(); else { delay.stop(); armed = false; } }
    Timer { id: delay; interval: 500; onTriggered: tip.armed = true }
    Rectangle {
        id: bubble
        width: label.implicitWidth + 18; height: 26; radius: 8
        color: Theme.surface3
        opacity: tip.armed ? 1 : 0
        y: tip.armed ? 0 : 4
        Behavior on opacity { NumberAnimation { duration: Theme.quick } }
        Behavior on y { NumberAnimation { duration: Theme.quick; easing.type: Theme.easeIn } }
        Txt { id: label; anchors.centerIn: parent; text: tip.text; size: 11; color: Theme.ink }
    }
}
