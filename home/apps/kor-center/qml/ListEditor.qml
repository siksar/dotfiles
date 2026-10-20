// Metin listesi: satırlar (sil), altta ekleme kutusu (Enter).
import QtQuick

Column {
    id: le
    property var items: []
    property string placeholder: "Yeni öğe"
    property bool mono: true
    signal edited(var list)
    spacing: 8

    Repeater {
        model: le.items
        Rectangle {
            id: li
            required property string modelData
            required property int index
            width: le.width; height: 38; radius: 9
            color: lh.hovered ? Theme.surface2 : Theme.sunken
            border.width: 1; border.color: Theme.hairline
            HoverHandler { id: lh }
            Txt {
                anchors.left: parent.left; anchors.leftMargin: 12
                anchors.right: del.left; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: li.modelData
                font.family: le.mono ? Theme.mono : Theme.face
                size: 12
                elide: Text.ElideRight
            }
            IconBtn {
                id: del
                anchors.right: parent.right; anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                size: 28; icon: "delete"; tip: "Sil"
                onClicked: { var l = le.items.slice(); l.splice(li.index, 1); le.edited(l); }
            }
        }
    }
    Row {
        spacing: 8
        TextBox {
            id: add
            width: le.width - addBtn.width - 8
            mono: le.mono
            placeholder: le.placeholder
            onCommitted: t => { if (t.trim()) { le.edited(le.items.concat([t.trim()])); add.input.text = ""; } }
        }
        Btn {
            id: addBtn
            icon: "add"; text: "Ekle"
            onClicked: { var t = add.input.text.trim(); if (t) { le.edited(le.items.concat([t])); add.input.text = ""; } }
        }
    }
}
