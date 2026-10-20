// Düğme: kind = primary (turuncu dolu) | ghost (saydam) | soft (yüzey) | danger.
import QtQuick

Rectangle {
    id: btn
    property string text: ""
    property string icon: ""
    property string kind: "soft"
    property bool busy: false
    property bool small: false
    signal clicked()

    readonly property bool hot: area.containsMouse && btn.enabled
    readonly property color base: kind === "primary" ? Theme.accent
        : kind === "danger" ? Theme.alpha(Theme.error, 0.16)
        : kind === "ghost" ? "transparent" : Theme.surface2
    readonly property color fg: kind === "primary" ? Theme.onAccent
        : kind === "danger" ? Theme.error : Theme.ink

    implicitHeight: small ? 30 : 38
    implicitWidth: row.implicitWidth + (small ? 22 : 30)
    radius: small ? 9 : 11
    opacity: enabled ? 1 : 0.45
    color: area.pressed ? Qt.darker(base, kind === "primary" ? 1.12 : 1.0)
        : hot ? (kind === "primary" ? Qt.lighter(base, 1.08) : Theme.alpha(kind === "danger" ? Theme.error : Theme.ink, kind === "danger" ? 0.22 : 0.09))
        : base
    border.width: kind === "ghost" ? 1 : 0
    border.color: Theme.hairline
    scale: area.pressed ? 0.97 : 1
    Behavior on color { ColorAnimation { duration: Theme.quick } }
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: Theme.quick } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        Spinner { visible: btn.busy; anchors.verticalCenter: parent.verticalCenter; size: 15; color: btn.fg }
        Icon {
            visible: btn.icon !== "" && !btn.busy
            anchors.verticalCenter: parent.verticalCenter
            text: btn.icon; size: btn.small ? 16 : 18; color: btn.fg
        }
        Txt {
            visible: btn.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: btn.text; color: btn.fg
            size: btn.small ? 12 : 13; strong: btn.kind === "primary"
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: btn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (btn.enabled && !btn.busy) btn.clicked()
    }
}
