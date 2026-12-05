# Ablanın hesabı (HM) — macOS temalı KDE Plasma 6, plasma-manager ile bildirimsel.
# Sistem tarafı: system/desktop/plasma.nix (Plasma, SDDM teması, uygulamalar), system/security/users.nix.
# overrideConfig kapalı: abla Sistem Ayarları'ndan değiştirdiğini korur; burada yazılan anahtarlar her
# girişte yeniden uygulanır (paneller yalnız bu dosya değişince yeniden kurulur).
{ lib, pkgs, inputs, ... }:

let
  whitesur = pkgs.whitesur-kde;
  wallpaper = "${whitesur}/share/wallpapers/WhiteSur-light/contents/images/3840x2160.jpg";
in
{
  imports = [
    inputs.plasma-manager.homeModules.plasma-manager
    ../apps/kor-center.nix
  ];

  # Kor Merkezi: macOS WhiteSur açık temalı, yalnız Plasma'ya uygun denetimler (pil, fan, klavye RGB).
  korCenter = {
    mode = "plasma";
    style = "macos";
  };

  # Eski HM neslinden kalan salt-okunur /nix/store sembolik bağı varsa plasma-manager'ın
  # write_config.py'si yerinde yazmaya çalışıp EROFS ile çöküyor; configure-plasma'dan önce çöz.
  home.activation.fixKvantumSymlink = lib.hm.dag.entryBefore [ "configure-plasma" ] ''
    kv="$HOME/.config/Kvantum/kvantum.kvconfig"
    if [ -L "$kv" ]; then
      rm -f "$kv"
    fi
  '';

  home.username = "abla";
  home.homeDirectory = "/home/abla";
  home.stateVersion = "26.05";

  # Stylix'in HM entegrasyonu her kullanıcıya otomatik iner (zixar'ın koyu base16 paleti); burada
  # yalnız WhiteSur olsun.
  stylix.enable = lib.mkForce false;

  # GTK uygulamaları (Firefox vb.) için macOS açık tema; KDE'nin gtkconfig'i de bu dosyaları okur.
  programs.plasma.configFile = {
    "gtk-3.0/settings.ini".Settings = {
      gtk-theme-name = "WhiteSur-Light";
      gtk-icon-theme-name = "WhiteSur";
      gtk-cursor-theme-name = "macOS";
      gtk-decoration-layout = "close,minimize,maximize:";
    };
    "gtk-4.0/settings.ini".Settings = {
      gtk-theme-name = "WhiteSur-Light";
      gtk-icon-theme-name = "WhiteSur";
      gtk-cursor-theme-name = "macOS";
      gtk-decoration-layout = "close,minimize,maximize:";
    };

    # Arayüz Türkçe; biçimler (tarih, para, ölçü) Türkiye.
    "plasma-localerc" = {
      Formats.LANG = "tr_TR.UTF-8";
      Translations.LANGUAGE = "tr";
    };

    # Güç profili (PPD) sistemin işi (system/kernel/power-display.nix): PowerDevil hiçbir kipte dokunmasın.
    "powerdevilrc" = {
      "AC/Performance".PowerProfile = "";
      "Battery/Performance".PowerProfile = "";
      "LowBattery/Performance".PowerProfile = "";
    };

    # Dolphin = Finder: tek tıkla değil çift tıkla aç (macOS gibi), bölmeli görünüm ve önizleme.
    "dolphinrc" = {
      General.ShowFullPath = false;
      General.RememberOpenedTabs = false;
      PreviewSettings.Plugins = "imagethumbnail,jpegthumbnail,svgthumbnail,ffmpegthumbs,windowsimagethumbnail,opendocumentthumbnail";
    };
    # Kvantum: Qt uygulamalarının pencere içi görünümü (salt-okunur symlink değil ki koyu/açık tema geçişi çalışsın).
    "Kvantum/kvantum.kvconfig".General.theme = "WhiteSur";
  };

  # İlk girişte bile plasma-manager autostart koşmadan önce Plasma arayüzü Türkçe başlasın.
  xdg.configFile."environment.d/20-locale.conf".text = ''
    LANG=tr_TR.UTF-8
    LANGUAGE=tr
  '';

  programs.plasma = {
    enable = true;

    workspace = {
      clickItemTo = "select"; # çift tıkla aç (macOS Finder gibi)
      theme = "WhiteSur";
      colorScheme = "WhiteSur";
      iconTheme = "WhiteSur";
      widgetStyle = "kvantum";
      cursor = {
        theme = "macOS";
        size = 24;
      };
      windowDecorations = {
        library = "org.kde.kwin.aurorae";
        theme = "__aurorae__svg__WhiteSur";
      };
      splashScreen.theme = "com.github.vinceliuice.WhiteSur";
      inherit wallpaper;
    };

    kscreenlocker.appearance.wallpaper = wallpaper;

    fonts = {
      general = { family = "Inter"; pointSize = 10; };
      menu = { family = "Inter"; pointSize = 10; };
      toolbar = { family = "Inter"; pointSize = 10; };
      windowTitle = { family = "Inter"; pointSize = 10; weight = "demiBold"; };
      small = { family = "Inter"; pointSize = 8; };
      fixedWidth = { family = "Hack"; pointSize = 10; };
    };

    kwin = {
      # macOS: kapat / küçült / büyüt solda.
      titlebarButtons.left = [ "close" "minimize" "maximize" ];
      titlebarButtons.right = [ ];
      effects = {
        minimization.animation = "magiclamp"; # Dock'a "cin lambası" ile küçülme
        blur.enable = true;
        shakeCursor.enable = true; # imleci sallayınca büyür (macOS'taki gibi)
        translucency.enable = false;
        wobblyWindows.enable = false;
      };
      virtualDesktops = {
        number = 1;
        rows = 1;
      };
    };

    input = {
      # Türkçe Q önde, İngilizce ikinci (geçiş: Meta+Alt+K veya tepsideki simge).
      keyboard.layouts = [ { layout = "tr"; } { layout = "us"; } ];
      # Dokunmatik yüzey (ELAN0A05:00 04F3:3337): dokun-tıkla, iki parmak sağ tık, doğal kaydırma.
      touchpads = [
        {
          enable = true;
          name = "ELAN0A05:00 04F3:3337 Touchpad";
          vendorId = "04f3";
          productId = "3337";
          tapToClick = true;
          naturalScroll = true;
          rightClickMethod = "twoFingers";
          disableWhileTyping = true;
        }
      ];
    };

    # Spotlight: Meta+Boşluk ya da Alt+Boşluk → KRunner (uygulama/dosya arama, hesap makinesi).
    shortcuts = {
      "services/org.kde.krunner.desktop"._launch = [ "Meta+Space" "Alt+Space" "Search" ];
      # Ekran görüntüsü: macOS kısayolları (Spectacle).
      "services/org.kde.spectacle.desktop" = {
        RectangularRegionScreenShot = [ "Meta+Shift+4" ];
        FullScreenScreenShot = [ "Meta+Shift+3" "Print" ];
      };
      kwin = {
        Overview = [ "Meta+Tab" "Meta+W" ]; # Mission Control
        "Window Close" = [ "Meta+Q" "Alt+F4" ];
      };
    };

    krunner = {
      position = "center";
      activateWhenTypingOnDesktop = true;
    };

    hotkeys.commands.kor-center = {
      name = "Kor Merkezi";
      key = "Meta+,";
      command = "kor-center";
    };

    # Uyku ve ekran karartma: s2idle uyumu (hibernate kapalı olduğu için kritik pilde de uyku).
    powerdevil = {
      AC = {
        whenLaptopLidClosed = "sleep";
        whenSleepingEnter = "standby";
        dimDisplay = {
          enable = true;
          idleTimeout = 240;
        };
        turnOffDisplay.idleTimeout = 330;
        autoSuspend.action = "nothing";
      };
      battery = {
        whenLaptopLidClosed = "sleep";
        whenSleepingEnter = "standby";
        dimDisplay = {
          enable = true;
          idleTimeout = 180;
        };
        turnOffDisplay.idleTimeout = 300;
        autoSuspend = {
          action = "sleep";
          idleTimeout = 900;
        };
      };
      lowBattery = {
        whenLaptopLidClosed = "sleep";
        whenSleepingEnter = "standby";
        autoSuspend = {
          action = "sleep";
          idleTimeout = 300;
        };
      };
      batteryLevels = {
        lowLevel = 20;
        criticalLevel = 10;
        criticalAction = "sleep";
      };
    };

    panels = [
      # Üst menü çubuğu: Apple menüsü yerine uygulama menüsü, global menü, sağda tepsi + saat.
      {
        location = "top";
        height = 28;
        floating = false;
        hiding = "none";
        widgets = [
          {
            kickoff = {
              icon = "start-here";
              sortAlphabetically = true;
              showButtonsFor = "power";
            };
          }
          "org.kde.plasma.appmenu"
          "org.kde.plasma.panelspacer"
          {
            systemTray.items = {
              shown = [ "org.kde.plasma.battery" "org.kde.plasma.networkmanagement" "org.kde.plasma.volume" ];
              hidden = [ "org.kde.plasma.clipboard" ];
            };
          }
          {
            digitalClock = {
              date = {
                enable = true;
                position = "besideTime";
                format.custom = "ddd d MMM";
              };
              time.format = "24h";
              calendar.firstDayOfWeek = "monday";
            };
          }
        ];
      }

      # Dock: altta, yüzen, ortalı, yalnız simgeler; solda Launchpad, sağda Çöp Kutusu.
      {
        location = "bottom";
        height = 60;
        floating = true;
        alignment = "center";
        lengthMode = "fit";
        hiding = "dodgewindows";
        widgets = [
          {
            kickerdash.icon = "appgrid"; # Launchpad
          }
          {
            iconTasks = {
              iconsOnly = true;
              launchers = [
                "applications:org.kde.dolphin.desktop"
                "applications:firefox.desktop"
                "applications:org.kde.gwenview.desktop"
                "applications:vlc.desktop"
                "applications:startcenter.desktop"
                "applications:org.kde.kcalc.desktop"
                "applications:kor-center.desktop"
                "applications:systemsettings.desktop"
              ];
              appearance = {
                showTooltips = true;
                highlightWindows = true;
                indicateAudioStreams = true;
                fill = false;
              };
              behavior = {
                grouping.method = "byProgramName";
                sortingMethod = "manually";
                showTasks.onlyInCurrentDesktop = false;
              };
            };
          }
          "org.kde.plasma.marginsseparator"
          "org.kde.plasma.trash"
        ];
      }
    ];
  };

  # Masaüstü kısayolları ve klasörler Türkçe adlarla (Belgeler, İndirilenler…).
  xdg.userDirs = {
    enable = true;
    createDirectories = true;
    desktop = "$HOME/Masaüstü";
    documents = "$HOME/Belgeler";
    download = "$HOME/İndirilenler";
    music = "$HOME/Müzik";
    pictures = "$HOME/Resimler";
    videos = "$HOME/Videolar";
    templates = "$HOME/Şablonlar";
    publicShare = "$HOME/Genel";
  };

  programs.home-manager.enable = true;
}
