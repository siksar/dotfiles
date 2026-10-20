// Kor metni: Lexend, varsayılan 13 px.
import QtQuick

Text {
    property real size: 13
    property bool strong: false
    font.family: Theme.face
    font.pixelSize: size
    font.weight: strong ? Font.DemiBold : Font.Normal
    color: Theme.ink
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    Behavior on color { ColorAnimation { duration: Theme.quick } }
}
