// Material Symbols Rounded bağ simgesi; fill 0–1 arası (dolu hâle yumuşak geçiş).
import QtQuick

Text {
    id: ic
    property real fill: 0
    property real size: 20
    font.family: Theme.icons
    font.pixelSize: ic.size
    font.weight: 500
    font.variableAxes: ({ "FILL": ic.fill, "opsz": Math.max(20, Math.min(48, ic.size)) })
    color: Theme.ink
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
    renderType: Text.NativeRendering
    Behavior on fill { NumberAnimation { duration: Theme.med; easing.type: Theme.easeIn } }
    Behavior on color { ColorAnimation { duration: Theme.quick } }
}
