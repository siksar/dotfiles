{ lib, ... }:

let
  # Kor Merkezi → Nix ve sistem → Temizlik.
  inherit ((import ../lib/kor { inherit lib; }).v.nix) gc optimise;
in
{
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];

    # trusted: flake nixConfig önbellekleri (extra-substituters) için şart.
    trusted-users = [ "root" "@wheel" ];

    # Üçüncü taraf önbellek düşerse switch takılmasın: 5 s'de vazgeç, fallback.
    connect-timeout = 5;
    fallback = true;

    download-buffer-size = 256 * 1024 * 1024;

    warn-dirty = false;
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
    flake = "/home/zixar/nixos-zixar";
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # nix-ld: FHS varsayan ikililer (npm/pip yerel modülleri, VS Code sunucusu, uv Python'ları).
  programs.nix-ld.enable = true;
}
