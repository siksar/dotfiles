{ pkgs, inputs, ... }:

{
  programs.steam = {
    enable = true;
    # Proton: proton-ge-bin varsayılan; proton-cachyos inatçı DX12 oyunları için.
    extraCompatPackages = [
      pkgs.proton-ge-bin
      inputs.chaotic.packages.${pkgs.stdenv.hostPlatform.system}.proton-cachyos
    ];
    protontricks.enable = true;
    # Remote Play (Steam Link / telefon) ve LAN'da oyun aktarımı (başka PC'den indirme yerine kopya).
    remotePlay.openFirewall = true;
    localNetworkGameTransfers.openFirewall = true;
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

  # Proton-CachyOS binary cache (chaotic).
  nix.settings = {
    substituters = [ "https://nyx-cache.chaotic.cx/" ];
    trusted-public-keys = [ "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk=" ];
  };
}
