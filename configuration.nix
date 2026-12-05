{ lib, pkgs, ... }:

let
  # Kor Merkezi (lib/kor): modül aç/kapa + ek paketler. Değer dosyadan, config'ten değil →
  # imports'ta güvenle kullanılır. Sıra korunur (paket listesinin sırası drvPath'e girer).
  kor = (import ./lib/kor { inherit lib; }).v;
  on = cond: path: lib.optional cond path;
  korPkgs = lib.concatMap (a:
    let p = lib.attrByPath (lib.splitString "." a) null pkgs; in
    if p == null then lib.warn "kor: nixpkgs'te '${a}' yok, atlandı" [ ] else [ p ]) kor.packages.system;
in
{
  imports = lib.flatten [
    ./hardware-configuration.nix
    ./system/nix.nix

    ./system/arch/aerox16/wmi.nix
    ./system/arch/aerox16/acpi.nix
    ./system/arch/aerox16/fn-keys.nix
    ./system/arch/aerox16/mux.nix
    ./system/arch/aerox16/dnotifier.nix

    ./system/drivers/gpu.nix
    ./system/drivers/input/keyboard-rgb/system.nix
    ./system/drivers/input/openrgb.nix
    ./system/drivers/usb-dac.nix
    ./system/drivers/firmware.nix

    ./system/kernel/linux.nix
    ./system/kernel/power.nix
    ./system/kernel/power-display.nix
    ./system/kernel/sched.nix
    ./system/kernel/cores.nix
    ./system/kernel/ryzen-smu.nix
    ./system/kernel/memory.nix

    ./system/init/limine.nix
    ./system/init/plymouth.nix
    ./system/init/locale.nix

    ./system/net/core.nix
    (on kor.apps.sqm ./system/net/sqm.nix)
    (on kor.apps.vpn ./system/net/vpn.nix)
    (on kor.apps.censorship ./system/net/censorship.nix)
    (on kor.apps.localsend ./system/net/localsend.nix)
    (on kor.apps.syncthing ./system/net/syncthing.nix) # yalnız HM Syncthing'in portları
    ./system/net/geoclue.nix
    ./system/net/bluetooth.nix

    ./system/sound.nix
    (on kor.apps.virt ./system/virt.nix)

    ./system/security/users.nix
    ./system/security/keyring.nix
    ./system/security/askpass.nix
    ./system/security/onepassword.nix

    ./system/desktop/login.nix
    ./system/desktop/theme.nix
    ./system/desktop/hyprland.nix
    ./system/desktop/plasma.nix
    ./system/desktop/zixar-services.nix
    ./system/desktop/external-display.nix

    (on kor.apps.steam ./usr/steam.nix)
    (on kor.apps.dlss5 ./usr/dlss5.nix)
    (on kor.apps.netflix ./usr/netflix.nix)
    (on kor.apps.copilot ./usr/github-copilot.nix)
    (on kor.apps.claudeDesktop ./usr/claude-desktop.nix)
    (on kor.apps.aidev ./usr/ai-dev.nix)
    ./usr/aero-eg61h.nix
  ];


  # Tek oturum: Hyprland (UWSM, HM rice'ı).
  desktop.hyprland.enable = true;

  # Ablanın oturumu: macOS temalı KDE Plasma 6 (system/desktop/plasma.nix, home/abla/).
  # SDDM seçicisinde Plasma görünmez; abla her zaman Plasma'ya, zixar Hyprland'e girer.
  desktop.plasma = {
    enable = true;
    forceUsers = [ "abla" ];
  };

  # HDMI portu muxsuz, doğrudan dGPU'ya bağlı.
  desktop.externalDisplay.enable = kor.apps.externalDisplay;
  services.displayManager.defaultSession = "hyprland-uwsm";

  # Çekirdek: "zen" (7.3.4) | "xanmod" (7.3.4) | "lts" (6.18) | "vanilla" (7.3.4) | "zixar" (kendi 7.3'ümüz).
  # 14 Kas 2026: zen 7.3.4 (önbellekli; geçiş sonrası dgpu-rtd3-probe.sh ile RTD3 kontrolü).
  zixar.kernel.variant = "zen";

  programs.dconf.enable = true;

  # iPhone/iPad USB bağlantısı ve kurtarma için Apple Mobile Device uyumluluğu.
  services.usbmuxd.enable = true;

  # JetBrainsMono Nerd Font: Stylix fonts.monospace.package'ı kendisi ekliyor.

  # Electron/Chromium native Wayland. ibus Türkçe girişi / ekran paylaşımı bozulursa sil.
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  environment.systemPackages = with pkgs; [
    vim
    git
    gh

    brightnessctl
    wl-clipboard
    pavucontrol

    bluetuith
    wiremix

    iw
    ethtool

    rustup
    deadnix
    statix
    nixfmt  # ağaç geneli çalıştırma: hizalı yorumları bozar
    jq
    # verify-context.sh (korctl doctor + tests/) python3'ü PATH'ten arar; scripts/power-audit.sh lspci/lsusb çağırır.
    # Eskiden Ryoku'nun paket listesinden geliyordu.
    python3
    pciutils
    usbutils

    claude-code
    codex
    opencode

    # iOS yönetimi: cihaz bilgisi/eşleştirme, IPSW restore, uygulama ve dosya erişimi.
    libimobiledevice
    idevicerestore
    ideviceinstaller
    ifuse

    dualsensectl
  ] ++ korPkgs; # Kor Merkezi → Paketler → Sistem paketleri

  system.stateVersion = "26.05";
}
