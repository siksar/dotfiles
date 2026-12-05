# KDE Plasma 6 — yalnız ablanın (`abla`) oturumu, macOS görünümü (WhiteSur). HM tarafı: home/abla/.
# zixar'ın oturumu değişmez: Plasma SDDM seçicisinde gizli (login.nix hiddenSessions); abla hangi oturumu
# seçerse seçsin login.nix'in sessionStart'ı onu Plasma'ya yönlendirir (desktop.plasma.forceUsers).
{ config, lib, pkgs, ... }:

let
  cfg = config.desktop.plasma;
  kde = pkgs.kdePackages;

  # SDDM giriş ekranı: WhiteSur-light (Qt6). whitesur-kde 2024-11-18, breeze bileşenlerindeki
  # VirtualKeyboardLoader'ı kullanıyor; Plasma 6.8'de o tip kaldırıldı, breeze temasının kendi
  # VirtualKeyboard.qml'ine taşındı → tema yüklenmiyor, SDDM yedek temaya düşüyordu (19 Kas 2026,
  # sddm-greeter-qt6 --test-mode). Breeze'in dosyası kopyalanıp çağrı ona çevrilir. Ayrı ad: whitesur-kde
  # de systemPackages'ta, aynı dizin adı buildEnv'de çakışır.
  sddmTheme = "macos";
  sddmThemePkg = pkgs.runCommand "sddm-theme-macos" { } ''
    src=${pkgs.whitesur-kde}/share/sddm/themes/WhiteSur-light
    breeze=${kde.plasma-desktop}/share/sddm/themes/breeze
    dst=$out/share/sddm/themes/${sddmTheme}
    mkdir -p $dst
    cp -r $src/. $dst/
    chmod -R u+w $dst
    cp $breeze/VirtualKeyboard.qml $breeze/QtVirtualKeyboard.qml $dst/
    substituteInPlace $dst/Main.qml --replace-fail "VirtualKeyboardLoader {" "VirtualKeyboard {"
    substituteInPlace $dst/metadata.desktop \
      --replace-fail "Theme-Id=WhiteSur-light" "Theme-Id=${sddmTheme}"
    # Duvar kağıdı: masaüstüyle aynı WhiteSur (açık).
    cp ${pkgs.whitesur-kde}/share/wallpapers/WhiteSur-light/contents/images/3840x2160.jpg $dst/background.jpeg
  '';

  # WhiteSur-dark simge teması upstream'de `Inherits=hicolor,breeze` (açık tema simgeleri!) ve
  # `icon-theme.cache -> ../WhiteSur/icon-theme.cache` ile geliyor; karanlık temaya geçince
  # eksik simgeler koyu-üstüne-koyu kalıp bozuluyordu (19 Kas 2026). Miras `breeze-dark,WhiteSur,hicolor`
  # yapılır ve WhiteSur-dark'ın kendi önbelleği üretilir.
  whitesurIcons = pkgs.whitesur-icon-theme.overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
      substituteInPlace $out/share/icons/WhiteSur-dark/index.theme \
        --replace-fail "Inherits=hicolor,breeze" "Inherits=breeze-dark,WhiteSur,hicolor"
      rm -f $out/share/icons/WhiteSur-dark/icon-theme.cache
      gtk-update-icon-cache -f -t $out/share/icons/WhiteSur-dark || true
    '';
  });
