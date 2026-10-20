// Kor Merkezi teması: Kor tasarım sistemi (claude.ai "Kor", 17 Eki 2026). Renkler etkin
// paletten (theme-sync'in ~/.cache/hypr-theme/ryoku-colors.json'u; yoksa kor.nix rolleri)
// canlı okunur; hareket kullanıcının tercihi: yavaş ve yumuşak (500–750 ms, easeOut giriş).
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "Env.js" as Env

Singleton {
    id: t

    property var roles: ({})
    function role(name, fallback) { return t.roles[name] ? t.roles[name] : fallback; }

    // ── renkler ─────────────────────────────────────────────────────────────
    readonly property color bg: role("background", "#16120f")          // zemin
    readonly property color surface: role("surfaceContainer", "#221c17") // yüzey
    readonly property color surface2: role("surfaceContainerHigh", "#2c241e")
    readonly property color surface3: role("surfaceContainerHighest", "#3a3029")
    readonly property color sunken: role("surfaceContainerLow", "#1d1814")
    readonly property color ink: role("onSurface", "#efe4d6")             // metin
    readonly property color dim: role("onSurfaceVariant", "#a8998a")      // metin-soluk
    readonly property color faint: role("outline", "#76685c")             // metin-silik
    readonly property color line: role("outlineVariant", "#3a3029")       // çizgi
    readonly property color accent: role("primary", "#d9823f")            // turuncu-parlak
    readonly property color accentDeep: role("primaryContainer", "#7a4319") // turuncu-koyu
    readonly property color onAccent: role("onPrimary", "#16120f")
    readonly property color error: role("error", "#c8553d")
    readonly property color success: role("color2", "#8f9e5e")
    readonly property color warn: role("color3", "#d9a441")
    readonly property color info: role("color4", "#7493a8")
    readonly property color hairline: Qt.rgba(ink.r, ink.g, ink.b, 0.07)
    readonly property color hover: Qt.rgba(ink.r, ink.g, ink.b, 0.06)
    readonly property color press: Qt.rgba(ink.r, ink.g, ink.b, 0.11)
    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }

    // ── yazı ────────────────────────────────────────────────────────────────
    readonly property string face: "Lexend"
    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property string icons: "Material Symbols Rounded"

    // ── ölçüler (Kor: boşluk 4/8, köşe 12) ─────────────────────────────────
    readonly property int r: 12
    readonly property int rSmall: 8
    readonly property int rLarge: 18
    readonly property int gap: 8

    // ── hareket ─────────────────────────────────────────────────────────────
    readonly property int slow: 620     // sayfa geçişi, panel
    readonly property int med: 420      // büyüme, kayma
    readonly property int quick: 200    // hover, renk
    readonly property int easeIn: Easing.OutCubic
    readonly property int easeOut: Easing.InCubic
    readonly property int easeMove: Easing.InOutCubic

    FileView {
        id: live
        path: Env.themeColors
        watchChanges: true
        printErrors: false
        onFileChanged: live.reload()
        onLoaded: { try { t.roles = JSON.parse(live.text()); } catch (e) {} }
        onLoadFailed: fallback.reload()
    }
    FileView {
        id: fallback
        path: Env.roles
        printErrors: false
        onLoaded: { if (Object.keys(t.roles).length === 0) { try { t.roles = JSON.parse(fallback.text()); } catch (e) {} } }
    }
}
