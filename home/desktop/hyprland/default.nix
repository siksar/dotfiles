{ config, lib, pkgs, osConfig ? { }, ... }:

let
  enabled = osConfig.desktop.hyprland.enable or false;

  # UWSM hedef adı oturum dosyası kimliğinden türer: wayland-session@hyprland.desktop.target
  sessionTarget = "wayland-session@hyprland.desktop.target";

  scripts = import ./scripts.nix { inherit pkgs; };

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
    # Kor Merkezi (home/apps/kor-center.nix): tek örnek, açıksa öne gelir.
    korCenter   = "${config.home.profileDirectory}/bin/kor-center";
    # Sesli Claude istemcisi (claude-ses.nix); kapalıyken çağrı boşa düşer.
    claudeSes   = "${config.home.profileDirectory}/bin/claude-ses";
    tenhourPower = "${config.home.profileDirectory}/bin/tenhour-power";
    tenhourIsland = config.hypr.tenhourIsland;
  };
  tenhour = config.hypr.rice == "10hour";
in
{
  imports = [
    ./kor.nix
    ./session.nix
    ./theme-sync.nix
    ./lyrics.nix
    ./claude-ses.nix
    ./tenhour.nix
    ./legacy-bar/bar.nix
  ];

  config = lib.mkIf enabled {
    # Kor rice'ının barı/başlatıcısı (Kairos) Ryoku'yla birlikte kaldırıldı; seçilirse inşa dursun.
    assertions = [{
      assertion = config.hypr.rice != "kor";
      message = "Kor rice'ının barı/başlatıcısı (Kairos) Ryoku'yla birlikte 5 Kas 2026'da kaldırıldı; hypr.rice = \"10hour\" kullan.";
    }];

    wayland.windowManager.hyprland = {
      enable = true;
      package = null;
      portalPackage = null;

      # Açık yaz: stateVersion kayması sessizce hyprlang'e çevirmesin.
      configType = "lua";

      # 10Hour opak pencereli, camsız: eklenti yüklenmez (rules.lua bloğu kendini atlar).
      plugins = lib.optional (!tenhour) hyprglass;

      # Stylix'in settings.config'inden SONRA: kenarlık renkleri, kullanıcı kısayolları/kuralları.
      extraConfig = ''
        require("kor").after()
      '' + lib.optionalString tenhour ''
        require("tenhour")
      '';

      # HM'in hyprland-session.target'ı KAPALI: UWSM ile birlikteyken stop'u compositor'ı indirir.
      systemd.enable = false;

      # Lua dosyaları readFile ile gömülü → lua/ adları serbest. Alfabetik require edilir.
      extraLuaFiles = {
        binds = builtins.readFile ./lua/binds.lua;
        look = builtins.readFile ./lua/look.lua;
        main = builtins.readFile ./lua/main.lua;
        rules = builtins.readFile ./lua/rules.lua;

        # 10Hour görünümü (tenhour.nix): yalnız hypr.rice = "10hour"da, after()'dan sonra.
        tenhour = {
          autoLoad = false;
          content = builtins.readFile ./lua/tenhour.lua;
        };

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
    # hyprglass verir. Stylix'in 0.85'i öbür oturumlarda kalır.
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
    # (graphical-session.target başka oturumlarda da etkin olabilir).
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
      # Firefox/Zen VA-API (RDD) doğrudan AMD iGPU'yu (860M) kullansın; /dev/nvidia0'ı açıp dGPU RTD3'ü bozmasın.
      export MOZ_DRM_DEVICE=/dev/dri/by-path/pci-0000:65:00.0-render
      # Varsayılan oturumda dGPU uyanmasını kes: GLVND 10_nvidia.json'ı 50_mesa.json'dan önce yükler,
      # Khronos Vulkan yükleyici de her vkCreateInstance'ta nvidia_icd.json'ı tarar. NixOS'ta 50_mesa.json
      # mutlak store yolu gömdüğü için 32-bit EGL uygulamaları adına opengl-driver-32 de eklenir.
      # Oyun/offload sarmalayıcıları (gamerun, nvidia-offload, dlssnr) bu ikisini kendi ortamında kaldırır.
      export VK_LOADER_DRIVERS_DISABLE="*nvidia*"
      export __EGL_VENDOR_LIBRARY_FILENAMES="/run/opengl-driver/share/glvnd/egl_vendor.d/50_mesa.json:/run/opengl-driver-32/share/glvnd/egl_vendor.d/50_mesa.json"
    '';
  };
}
