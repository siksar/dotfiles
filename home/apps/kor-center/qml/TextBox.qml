// Metin kutusu: Enter ya da odaktan çıkınca committed(text). mono: eş aralıklı yazı.
import QtQuick

Rectangle {
    id: tb
    property string text: ""
    property string placeholder: ""
    property string sent: ""
    property bool mono: false
    property alias input: field
    signal committed(string text)
    signal edited(string text)
    implicitWidth: 260
    implicitHeight: 36
    radius: 10
    color: field.activeFocus ? Theme.surface3 : ta.containsMouse ? Theme.surface2 : Theme.sunken
    border.width: 1
    border.color: field.activeFocus ? Theme.alpha(Theme.accent, 0.7) : Theme.hairline
    Behavior on color { ColorAnimation { duration: Theme.quick } }
    Behavior on border.color { ColorAnimation { duration: Theme.quick } }
    onTextChanged: if (!field.activeFocus) field.text = tb.text
    MouseArea { id: ta; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.IBeamCursor; onClicked: field.forceActiveFocus() }
    TextInput {
        id: field
        anchors.fill: parent
        anchors.leftMargin: 12; anchors.rightMargin: 12
        verticalAlignment: Text.AlignVCenter
        text: tb.text
        color: Theme.ink
        font.family: tb.mono ? Theme.mono : Theme.face
        font.pixelSize: tb.mono ? 12 : 13
        selectByMouse: true
        selectionColor: Theme.alpha(Theme.accent, 0.4)
        clip: true
        onTextEdited: { tb.sent = ""; tb.edited(text); }
        onAccepted: { tb.sent = text; tb.committed(text); }
        onActiveFocusChanged: if (!activeFocus && text !== tb.text && text !== tb.sent) tb.committed(text)
        Keys.onEscapePressed: { text = tb.text; tb.edited(text); focus = false; }
        Txt {
            anchors.verticalCenter: parent.verticalCenter
            visible: field.text.length === 0
            text: tb.placeholder
            color: Theme.faint
            font.family: field.font.family
            size: field.font.pixelSize
        }
    }
}
