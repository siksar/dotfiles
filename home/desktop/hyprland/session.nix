# Hyprland oturum servisleri; hepsi UWSM'in Hyprland hedefine bağlı (default.nix).
{ config, lib, pkgs, osConfig ? { }, ... }:

let
  enabled = osConfig.desktop.hyprland.enable or false;
  scripts = import ./scripts.nix { inherit pkgs; };
  inherit (config.stylix) fonts;
  # Kor Merkezi ayarları (lib/kor): boşta, bildirim, gece ışığı.
  kor = (import ../../../lib/kor { inherit pkgs; }).v;
  inherit (kor) idle notify sunset;
  # "07:00" → "7:00" (hyprsunset profili eskiden öyle yazılıydı; ikisi de geçerli).
  hm = t: lib.removePrefix "0" t;

  hyprctl = "${osConfig.programs.hyprland.package or pkgs.hyprland}/bin/hyprctl";
  dpms = state: "${hyprctl} dispatch 'hl.dsp.dpms({ action = \"${state}\" })'";
  brightnessctl = lib.getExe pkgs.brightnessctl;
  loginctl = "${pkgs.systemd}/bin/loginctl";

  # Arka plan oturumunda (ör. abla aktifken) ortak donanımı ve gizli kilidi tetiklememek için
  # yalnız aktif oturumda çalıştırıcı sarmalayıcı.
  activeCheck = ''
    sid="''${XDG_SESSION_ID:-}"
    [ -n "$sid" ] || sid=$(${loginctl} show-user "$USER" -p Display --value 2>/dev/null || true)
    [ -n "$sid" ] && [ "$(${loginctl} show-session "$sid" -p Active --value 2>/dev/null)" = "yes" ] || exit 0
  '';
  ifActive = pkgs.writeShellScript "hypr-if-active" ''
    ${activeCheck}
    exec "$@"
  '';

  # Karartma da yalnız kendi koyduğu işaretle geri alsın: arka plan oturumuna dönerken bayat parlaklık yazmasın.
  dimIdle = pkgs.writeShellScript "hypr-dim-idle" ''
    mark="''${XDG_RUNTIME_DIR:-/tmp}/hypr-dim-idle"
    case "''${1:-}" in
      off)
        ${activeCheck}
        : > "$mark"
        exec ${brightnessctl} -s set ${toString idle.dimLevel}%
        ;;
      on)
        [ -e "$mark" ] || exit 0
        rm -f "$mark"
        ${activeCheck}
        exec ${brightnessctl} -r
        ;;
    esac
  '';

  # Yalnız PİLDE uyku. Ayrı betik: hypridle config'i hyprlang, `$(…)` değişken sanılır.
  suspendOnBattery = pkgs.writeShellScript "hypr-idle-suspend" ''
    [ "$(cat /sys/class/power_supply/ACAD/online 2>/dev/null)" = 0 ] || exit 0
    exec ${pkgs.systemd}/bin/systemctl suspend
  '';

  # Olay tabanlı (yoklamasız) düşük pil bildirimi: upower olaylarıyla sysfs okur, her eşiği bir kez bildirir.
  batteryNotify = pkgs.writeShellApplication {
    name = "hypr-battery-notify";
    runtimeInputs = with pkgs; [ upower libnotify coreutils ];
    text = ''
      level=0
      check() {
        local status cap
        [ -r /sys/class/power_supply/BAT1/status ] || return 0
        [ -r /sys/class/power_supply/BAT1/capacity ] || return 0
        read -r status < /sys/class/power_supply/BAT1/status || return 0
        read -r cap < /sys/class/power_supply/BAT1/capacity || return 0
        if [ "$status" != "Discharging" ] || [ "$cap" -gt 22 ]; then
          level=0
          return 0
        fi
        if [ "$cap" -le 5 ] && [ "$level" -lt 3 ]; then
          level=3
          notify-send -a "Pil" -u critical "Kritik pil (%''${cap})" "Kısa süre içinde uykuya geçilecek" || true
        elif [ "$cap" -le 10 ] && [ "$level" -lt 2 ]; then
          level=2
          notify-send -a "Pil" -u critical "Pil çok düşük (%''${cap})" "Lütfen şarj cihazını bağlayın" || true
        elif [ "$cap" -le 20 ] && [ "$level" -lt 1 ]; then
          level=1
          notify-send -a "Pil" -u normal "Pil düşük (%''${cap})" "Şarj cihazını bağlayın" || true
        fi
      }
      check
      while IFS= read -r _; do
        check
      done < <(upower --monitor)
    '';
  };