in
{
  options.desktop.plasma = {
    enable = lib.mkEnableOption "KDE Plasma 6 (macOS temalı, ablanın oturumu)";
    forceUsers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "SDDM'de seçilen oturumdan bağımsız olarak her zaman Plasma'ya giren kullanıcılar.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.desktopManager.plasma6.enable = true;

    # qt.enable AÇIK kalmalı: QT_PLUGIN_PATH ve QML2_IMPORT_PATH'i (/run/current-system/sw/lib/qt-6/{plugins,qml})
    # o kurar; kapatılırsa plasmashell QML modüllerini (activityswitcher, folder vb.) hiç bulamaz (19 Kas 2026).
    # Stylix'in NixOS Qt hedefi kapatılır (yoksa plasma6.enable'ı görüp sistem geneline QT_QPA_PLATFORMTHEME=kde
    # ve QT_STYLE_OVERRIDE=breeze yazar → zixar'ın Hyprland Qt temasını ve ablanın Kvantum'unu ezer).
    # zixar kendi Qt değişkenlerini HM Stylix'ten alır; abla Plasma'da XDG_CURRENT_DESKTOP=KDE + kdeglobals kullanır.
    stylix.targets.qt.enable = false;

    # Gereksiz/kafa karıştırıcı varsayılanlar: PIM (KMail/Akonadi), ekran okuyucu, Plasma tarayıcı köprüsü.
    programs.kde-pim.enable = false;
    services.orca.enable = false;
    environment.plasma6.excludePackages = with kde; [
      plasma-browser-integration
      elisa       # müzik: VLC yeter
      khelpcenter
      konsole     # terminal: ablaya gerekmiyor, KRunner/menüde kalabalık yapıyor
    ];

    # Plasma modülü fontconfig varsayılanlarını (Noto/Hack) liste olarak ekliyor; Stylix'in sırası korunsun
    # diye zixar'ın değerleri mkForce ile sabit (ablanın Plasma'sı yazı tipini kendisi seçer: home/abla).
    fonts.fontconfig.defaultFonts = lib.mkForce {
      monospace = [ config.stylix.fonts.monospace.name ];
      sansSerif = [ config.stylix.fonts.sansSerif.name ];
      serif = [ config.stylix.fonts.serif.name ];
      emoji = [ config.stylix.fonts.emoji.name ];
    };

    # Plasma'nın portal eşlemesi açıkça (Hyprland'in config.hyprland'i ayrı kalır).
    xdg.portal.config.kde.default = [ "kde" "gtk" ];

    environment.systemPackages = with pkgs; [
      # macOS görünümü: Plasma/Aurorae/Kvantum/renk/SDDM teması + GTK, simge, imleç.
      whitesur-kde
      whitesur-gtk-theme
      whitesurIcons
      apple-cursor
      kde.qtstyleplugin-kvantum
      sddmThemePkg

      # Gündelik uygulamalar (Finder = Dolphin, Önizleme = Okular/Gwenview Plasma'dan gelir).
      firefox
      libreoffice-qt
      hunspellDicts.tr_TR
      vlc
      kde.kcalc
      kde.kcharselect
      kde.filelight
      kde.partitionmanager
      kde.kdeconnect-kde
    ];

    # Kor Merkezi simgeleri için material-symbols eklendi.
    fonts.packages = with pkgs; [ inter material-symbols ];

    # Ablanın etkin oturumunda kapatma / yeniden başlatma / uyku eylemleri parola sormasın.
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (subject.user == "abla" && subject.active &&
            (action.id == "org.freedesktop.login1.power-off" ||
             action.id == "org.freedesktop.login1.power-off-multiple-sessions" ||
             action.id == "org.freedesktop.login1.power-off-ignore-inhibit" ||
             action.id == "org.freedesktop.login1.reboot" ||
             action.id == "org.freedesktop.login1.reboot-multiple-sessions" ||
             action.id == "org.freedesktop.login1.reboot-ignore-inhibit" ||
             action.id == "org.freedesktop.login1.suspend" ||
             action.id == "org.freedesktop.login1.suspend-multiple-sessions" ||
             action.id == "org.freedesktop.login1.suspend-ignore-inhibit")) {
          return polkit.Result.YES;
        }
      });
    '';

    # Giriş ekranındaki profil resmi (SDDM + Plasma kullanıcı ayarı AccountsService'ten okur). `L`: yalnız
    # yoksa oluşturur; Sistem Ayarları'ndan başka resim seçilirse ezilmez.
    systemd.tmpfiles.rules = map (u:
      "L /var/lib/AccountsService/icons/${u} - - - - ${kde.plasma-workspace}/share/plasma/avatars/photos/Sunflower.png"
    ) cfg.forceUsers;

    # SDDM teması: ortak giriş ekranı. Tema QML'i breeze bileşenleri + Qt5Compat ister.
    services.displayManager.sddm = {
      theme = sddmTheme;
      extraPackages = with kde; [ plasma-workspace qt5compat ];
    };

    # Telefon eşleştirme (KDE Connect) portları; yalnız yerel ağ.
    networking.firewall = rec {
      allowedTCPPortRanges = [ { from = 1714; to = 1764; } ];
      allowedUDPPortRanges = allowedTCPPortRanges;
    };
  };
}
