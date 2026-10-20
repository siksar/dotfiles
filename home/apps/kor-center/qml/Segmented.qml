// Seçim düğmeleri: seçili parçanın altında turuncu zemin yumuşakça kayar.
import QtQuick

Rectangle {
    id: seg
    property var options: []        // [{ value, label }]
    property var current
    signal picked(var value)
    implicitHeight: 34
    implicitWidth: row.implicitWidth + 8
    radius: 10
    color: Theme.sunken
    border.width: 1
    border.color: Theme.hairline

    function eq(a, c) { return typeof a === "number" && typeof c === "number" ? Math.abs(a - c) < 1e-6 : a === c; }
    readonly property int idx: {
        for (var i = 0; i < seg.options.length; i++) if (seg.eq(seg.options[i].value, seg.current)) return i;
        return -1;
    }

    Rectangle {
        id: pill
        visible: seg.idx >= 0
        // rep.count bağımlılığı: öğeler oluşunca yeniden hesaplansın (itemAt bildirim vermez).
        readonly property Item target: seg.idx >= 0 && rep.count > seg.idx ? rep.itemAt(seg.idx) : null
        x: target ? row.x + target.x : 4
        width: target ? target.width : 0
        y: 4; height: seg.height - 8
        radius: 7
        color: Theme.accent
        Behavior on x { NumberAnimation { duration: Theme.med; easing.type: Theme.easeMove } }
        Behavior on width { NumberAnimation { duration: Theme.med; easing.type: Theme.easeMove } }
    }
    Row {
        id: row
        x: 4
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
            id: rep
            model: seg.options
            Item {
                id: opt
                required property var modelData
                required property int index
                readonly property bool on: opt.index === seg.idx
                width: lbl.implicitWidth + 26
                height: seg.height - 8
                Txt {
                    id: lbl
                    anchors.centerIn: parent
                    text: opt.modelData.label !== undefined ? opt.modelData.label : String(opt.modelData.value)
                    color: opt.on ? Theme.onAccent : (oa.containsMouse ? Theme.ink : Theme.dim)
                    size: 12; strong: opt.on
                }
                MouseArea {
                    id: oa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: seg.picked(opt.modelData.value)
                }
            }
        }
    }
}
