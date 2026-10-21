{ config, lib, pkgs, osConfig ? { }, ... }:

let
  enabled = osConfig.desktop.hyprland.enable or false;

  # UWSM hedef adı oturum dosyası kimliğinden türer: wayland-session@hyprland.desktop.target
  sessionTarget = "wayland-session@hyprland.desktop.target";

  scripts = import ./scripts.nix { inherit pkgs; };
  ryoku = import ./ryoku-units.nix { inherit lib osConfig; };

  # Kor Merkezi ayarları (lib/kor): Lua'ya korsettings modülü olarak gider.
  kor = import ../../../lib/kor { inherit pkgs; };

  hyprglass = pkgs.callPackage ./hyprglass.nix {
    inherit (pkgs.hyprlandPlugins) mkHyprlandPlugin;
    hyprland = osConfig.programs.hyprland.package or pkgs.hyprland;
  };

  # Betikler PATH'te değil; Lua store yollarını bu tablodan alır.
  luaPaths = {
    files       = lib.getExe pkgs.nautilus;
    notify      = lib.getExe' pkgs.libnotify "notify-send";
    playerctl   = lib.getExe pkgs.playerctl;
    colorPicker = "${lib.getExe pkgs.hyprpicker} --autocopy --format=hex";
    osd         = lib.getExe scripts.osd;
    screenshot  = lib.getExe scripts.screenshot;
    nightLight  = lib.getExe scripts.nightLight;
    dnd         = lib.getExe scripts.dnd;
    # Ryoku'nun duvar kağıdı seçicisi (ryoku-bridge.nix daemon'u çalıştırır).
    ryogami     = ryoku.ryogamiExec;
    # Bar seçimi (kairos.nix hypr.bar): başlatıcı kısayolu ve üst boşluk ona göre.
    bar         = config.hypr.bar;
    # Kor Merkezi (home/apps/kor-center.nix): tek örnek, açıksa öne gelir.
    korCenter   = "${config.home.profileDirectory}/bin/kor-center";
    # Tema (kor.nix hypr.theme): kor.after() kenarlık renklerini yalnız "kor"da yazar.
    theme       = config.hypr.theme;
  };
in
{
  imports = [
    ./bar.nix
    ./kairos.nix
    ./kor.nix
    ./session.nix
    ./theme-sync.nix
    ./ryoku-bridge.nix
    ./lyrics.nix
  ];

  config = lib.mkIf enabled {
    # Rice'ın barı/başlatıcısı (kairos.nix), Super+V (ryoku-bridge.nix), Super+W ve Super+M
    # (lyrics.nix) Ryoku paketleriyle koşar (ryoku-units.nix). Ryoku kapalıyken bunlar
    # sessizce kalkıyor, kısayollar boşa düşüyordu (21 Eki değerlendirmesi): inşa dursun.
    assertions = [{
      assertion = ryoku.available;
      message = "Hyprland (UWSM) rice'ı Ryoku paketlerini kullanır: Kairos barı ve başlatıcısı, pano (Super+V), duvar kağıdı seçicisi (Super+W), şarkı kartı (Super+M). desktop.ryoku.enable açık olmalı (Kor Merkezi → Uygulamalar → Ryoku).";
    }];

    wayland.windowManager.hyprland = {
      enable = true;
      package = null;
      portalPackage = null;

      # Açık yaz: stateVersion kayması sessizce hyprlang'e çevirmesin.
      configType = "lua";

      plugins = [ hyprglass ];

      # Stylix'in settings.config'inden SONRA: kenarlık renkleri, kullanıcı kısayolları/kuralları.
      extraConfig = ''
        require("kor").after()
      '';

      # HM'in hyprland-session.target'ı KAPALI: UWSM ile birlikteyken stop'u compositor'ı indirir.
      systemd.enable = false;

      # Lua dosyaları readFile ile gömülü → lua/ adları serbest. Alfabetik require edilir.
      extraLuaFiles = {
        binds = builtins.readFile ./lua/binds.lua;
        look = builtins.readFile ./lua/look.lua;
        main = builtins.readFile ./lua/main.lua;
        rules = builtins.readFile ./lua/rules.lua;
        voice = builtins.readFile ./lua/voice.lua;

        # Kor Merkezi köprüsü: değerler (K) + after(); diğer dosyalar require("kor") eder.
        kor = {
          autoLoad = false;
          content = builtins.readFile ./lua/kor.lua;
        };
        korsettings = {
          autoLoad = false;
          content = kor.lua;
        };

        nixpaths = {
          autoLoad = false;
          content = ''
            -- Home Manager üretti (home/desktop/hyprland/default.nix, luaPaths).
            return {
            ${lib.concatStrings (lib.mapAttrsToList (n: v: "  ${n} = ${builtins.toJSON v},\n") luaPaths)}}
          '';
        };
      };
    };

    # Hyprland'de ghostty zemini opak: camı pencere saydamlığı (%70, look.lua) +
    # hyprglass verir, Ryoku'nun kitty'si gibi. Stylix'in 0.85'i öbür oturumlarda kalır.
    # İsteğe bağlı ek config runtime dizininde, yalnız bu oturumda var.
    programs.ghostty.settings.config-file = [ "?/run/user/1000/ghostty-hyprland" ];

    systemd.user.services.ghostty-glass = {
      Unit = {
        Description = "ghostty opak zemin (yalnız Hyprland oturumu, cam pencereden)";
        PartOf = [ sessionTarget ];
        Before = [ sessionTarget ];
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.bash}/bin/bash -c 'printf \"background-opacity = 1.0\\n\" > %t/ghostty-hyprland'";
        ExecStop = "${pkgs.coreutils}/bin/rm -f %t/ghostty-hyprland";
      };
      Install.WantedBy = [ sessionTarget ];
    };

    # Karantina: tüm HM Wayland servisleri yalnız UWSM'in Hyprland hedefine bağlanır
    # (graphical-session.target Ryoku oturumunda da etkin).
    wayland.systemd.target = sessionTarget;

    # UWSM ortamı yalnız Hyprland'de okunur; oturuma özel env buraya, sessionVariables'a değil.
    xdg.configFile."uwsm/env-hyprland".text = ''
      # Qt uygulamaları Wayland'de; XWayland yedek.
      export QT_QPA_PLATFORM="wayland;xcb"
      # Electron: NIXOS_OZONE_WL sistemde zaten var; bu, nixpkgs sarmalayıcısı
      # olmayan ikililer için (AppImage'lar, github-copilot).
      export ELECTRON_OZONE_PLATFORM_HINT=auto
      # SDL_VIDEODRIVER BİLEREK YOK: eski SDL2 (<2.0.22) virgüllü listeyi tanımaz
      # ve görüntüyü hiç açamaz — Steam'in yerel Linux oyunları bundan etkilenir.
    '';
  };
}
