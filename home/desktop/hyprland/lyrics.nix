# Şarkı sözleri yüzeyi (Super+M), UWSM Hyprland oturumu. Ryoku'daki `lyrics` bar
# eklentisinin (~/ryoku-plugins/lyrics) servisi + paneli, ryoku-shell'siz:
# lyrics/Main.qml (MPRIS + lrclib.net) ve lyrics/Panel.qml eklentiyle aynı dosyalar,
# lyrics/shell.qml onları odaktaki ekranın üstünde cam bir kartta açar.
# Ryoku.PluginKit (tema) ryoku-qs'in import yolunda; palet theme-sync'in colors.json'u.
{ config, lib, osConfig ? { }, ... }:

let
  ryogami = osConfig.systemd.user.services.ryogami or null;
  enabled = (osConfig.desktop.hyprland.enable or false) && ryogami != null;
  target = config.wayland.systemd.target;

  # ryoku-qs: Ryoku'nun QML modülleriyle sarılı quickshell (ryoku-bridge.nix'teki gibi).
  ryokuQs = lib.findFirst (lib.hasSuffix "-ryoku-qs/bin") (throw "ryogami PATH'inde ryoku-qs yok")
    (lib.splitString ":" ryogami.environment.PATH);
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
      ExecStart = "${ryokuQs}/ryoku-qs -p ${./lyrics}/shell.qml";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ target ];
  };
}
