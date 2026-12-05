# Kor Merkezi (18 Eki 2026): Hyprland, oturum ve Nix ayarlarını tek GUI'den
# yöneten uygulama + arka ucu korctl. Tek kaynak lib/kor (schema.json + settings.json);
# GUI ve korctl settings.json'a yazar, Nix inşada okur, canlı katman (~/.local/state/kor)
# inşa edilmemiş değerleri Hyprland/kitty'ye anında taşır.
#
#   kor-center [sayfa]   GUI (tek örnek; açıksa o sayfaya geçer). Super+, ve başlatıcı.
#   korctl …             arka uç (state/set/ops/git/gens…), bkz. kor-center/korctl.py.
#   kor-night on|off     gece kipi; zamanlayıcılar night.start / night.end'de çağırır.
{ config, lib, pkgs, osConfig ? { }, ... }:

let
  cfg = config.korCenter;
  isHypr = cfg.mode == "hypr";
  isMacos = cfg.style == "macos";
  defaultChargeLimit = osConfig.hardware.aero-eg61h.chargeLimit or 80;

  korLib = import ../../lib/kor { inherit pkgs; };
  kor = korLib.v;
  repo = osConfig.programs.nh.flake or "${config.home.homeDirectory}/nixos-zixar";
  hyprland = osConfig.programs.hyprland.package or pkgs.hyprland;
  kbd-rgb = pkgs.callPackage ../../system/drivers/input/keyboard-rgb/package.nix { };
  # Simge: turuncu NixOS kar tanesi (hicolor "kor-center").
  korIcon = import ./kor-center/icon.nix { inherit pkgs; };
  iconSvg = "${korIcon}/share/icons/hicolor/scalable/apps/kor-center.svg";

  korctl = pkgs.writeShellApplication {
    name = "korctl";
    runtimeInputs =
      if isHypr then
        [ pkgs.python3 pkgs.git pkgs.resvg pkgs.awww pkgs.procps pkgs.wl-clipboard pkgs.libnotify pkgs.systemd hyprland ]
      else
        [ pkgs.python3 pkgs.procps pkgs.libnotify pkgs.systemd ];
    # PATH devralınır: kbd-rgb, openrgb, pkexec, nh, statix, deadnix sistemden gelir.
    text = ''
      export PATH="$PATH:/run/wrappers/bin:/run/current-system/sw/bin:/etc/profiles/per-user/${config.home.username}/bin"
      export KOR_MODE="${cfg.mode}"
      export KOR_CHARGE_LIMIT="${toString defaultChargeLimit}"
      export KOR_ICON="${iconSvg}"
      ${if isHypr then ''
        export KOR_REPO="''${KOR_REPO:-${repo}}"
      '' else ''
        export KOR_SCHEMA="''${KOR_SCHEMA:-${../../lib/kor/schema.json}}"
        export KOR_SETTINGS="''${KOR_SETTINGS:-''${XDG_STATE_HOME:-$HOME/.local/state}/kor/plasma-settings.json}"
      ''}
      exec python3 ${./kor-center/korctl.py} "$@"
    '';
  };

  # GUI ağacı: QML + üretilmiş Env.js (yollar, ikililer).
  envJs = pkgs.writeText "Env.js" (
    ".pragma library\n// kor-center.nix üretti.\n"
    + lib.concatStrings (lib.mapAttrsToList (n: v: "var ${n} = ${builtins.toJSON v};\n") {
      korctl = [ (lib.getExe korctl) ];
      roles = if isHypr then "${config.hypr.korRoles}" else "";
      themeColors = if isMacos then "" else "${config.xdg.cacheHome}/hypr-theme/roles.json";
      icon = iconSvg;
      inherit (cfg) mode style;
      user = config.home.username;
      chargeLimit = defaultChargeLimit;
    })
  );
  qmlTree = pkgs.runCommand "kor-center-qml" { } ''
    mkdir -p $out
    cp -r ${./kor-center/qml}/. $out/
    chmod -R u+w $out
    cp ${envJs} $out/Env.js
  '';

  kor-center = pkgs.writeShellApplication {
    name = "kor-center";
    runtimeInputs = [ pkgs.quickshell ];
    text = ''
      # Tek örnek: açıksa IPC ile öne getir (ve sayfaya geç), değilse başlat.
      page="''${1:-}"
      if qs -p ${qmlTree}/shell.qml ipc call center open "$page" >/dev/null 2>&1; then
        exit 0
      fi
      export KOR_PAGE="$page"
      exec qs -p ${qmlTree}/shell.qml
    '';
  };

  # ── gece kipi ──────────────────────────────────────────────────────────────
  inherit (kor) night;
  inherit (kor.rgb) mouse;
  kor-night = pkgs.writeShellApplication {
    name = "kor-night";
    runtimeInputs = [ hyprland kbd-rgb pkgs.mako pkgs.brightnessctl pkgs.systemd pkgs.gnugrep pkgs.coreutils ];
    text = ''
      # Kor Merkezi → Güç ve gece. on: ekran kapanır, klavye/fare ışığı söner, rahatsız
      # etme açılır, laptop uyumaz. off: hepsi geri gelir (sabah ışıklar her durumda yanar).
      st="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/kor-night"
      log="''${XDG_STATE_HOME:-$HOME/.local/state}/kor/night.log"
      mkdir -p "$(dirname "$log")"
      bl=""
      for d in /sys/class/backlight/*; do [ -e "$d" ] && { bl=$d; break; }; done
      ${lib.optionalString night.mouse "openrgb=/run/current-system/sw/bin/openrgb"}
      dpms() {
        hyprctl dispatch "hl.dsp.dpms({ action = \"$1\" })" >/dev/null 2>&1 || true
      }
      echo "$(date '+%F %T') ''${1:-}" >> "$log"
      case "''${1:-}" in
        on)
          mkdir -p "$st"
          ${lib.optionalString night.stayAwake ''systemctl --user start kor-night-awake.service || true''}
          ${lib.optionalString night.kbd ''
            if kbd-rgb status --json 2>/dev/null | grep -q '"on":true'; then
              kbd-rgb off >/dev/null 2>&1 && : > "$st/kbd"
            fi''}
          ${lib.optionalString night.mouse ''
            [ -x "$openrgb" ] && timeout 40 "$openrgb" --noautoconnect -d '${"Glorious Model I"}' -m Off >/dev/null 2>&1 && : > "$st/mouse"''}
          ${lib.optionalString night.dnd ''
            if ! makoctl mode 2>/dev/null | grep -qx do-not-disturb; then
              makoctl mode -a do-not-disturb >/dev/null 2>&1 && : > "$st/dnd"
              # Bar DND simgesi yalnız sinyalle tazelenir (bar.nix custom/dnd, signal 8).
              systemctl --user kill --kill-whom=main --signal=SIGRTMIN+8 waybar.service 2>/dev/null || true
            fi''}
          ${lib.optionalString night.screen ''
            [ -n "$bl" ] && cat "$bl/brightness" > "$st/brightness"
            dpms off''}
          ;;
        off)
          dpms on
          if [ -n "$bl" ] && [ -f "$st/brightness" ]; then
            want=$(cat "$st/brightness"); cur=$(cat "$bl/brightness")
            [ "$want" -gt "$cur" ] && brightnessctl -q set "$want"
          fi
          ${lib.optionalString night.kbd ''kbd-rgb on >/dev/null 2>&1 || true''}
          ${lib.optionalString night.mouse ''
            [ -x "$openrgb" ] && timeout 40 "$openrgb" --noautoconnect -d '${"Glorious Model I"}' -m '${mouse.mode}' ${
              lib.optionalString (lib.elem mouse.mode [ "Custom" "Breathing" ]) "-c ${lib.toUpper (lib.removePrefix "#" mouse.color)}"
            } >/dev/null 2>&1 || true''}
          if [ -f "$st/dnd" ]; then makoctl mode -r do-not-disturb >/dev/null 2>&1 || true; fi
          systemctl --user kill --kill-whom=main --signal=SIGRTMIN+8 waybar.service 2>/dev/null || true
          systemctl --user stop kor-night-awake.service 2>/dev/null || true
          rm -rf "$st"
          ;;
        *) echo "kullanım: kor-night on|off" >&2; exit 2 ;;
      esac
    '';
  };

  # Askıdan dönüşte kaçırılan start/end olayları aynı anda ateşlenir; ExecCondition yalnız
  # şu anki saat penceresine uyan yönü çalıştırır (1 = pencere içi, 0 = dışı; uymazsa hatasız atlar).
  nightWindow = pkgs.writeShellApplication {
    name = "kor-night-window";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      now=$(date +%H:%M)
      start=${night.start}
      end=${night.end}
      inside=0
      if [[ "$start" < "$end" ]]; then
        if [[ "$now" > "$start" || "$now" == "$start" ]] && [[ "$now" < "$end" ]]; then inside=1; fi
      else
        if [[ "$now" > "$start" || "$now" == "$start" || "$now" < "$end" ]]; then inside=1; fi
      fi
      [ "$inside" = "$1" ]
    '';
  };

  inhibit = why: "${pkgs.systemd}/bin/systemd-inhibit --what=sleep:handle-lid-switch:handle-suspend-key:handle-hibernate-key --mode=block --who='Kor Merkezi' --why='${why}' ${pkgs.coreutils}/bin/sleep infinity";
in
{
  options.korCenter = {
    mode = lib.mkOption {
      type = lib.types.enum [ "hypr" "plasma" ];
      default = "hypr";
      description = "Kor Merkezi çalışma kipi (Hyprland tam yönetim veya KDE Plasma donanım/pil kipi).";
    };
    style = lib.mkOption {
      type = lib.types.enum [ "kor" "macos" ];
      default = if config.korCenter.mode == "plasma" then "macos" else "kor";
      description = "Arayüz teması (Kor koyu veya macOS WhiteSur açık).";
    };
  };

  config = {
    home.packages = [ korctl kor-center korIcon ] ++ lib.optional isHypr kor-night;

    # Etkin neslin ayar damgası: korctl canlı katmanı buna bağlar, GUI "bekleyen" farkı buradan.
    xdg.configFile."kor/built.json" = lib.mkIf isHypr {
      source = korLib.builtJson;
    };

    xdg.desktopEntries.kor-center = {
      name = "Kor Merkezi";
      genericName = "Sistem ayarları";
      comment =
        if isHypr then
          "Hyprland, oturum ve Nix ayarları; inşa et, test et, uygula"
        else
          "Pil, fan, klavye ışığı ve sistem durumu";
      exec = "kor-center";
      icon = "kor-center";
      terminal = false;
      categories = [ "Settings" "DesktopSettings" ]; # tek ana kategori: menülerde iki kez çıkmasın
      settings.Keywords = "kor;ayar;settings;nix;hyprland;build;insa;pil;fan;rgb;";
    };

    # Uyanık kal (GUI'deki düğme): uyku, kapak ve uyku tuşu kilitli.
    systemd.user.services = {
      kor-awake = {
        Unit.Description = "Kor Merkezi: uyanık kal (uyku/kapak kilidi)";
        Service.ExecStart = inhibit "Uyanık kal açık";
      };
    } // lib.optionalAttrs isHypr {
      kor-night-awake = {
        Unit.Description = "Kor gece kipi: gece boyunca uyuma";
        Service.ExecStart = inhibit "Gece kipi: gece boyunca çalışma sürüyor";
      };
      kor-night-start = {
        Unit.Description = "Kor gece kipi: ışıkları söndür";
        Service = {
          Type = "oneshot";
          ExecCondition = "${lib.getExe nightWindow} 1";
          ExecStart = "${lib.getExe kor-night} on";
        };
      };
      kor-night-end = {
        Unit.Description = "Kor gece kipi: ışıkları geri yak";
        Service = {
          Type = "oneshot";
          ExecCondition = "${lib.getExe nightWindow} 0";
          ExecStart = "${lib.getExe kor-night} off";
        };
      };
    };

    systemd.user.timers = lib.mkIf (isHypr && night.enabled) {
      kor-night-start = {
        Unit.Description = "Kor gece kipi başlangıcı (${night.start})";
        Timer = { OnCalendar = "*-*-* ${night.start}:00"; Persistent = false; };
        Install.WantedBy = [ "timers.target" ];
      };
      kor-night-end = {
        Unit.Description = "Kor gece kipi bitişi (${night.end})";
        Timer = { OnCalendar = "*-*-* ${night.end}:00"; Persistent = false; };
        Install.WantedBy = [ "timers.target" ];
      };
    };
  };
}
