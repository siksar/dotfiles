// Bir çıkışın ada penceresi (Kairos'un Scene'i). Pencere adanın en büyük
// hâlini baştan taşır ve hiç yeniden boyutlanmaz; girişi yalnız üç gövdeye
// maskeler, yalnız dinlenme bandını ayırır: döşeli pencereler hapı aşar, açılan
// ada onların üstüne taşar (yüzen ada).

import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property var sys
    property bool launcherOpen: false
    signal powerRequested()

    readonly property real restWidth: island.restWidth
    readonly property real topGap: island.topGap
    readonly property real restHeight: island.restHeight

    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: island.band
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "hypr-island"
    WlrLayershell.keyboardFocus: island.quickOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    anchors { top: true; left: true; right: true }
    implicitHeight: island.reach

    // Giriş yalnız gövdelerde; aradaki şerit tıkları alttaki pencerelere geçirir.
    mask: Region {
        item: island.clockItem
        Region { item: island.musicItem }
        Region { item: island.wsItem }
    }

    // "Uyanık tut" karosu: her çıkışın penceresi taşır, biri yeter.
    IdleInhibitor {
        window: win
        enabled: win.sys.awake
    }

    Island {
        id: island
        sys: win.sys
        window: win
        y: island.topGap
        // Saatin dinlenme merkezi ekranın orta çizgisine: orada dinlenir, orada büyür.
        x: Math.round(win.width / 2 - island.clockRestCentre)
        suspended: win.launcherOpen
        onPowerRequested: win.powerRequested()
    }
}
