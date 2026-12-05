// Kor Merkezi teması: Kor tasarım sistemi (claude.ai "Kor", 17 Eki 2026). Renkler etkin
// paletten (theme-sync'in ~/.cache/hypr-theme/roles.json'u; yoksa kor.nix rolleri)
// canlı okunur; hareket kullanıcının tercihi: yavaş ve yumuşak (500–750 ms, easeOut giriş).
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "Env.js" as Env

Singleton {
    id: t

    readonly property bool macos: Env.style === "macos"
    readonly property bool plasma: Env.mode === "plasma"

    property var roles: ({})
    function role(name, fallback) { return t.roles[name] ? t.roles[name] : fallback; }

    // ── renkler ─────────────────────────────────────────────────────────────
    readonly property color bg: macos ? "#f5f5f7" : role("background", "#16120f")          // zemin
    readonly property color surface: macos ? "#ffffff" : role("surfaceContainer", "#221c17") // yüzey
    readonly property color surface2: macos ? "#f0f0f3" : role("surfaceContainerHigh", "#2c241e")
    readonly property color surface3: macos ? "#e5e5ea" : role("surfaceContainerHighest", "#3a3029")
    readonly property color sunken: macos ? "#ececf0" : role("surfaceContainerLow", "#1d1814")
    readonly property color ink: macos ? "#1d1d1f" : role("onSurface", "#efe4d6")             // metin
    readonly property color dim: macos ? "#6e6e73" : role("onSurfaceVariant", "#a8998a")      // metin-soluk
    readonly property color faint: macos ? "#8e8e93" : role("outline", "#76685c")             // metin-silik
    readonly property color line: macos ? "#d2d2d7" : role("outlineVariant", "#3a3029")       // çizgi
    readonly property color accent: macos ? "#007aff" : role("primary", "#d9823f")            // vurgu
    readonly property color accentDeep: macos ? "#0051d5" : role("primaryContainer", "#7a4319")
    readonly property color onAccent: macos ? "#ffffff" : role("onPrimary", "#16120f")
    readonly property color error: macos ? "#ff3b30" : role("error", "#c8553d")
    readonly property color success: macos ? "#34c759" : role("color2", "#8f9e5e")
    readonly property color warn: macos ? "#ff9500" : role("color3", "#d9a441")
    readonly property color info: macos ? "#007aff" : role("color4", "#7493a8")
    readonly property color hairline: macos ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(ink.r, ink.g, ink.b, 0.07)
    readonly property color hover: macos ? Qt.rgba(0, 0, 0, 0.04) : Qt.rgba(ink.r, ink.g, ink.b, 0.06)
    readonly property color press: macos ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(ink.r, ink.g, ink.b, 0.11)
    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }

    // ── yazı ────────────────────────────────────────────────────────────────
    readonly property string face: macos ? "Inter" : "Lexend"
    readonly property string mono: macos ? "Hack" : "JetBrainsMono Nerd Font"
    readonly property string icons: "Material Symbols Rounded"

    // ── ölçüler (Kor: boşluk 4/8, köşe 12; macOS: köşe 10) ──────────────────
    readonly property int r: macos ? 10 : 12
    readonly property int rSmall: macos ? 7 : 8
    readonly property int rLarge: macos ? 14 : 18
    readonly property int gap: 8

    // ── hareket ─────────────────────────────────────────────────────────────
    readonly property int slow: macos ? 240 : 620     // sayfa geçişi, panel
    readonly property int med: macos ? 180 : 420      // büyüme, kayma
    readonly property int quick: macos ? 110 : 200    // hover, renk
    readonly property int easeIn: Easing.OutCubic
    readonly property int easeOut: Easing.InCubic
    readonly property int easeMove: Easing.InOutCubic

    FileView {
        id: live
        path: t.macos ? "" : Env.themeColors
        watchChanges: true
        printErrors: false
        onFileChanged: live.reload()
        onLoaded: { try { t.roles = JSON.parse(live.text()); } catch (e) {} }
        onLoadFailed: fallback.reload()
    }
    FileView {
        id: fallback
        path: t.macos ? "" : Env.roles
        printErrors: false
        onLoaded: { if (Object.keys(t.roles).length === 0) { try { t.roles = JSON.parse(fallback.text()); } catch (e) {} } }
    }
}
