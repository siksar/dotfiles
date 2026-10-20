// Çalışma alanı balonu: saatin sağında, müzik balonunun simetriği. Dinlenirken
// noktalar (etkin olan uzun bir hap), üstüne gelince numarasız haplara açılır;
// büyüyen saat onu yana iter. 1-4 hep görünür, diğerleri varken. Tekerlek
// komşu alana geçer. Rahatsız etme açıkken sonda küçük bir işaret taşır.

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import shell.services as R
import shell.barkit as Pill
import "../modules/bar/barstyles/kairos/IslandMetrics.js" as M

Rectangle {
    id: ws

    property color ink: "#ffffff"
    property color accent: "#7fd4d4"
    property bool dnd: false
    property real restHeight: M.restHeight

    // 0..1: üstüne gelme açılımı (Island'ın grace zamanlayıcısından).
    property real open: 0

    readonly property var ids: {
        var set = { 1: true, 2: true, 3: true, 4: true };
        var all = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        for (var i = 0; i < all.length; i++)
            if (all[i] && all[i].id > 0) set[all[i].id] = true;
        return Object.keys(set).map(Number).sort(function (a, b) { return a - b; });
    }
    readonly property int activeId: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1

    function occupied(id) {
        var all = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        for (var i = 0; i < all.length; i++) {
            var w = all[i];
            if (!w || w.id !== id) continue;
            if (w.toplevels) return w.toplevels.values.length > 0;
            return (w.lastIpcObject && w.lastIpcObject.windows > 0) === true;
        }
        return false;
    }
    // Lua dispatch (waybar yamasındakiyle aynı biçim): sayı ya da "e+1" seçicisi.
    // Adı "focus" OLAMAZ: Item'ın yerleşik focus özelliğini gölgeler, çağrı TypeError.
    function goTo(sel) { Hyprland.dispatch("hl.dsp.focus({ workspace = " + JSON.stringify(sel) + " })"); }

    readonly property real padX: 13
    width: Math.round(row.width + 2 * ws.padX)
    height: ws.restHeight
    radius: height / 2
    color: Qt.rgba(R.Theme.surfaceContainer.r, R.Theme.surfaceContainer.g, R.Theme.surfaceContainer.b, 0.78) // Kor yuzey-cam

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => ws.goTo(e.angleDelta.y > 0 ? "e-1" : "e+1")
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6 + 2 * ws.open

        Repeater {
            model: ws.ids

            Item {
                id: dot
                required property int modelData
                readonly property bool active: dot.modelData === ws.activeId
                readonly property bool busy: ws.occupied(dot.modelData)
                // Nokta → hap; etkin olan dinlenirken de uzun.
                readonly property real restW: dot.active ? 20 : 8
                width: Math.round(dot.restW + (22 - dot.restW) * ws.open)
                height: ws.restHeight
                Behavior on width {
                    enabled: !R.Motion.reduce
                    NumberAnimation { duration: R.Motion.morph; easing.type: R.Motion.easeStandard }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: Math.round(8 + 12 * ws.open)
                    radius: height / 2
                    color: dot.active ? ws.accent
                        : Qt.rgba(ws.ink.r, ws.ink.g, ws.ink.b, dot.busy ? 0.55 : 0.2)
                    Behavior on color {
                        enabled: !R.Motion.reduce
                        ColorAnimation { duration: R.Motion.standard; easing.type: R.Motion.easeStandard }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.leftMargin: -3
                    anchors.rightMargin: -3
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ws.goTo(dot.modelData)
                }
            }
        }

        Pill.MaterialIcon {
            visible: ws.dnd
            anchors.verticalCenter: parent.verticalCenter
            text: "notifications_off"
            color: ws.ink
            opacity: 0.7
            font.pixelSize: 15
        }
    }
}
