// Alt eylem çubuğu: bekleyen değişiklik ya da süren iş varken aşağıdan süzülür.
import QtQuick

Rectangle {
    id: ab
    signal openBuild()
    signal openDiff()
    readonly property bool show: Backend.running !== null || Backend.pending.length > 0
    height: 64
    radius: 18
    color: Theme.surface2
    border.width: 1; border.color: Theme.hairline
    opacity: ab.show ? 1 : 0
    anchors.bottomMargin: ab.show ? 18 : -height
    Behavior on opacity { NumberAnimation { duration: Theme.slow; easing.type: Theme.easeIn } }
    Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.slow; easing.type: Theme.easeIn } }

    readonly property var prog: Backend.progress
    readonly property real frac: {
        var p = ab.prog;
        if (!p) return 0;
        var b = p.builds || [0, 0], d = p.downloads || [0, 0];
        var done = (b[0] || 0) + (d[0] || 0), exp = (b[1] || 0) + (d[1] || 0);
        return exp > 0 ? done / exp : 0;
    }

    // ilerleme şeridi
    Rectangle {
        visible: Backend.running !== null
        anchors.left: parent.left; anchors.bottom: parent.bottom
        anchors.leftMargin: 18; anchors.bottomMargin: 0
        height: 3; radius: 2
        width: (ab.width - 36) * ab.frac
        color: Theme.accent
        Behavior on width { NumberAnimation { duration: Theme.slow; easing.type: Theme.easeIn } }
    }

    Row {
        x: 20
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14
        Spinner { visible: Backend.running !== null; anchors.verticalCenter: parent.verticalCenter }
        Icon { visible: Backend.running === null; text: "pending_actions"; color: Theme.warn; size: 22; anchors.verticalCenter: parent.verticalCenter }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Txt {
                strong: true
                text: Backend.running ? Backend.running.label + (Backend.step ? " · " + Backend.step : "")
                    : Backend.pending.length + " değişiklik sisteme işlenmedi"
            }
            Txt {
                size: 11; color: Theme.dim
                text: {
                    if (Backend.running) {
                        var p = ab.prog;
                        if (!p) return "Başlıyor…";
                        var s = [];
                        if (p.builds && p.builds[1]) s.push("derleme " + p.builds[0] + "/" + p.builds[1]);
                        if (p.downloads && p.downloads[1]) s.push("indirme " + p.downloads[0] + "/" + p.downloads[1]);
                        if (p.current) s.push(String(p.current).replace(/^building '\/nix\/store\/[a-z0-9]+-/, "").replace(/\.drv'.*$/, ""));
                        return s.join(" · ") || "Değerlendiriliyor…";
                    }
                    var live = Backend.pending.length - Backend.pendingSystem.length;
                    return (live > 0 ? live + " tanesi canlı uygulandı; " : "") + "kalıcı olması için inşa et ve uygula";
                }
                elide: Text.ElideRight
                width: Math.min(implicitWidth, ab.width - 560)
            }
        }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        Btn { visible: Backend.running === null; kind: "ghost"; small: true; icon: "difference"; text: "Fark"; onClicked: ab.openDiff() }
        Btn { visible: Backend.running === null; kind: "ghost"; small: true; icon: "undo"; text: "Geri al"; onClicked: Backend.revertAll() }
        Btn { visible: Backend.running === null; kind: "soft"; small: true; icon: "science"; text: "Test et"; onClicked: { Backend.startOp("test"); ab.openBuild(); } }
        Btn { visible: Backend.running === null; kind: "primary"; small: true; icon: "rocket_launch"; text: "İnşa et ve uygula"; onClicked: { Backend.startOp("switch"); ab.openBuild(); } }
        Btn { visible: Backend.running !== null; kind: "soft"; small: true; icon: "terminal"; text: "Günlük"; onClicked: ab.openBuild() }
        Btn { visible: Backend.running !== null; kind: "danger"; small: true; icon: "stop_circle"; text: "İptal"; onClicked: Backend.cancelOp() }
    }
}
