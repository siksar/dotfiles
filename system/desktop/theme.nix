{ pkgs, ... }:

{
  stylix = import ../../lib/theme.nix { inherit pkgs; } // {
    # Özel limine teması korunur (system/init/limine.nix).
    targets.limine.enable = false;
    targets.plymouth.enable = false;
    # /etc/fish/config.fish her kabukta base16-fish ile OSC 4 basıp terminal paletini
    # clouds-dusk'a boyuyordu (Ryoku'da da): palet terminalin kendisinden (Ryoku/matugen).
    targets.fish.enable = false;
  };
}
