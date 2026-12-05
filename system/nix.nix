{ config, lib, ... }:

let
  # Kor Merkezi → Nix ve sistem → Temizlik.
  inherit ((import ../lib/kor { inherit lib; }).v.nix) gc optimise;
in
{
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];

    # trusted-users'ta @wheel YOK (21 Eki 2026): trusted kullanıcı daemon'a imzasız yol ve
    # keyfi substituter verebilir = parolasız root eşdeğeri. Eski gerekçe ("flake nixConfig
    # önbellekleri için şart") geçersizdi: accept-flake-config=false, flake.nix'te nixConfig
    # yok, önbellekler sistem düzeyinde (aşağıda). nh os build/switch sudo ile root'ta
    # çalışır; kullanıcı olarak nix build/eval güvenilmez kullanıcıyla da çalışır.
    trusted-users = lib.mkForce [ "root" ];

    # Depo dolmadan otomatik çöp toplama eşikleri (20 GiB altında tetikle, 50 GiB'ye dek temizle).
    min-free = 20 * 1024 * 1024 * 1024;
    max-free = 50 * 1024 * 1024 * 1024;

    # Proton-CachyOS ikilileri (chaotic/nyx; usr/steam.nix, usr/dlss5.nix). Önbellek hash'leri
    # nyx'in kendi nixpkgs pin'ine bağlı, bu yüzden flake'te follows YOK. cache.nixos.org
    # NixOS varsayılanından gelir; burada yalnız eklenir.
    extra-substituters = [ "https://nyx-cache.chaotic.cx/" ];
    extra-trusted-public-keys = [ "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk=" ];

    # Üçüncü taraf önbellek düşerse switch takılmasın: 5 s'de vazgeç, fallback.
    connect-timeout = 5;
    fallback = true;

    download-buffer-size = 256 * 1024 * 1024;

    # warn-dirty bilerek varsayılan (açık): kirli ağaçtan switch'te "Git tree is dirty"
    # görünür; system.configurationRevision (flake.nix) de dirtyRev'i kaydeder.
  };

  # Hardlink tekilleştirme yalnız haftalık: auto-optimise-store her derlemeyi senkron yavaşlatır.
  nix.optimise = {
    automatic = optimise;
    dates = [ "weekly" ];
  };

  nix.channel.enable = false;

  programs.nh = {
    enable = true;
    clean.enable = gc.enable;
    clean.extraArgs = "--keep-since ${gc.keepSince} --keep ${toString gc.keep}";
    flake = "${config.users.users.zixar.home}/nixos-zixar";
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # nix-ld: FHS varsayan ikililer (npm/pip yerel modülleri, VS Code sunucusu, uv Python'ları).
  programs.nix-ld.enable = true;
}
