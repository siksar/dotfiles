# Ryoku'nun duvar kağıdı seçicisi (Super+W) ve pano yüzeyi (Super+V), UWSM Hyprland
# oturumunda. İkisi de Ryoku'da ryoku-shell'e yaslanır; o daemon bar/dock/bildirim/
# polkit… hepsini birden getirdiği için burada çalışmaz. Onun yerine:
#
#   ryogami        Ryoku'nun kendi duvar kağıdı daemon'u + seçicisi, NixOS'taki birimin
#                  (system/desktop/ryoku.nix, upstream modül) aynısı. Seçilen resim
#                  ~/.cache/ryogami/outputs.json'a düşer; awww'ya ve palete theme-sync
#                  taşır. Duvar kağıdı kitaplığı iki oturumda ortak.
#   ryoku-clipd    pano geçmişi: ryoku-shell'in `clipboard` sözleşmesi ve deposu
#                  (ryoku-bridge/clipd.py) → geçmiş iki oturumda ortak.
#   ryoku-clip     Ryoku'nun ClipboardSurface.qml'i, küçük bir giriş dosyasıyla
#                  (ryoku-bridge/clip.qml); soketi ryoku-clipd'ye çevrili.
{ config, lib, pkgs, inputs, osConfig ? { }, ... }:

let
  ryogami = osConfig.systemd.user.services.ryogami or null;
  enabled = (osConfig.desktop.hyprland.enable or false) && ryogami != null;
  target = config.wayland.systemd.target;

  # Ryoku'nun sarılı paketleri ryogami biriminin PATH'inde; HM'de yeniden
  # değerlendirilmez (ryoku.nix kendi nixpkgs sarmalayıcısıyla kuruyor).
  ryokuBin = name: lib.findFirst (lib.hasSuffix "-${name}/bin") (throw "ryogami PATH'inde ${name} yok")
    (lib.splitString ":" ryogami.environment.PATH);

  # Ryoku'nun shell/ ağacı + giriş dosyası. quickshell yapılandırma klasörü dışından
  # modül almıyor: giriş shell/ kökünde, Ryoku'nun shell.qml'inin yanında.
  clipShell = pkgs.runCommand "ryoku-clip-qml" { } ''
    mkdir -p $out
    cp -r ${inputs.ryoku}/ryoku/shell/quickshell/shell $out/shell
    chmod -R u+w $out/shell
    substituteInPlace $out/shell/services/Clipboard.qml \
      --replace-fail '"/ryoku-shell.sock"' '"/ryoku-clip.sock"'
    cp ${./ryoku-bridge/clip.qml} $out/shell/ryoku-clip.qml
  '';

  clipd = pkgs.writeShellApplication {
    name = "ryoku-clipd";
    runtimeInputs = with pkgs; [ wl-clipboard bash ];
    text = ''
      exec ${pkgs.python3.withPackages (p: [ p.pillow ])}/bin/python3 ${./ryoku-bridge/clipd.py}
    '';
  };

  session = {
    PartOf = [ target ];
    After = [ target ];
    ConditionEnvironment = "WAYLAND_DISPLAY";
  };
in
lib.mkIf enabled {
  # Super+V artık Ryoku'nun yüzeyi; cliphist'in ikinci bir geçmiş tutmasına gerek yok.
  services.cliphist.enable = lib.mkForce false;

  systemd.user.services = {
    # NixOS'taki ryogami.service yalnız Ryoku oturumunda (RYOKU_SESSION=1) kalkar;
    # ad çakışmasın diye ayrı birim. KillMode varsayılan: oturum kapanınca seçici
    # quickshell'i de gitsin (Ryoku'daki KillMode=process onu öksüz bırakırdı).
    hypr-ryogami = {
      Unit = session // {
        Description = "Ryogami duvar kağıdı daemon'u (yalnız Hyprland oturumu)";
        StartLimitIntervalSec = 60;
        StartLimitBurst = 5;
      };
      Service = {
        ExecStart = ryogami.serviceConfig.ExecStart;
        Environment = lib.mapAttrsToList (n: v: "${n}=${v}") ryogami.environment;
        Restart = "always";
        RestartSec = 2;
      };
      Install.WantedBy = [ target ];
    };

    ryoku-clipd = {
      Unit = session // { Description = "Ryoku pano geçmişi (yalnız Hyprland oturumu)"; };
      Service = {
        ExecStart = lib.getExe clipd;
        Restart = "always";
        RestartSec = 1;
      };
      Install.WantedBy = [ target ];
    };

    # Clipboard.qml soketi düşünce bir kez yeniden dener, sonra bekler: daemon yeniden
    # başlarsa PartOf yüzeyi de yeniden başlatır.
    ryoku-clip = {
      Unit = session // {
        Description = "Ryoku pano yüzeyi, Super+V (yalnız Hyprland oturumu)";
        PartOf = [ target "ryoku-clipd.service" ];
        Requires = [ "ryoku-clipd.service" ];
        After = [ target "ryoku-clipd.service" ];
      };
      Service = {
        ExecStart = "${ryokuBin "ryoku-qs"}/ryoku-qs -p ${clipShell}/shell/ryoku-clip.qml";
        Environment = [ "QML_IMPORT_PATH=${clipShell}" "QML2_IMPORT_PATH=${clipShell}" ];
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ target ];
    };
  };
}
