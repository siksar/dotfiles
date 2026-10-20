// Sayfa başlığı: büyük simge kutusu, başlık, alt başlık, sağda eylemler.
import QtQuick

Item {
    id: ph
    property var page: null
    property string title: page ? page.title : ""
    property string subtitle: page ? (page.subtitle || "") : ""
    property string icon: page ? page.icon : "tune"
    default property alias actions: act.data
    width: parent ? parent.width : 800
    height: 76
    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 16
        Rectangle {
            width: 52; height: 52; radius: 16
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.accent }
                GradientStop { position: 1; color: Theme.accentDeep }
            }
            Icon { anchors.centerIn: parent; text: ph.icon; size: 26; color: Theme.onAccent; fill: 1 }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Txt { text: ph.title; size: 24; strong: true }
            Txt { text: ph.subtitle; size: 13; color: Theme.dim; visible: text !== "" }
        }
    }
    Row { id: act; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 8 }
}
