# Hyprland oturum servisleri; hepsi UWSM'in Hyprland hedefine bağlı (default.nix).
{ config, lib, pkgs, osConfig ? { }, ... }:

let
  enabled = osConfig.desktop.hyprland.enable or false;
  scripts = import ./scripts.nix { inherit pkgs; };
  inherit (config.stylix) fonts;
  isl = import ./island.nix;
  # Kor Merkezi ayarları (lib/kor): boşta, bildirim, kilit, gece ışığı.
  kor = (import ../../../lib/kor { inherit pkgs; }).v;
  inherit (kor) idle notify lock sunset;
  # "07:00" → "7:00" (hyprsunset profili eskiden öyle yazılıydı; ikisi de geçerli).
  hm = t: lib.removePrefix "0" t;

  # Renkler theme-sync.nix'ten; SIGUSR1 CSS'i yeniden yükler (launcher.py).
  launcherCss = pkgs.writeText "hypr-launcher.css" (
    ''
      @import url("file://${config.xdg.cacheHome}/hypr-theme/colors.css");
    ''
    + ''
      @define-color island alpha(@base00, 0.90);
      @define-color tile alpha(@base02, 0.55);
      @define-color tile-hover alpha(@base03, 0.55);
    ''
    + builtins.readFile ./launcher/style.css
  );
  launcherConfig = pkgs.writeText "hypr-launcher.json" (builtins.toJSON {
    css = launcherCss;
    inherit (isl) header;
    inherit (isl.launcher) rowHeight iconSize restWidth leadMs closeLead;
    inherit (isl) spring;
    signal = 10;
    iconTheme = "Adwaita";
    modes = lib.mapAttrs (name: m: m // {
      apps = {
        placeholder = "Uygulama, pencere ya da komut ara…";
        chip = "Başlat";
        footer = [ [ "↵" "aç" ] [ "Tab" "eylemler" ] [ "=" "hesapla" ] [ ">" "komut" ] [ "Esc" "kapat" ] ];
      };
      clip = {
        placeholder = "Panoda ara…";
        chip = "Pano";
        footer = [ [ "↵" "kopyala" ] [ "⇧ Del" "sil" ] [ "Esc" "kapat" ] ];
      };
      power = {
        placeholder = "Güç…";
        chip = "Güç";
        footer = [ [ "↵" "seç" ] [ "Esc" "vazgeç" ] ];
      };
    }.${name}) isl.launcher.modes;
    bin = {
      uwsmApp = "${pkgs.uwsm}/bin/uwsm-app";
      uwsm = lib.getExe pkgs.uwsm;
      wlCopy = "${pkgs.wl-clipboard}/bin/wl-copy";
      cliphist = lib.getExe pkgs.cliphist;
      systemctl = "${pkgs.systemd}/bin/systemctl";
      loginctl = "${pkgs.systemd}/bin/loginctl";
      makoctl = "${pkgs.mako}/bin/makoctl";
      dnd = lib.getExe scripts.dnd;
      nightLight = lib.getExe scripts.nightLight;
      screenshot = lib.getExe scripts.screenshot;
      colorPicker = "${lib.getExe pkgs.hyprpicker} --autocopy --format=hex";
    };
  });

  hyprctl = "${osConfig.programs.hyprland.package or pkgs.hyprland}/bin/hyprctl";
  dpms = state: "${hyprctl} dispatch 'hl.dsp.dpms({ action = \"${state}\" })'";
  brightnessctl = lib.getExe pkgs.brightnessctl;
  loginctl = "${pkgs.systemd}/bin/loginctl";

  # Yalnız PİLDE uyku. Ayrı betik: hypridle config'i hyprlang, `$(…)` değişken sanılır.
  suspendOnBattery = pkgs.writeShellScript "hypr-idle-suspend" ''
    [ "$(cat /sys/class/power_supply/ACAD/online 2>/dev/null)" = 0 ] || exit 0
    exec ${pkgs.systemd}/bin/systemctl suspend
  '';
