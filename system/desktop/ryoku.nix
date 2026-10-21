# Ryoku masaüstü (github:aethctl/Ryoku-on-NixOS) — SDDM'de "Ryoku" oturumu, aynı kullanıcı.
# Upstream modül her şeyi kurar (Ryoku'nun Hyprland'i, kabuk, servisler, SDDM teması);
# burada: katmanlı oturum girdileri (ryoku-session.sh), oturum dışı koruma, çakışma düzeltmeleri.
# DM düzeni login.nix'te.
{ config, inputs, lib, pkgs, ... }:

let
  cfg = config.desktop.ryoku;

  # Ryoku flake'i nixpkgs'i kendi config'iyle import eder (host nixpkgs.config ulaşmaz).
  # Host nixpkgs'te ryomotion'ın electron_41'i EOL/insecure → çıktılar burada, nixpkgs'i
  # tek izinli bir sarmalayıcıyla değiştirilerek yeniden değerlendirilir. follows: flake.nix.
  nixpkgsShim = builtins.toFile "ryoku-nixpkgs.nix" ''
    args: import ${inputs.nixpkgs} (args // {
      config = (args.config or { }) // {
        # Predicate türev özniteliklerini alır: electron'da name yok, pname + version var.
        allowInsecurePredicate = pkg:
          (pkg.pname or "") == "electron" && builtins.match "41[.].*" (pkg.version or "") != null;
      };
    })
  '';
  ryoku =
    let
      outputs = (import "${inputs.ryoku}/flake.nix").outputs (inputs.ryoku.inputs // {
        self = ryoku;
        ryokuPackagesNixpkgs = nixpkgsShim;
      });
    in
    inputs.ryoku // outputs;
  ryokuPkgs = ryoku.packages.${pkgs.stdenv.hostPlatform.system};
  hyprland = config.programs.hyprland.package;

  # output.power `hl.dsp.dpms({ state = … })` gönderiyor; Hyprland 0.56 Lua bağlaması yalnız
  # `action`'ı okur, gerisi TOGGLE. Her "on" çevirme olunca girişte ve uyanışta (kabuk 15 sn
  # boyunca saniyede bir "on" der) panel tek sayıda çağrıda kapalı kalıyordu (12 Eki).
  # Servis PATH'leri upstream store yolunu taşıdığı için yamalı ikili onların da önüne konur.
  wmHyprland = ryokuPkgs.ryoku-wm-hyprland.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace ryoku/wm/hyprland/act.go \
        --replace-fail 'hl.dsp.dpms({ state = ' 'hl.dsp.dpms({ action = '
    '';
  });

  hyprPlugins = pkgs.runCommand "ryoku-hypr-plugins-no-imgborders" { } ''
    mkdir $out
    for f in ${ryokuPkgs.ryoku-hypr-plugins}/lib/hyprland/plugins/{.abi,*}; do
      case "''${f##*/}" in imgborders.*) ;; *) ln -s "$f" $out/ ;; esac
    done
  '';

  # Katmana özel (ryoku-session.sh): HM/Stylix'in yönettiği ya da matugen'in bütün dosyayı
  # ezdiği adlar. Ryoku'nun materialize ettiği ama burada olmayanlar gerçek ~/.config'e gider.
  private = [
    "hypr" "niri" "fish" "starship.toml" "nvim" "yazi" "btop"
    "gtk-3.0" "gtk-4.0" "qt6ct" "dconf"
    "wireplumber" "pip" "chromium-flags.conf"
    "cava" "zathura" "Sidra"
  ];
  # Ryoku'ya özgü, kullanıcıda karşılığı yok: gerçek ~/.config'de, katmanda link.
  shared = [ "ryoku" "quickshell" "matugen" "qylock" "kitty" "fastfetch" "hyprland-preview-share-picker" ];

  session = pkgs.writeShellApplication {
    name = "ryoku-session";
    runtimeInputs = with pkgs; [ coreutils systemd dbus ryokuPkgs.ryoku-materialize ];
    runtimeEnv = {
      RYOKU_PRIVATE = toString private;
      RYOKU_SHARED = toString shared;
      RYOKU_HYPRLAND = "${config.programs.hyprland.package}/bin/start-hyprland";
      RYOKU_NIRI_SESSION = lib.getExe niriSession;
    };
    text = builtins.readFile ./ryoku-session.sh;
  };

  # Niri-glass (flake.nix): cam efekti kaynak dosyaları sistemin niri'sine. Overlay bütün
  # dosyaları değiştirir; tabanı 49fc611 (26.04 + 36 commit), bu 8 dosya o aralıkta aynı.
  # niri sürümü değişince derleme kırılabilir → overlay'i eşine çek ya da bunu kaldır.
  niriGlass = pkgs.niri.overrideAttrs (old: {
    pname = "niri-glass";
    meta = old.meta // { mainProgram = "niri"; };
    postPatch = (old.postPatch or "") + ''
      chmod -R u+w src/render_helpers niri-config/src
      for f in src/render_helpers/{liquid_glass,background_effect,framebuffer_effect,xray,mod}.rs \
               src/render_helpers/shaders/{clipped_surface.frag,mod.rs} \
               niri-config/src/appearance.rs; do
        cp --no-preserve=mode ${inputs.niri-glass}/$f $f
      done
      # Fork her karede warn! seviyesinde hata ayıklama satırı basıyor → journal seli.
      substituteInPlace src/render_helpers/background_effect.rs \
        --replace-fail 'warn!("LIQUID GLASS:' 'tracing::trace!("LIQUID GLASS:'
    '';
  });

  # niri-session systemd'ye niri.service kurar; PATH'i upstream ryoku-niri-session'daki gibi.
  niriSession = pkgs.writeShellScriptBin "ryoku-niri-launch" ''
    export PATH="${lib.makeBinPath (with pkgs; [
      config.programs.niri.package bash coreutils dbus gnugrep procps systemd
    ])}:$PATH"
    exec ${config.programs.niri.package}/bin/niri-session "$@"
  '';

  sessions = pkgs.runCommand "ryoku-sessions" {
    passthru.providedSessions = [ "ryoku" "ryoku-on-niri" ];
  } ''
    mkdir -p $out/share/wayland-sessions
    cat > $out/share/wayland-sessions/ryoku.desktop <<EOF
    [Desktop Entry]
    Name=Ryoku
    Comment=Ryoku masaüstü (Hyprland), ayrı config katmanı
    Exec=${lib.getExe session} hyprland
    Type=Application
    DesktopNames=Hyprland
    EOF
    cat > $out/share/wayland-sessions/ryoku-on-niri.desktop <<EOF
    [Desktop Entry]
    Name=Ryoku (Niri)
    Comment=Ryoku masaüstü (Niri), ayrı config katmanı
    Exec=${lib.getExe session} niri
    Type=Application
    DesktopNames=niri
    EOF
  '';

  # matugen ~'yi $HOME'dan açar; Ryoku oturumunda ryoku-session'ın sahte evine yönlenir.
  # Oturum dışında (RYOKU_MATUGEN_HOME yok) olduğu gibi geçer.
  matugen = lib.hiPrio (pkgs.writeShellScriptBin "matugen" ''
    if [ -n "''${RYOKU_MATUGEN_HOME:-}" ] && [ -d "$RYOKU_MATUGEN_HOME" ]; then
      export HOME="$RYOKU_MATUGEN_HOME"
    fi
    exec ${lib.getExe' ryokuPkgs.ryoku-matugen "matugen"} "$@"
  '');

  # Yalnız Ryoku oturumunda (yönetici ortamında RYOKU_SESSION=1, ryoku-session.sh koyar).
  # materialize en kritiği: oturum dışında koşarsa gerçek ~/.config'e (HM dosyalarına) yazar.
  onlyInRyoku = {
    unitConfig.ConditionEnvironment = "RYOKU_SESSION=1";
  };

  envReset = pkgs.writeShellScript "ryoku-env-reset" ''
    ${pkgs.dbus}/bin/dbus-update-activation-environment --systemd \
      XDG_CONFIG_HOME= RYOKU_SESSION= RYOKU_MATUGEN_HOME= || true
    ${pkgs.systemd}/bin/systemctl --user unset-environment \
      XDG_CONFIG_HOME RYOKU_SESSION RYOKU_MATUGEN_HOME
    ${pkgs.systemd}/bin/systemctl --user stop dconf.service || true
  '';
in
{
  imports = [ ryoku.nixosModules.default ];

  options.desktop.ryoku.enable = lib.mkEnableOption
    "Ryoku masaüstü — SDDM'de ayrı oturum (katmanlı XDG_CONFIG_HOME)";

  config = lib.mkIf cfg.enable {
    programs.ryoku = {
      enable = true;
      # Tarayıcı ve varsayılan oturum ev sahibinde (zen/brave/helium; hyprland-uwsm).
      browser = null;
      shell = "fish";
      # Docker/flatpak/vm yok: servis açarlar, sistemde kullanılmıyorlar.
      # openrgb listede YOK: stok paket, system/drivers/input/openrgb.nix'teki AERO yamalı
      # derlemeyi (0414:8104) PATH'te gölgeliyordu; udev kuralları da oradan gelir.
      optionalApps = [
        "prompt" "fastfetch" "yazi" "cli-tools" "git-tools" "pavucontrol"
        "songrec" "upscale" "localsend" "gamescope" "gamemode" "mangohud"
      ];
      # /etc/nixos bu repoya symlink; Hub güncellemesi yalnız `ryoku` girdisini ilerletir.
      updateFlake = "${config.users.users.zixar.home}/nixos-zixar";
    };

    # Yalnız niri oturumunu etkiler (Hyprland'de yok); ayarlar katmandaki niri/user.kdl'de.
    # Ryoku da mkForce (50) koyuyor; 40 onu yener.
    programs.niri.package = lib.mkOverride 40 niriGlass;

    services.displayManager.sessionPackages = [ sessions ];

    # Ryoku /etc/iwd/main.conf'u boş /var/lib/ryoku dosyasına bağlıyor; NixOS'unki NM+iwd için
    # DriverQuirks.DefaultInterface taşır (yoksa wlan0 kaybolabiliyor, bkz. net/core.nix yarışı).
    # Aynı üreteç → iwd modülüyle aynı store yolu.
    environment.etc."iwd/main.conf" = lib.mkForce {
      mode = "symlink";
      source = (pkgs.formats.ini { }).generate "main.conf" (lib.recursiveUpdate
        { DriverQuirks.DefaultInterface = "?*"; }
        config.networking.wireless.iwd.settings);
    };

    # Hub (ryoku-wm-hyprland) pluginleri sabit /usr/lib/hyprland/plugins'te arar; modülün
    # verdiği RYOKU_HYPR_PLUGIN_DIR'i okumaz → settings.lua "no copy built" yazıp hyprbars,
    # hyprglass, dynamic-cursors, hyprfocus'u hiç yüklemiyordu. Link nesille gelir.
    # imgborders çıkarıldı: kancalarını PLUGIN_EXIT'te sökmüyor, Hub'dan kapatınca sonraki
    # pencere açılışı silinmiş config değerini okuyup Hyprland'i SEGV'liyor. Dosya yoksa Hub
    # "no copy built" der ve hiç yüklemez.
    systemd.tmpfiles.rules = [
      "L+ /usr/lib/hyprland/plugins - - - - ${hyprPlugins}"
    ];

    # Ryoku stok niri'yi de systemPackages'a koyuyor; PATH'teki niri (validate/msg) cam sürümü olsun.
    environment.systemPackages = [ matugen (lib.hiPrio niriGlass) (lib.hiPrio wmHyprland) ];
    systemd.user.services = {
      ryoku-materialize = onlyInRyoku;
      # Upstream runtimePackages'ta Hyprland yok: ryoku-wm-hyprland hyprctl'i PATH'te arar.
      ryoku-shell = onlyInRyoku // { path = lib.mkBefore [ wmHyprland matugen hyprland ]; };
      ryogami = onlyInRyoku // { path = lib.mkBefore [ wmHyprland matugen hyprland ]; };
      hypridle = onlyInRyoku // { path = lib.mkBefore [ wmHyprland hyprland ]; };
      ryoku-bluetooth-reset = onlyInRyoku;
      ryoku-ai-usage = onlyInRyoku;
      # default.target'a bağlı; /etc/systemd/user her kullanıcıya açılır → sddm greeter'ının
      # yöneticisi de başlatıp 3600 portunda zixar'ınkiyle çakışıyor, 2 s'de bir yeniden doğuyordu.
      ryoku-rashin.unitConfig.ConditionUser = "!@system";

      # Ryoku oturumu sert kesilirse (SIGKILL) temizlik koşmaz; UWSM Hyprland ortamı
      # yüklenmeden önce kalıntıyı sil. Yalnız UWSM yolunda tetiklenir.
      ryoku-env-reset = {
        description = "Ryoku katman ortamını UWSM Hyprland oturumundan temizle";
        wantedBy = [ "wayland-wm-env@hyprland.desktop.service" ];
        before = [ "wayland-wm-env@hyprland.desktop.service" ];
        unitConfig.ConditionEnvironment = "RYOKU_SESSION";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = envReset;
        };
      };
    };
    systemd.user.sockets.ryotunesd.unitConfig.ConditionUser = "!@system";
  };
}
