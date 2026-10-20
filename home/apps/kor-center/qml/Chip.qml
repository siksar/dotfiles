// Küçük durum rozeti: kind = accent | warn | ok | info | muted.
import QtQuick

Rectangle {
    id: chip
    property string text: ""
    property string icon: ""
    property string kind: "muted"
    readonly property color tone: kind === "accent" ? Theme.accent : kind === "warn" ? Theme.warn
        : kind === "ok" ? Theme.success : kind === "info" ? Theme.info : kind === "error" ? Theme.error : Theme.dim
    implicitHeight: 22
    implicitWidth: row.implicitWidth + 14
    radius: 11
    color: Theme.alpha(tone, 0.14)
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
        Icon { visible: chip.icon !== ""; text: chip.icon; size: 13; color: chip.tone; anchors.verticalCenter: parent.verticalCenter }
        Txt { text: chip.text; size: 11; color: chip.tone; strong: true; anchors.verticalCenter: parent.verticalCenter }
    }
}
