// Bildirim baloncukları: sağ üstte, 3.5 sn sonra solar.
import QtQuick

Column {
    id: ts
    spacing: 8
    width: 360
    // ListModel: eklemede mevcut baloncuklar yeniden kurulmaz (animasyonları ve süreleri bozulmaz).
    ListModel { id: toastModel }
    property int seq: 0
    function push(text, kind) {
        ts.seq += 1;
        toastModel.append({ tid: ts.seq, text: text, kind: kind || "info" });
        while (toastModel.count > 4) toastModel.remove(0);
    }
    function drop(tid) {
        for (var i = 0; i < toastModel.count; i++) if (toastModel.get(i).tid === tid) { toastModel.remove(i); return; }
    }
    Connections { target: Backend; function onToast(text, kind) { ts.push(text, kind); } }
    Repeater {
        model: toastModel
        Rectangle {
            id: toast
            required property int tid
            required property string text
            required property string kind
            readonly property var modelData: ({ id: toast.tid, text: toast.text, kind: toast.kind })
            readonly property color tone: kind === "error" ? Theme.error : kind === "success" ? Theme.success : kind === "warn" ? Theme.warn : Theme.info
            width: ts.width
            height: tRow.implicitHeight + 22
            radius: 14
            color: Theme.surface2
            border.width: 1; border.color: Theme.alpha(tone, 0.4)
            opacity: 0
            x: 24
            Component.onCompleted: { opacity = 1; x = 0; life.start(); }
            Behavior on opacity { NumberAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
            Behavior on x { NumberAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
            Timer { id: life; interval: toast.modelData.kind === "error" ? 6000 : 3500; onTriggered: { toast.opacity = 0; toast.x = 24; gone.start(); } }
            Timer { id: gone; interval: Theme.med; onTriggered: ts.drop(toast.modelData.id) }
            Row {
                id: tRow
                x: 14; y: 11
                width: parent.width - 28
                spacing: 10
                Icon {
                    text: toast.modelData.kind === "error" ? "error" : toast.modelData.kind === "success" ? "check_circle" : toast.modelData.kind === "warn" ? "warning" : "info"
                    color: toast.tone; size: 20; fill: 1
                }
                Txt { width: parent.width - 30; text: toast.modelData.text; wrapMode: Text.WordWrap; size: 12; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea { anchors.fill: parent; onClicked: { toast.opacity = 0; gone.start(); } }
        }
    }
}
