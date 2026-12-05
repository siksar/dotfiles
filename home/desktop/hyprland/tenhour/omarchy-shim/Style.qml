pragma Singleton
// Omarchy qs.Commons.Style yerine: rakam/simge yazısı (tema monospace'i) ve ölçek.
import QtQuick
import Quickshell
Singleton {
    readonly property font font: Qt.font({ family: Quickshell.env("TENHOUR_MONO") || "JetBrainsMono Nerd Font" })
    readonly property real fontScale: 1.0
    readonly property QtObject spacing: QtObject { readonly property real scale: 1.0 }
    function space(px) { return px; }
}