in
lib.mkIf enabled {
  programs.hyprlock = {
    enable = true;
    settings = {
      # $rk_*: theme-sync.nix (Ryoku paleti + duvar kağıdı, yoksa Stylix).
      source = [ "${config.xdg.cacheHome}/hypr-theme/hyprlock.conf" ];

      general = {
        hide_cursor = true;
        ignore_empty_input = true;
        immediate_render = true; # kilit ilk karede çizilsin (uyku öncesi yarış)
      };
      animations.enabled = true;

      background = {
        path = "$rk_wall";
        color = "$rk_bg";
        blur_passes = lock.blur; # Kor Merkezi → Bildirim ve kilit (3)
        blur_size = 7;
        inherit (lock) brightness; # 0.55
        vibrancy = 0.17;
      };

      # Yerleşim: Kor tuvalinin kilit artboard'u (saat, Z rozeti, ad, hap parola alanı,
      # altta medya + pil). Tuval 1280x800 çizildi; panel 2560x1600'de ölçüler ~1.6x.
      shape = {
        monitor = "";
        size = "104, 104";
        rounding = -1; # daire
        color = "$rk_surface";
        border_size = 3;
        border_color = "$rk_accent";
        position = "0, -10";
        halign = "center";
        valign = "center";
      };

      input-field = {
        monitor = "";
        size = "420, 64";
        position = "0, -200";
        halign = "center";
        valign = "center";
        outline_thickness = 3;
        rounding = -1; # hap
        dots_size = 0.22;
        dots_spacing = 0.35;
        dots_center = true;
        fade_on_empty = false;
        font_family = fonts.sansSerif.name;
        placeholder_text = "<i>Parola</i>";
        outer_color = "$rk_accent";
        inner_color = "$rk_bg";
        font_color = "$rk_fg";
        fail_color = "$rk_fail";
        check_color = "$rk_check";
        fail_text = "<i>$FAIL · $ATTEMPTS</i>";
      };

      label = [
        {
          monitor = "";
          text = "$TIME";
          font_size = lock.clockSize; # 200
          font_family = "${fonts.sansSerif.name} Light";
          color = "$rk_fg";
          position = "0, 330";
          halign = "center";
          valign = "center";
        }
        {
          monitor = "";
          text = "cmd[update:3600000] date +'%A, %-d %B'";
          font_size = 26;
          font_family = fonts.sansSerif.name;
          color = "$rk_fg_dim";
          position = "0, 180";
          halign = "center";
          valign = "center";
        }
        {
          monitor = "";
          text = "Z";
          font_size = 40;
          font_family = "${fonts.sansSerif.name} Medium";
          color = "$rk_accent";
          position = "0, -10";
          halign = "center";
          valign = "center";
        }
        {
          monitor = "";
          text = "$USER";
          font_size = 20;
          font_family = "${fonts.sansSerif.name} Medium";
          color = "$rk_fg";
          position = "0, -100";
          halign = "center";
          valign = "center";
        }
      ] ++ lib.optional lock.media
        {
          monitor = "";
          text = "cmd[update:3000] ${lib.getExe pkgs.playerctl} metadata --format '{{artist}} · {{title}}' 2>/dev/null || true";
          font_size = 18;
          font_family = fonts.sansSerif.name;
          color = "$rk_fg_dim";
          position = "48, 40";
          halign = "left";
          valign = "bottom";
        }
      ++ lib.optional lock.battery
        {
          monitor = "";
          text = "cmd[update:30000] echo \"$(cat /sys/class/power_supply/BAT*/capacity)%\"";
          font_size = 18;
          font_family = fonts.sansSerif.name;
          color = "$rk_fg_dim";
          position = "-48, 40";
          halign = "right";
          valign = "bottom";
        };
    };
  };

  # 4 dk kararma → 5 dk kilit → 5.5 dk ekran kapalı → 15 dk uyku (yalnız pilde).
  # Süreler Kor Merkezi → Güç ve gece (lib/kor idle.*); 0 = o adım yok.
  # package = null: modül yalnız hypridle.conf'u yazar, birim aşağıda başka adla. ~/.config'teki
  # "hypridle.service" /etc'dekini gölgeler; Ryoku oturumu kendi hypridle.service'ine bağlı.
  services.hypridle = {
    enable = true;
    package = null;
    settings = {
      general = {
        lock_cmd = "${pkgs.procps}/bin/pidof hyprlock || ${lib.getExe config.programs.hyprlock.package}";
        before_sleep_cmd = "${loginctl} lock-session"; # kapak kapanınca da kilitli uyan
        after_sleep_cmd = dpms "on";
        ignore_dbus_inhibit = false;
      };
      listener = lib.filter (l: l.timeout > 0) [
        {
          timeout = idle.dim;
          on-timeout = "${brightnessctl} -s set ${toString idle.dimLevel}%";
          on-resume = "${brightnessctl} -r";
        }
        {
          timeout = idle.kbd;
          on-timeout = "${lib.getExe scripts.kbdIdle} off";
          on-resume = "${lib.getExe scripts.kbdIdle} on";
        }
        {
          timeout = idle.lock;
          on-timeout = "${loginctl} lock-session";
        }
        {
          timeout = idle.dpms;
          on-timeout = dpms "off";
          on-resume = dpms "on";
        }
        {
          timeout = idle.suspend;
          on-timeout = if idle.suspendBatteryOnly then "${suspendOnBattery}" else "${pkgs.systemd}/bin/systemctl suspend";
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

  # package = null BİLEREK: HM paketi D-Bus aktivasyon dosyasını profile koyar, mako
  # Ryoku oturumunda bildirim adını kapabilirdi. Yerine yalnız Hyprland hedefli birim.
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

  # Claude sesli asistan: arka planda hazır Chromium; tuş soket2'ye olay yayar (lua/voice.lua).
  systemd.user.services.claude-voice = lib.mkIf kor.apps.claudeVoice {
    Unit = {
      Description = "Claude sesli asistan (Copilot tuşu) — yalnız Hyprland oturumu";
      PartOf = [ config.wayland.systemd.target ];
      After = [ config.wayland.systemd.target ];
      ConditionEnvironment = [ "WAYLAND_DISPLAY" "HYPRLAND_INSTANCE_SIGNATURE" ];
    };
    Service = {
      ExecStart = "${lib.getExe scripts.claudeVoice} --daemon";
      Restart = "always";
      RestartSec = 1;
      # 75 = başka bir örnek çalışıyor (voice.py ALONE): yeniden deneme anlamsız.
      RestartPreventExitStatus = 75;
    };
    Install.WantedBy = [ config.wayland.systemd.target ];
  };

  services.cliphist = {
    enable = true;
    allowImages = true;
    extraOptions = [ "-max-items" "500" ];
  };

  # nm-applet autostart'ını gölgele (Hidden=true): waybar ağ modülünün tekrarı.
  xdg.configFile."autostart/nm-applet.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Network
    Hidden=true
  '';

  # Polkit ajanı yoksa Hyprland'de her polkit isteği sessizce reddedilir.
  services.hyprpolkitagent.enable = true;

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

  # Yalnız waybar adasıyla; Kairos adası kendi başlatıcısını taşır (kairos.nix).
  systemd.user.services.hypr-launcher = lib.mkIf (config.hypr.bar == "waybar") {
    Unit = {
      Description = "hypr-launcher — adanın başlatıcısı (yalnız Hyprland oturumu)";
      PartOf = [ config.wayland.systemd.target ];
      After = [ config.wayland.systemd.target ];
      ConditionEnvironment = [ "WAYLAND_DISPLAY" "HYPRLAND_INSTANCE_SIGNATURE" ];
    };
    Service = {
      ExecStart = "${lib.getExe scripts.launcher} --config ${launcherConfig}";
      Restart = "always";
      RestartSec = 1;
    };
    Install.WantedBy = [ config.wayland.systemd.target ];
  };
}
