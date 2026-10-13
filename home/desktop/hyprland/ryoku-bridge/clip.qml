// Ryoku'nun pano yüzeyi (Super+V), ryoku-shell'siz: UWSM Hyprland oturumu.
// shell.qml'deki clipboardLoader'ın aynısı, tek fark açık bayrağı ShellState
// yerine burada ve yalnız odaktaki çıkışta. Yüzey, kartlar, tema ve hareket
// Ryoku'nun kendi QML'i: ryoku-bridge.nix bu dosyayı Ryoku'nun shell/ köküne koyar
// (quickshell yapılandırma klasörü dışından modül almıyor). Geçmiş ryoku-clipd'den
// gelir (Clipboard.qml soketi ona çevrilir).
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "modules/clipboard"

ShellRoot {
    id: root

    // Açık olduğu çıkışın adı; "" kapalı.
    property string openOn: ""

    function toggle() {
        if (root.openOn !== "") {
            root.openOn = "";
            return;
        }
        const mon = Hyprland.focusedMonitor;
        root.openOn = mon ? mon.name : (Quickshell.screens.length ? Quickshell.screens[0].name : "");
    }

    // Hyprland: hl.dsp.global("ryoku-clip:toggle") — süreç doğmaz.
    GlobalShortcut {
        appid: "ryoku-clip"
        name: "toggle"
        description: "Pano geçmişi"
        onPressed: root.toggle()
    }

    // Elle: qs -p … ipc call clipboard toggle
    IpcHandler {
        target: "clipboard"
        function toggle(): void { root.toggle(); }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property ShellScreen modelData

            LazyLoader {
                id: clipboardLoader
                property bool open: root.openOn === perScreen.modelData.name
                property bool showNow: false
                activeAsync: open || clipboardHold.running
                onItemChanged: if (clipboardLoader.item) Qt.callLater(function() { clipboardLoader.showNow = clipboardLoader.open; })
                onOpenChanged: {
                    if (clipboardLoader.open) {
                        if (clipboardLoader.item) clipboardLoader.showNow = true;
                        return;
                    }
                    clipboardLoader.showNow = false;
                    if (clipboardLoader.active) clipboardHold.restart();
                }
                ClipboardSurface {
                    screen: perScreen.modelData
                    active: clipboardLoader.showNow
                    onRequestClose: root.openOn = ""
                }
            }
            // Kapanış hareketi bitene ve sonraki açılış ılık kalsın diye 15 sn tutulur.
            Timer { id: clipboardHold; interval: 15000 }
        }
    }
}
