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
    // Kor Merkezi ayarları: inşa edilen + canlı katman (KorSettings.qml).
    H.KorSettings { id: kset }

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
        // Bar paneli: calendar | net | audio | battery (aynı ad yeniden → kapat).
        function panel(name: string): void {
            const mon = Hyprland.focusedMonitor;
            const all = screens.instances;
            for (let i = 0; i < all.length; i++)
                if (!mon || all[i].modelData.name === mon.name || all.length === 1) all[i].bar.kor.toggle(name);
        }
    }

    Variants {
        id: screens
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property ShellScreen modelData
            readonly property alias launcher: launcherWin
            readonly property alias bar: bar

            H.Bar {
                id: bar
                screen: perScreen.modelData
                sys: system
                cfg: kset
                launcherOpen: launcherWin.openRequested
                onPowerRequested: root.launcher("power")
                onLauncherRequested: root.launcher("apps")
            }

            H.Launcher {
                id: launcherWin
                screen: perScreen.modelData
                cfg: kset
                restWidth: bar.restWidth
                topGap: bar.topGap
                restHeight: bar.restHeight
            }
        }
    }
}
