// Bir çıkışın ada penceresi. Pencere adanın en büyük hâlini baştan taşır ve hiç
// yeniden boyutlanmaz; girişi yalnız gövdeye maskeler, yalnız dinlenme bandını
// ayırır: döşeli pencereler hapı aşar, açılan kart onların üstüne taşar.
// 17 Eki 2026: Kairos'un üç balonlu adası yerine Kor adası (KorBar.qml); eski Island.qml zinciri 21 Eki silindi.

import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property var sys
    property var cfg: null
    property bool launcherOpen: false
    signal powerRequested()
    signal launcherRequested()

    readonly property alias kor: island
    readonly property real restWidth: island.restWidth
    readonly property real topGap: island.topGap
    readonly property real restHeight: island.restHeight

    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    // Kor Merkezi → Bar: "Pencereler barın altına girmesin" kapalıysa band 0.
    exclusiveZone: island.band
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "hypr-island"
    WlrLayershell.keyboardFocus: island.panel !== "" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Üst ya da alt kenar (Kor Merkezi → Bar → Konum).
    anchors { top: !island.atBottom; bottom: island.atBottom; left: true; right: true }
    implicitHeight: island.reach + island.topGap

    // Giriş yalnız gövdelerde; aradaki şerit tıkları alttaki pencerelere geçirir.
    mask: Region {
        item: island.pillItem
        Region { item: island.cardItem }
    }

    // "Uyanık tut" karosu: her çıkışın penceresi taşır, biri yeter.
    IdleInhibitor {
        window: win
        enabled: win.sys.awake
    }

    KorBar {
        id: island
        sys: win.sys
        cfg: win.cfg
        window: win
        // Tam genişlik: hap hizaya göre (sol/orta/sağ) KorBar içinde yerleşir.
        x: 0
        y: island.atBottom ? win.height - island.height - island.topGap : island.topGap
        suspended: win.launcherOpen
        onPowerRequested: win.powerRequested()
        onLauncherRequested: win.launcherRequested()
    }
}
