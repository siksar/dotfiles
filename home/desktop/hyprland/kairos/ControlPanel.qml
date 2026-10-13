// Saat adasının büyüdüğü kontrol paneli: eski waybar panelinin içeriği (ağ,
// bluetooth, rahatsız etme, gece ışığı, uyanık tut, güç profili; ses ve
// parlaklık; pil/sıcaklık/fan/CPU/RAM/dGPU). Son genişlikte sabit yerleşir; ada
// büyürken kırpma onu açığa çıkarır (Kairos'un hızlı ayarlarıyla aynı yol).

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.UPower
import shell.services as R
import shell.barkit as Pill

Column {
    id: panel

    required property var sys
    property color ink: "#ffffff"
    property color accent: "#7fd4d4"

    readonly property real tileW: Math.floor((panel.width - 2 * 10) / 3)

    spacing: 12

    Grid {
        columns: 3
        columnSpacing: 10
        rowSpacing: 10

        Tile {
            width: panel.tileW; height: 58
            ink: panel.ink; accent: panel.accent
            on: panel.sys.wifiOn && panel.sys.netKind !== "none"
            icon: panel.sys.netKind === "ethernet" ? "lan" : (panel.sys.wifiOn ? "wifi" : "wifi_off")
            title: panel.sys.netKind === "ethernet" ? "Kablolu" : "Wi-Fi"
            sub: !panel.sys.wifiOn && panel.sys.netKind === "none" ? "Kapalı"
                : (panel.sys.netName || "Bağlı değil")
            onToggled: panel.sys.toggleWifi()
            onSecondary: panel.sys.wifiSettings()
        }
        Tile {
            width: panel.tileW; height: 58
            ink: panel.ink; accent: panel.accent
            on: panel.sys.btOn
            icon: panel.sys.btConnected.length > 0 ? "bluetooth_connected"
                : (panel.sys.btOn ? "bluetooth" : "bluetooth_disabled")
            title: "Bluetooth"
            sub: !panel.sys.btOn ? "Kapalı" : (panel.sys.btConnected.length > 0
                ? (panel.sys.btConnected[0].name || panel.sys.btConnected[0].deviceName || "Bağlı")
                    + (panel.sys.btConnected[0].batteryAvailable
                        ? " · " + Math.round(panel.sys.btConnected[0].battery * 100) + "%" : "")
                : "Açık")
            onToggled: panel.sys.toggleBt()
            onSecondary: panel.sys.btSettings()
        }
        Tile {
            width: panel.tileW; height: 58
            ink: panel.ink; accent: panel.accent
            on: panel.sys.dnd
            icon: panel.sys.dnd ? "notifications_off" : "notifications"
            title: "Rahatsız etme"
            sub: panel.sys.dnd ? "Açık" : "Kapalı"
            onToggled: panel.sys.toggleDnd()
            onSecondary: panel.sys.clearNotifications()
        }
        Tile {
            width: panel.tileW; height: 58
            ink: panel.ink; accent: panel.accent
            on: panel.sys.night
            icon: "nightlight"
            title: "Gece ışığı"
            sub: panel.sys.night ? "4500 K" : "Kapalı"
            onToggled: panel.sys.toggleNight()
        }
        Tile {
            width: panel.tileW; height: 58
            ink: panel.ink; accent: panel.accent
            on: panel.sys.awake
            icon: "coffee"
            title: "Uyanık tut"
            sub: panel.sys.awake ? "Uyku kapalı" : "Normal"
            onToggled: panel.sys.awake = !panel.sys.awake
        }
        Tile {
            width: panel.tileW; height: 58
            ink: panel.ink; accent: panel.accent
            on: panel.sys.profile !== PowerProfile.Balanced
            icon: panel.sys.profile === PowerProfile.Performance ? "speed"
                : (panel.sys.profile === PowerProfile.PowerSaver ? "eco" : "balance")
            title: "Güç profili"
            sub: panel.sys.profile === PowerProfile.Performance ? "Performans"
                : (panel.sys.profile === PowerProfile.PowerSaver ? "Tasarruf" : "Dengeli")
            onToggled: panel.sys.cycleProfile()
        }
    }

    Column {
        width: panel.width
        spacing: 4

        SliderRow {
            width: parent.width
            ink: panel.ink; accent: panel.accent
            icon: panel.sys.muted ? "volume_off"
                : (panel.sys.volume < 0.34 ? "volume_mute" : (panel.sys.volume < 0.67 ? "volume_down" : "volume_up"))
            dim: panel.sys.muted
            value: panel.sys.volume
            label: panel.sys.muted ? "sessiz" : Math.round(panel.sys.volume * 100) + "%"
            onMoved: v => panel.sys.setVolume(v)
            onIconClicked: panel.sys.toggleMute()
            onIconRightClicked: panel.sys.mixer()
        }
        SliderRow {
            width: parent.width
            ink: panel.ink; accent: panel.accent
            icon: "brightness_6"
            value: panel.sys.brightness
            onMoved: v => panel.sys.setBrightness(v)
        }
    }

    // İstatistik şeridi: tıklanabilenler btop'u ya da fan döngüsünü açar.
    Row {
        id: stats
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 6

        StatChip {
            ink: panel.ink
            shown: panel.sys.hasBattery
            icon: panel.sys.charging ? "battery_charging_full" : "battery_full"
            label: panel.sys.batPct + "%" + (!panel.sys.charging && panel.sys.batWatts > 0.05 ? " · " + panel.sys.batWatts.toFixed(1) + " W" : "")
            warn: !panel.sys.charging && panel.sys.batPct <= 20
        }
        StatChip {
            ink: panel.ink
            icon: "thermostat"
            label: panel.sys.temp + "°"
            warn: panel.sys.temp >= 90
        }
        StatChip {
            ink: panel.ink
            shown: panel.sys.fanLabel.length > 0
            icon: "mode_fan"
            label: panel.sys.fanLabel
            onClicked: panel.sys.cycleFan()
        }
        StatChip {
            ink: panel.ink
            icon: "memory"
            label: panel.sys.cpu + "%"
            onClicked: panel.sys.btop()
        }
        StatChip {
            ink: panel.ink
            icon: "memory_alt"
            label: panel.sys.mem + "%"
            onClicked: panel.sys.btop()
        }
        StatChip {
            ink: panel.ink
            shown: panel.sys.dgpuAwake
            icon: "developer_board"
            label: "dGPU"
        }
    }
}
