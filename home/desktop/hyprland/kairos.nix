# UWSM Hyprland barı ve başlatıcısı: Ryoku Kairos adasının hareketi, eski waybar
# adasının içeriğiyle (kairos/). Ryoku'nun kendi QML'i (müzik yüzeyi, tarih çarkı,
# tema, hareket eğrileri) ryoku-shell daemon'u olmadan, yamalı quickshell'de
# (ryoku-qs) koşar; pano yüzeyiyle (ryoku-bridge.nix) aynı yol.
#
# `hypr.bar = "waybar"` eski adaya (bar.nix + hypr-launcher) döner.
{ config, lib, pkgs, inputs, osConfig ? { }, ... }:

let
  ryogami = osConfig.systemd.user.services.ryogami or null;
  enabled = (osConfig.desktop.hyprland.enable or false) && ryogami != null;
  target = config.wayland.systemd.target;
  scripts = import ./scripts.nix { inherit pkgs; };
  kor = import ../../../lib/kor { inherit pkgs; };

  ryokuBin = name: lib.findFirst (lib.hasSuffix "-${name}/bin") (throw "ryogami PATH'inde ${name} yok")
    (lib.splitString ":" ryogami.environment.PATH);

  # QML'in çağırdığı ikililer: PATH'e güvenmeden store yoluyla.
  paths = {
    dnd = lib.getExe scripts.dnd;
    nightLight = lib.getExe scripts.nightLight;
    fanStatus = lib.getExe scripts.fanStatus;
    screenshot = lib.getExe scripts.screenshot;
    colorPicker = [ (lib.getExe pkgs.hyprpicker) "--autocopy" "--format=hex" ];
    ryogami = ryogami.serviceConfig.ExecStart or "ryogami";
    uwsmApp = "${pkgs.uwsm}/bin/uwsm-app";
    uwsm = lib.getExe pkgs.uwsm;
    systemctl = "${pkgs.systemd}/bin/systemctl";
    loginctl = "${pkgs.systemd}/bin/loginctl";
    makoctl = "${pkgs.mako}/bin/makoctl";
    nmcli = "${pkgs.networkmanager}/bin/nmcli";
    brightnessctl = lib.getExe pkgs.brightnessctl;
    pwvucontrol = lib.getExe pkgs.pwvucontrol;
    overskride = lib.getExe pkgs.overskride;
    gnomeControlCenter = "${pkgs.gnome-control-center}/bin/gnome-control-center";
    wlCopy = "${pkgs.wl-clipboard}/bin/wl-copy";
    # Kor Merkezi: inşa edilen ayarlar (KorSettings.qml) ve uygulamayı açan komut.
    korBuilt = "${kor.builtJson}";
    korCenter = "${config.home.profileDirectory}/bin/kor-center";
  };
  pathsJs = pkgs.writeText "Paths.js" (
    ".pragma library\n// kairos.nix üretti.\n"
    + lib.concatStrings (lib.mapAttrsToList (n: v: "var ${n} = ${builtins.toJSON v};\n") paths)
  );

  # Adanın bileşenleri: açık liste, glob değil — kairos/'a düşen taslak ya da eski bir
  # dosya sessizce store'a girmesin. Giriş (island.qml) ayrı kopyalanır.
  qmlFiles = [ "Bar.qml" "KorBar.qml" "KorSettings.qml" "Launcher.qml" "Sys.qml" "Tile.qml" "lib.js" ];

  # Ryoku'nun shell/ ağacı + ada. Giriş shell/ kökünde olmalı; bileşenler
  # shell/hyprisland/ altında ("../modules/bar/barstyles/kairos" oradan çözülür).
  islandShell = pkgs.runCommand "hypr-island-qml" { } (''
    mkdir -p $out
    cp -r ${inputs.ryoku}/ryoku/shell/quickshell/shell $out/shell
    chmod -R u+w $out/shell
    mkdir $out/shell/hyprisland
    cp ${./kairos/island.qml} $out/shell/hypr-island.qml
    ${lib.concatMapStrings (f: "cp ${./kairos + "/${f}"} $out/shell/hyprisland/${f}\n") qmlFiles}
    cp ${pathsJs} $out/shell/hyprisland/Paths.js
    # Müzik balonu Ryoku'nun: gri kenar çizgisi yerine ada haplarıyla aynı cam zemin (Kor: yuzey-cam).
    m=$out/shell/modules/bar/barstyles/kairos/components/MusicSurface.qml
    sed -i -e 's/^    border.width: 1$/    border.width: 0/' \
      -e 's/^    color: Theme.shadow$/    color: Qt.rgba(Theme.surfaceContainer.r, Theme.surfaceContainer.g, Theme.surfaceContainer.b, 0.78)/' $m
    grep -q 'border.width: 0' $m && grep -q 'Theme.surfaceContainer.b, 0.78' $m  # Ryoku güncellenince kırılırsa derleme dursun
    # Palet: Ryoku'nun ortak colors.json'u yerine theme-sync'in kopyası (Kor ya da Ryoku'nunki).
    s=$out/shell/services/Scheme.qml
    sed -i 's|"/ryoku/colors.json"|"/hypr-theme/ryoku-colors.json"|' $s
    grep -q '/hypr-theme/ryoku-colors.json' $s
  '' + lib.optionalString (config.hypr.theme == "kor") ''
    # Kor sabit: Ryoku'da adlı tema seçili olsa da (shell.json) ada Scheme'i okusun.
    t=$out/shell/services/Theme.qml
    sed -i -e 's/^\(    readonly property bool matchWallpaper:\) Config.matchWallpaper$/\1 true/' \
      -e 's/^\(    property var namedScheme:\) Config.themePalette$/\1 null/' $t
    grep -q 'matchWallpaper: true$' $t && grep -q 'namedScheme: null$' $t
  '');
in
{
  options.hypr.bar = lib.mkOption {
    type = lib.types.enum [ "kairos" "waybar" ];
    default = "kairos";
    description = "UWSM Hyprland oturumunun barı: Kairos adası (kairos.nix) ya da eski waybar adası (bar.nix).";
  };

  config = lib.mkIf (enabled && config.hypr.bar == "kairos") {
    systemd.user.services.hypr-island = {
      Unit = {
        Description = "Kairos adası: bar + başlatıcı (yalnız Hyprland oturumu)";
        PartOf = [ target ];
        After = [ target ];
        ConditionEnvironment = [ "WAYLAND_DISPLAY" "HYPRLAND_INSTANCE_SIGNATURE" ];
      };
      Service = {
        ExecStart = "${ryokuBin "ryoku-qs"}/ryoku-qs -p ${islandShell}/shell/hypr-island.qml";
        Environment = [ "QML_IMPORT_PATH=${islandShell}" "QML2_IMPORT_PATH=${islandShell}" ];
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ target ];
    };
  };
}
