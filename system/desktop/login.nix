# SDDM — Wayland greeter (weston kiosk), WhiteSur teması (plasma.nix açıkken; yoksa NixOS varsayılanı).
# Hibrit GPU düzeltmeleri: greeter paneli süren kartta açılır, oturum weston DRM'i bırakınca başlar.
# Varsayılan oturum configuration.nix'te.
{ config, lib, pkgs, ... }:

let
  sddm = config.services.displayManager.sddm;
  xcfg = config.services.xserver;

  # NixOS sddm modülünün varsayılan weston ini'si (klavye düzeni + dokun-tıkla), aynı biçimde.
  westonIni = (pkgs.formats.ini { }).generate "weston.ini" {
    libinput = {
      enable-tap = config.services.libinput.mouse.tapping;
      left-handed = config.services.libinput.mouse.leftHanded;
    };
    keyboard = {
      keymap_model = xcfg.xkb.model;
      keymap_layout = xcfg.xkb.layout;
      keymap_variant = xcfg.xkb.variant;
      keymap_options = xcfg.xkb.options;
    };
  };

  # weston varsayılan olarak boot_vga=1 kartı alır; iGPU'da boot_vga dosyası yok → ilk kart
  # NVIDIA (card0, bağlı çıkış yok) → "Could not enable any output", siyah ekran (9 Eki).
  # Paneli süren kart aero-mux-detect'in symlink'i (arch/aerox16/mux.nix, DM'den önce koşar).
  # Panel NVIDIA'daysa (MUX dGPU) pixman: aksi halde imleç görünmez.
  compositor = pkgs.writeShellScript "sddm-weston-panel" ''
    card=$(${pkgs.coreutils}/bin/readlink -f /dev/dri/gpu-primary)
    if [ -e "$card" ]; then
      name=''${card##*/}
      args=(--drm-device="$name")
      if [ "$(${pkgs.coreutils}/bin/cat "/sys/class/drm/$name/device/vendor" 2>/dev/null)" = 0x10de ]; then
        args+=(--renderer=pixman)
      fi
      exec ${lib.getExe pkgs.weston} --shell=kiosk -c ${westonIni} "''${args[@]}" "$@"
    fi
    exec ${lib.getExe pkgs.weston} --shell=kiosk -c ${westonIni} "$@"
  '';

  # Oturum komutu: weston DRM'i bırakmadan compositor kart taramasın (hibrit GPU'da
  # iGPU düşüp siyah ekran). Weston en çok 8 sn beklenir, sonra SDDM'in wayland-session'ı.
  sessionSettle = pkgs.writeShellScript "sddm-session-settle" ''
    PATH=${lib.makeBinPath (with pkgs; [ procps coreutils ])}
    waited=
    for _ in $(seq 80); do
      pgrep -x weston >/dev/null || break
      waited=1
      sleep 0.1
    done
    [ -n "$waited" ] && sleep 0.3
    exec ${sddm.package.unwrapped}/share/sddm/scripts/wayland-session "$@"
  '';

  # Oturum çökerse (cleanup koşmaz) kullanıcı yöneticisinde graphical-session.target açık kalır;
  # UWSM "already active" deyip 1 sn'de çıkar, SDDM greeter'ı geri getirmez → siyah VT (28 Eki).
  # Bu kullanıcının başka canlı grafik oturumu yoksa artakalan hedefi durdur, sonra başlat.
  # Plasma kullanıcıları (desktop.plasma.forceUsers, plasma.nix): seçicide Plasma gizli, hangi oturum
  # seçilirse seçilsin Plasma Wayland açılır. SDDM'in verdiği masaüstü kimliği (Hyprland) burada düzeltilir.
  # KWin varsayılan olarak ilk DRM kartını (bağlı çıkışı olmayan NVIDIA) birincil sayabilir: Hyprland'deki
  # gibi paneli süren kart önde (KWIN_DRM_DEVICES de ':' ile bölünür).
  plasma = config.desktop.plasma;
  pw = pkgs.kdePackages.plasma-workspace;
  plasmaRedirect = lib.optionalString (plasma.enable && plasma.forceUsers != [ ]) ''
    case "$(id -un)" in
      ${lib.concatStringsSep "|" plasma.forceUsers})
        export XDG_CURRENT_DESKTOP=KDE XDG_SESSION_DESKTOP=KDE DESKTOP_SESSION=plasma
        export KWIN_DRM_DEVICES=${config.environment.sessionVariables.AQ_DRM_DEVICES or "/dev/dri/gpu-primary"}
        set -- ${pw}/libexec/plasma-dbus-run-session-if-needed ${pw}/bin/startplasma-wayland
        ;;
    esac
  '';

  sessionStart = pkgs.writeShellScript "sddm-session-start" ''
    PATH=${lib.makeBinPath (with pkgs; [ systemd gawk coreutils ])}
    ${plasmaRedirect}
    busy=
    for s in $(loginctl list-sessions --no-legend | awk -v u="$(id -u)" '$2 == u { print $1 }'); do
      [ "$s" = "''${XDG_SESSION_ID:-}" ] && continue
      t=$(loginctl show-session "$s" -p Type --value 2>/dev/null)
      st=$(loginctl show-session "$s" -p State --value 2>/dev/null)
      case "$t:$st" in wayland:active | wayland:online | x11:active | x11:online) busy=1 ;; esac
    done
    if [ -z "$busy" ]; then
      systemctl --user stop graphical-session.target graphical-session-pre.target 2>/dev/null || true
    fi
    exec ${sessionSettle} "$@"
  '';

  # Seçicide gösterilmeyenler: düz Hyprland (HM servisleri UWSM hedefine bağlı, gelmez); Plasma
  # (yalnız forceUsers'a, sessionStart üzerinden). X11 oturumu yok: plasmax11 dahil xsessions boş.
  hiddenSessions = [ "hyprland" ] ++ lib.optional plasma.enable "plasma";
  sessionDir = pkgs.runCommand "sddm-wayland-sessions" { } ''
    mkdir -p $out
    for f in ${config.services.displayManager.sessionData.desktops}/share/wayland-sessions/*.desktop; do
      case "$(basename "$f" .desktop)" in
        ${lib.concatStringsSep "|" hiddenSessions}) ;;
        *) ln -s "$f" $out/ ;;
      esac
    done
  '';
  emptySessionDir = pkgs.runCommand "sddm-no-xsessions" { } "mkdir -p $out";
in
{
  services.displayManager.sddm = {
    enable = true;
    wayland = {
      enable = true;
      compositorCommand = "${compositor}";
    };
    settings = {
      General.GreeterEnvironment = lib.concatStringsSep "," [
        "QT_QPA_PLATFORM=wayland"
        "XCURSOR_THEME=${config.stylix.cursor.name}"
        "XCURSOR_SIZE=${toString config.stylix.cursor.size}"
        "XCURSOR_PATH=${config.stylix.cursor.package}/share/icons"
      ];
      Wayland = {
        SessionCommand = "${sessionStart}";
        SessionDir = "${sessionDir}";
      };
      X11.SessionDir = lib.mkIf plasma.enable "${emptySessionDir}";
    };
  };
}
