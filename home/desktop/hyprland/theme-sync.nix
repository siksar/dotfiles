# Ryoku teması → UWSM Hyprland oturumu. Duvar kağıdı iki oturumda da ryogami'den seçilir
# (Super+W; UWSM'de ryoku-bridge.nix); bu oturum ryogami'nin çıktısını izler, paleti
# ryoku-shell yoksa kendisi üretir. Stylix yalnız Ryoku hiç çalışmamışken yedek.
# Betik: theme-sync.py.
{ config, lib, pkgs, inputs, osConfig ? { }, ... }:

let
  enabled = osConfig.desktop.hyprland.enable or false;
  inherit (config.lib.stylix) colors;
  cache = "${config.xdg.cacheHome}/hypr-theme";

  # Ryoku'nun matugen çıktıları: katman özelse ryoku-session.sh'in katmanında
  # (fish özel), değilse gerçek ~/.config'te (ghostty, tmux paylaşılan).
  ryokuLayer = "${config.xdg.dataHome}/ryoku/xdg-config";

  fallback = pkgs.writeText "hypr-theme-fallback.json" (builtins.toJSON {
    colors = lib.genAttrs
      (map (n: "base0${n}") [ "0" "1" "2" "3" "4" "5" "6" "7" "8" "9" "A" "B" "C" "D" "E" "F" ])
      (n: colors.${n});
    wallpaper = "${config.stylix.image}";
  });

  # ryoku-shell (matugen-preview) ve matugen: Ryoku'nun kendi ryogami biriminin PATH'i
  # (system/desktop/ryoku.nix'in sarılı paketleri; HM'de ayrıca değerlendirilmez).
  ryokuPath = osConfig.systemd.user.services.ryogami.environment.PATH or "";

  sync = pkgs.writeShellApplication {
    name = "hypr-theme-sync";
    # glib yerine şemalı gsettings (scripts.nix): yoksa gtk_retheme sessizce hiçbir şey yapmıyordu.
    runtimeInputs = (with pkgs; [ awww ffmpeg-headless mako procps systemd ])
      ++ [ (import ./scripts.nix { inherit pkgs; }).gsettings ];
    text = ''
      export PATH="$PATH:${ryokuPath}"
      exec ${lib.getExe pkgs.python3} ${./theme-sync.py} \
        --fallback ${fallback} \
        --fish-colors ${ryokuLayer}/fish/conf.d/ryoku-colors.fish \
        --gtk-template ${inputs.stylix}/modules/gtk/gtk.css.mustache \
        ${lib.optionalString (config.hypr.theme == "kor") "--fixed --roles ${config.hypr.korRoles}"} "$@"
    '';
  };

  target = config.wayland.systemd.target;
in
lib.mkIf enabled {
  # Statik Stylix renkleri yerine canlı dosyalar; Stylix font/imleç/tema adı vermeye devam eder.
  stylix.targets = {
    hyprland.hyprpaper.enable = false; # duvar kağıdı awww'da (yumuşak geçiş)
    waybar.enable = false;             # bar.nix colors.css'i import eder
    mako.enable = false;               # session.nix include eder
    hyprlock.enable = false;           # session.nix $rk_* değişkenleri
    # base16-fish kabuk açılışında OSC 4 ile terminal paletini clouds-dusk'a geri boyuyordu.
    fish.enable = false;
  };

  # GTK kullanıcı CSS'i: Stylix'in şablonu, canlı renklerle (adw-gtk3 teması Stylix'ten).
  xdg.configFile = lib.genAttrs [ "gtk-3.0/gtk.css" "gtk-4.0/gtk.css" ] (_: {
    source = lib.mkForce (pkgs.writeText "gtk.css" ''
      @import url("file://${cache}/gtk.css");
    '');
  });

  # ghostty: palet Ryoku'nun matugen çıktısından; theme = stylix yalnız dosya yokken kalır.
  programs.ghostty.settings.config-file = lib.mkAfter [ "?${config.xdg.configHome}/ghostty/ryoku-colors" ];

  # fish: Ryoku'nun sözdizimi + fzf renkleri (dosya yoksa sessizce atlanır).
  programs.fish.interactiveShellInit = ''
    test -r ${ryokuLayer}/fish/conf.d/ryoku-colors.fish
    and source ${ryokuLayer}/fish/conf.d/ryoku-colors.fish
  '';

  programs.tmux.extraConfig = ''
    source-file -q ${config.xdg.configHome}/tmux/ryoku-colors.conf
  '';

  home.packages = [ sync ];

  # Waybar/başlatıcı/hyprlock import'ları ilk girişte de dolu olsun.
  home.activation.hyprThemeRender = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${lib.getExe sync} --render-only || true
  '';

  systemd.user.services = {
    awww = {
      Unit = {
        Description = "awww duvar kağıdı (yalnız Hyprland oturumu)";
        PartOf = [ target ];
        After = [ target ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        ExecStart = "${pkgs.awww}/bin/awww-daemon";
        Restart = "on-failure";
      };
      Install.WantedBy = [ target ];
    };

    hypr-theme-sync = {
      Unit = {
        Description = "Ryoku duvar kağıdı + paletini Hyprland oturumuna uygula";
        PartOf = [ target ];
        After = [ target "awww.service" ];
        Wants = [ "awww.service" ];
        Before = [ "waybar.service" "mako.service" "hypr-launcher.service" "hypr-island.service" ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        Type = "oneshot";
        # Ryoku birkaç dosyayı art arda yazar: kısa bekleme olayları birleştirir.
        ExecStartPre = "${pkgs.coreutils}/bin/sleep 0.3";
        ExecStart = lib.getExe sync;
      };
      Install.WantedBy = [ target ];
    };
  };

  systemd.user.paths.hypr-theme-sync = {
    Unit = {
      Description = "Ryoku tema dosyalarını izle";
      PartOf = [ target ];
      After = [ target ];
    };
    Path.PathChanged = [
      "${config.xdg.cacheHome}/ryoku/colors.json"
      "${config.xdg.cacheHome}/ryogami/outputs.json"
    ];
    Install.WantedBy = [ target ];
  };
}
