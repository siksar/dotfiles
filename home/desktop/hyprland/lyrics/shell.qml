// Şarkı sözleri kartı (Super+M), UWSM Hyprland oturumu. ryoku-qs ile koşar:
// Main.qml (MPRIS + LRCLIB) veriyi, KorCard.qml (Kor tasarımı) kartı çizer.
// Kart ekranın üst ortasında, üst bardan 8 px aşağıda süzülür; dışarı tık ve
// Esc kapatır. Renkler KorCard'da sabit; Ryoku temasına bağlı değil.
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

ShellRoot {
    id: root

    // Açık olduğu çıkışın adı; "" kapalı.
    property string openOn: ""

    // Kartın üst kenarı (ekran px): üst bar 8 px boşluk + 36 px yükseklik, kart 8 px altında.
    readonly property int cardTop: 52
    // Gölgenin sığması için kartın çevresindeki boş pay (px).
    readonly property int shadowPad: 48

    function toggle() {
        if (root.openOn !== "") {
            root.openOn = "";
            return;
        }
        const mon = Hyprland.focusedMonitor;
        root.openOn = mon ? mon.name : (Quickshell.screens.length ? Quickshell.screens[0].name : "");
    }

    // Eklenti sözleşmesinin bu oturumda gereken kısmı (Main.qml pluginSettings okur).
    QtObject {
        id: api
        readonly property var mainInstance: svc
        readonly property var pluginSettings: ({})
        readonly property bool panelOpen: root.openOn !== ""
        function togglePanel() { root.toggle(); }
        function openPanel() { if (root.openOn === "") root.toggle(); }
        function closePanel() { root.openOn = ""; }
        function saveSetting(key, value) {}
    }

    Main {
        id: svc
        pluginApi: api
        // Saati yalnız açık kart okur.
        needClock: root.openOn !== ""
    }

    // Hyprland: hl.dsp.global("hypr-lyrics:toggle") — süreç doğmaz.
    GlobalShortcut {
        appid: "hypr-lyrics"
        name: "toggle"
        description: "Şarkı sözleri paneli"
        onPressed: root.toggle()
    }

    // Elle: qs -p … ipc call lyrics toggle
    IpcHandler {
        target: "lyrics"
        function toggle(): void { root.toggle(); }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property ShellScreen modelData
            readonly property bool open: root.openOn === perScreen.modelData.name

            // Kapanış hareketi bitene dek yüzey yerinde kalır.
            Timer {
                id: hold
                interval: 440
            }
            onOpenChanged: if (!perScreen.open) hold.restart()

            LazyLoader {
                active: perScreen.open || hold.running

                PanelWindow {
                    id: win
                    screen: perScreen.modelData
                    WlrLayershell.namespace: "hypr-lyrics"
                    WlrLayershell.layer: WlrLayer.Top
                    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
                    // Pencere tüm ekranı kaplar ama girdi yalnız kartta (mask); bar
                    // ve pencereler kartın dışında aynen çalışır.
                    exclusionMode: ExclusionMode.Ignore
                    anchors { top: true; bottom: true; left: true; right: true }
                    color: "transparent"
                    mask: Region { item: card }

                    // Dışarı tık kapatır; tıklama yine alttaki pencereye gider.
                    HyprlandFocusGrab {
                        windows: [win]
                        active: perScreen.open
                        onCleared: root.openOn = ""
                    }

                    // Çerçeve: gölge ve açılış hareketi burada; kart içinde.
                    Item {
                        id: frame
                        readonly property int pad: root.shadowPad
                        width: card.width + 2 * frame.pad
                        height: card.height + 2 * frame.pad
                        x: Math.round((win.width - frame.width) / 2)
                        y: root.cardTop - frame.pad

                        // Açılış: yukarıdan süzülüp belirir; yavaş ve yumuşak.
                        property bool shown: false
                        Component.onCompleted: Qt.callLater(() => frame.shown = Qt.binding(() => perScreen.open))
                        opacity: frame.shown ? 1 : 0
                        scale: frame.shown ? 1 : 0.97
                        transformOrigin: Item.Top
                        transform: Translate {
                            y: frame.shown ? 0 : -14
                            Behavior on y { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
                        }
                        Behavior on opacity { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
                        Behavior on scale   { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

                        // Gölge: 0 12px 32px rgba(0,0,0,0.45). Katman efekti, kartla birlikte.
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: "#000000"
                            shadowOpacity: 0.45
                            shadowBlur: 0.6
                            shadowHorizontalOffset: 0
                            shadowVerticalOffset: 12
                        }

                        KorCard {
                            id: card
                            x: frame.pad
                            y: frame.pad
                            service: svc
                            focus: true
                            Keys.onEscapePressed: root.openOn = ""
                        }
                    }
                }
            }
        }
    }
}
