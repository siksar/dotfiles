{ pkgs, inputs, ... }:

{
  networking.firewall.interfaces =
    let
      lan = {
        allowedTCPPortRanges = [ { from = 27036; to = 27037; } ];
        allowedTCPPorts = [ 27040 ];
        allowedUDPPortRanges = [ { from = 27031; to = 27036; } ];
      };
    in
    {
      eno1 = lan;
      wlan0 = lan;
    };

  programs.steam = {
    enable = true;
    # Proton: proton-ge-bin varsayılan; proton-cachyos inatçı DX12 oyunları için.
    extraCompatPackages = [
      pkgs.proton-ge-bin
      inputs.chaotic.packages.${pkgs.stdenv.hostPlatform.system}.proton-cachyos
    ];
    protontricks.enable = true;
    # Vulkan GPU0 = 860M: Steam'in arka plan shader derlemesi (fossilize_replay --device-index 0)
    # oyunların koşmadığı iGPU'ya derliyordu (26 Eki: shadercache'te RADV 130 MB, kova KRACKAN1).
    # Mesa device_select RTX'i başa alır; gamescope oturumu --prefer-vk-device ile iGPU'da kalır.
    package = pkgs.steam.override {
      extraEnv.MESA_VK_DEVICE_SELECT = "10de:2d19";
    };
    # Remote Play (Steam Link / telefon) ve LAN'da oyun aktarımı (başka PC'den indirme yerine kopya).
    # openFirewall tüm arayüzleri açardı; yukarıda yalnız eno1/wlan0'a aynı portlar elle açılır
    # (Remote Play TCP 27036-27037 + UDP 27031-27036, LAN aktarımı TCP 27040).
    remotePlay.openFirewall = false;
    localNetworkGameTransfers.openFirewall = false;
    # gamerun'ı pressure-vessel kum havuzuna koyar (/usr/bin/gamerun).
    extraPackages = [ (import ../lib/gamerun.nix { inherit pkgs; }) ];

    # SDDM'de "Steam (gamescope)" oturumu: SteamOS gibi Big Picture, compositor = gamescope (DRM).
    # Panel iGPU'da → gamescope oraya; oyunlar launch options'taki gamerun ile dGPU'da.
    gamescopeSession = {
      enable = true;
      args = [
        "--prefer-vk-device" "1002:1114"
        "-W" "2560" "-H" "1600" "-r" "165"
        "--adaptive-sync"
        "--mangoapp"
      ];
    };
  };

  # MFG araçları (lib/mfg.nix): mfgctl (Streamline yükseltme, OptiScaler fork'u → DLSS-G/MFG) PATH'te;
  # lsfg-vk katmanı explicit manifest olarak — yalnız gamerun GR_LSFG'de VK_INSTANCE_LAYERS'la yüklenir.
  environment.systemPackages = with (import ../lib/mfg.nix { inherit pkgs; }); [ mfgctl lsfgLayer ];

  # Elle kullanım için (gamerun GR_GS kendi store yolunu kullanır). capSysNice YOK: setcap'li
  # sarmalayıcı Steam'in bwrap kum havuzunda (no_new_privs) açılamıyor.
  programs.gamescope.enable = true;

  # Xbox kablosuz (Bluetooth) pad: rumble, tetik titreşimi, doğru tuş haritası.
  hardware.xpadneo.enable = true;

  # Denetleyiciler: Steam'in kendi kuralları (hardware.steam-hardware) yalnız Valve/temel
  # pad'leri kapsar; bu set 8BitDo, DualSense, Switch Pro vb.'yi Steam dışı (Heroic,
  # emülatörler) için de hidraw/uinput'a açar. uinput: sanal pad (Steam Input, Proton).
  services.udev.packages = [ pkgs.game-devices-udev-rules ];
  hardware.uinput.enable = true;

  # Kart düşürme (ArchiSteamFarm): kartı kalan satın alınmış oyunları sırayla "oynuyor" gösterir; gerçek
  # oyun açılınca kendiliğinden bekler. Arayüz http://127.0.0.1:1242 (yalnız localhost, IPC şifresi yok).
  # Şifre config'de YOK: bot şifre isteyince web arayüzü sorar, Steam Guard kodu da oradan girilir; ASF
  # sonra yenileme jetonunu /var/lib/archisteamfarm'da saklar (jeton düşerse arayüz yeniden sorar).
  # Config dosyaları her başlatmada buradan yeniden yazılır, web arayüzündeki ayar değişikliği kalıcı değil.
  services.archisteamfarm = {
    enable = true;
    bots.zixar = {
      username = "schmerzier";
      settings = {
        # ASF Steam grubuna katılma / profil duyurusu yapma.
        RemoteCommunication = 0;
        # Offline: ana hesap; arkadaşlar sürekli "Oynuyor: X" görmesin, durumu Steam istemcisi yönetsin.
        # Kart düşmesi oturum açmadan da sayılır (ASF wiki, OnlineStatus).
        OnlineStatus = 0;
        # 16 SkipRefundableGames (iade süresindeki oyuna dokunma) + 256 AutoUnpackBoosterPacks.
        # Laptop sürekli açık: ShutdownOnFarmingFinished yok, ASF yeni alınan oyunları kendisi yakalar.
        FarmingPreferences = 16 + 256;
      };
    };
  };

  # Proton-CachyOS binary cache (chaotic): system/nix.nix'te tanımlı.
}
