# Şarkı kartı (Super+M), UWSM Hyprland oturumu. Ryoku'daki `lyrics` bar eklentisinin
# (~/ryoku-plugins/lyrics) servisi, ryoku-shell'siz ryoku-qs ile koşar:
# lyrics/Main.qml (MPRIS + lrclib.net) veriyi, lyrics/KorCard.qml Kor tasarımındaki
# kartı (alt kısımda senkron sözler) çizer; lyrics/shell.qml kartı üst ortada açar.
# Renkler kartta sabit Kor paletidir; Ryoku.PluginKit yalnız simge ve Theme.joinArtists için.
{ config, lib, pkgs, osConfig ? { }, ... }:

let
  ryoku = import ./ryoku-units.nix { inherit lib osConfig; };
  # Kor Merkezi → Uygulamalar → Şarkı sözleri kartı.
  enabled = (osConfig.desktop.hyprland.enable or false) && ryoku.available
    && (import ../../../lib/kor { inherit pkgs; }).v.apps.lyrics;
  target = config.wayland.systemd.target;
in
lib.mkIf enabled {
  systemd.user.services.hypr-lyrics = {
    Unit = {
      Description = "Şarkı sözleri paneli, Super+M (yalnız Hyprland oturumu)";
      PartOf = [ target ];
      After = [ target ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${ryoku.qs} -p ${./lyrics}/shell.qml";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ target ];
  };
}
