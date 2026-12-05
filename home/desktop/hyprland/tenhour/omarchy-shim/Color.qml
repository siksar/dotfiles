pragma Singleton
// Omarchy kabuğunun qs.Commons.Color'ı yerine (tenhour.nix, omarchy-dynamic-island).
// Eklenti bunlardan yalnız background/foreground/accent/urgent ve tema dizinini okur.
import QtQuick
import Quickshell
Singleton {
    readonly property color background: "#000000"
    readonly property color foreground: "#f2f2f2"
    readonly property color accent: Quickshell.env("TENHOUR_ACCENT") || "#cdb88f"
    readonly property color urgent: "#d26a5c"
    readonly property string currentThemePath: Quickshell.env("TENHOUR_THEME_DIR") || ""
}
