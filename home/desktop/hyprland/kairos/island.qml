// UWSM Hyprland oturumunun barı ve başlatıcısı: Ryoku Kairos'un ada hareketi,
// eski waybar adasının içeriğiyle. ryoku-shell'siz çalışır: Kairos'un QML
// bileşenleri (müzik yüzeyi, tarih çarkı, pil, saat) ve Ryoku servisleri
// (tema, hareket, MPRIS) doğrudan, yazma gerektirenler hariç.
//
// kairos.nix bu dosyayı Ryoku'nun shell/ köküne hypr-island.qml olarak koyar
// (quickshell yapılandırma klasörü dışından modül almıyor); bileşenler
// shell/hyprisland/ altında (modül adı tire almaz).
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma UseQApplication
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "hyprisland" as H

ShellRoot {
    id: root

    H.Sys { id: system }

    // Başlatıcı odaktaki çıkışta açılır.
    function launcher(mode) {
        const mon = Hyprland.focusedMonitor;
        const all = screens.instances;
        let name = mon ? mon.name : "";
        if (!all.some(s => s.modelData.name === name) && all.length)
            name = all[0].modelData.name;
        for (let i = 0; i < all.length; i++) {
            const s = all[i];
            if (s.modelData.name === name) s.launcher.request(mode);
            else s.launcher.hide();
        }
    }

    // Hyprland: hl.dsp.global("hypr-island:launcher") — süreç doğmaz.
    GlobalShortcut {
        appid: "hypr-island"
        name: "launcher"
        description: "Başlatıcı"
        onPressed: root.launcher("apps")
    }
    GlobalShortcut {
        appid: "hypr-island"
        name: "power"
        description: "Güç menüsü"
        onPressed: root.launcher("power")
    }

    // Elle: ryoku-qs -p … ipc call island launcher apps
    IpcHandler {
        target: "island"
        function launcher(mode: string): void { root.launcher(mode || "apps"); }
        function refresh(): void { system.refresh(); }
    }

    Variants {
        id: screens
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property ShellScreen modelData
            readonly property alias launcher: launcherWin

            H.Bar {
                id: bar
                screen: perScreen.modelData
                sys: system
                launcherOpen: launcherWin.openRequested
                onPowerRequested: root.launcher("power")
            }

            H.Launcher {
                id: launcherWin
                screen: perScreen.modelData
                restWidth: bar.restWidth
                topGap: bar.topGap
                restHeight: bar.restHeight
            }
        }
    }
}
