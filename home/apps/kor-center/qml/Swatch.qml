// Palet örneği: yan yana küçük renk kareleri.
import QtQuick

Row {
    property var colors: []
    spacing: 0
    Repeater {
        model: parent.colors
        Rectangle {
            required property var modelData
            required property int index
            width: 12; height: 18
            color: modelData
            radius: 0
            Rectangle { visible: index === 0; anchors.left: parent.left; width: 4; height: parent.height; color: parent.color; radius: 3 }
        }
    }
}
