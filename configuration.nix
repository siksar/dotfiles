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
    ./system/init/locale.nix

    ./system/net/core.nix
    (on kor.apps.sqm ./system/net/sqm.nix)
    (on kor.apps.vpn ./system/net/vpn.nix)
    (on kor.apps.censorship ./system/net/censorship.nix)
    (on kor.apps.localsend ./system/net/localsend.nix)
    (on kor.apps.syncthing ./system/net/syncthing.nix) # yalnız HM Syncthing'in portları
    ./system/net/geoclue.nix

    ./system/sound.nix
    (on kor.apps.virt ./system/virt.nix)

    ./system/security/users.nix
    ./system/security/keyring.nix
    ./system/security/askpass.nix
    ./system/security/onepassword.nix

    ./system/desktop/login.nix
    ./system/desktop/theme.nix
    ./system/desktop/hyprland.nix
    ./system/desktop/ryoku.nix
    ./system/desktop/external-display.nix

    (on kor.apps.steam ./usr/steam.nix)
    (on kor.apps.dlss5 ./usr/dlss5.nix)
    (on kor.apps.netflix ./usr/netflix.nix)
    (on kor.apps.copilot ./usr/github-copilot.nix)
    (on kor.apps.claudeDesktop ./usr/claude-desktop.nix)
    (on kor.apps.aidev ./usr/ai-dev.nix)
    ./usr/aero-eg61h.nix
  ];


  # İki oturum: Hyprland (UWSM, HM rice'ı; varsayılan) ve Ryoku (SDDM'de seçilir).
  desktop.hyprland.enable = true;
  desktop.ryoku.enable = kor.apps.ryoku; # Kor Merkezi → Uygulamalar

  # HDMI portu muxsuz, doğrudan dGPU'ya bağlı.
  desktop.externalDisplay.enable = kor.apps.externalDisplay;
  services.displayManager.defaultSession = "hyprland-uwsm";

  programs.dconf.enable = true;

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

    claude-code
    codex
    opencode

    dualsensectl
  ] ++ korPkgs; # Kor Merkezi → Paketler → Sistem paketleri

  system.stateVersion = "26.05";
}
