{ pkgs, ... }:

{
  stylix = import ../../lib/theme.nix { inherit pkgs; } // {
    # Özel limine teması korunur (system/init/limine.nix).
    targets.limine.enable = false;
    targets.plymouth.enable = false;
    # /etc/fish/config.fish her kabukta base16-fish ile OSC 4 basıp terminal paletini
    # clouds-dusk'a boyuyordu (Ryoku'da da): palet terminalin kendisinden (Ryoku/matugen).
    targets.fish.enable = false;
    # Hedef BrowserThemeColor'ı base00'a kilitliyordu (Brave/Chromium yönetilen ilke).
    targets.chromium.enable = false;
  };

  # Brave/Chromium tohum rengi: klavye/fareyle aynı turuncu (kbd-rgb `orange`, 255,120,0).
  programs.chromium = {
    enable = true; # yalnız /etc ilkeleri; tarayıcı kurmaz
    extraOpts.BrowserThemeColor = "#ff7800";
  };
}
