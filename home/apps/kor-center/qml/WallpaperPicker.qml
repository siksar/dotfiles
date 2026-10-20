// Duvar kağıdı ızgarası (lib/wallpapers): tık = canlı önizleme + ayar; ilk kutu palet varsayılanı.
import QtQuick

Column {
    id: wp
    property string current: ""
    signal picked(string name)
    spacing: 12
    property var items: []
    property bool loading: true
    function load() { wp.loading = true; Backend.call(["wallpapers"], function (r) { wp.loading = false; if (r.ok) wp.items = r.items; }); }
    Component.onCompleted: load()

    Grid {
        id: grid
        width: parent.width
        columns: Math.max(2, Math.floor((width + 10) / 190))
        spacing: 10
        readonly property real cell: (width - (columns - 1) * spacing) / columns
        Repeater {
            model: [{ name: "", preview: "" }].concat(wp.items)
            Rectangle {
                id: tile
                required property var modelData
                readonly property bool on: wp.current === tile.modelData.name
                width: grid.cell; height: grid.cell * 0.625
                radius: 12
                color: Theme.sunken
                border.width: tile.on ? 2 : 1
                border.color: tile.on ? Theme.accent : Theme.hairline
                scale: ta.pressed ? 0.98 : ta.containsMouse ? 1.02 : 1
                Behavior on scale { NumberAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
                Behavior on border.color { ColorAnimation { duration: Theme.quick } }
                clip: true
                Image {
                    anchors.fill: parent; anchors.margins: tile.on ? 2 : 1
                    visible: tile.modelData.preview !== ""
                    source: tile.modelData.preview ? "file://" + tile.modelData.preview : ""
                    sourceSize.width: 360
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.slow } }
                }
                Column {
                    visible: tile.modelData.name === ""
                    anchors.centerIn: parent
                    spacing: 6
                    Icon { anchors.horizontalCenter: parent.horizontalCenter; text: "palette"; size: 26; color: Theme.accent }
                    Txt { anchors.horizontalCenter: parent.horizontalCenter; text: "Paletin kendi"; size: 12; color: Theme.dim }
                }
                Rectangle {
                    visible: tile.modelData.name !== ""
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    height: 26
                    color: Theme.alpha(Theme.bg, 0.72)
                    Txt { anchors.centerIn: parent; text: tile.modelData.name; size: 11; elide: Text.ElideMiddle; width: parent.width - 16; horizontalAlignment: Text.AlignHCenter }
                }
                Rectangle {
                    visible: tile.on
                    anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
                    width: 24; height: 24; radius: 12; color: Theme.accent
                    Icon { anchors.centerIn: parent; text: "check"; size: 16; color: Theme.onAccent }
                }
                MouseArea { id: ta; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: wp.picked(tile.modelData.name) }
            }
        }
    }
    Row {
        spacing: 8
        TextBox { id: path; width: Math.min(420, wp.width - 140); mono: true; placeholder: "~/Resimler/duvar.jpg — repoya kopyalanır" }
        Btn {
            icon: "add_photo_alternate"; text: "Ekle"
            onClicked: {
                var p = path.input.text.trim();
                if (!p) return;
                Backend.call(["wallpaper-import", p], function (r) {
                    if (r.ok) { path.input.text = ""; wp.load(); Backend.refreshState(); Backend.toast("Duvar kağıdı eklendi: " + r.name, "success"); }
                    else Backend.toast(r.error || "eklenemedi", "error");
                });
            }
        }
    }
}
