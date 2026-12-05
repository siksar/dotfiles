// Grup kartı: başlık + içerik; Kor yüzeyi, ince cam kenarı.
import QtQuick

Rectangle {
    id: card
    property string title: ""
    property string icon: ""
    property string subtitle: ""
    default property alias content: inner.data
    property alias header: headExtra.data
    width: parent ? parent.width : 600
    implicitHeight: col.implicitHeight + 8
    // Sayfa açılınca kartlar sırayla süzülür (stagger: sıra × 60 ms; macOS kipinde hızlı açılış).
    property int stagger: 0
    opacity: 0
    transform: Translate { id: rise; y: Theme.macos ? 6 : 16 }
    Component.onCompleted: enter.start()
    SequentialAnimation {
        id: enter
        PauseAnimation { duration: Theme.macos ? 0 : Math.min(6, card.stagger) * 60 }
        ParallelAnimation {
            NumberAnimation { target: card; property: "opacity"; to: 1; duration: Theme.macos ? 180 : 520; easing.type: Easing.OutCubic }
            NumberAnimation { target: rise; property: "y"; to: 0; duration: Theme.macos ? 180 : 620; easing.type: Easing.OutCubic }
        }
    }
    radius: Theme.rLarge
    color: Theme.surface
    border.width: 1
    border.color: Theme.hairline
    Column {
        id: col
        width: parent.width
        topPadding: card.title !== "" ? 16 : 6
        bottomPadding: 4
        Item {
            visible: card.title !== ""
            width: parent.width
            height: 34
            Row {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Icon { visible: card.icon !== ""; text: card.icon; size: 18; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Txt { text: card.title; size: 15; strong: true }
                    Txt { visible: card.subtitle !== ""; text: card.subtitle; size: 11; color: Theme.dim }
                }
            }
            Row { id: headExtra; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 6 }
        }
        Column {
            id: inner
            x: 6
            width: parent.width - 12
            spacing: 0
        }
    }
}