in
lib.mkIf enabled {
  programs.hyprlock = {
    enable = true;
    # settings: tenhour.nix (10Hour kilit yerleşimi); Kor yerleşimi 5 Kas'ta Kairos ile kalktı.
  };

  # 4 dk kararma → 5 dk kilit → 5.5 dk ekran kapalı → 15 dk uyku (yalnız pilde).
  # Süreler Kor Merkezi → Güç ve gece (lib/kor idle.*); 0 = o adım yok.
  # package = null: modül yalnız hypridle.conf'u yazar, birim aşağıda başka adla (hypridle.service adı
  # /etc'teki birimle gölgelenirdi).
  services.hypridle = {
    enable = true;
    package = null;
    settings = {
      general = {
        lock_cmd = "${pkgs.procps}/bin/pidof hyprlock || ${lib.getExe config.programs.hyprlock.package}";
        before_sleep_cmd = "${loginctl} lock-session"; # kapak kapanınca da kilitli uyan
        after_sleep_cmd = dpms "on";
        # 3 = uykuyu oturum gerçekten kilitlenene dek tut. 8 Kas 23:44: hyprlock uyku
        # girişiyle yarıştı, yüzey kurulmadan donduruldu; pidof onu canlı sayınca
        # sonraki uyanışlarda kilit hiç çizilmedi (9 Kas, tty'den kurtarıldı).
        inhibit_sleep = 3;
        ignore_dbus_inhibit = false;
      };
      listener = lib.filter (l: l.timeout > 0) [
        {
          timeout = idle.dim;
          on-timeout = "${dimIdle} off";
          on-resume = "${dimIdle} on";
        }
        {
          timeout = idle.kbd;
          on-timeout = "${ifActive} ${lib.getExe scripts.kbdIdle} off";
          on-resume = "${ifActive} ${lib.getExe scripts.kbdIdle} on";
        }
        {
          timeout = idle.lock;
          on-timeout = "${ifActive} ${loginctl} lock-session";
        }
        {
          timeout = idle.dpms;
          on-timeout = "${ifActive} ${dpms "off"}";
          on-resume = "${ifActive} ${dpms "on"}";
        }
        {
          timeout = idle.suspend;
          on-timeout = "${ifActive} ${if idle.suspendBatteryOnly then "${suspendOnBattery}" else "${pkgs.systemd}/bin/systemctl suspend"}";
        }
      ];
    };
  };

  systemd.user.services.hyprland-idle = {
    Unit = {
      Description = "hypridle (yalnız Hyprland oturumu)";
      PartOf = [ config.wayland.systemd.target ];
      After = [ config.wayland.systemd.target ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
      X-Restart-Triggers = [ "${config.xdg.configFile."hypr/hypridle.conf".source}" ];
    };
    Service = {
      ExecStart = lib.getExe pkgs.hypridle;
      Restart = "always";
      RestartSec = 10;
    };
    Install.WantedBy = [ config.wayland.systemd.target ];
  };

  systemd.user.services.hypr-battery-notify = {
    Unit = {
      Description = "Olay tabanlı düşük pil bildirimi (yalnız Hyprland oturumu)";
      PartOf = [ config.wayland.systemd.target ];
      After = [ config.wayland.systemd.target ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = lib.getExe batteryNotify;
      Restart = "always";
      RestartSec = 5;
    };
    Install.WantedBy = [ config.wayland.systemd.target ];
  };

  # package = null BİLEREK: HM paketi D-Bus aktivasyon dosyasını profile koyar, mako
  # başka oturumlarda da bildirim adını kapabilirdi. Yerine yalnız Hyprland hedefli birim.
  services.mako = {
    enable = true;
    package = null;
    settings = {
      # Renkler (aciliyet bölümleri dahil) theme-sync.nix'in include'unda.
      include = "${config.xdg.cacheHome}/hypr-theme/mako";
      inherit (notify) anchor width; # Kor Merkezi → Bildirim ve kilit
      layer = "overlay";
      # Kor: 360 px kart, 12 köşe, 1 px cam kenarı (tuvaldeki Bildirim artboard'u).
      height = 200;
      outer-margin = 12;
      margin = "8";
      padding = "14,16";
      border-size = 1;
      border-radius = notify.radius;
      font = "${fonts.sansSerif.name} ${toString notify.fontSize}";
      # '%%': mako biçiminde çıplak % belirteç sayılır, config hiç yüklenmez (3 Eki 2026).
      format = "<span size='small' alpha='60%%'>%a</span>\\n<b>%s</b>\\n%b";
      default-timeout = notify.timeout;
      max-visible = notify.maxVisible;
      max-history = 50;
      sort = "-time";
      markup = true;
      actions = true;
      icons = true;
      icon-location = "left";
      max-icon-size = 36;
      group-by = "app-name,summary";

      "urgency=critical" = {
        border-size = 2;
        default-timeout = 0;
      };

      "mode=do-not-disturb".invisible = 1;
      "mode=do-not-disturb category=osd".invisible = 0;
      "mode=do-not-disturb urgency=critical".invisible = 0;

      "category=osd" = {
        anchor = "bottom-center";
        outer-margin = "0,0,96,0";
        width = 280;
        height = 48;
        padding = "12,18";
        border-radius = 24; # hap
        format = "<b>%s</b>";
        font = "${fonts.sansSerif.name} 12";
        text-alignment = "center";
        default-timeout = 1200;
        history = 0;
        group-by = "category";
        icons = false;
      };
    };
  };

  systemd.user.services.mako = {
    Unit = {
      Description = "mako bildirim daemon'u (yalnız Hyprland oturumu)";
      PartOf = [ config.wayland.systemd.target ];
      After = [ config.wayland.systemd.target ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      Type = "dbus";
      BusName = "org.freedesktop.Notifications";
      ExecStart = lib.getExe pkgs.mako;
      ExecReload = "${pkgs.mako}/bin/makoctl reload";
      Restart = "on-failure";
    };
    Install.WantedBy = [ config.wayland.systemd.target ];
  };

  # nm-applet autostart'ını gölgele (Hidden=true): ağ durumu barda gösteriliyor, tepsi simgesi tekrar olurdu.
  xdg.configFile."autostart/nm-applet.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Network
    Hidden=true
  '';

  # KDE Connect autostart'ını gölgele (Hidden=true): Hyprland oturumunda gereksiz yere başlamasın.
  xdg.configFile."autostart/org.kde.kdeconnect.daemon.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=KDE Connect
    Hidden=true
  '';

  # Polkit ajanı yoksa Hyprland'de her polkit isteği sessizce reddedilir.
  services.hyprpolkitagent.enable = true;

  # zixar'a özel Stage 2 sistem servislerini (open-webui, n8n, podman sandbox; system/desktop/zixar-services.nix)
  # yalnız bu oturum açıkken çalıştır; oturum kapanınca durdur (abla oturumunda sıfır yük).
  systemd.user.services.zixar-system-services = {
    Unit = {
      Description = "zixar grafik oturumuna bağlı sistem servisleri";
      PartOf = [ config.wayland.systemd.target ];
      After = [ config.wayland.systemd.target ];
    };
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.systemd}/bin/systemctl start --no-block zixar-session.target";
      ExecStop = "${pkgs.systemd}/bin/systemctl stop --no-block zixar-session.target";
    };
    Install.WantedBy = [ config.wayland.systemd.target ];
  };

  # Takvim Kor Merkezi → Pencereler → Gece ışığı; kapalıysa gün boyu nötr (Super+Shift+N yine çalışır).
  services.hyprsunset = {
    enable = true;
    settings.profile =
      if sunset.enabled then [
        {
          time = hm sunset.end;
          identity = true;
        }
        {
          time = hm sunset.start;
          inherit (sunset) temperature;
        }
      ] else [
        {
          time = "0:00";
          identity = true;
        }
      ];
  };
}
