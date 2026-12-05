{ lib, pkgs, ... }:

let
  # Kor Merkezi (lib/kor): uygulama modüllerini aç/kapa + ek kullanıcı paketleri (configuration.nix'teki gibi).
  kor = (import ./lib/kor { inherit lib; }).v;
  on = cond: path: lib.optional cond path;
in
{
  imports = lib.flatten [
    ./home/shell/fish.nix
    ./home/shell/starship.nix
    ./home/shell/kitty.nix
    ./home/shell/ghostty.nix
    ./home/shell/tmux.nix
    ./home/shell/nix-index.nix

    ./home/desktop/hyprland

    (on kor.apps.vesktop ./home/apps/vesktop.nix)
    (on kor.apps.zen ./home/apps/zen.nix)
    (on kor.apps.helium ./home/apps/helium.nix)
    ./home/apps/adam.nix
    (on kor.apps.brave ./home/apps/brave.nix)
    (on kor.apps.media ./home/apps/media.nix)
    (on kor.apps.games ./home/apps/games.nix)
    (on kor.apps.minecraft ./home/apps/minecraft.nix)
    (on kor.apps.emu ./home/apps/emu.nix)
    (on kor.apps.lutris ./home/apps/lutris.nix)
    (on kor.apps.opencode ./home/apps/opencode.nix)
    (on kor.apps.jcode ./home/apps/jcode.nix)
    (on kor.apps.antigravity ./home/apps/antigravity.nix)
    (on kor.apps.downloads ./home/apps/downloads.nix)
    (on kor.apps.streamrip ./home/apps/streamrip.nix)
    (on kor.apps.lollypop ./home/apps/lollypop.nix)
    (on kor.apps.syncthing ./home/apps/syncthing.nix)
    (on kor.apps.backup ./home/apps/backup.nix)

    # Hermes Agent: CLI + Telegram gateway (sırlar ~/.secrets/hermes.env).
    ./home/apps/hermes.nix

    # Kor Merkezi: bu ayarların GUI'si + korctl + gece kipi.
    ./home/apps/kor-center.nix
  ];

  # Kor Merkezi → Paketler → Kullanıcı paketleri (nixpkgs adı; bulunamayan uyarıyla atlanır).
  home.packages = lib.concatMap (a:
    let p = lib.attrByPath (lib.splitString "." a) null pkgs; in
    if p == null then lib.warn "kor: nixpkgs'te '${a}' yok, atlandı" [ ] else [ p ]) kor.packages.home;

  home.username      = "zixar";
  home.homeDirectory = "/home/zixar";
  home.stateVersion  = "26.05";
  programs.home-manager.enable = true;

  # UWSM Hyprland rice'ı (home/desktop/hyprland/tenhour.nix): "10hour" sade waybar + rofi
  # (25 Eki 2026 deneme), "kor" (Kairos adası) 5 Kas 2026'da kaldırıldı.
  hypr.rice = "10hour";
  # 10Hour'un adası: "waybar" = eski waybar adası (25 Eki 2026 geri istendi),
  # "omarchy" = omarchy-dynamic-island, "own" = tenhour/island.qml.
  hypr.tenhourIsland = "waybar";

  # qtct: Stylix'in 'gnome' Qt platformu desteklenmiyor (eval uyarısı).
  stylix.targets.qt.platform = "qtct";
  # rofi yok; hedef açıkken eski seçenek adıyla uyarı basıyor.
  stylix.targets.rofi.enable = false;

  programs.bash.enable = true;

  # .bashrc'nin etkileşimsiz `return`'ü hm-setup-env'i (bash -el) öldürüyordu → yalnız
  # etkileşimli kabukta içer. text mkDefault olduğundan source force'lanmalı.
  home.file.".bash_profile".source = lib.mkForce (pkgs.writeText "bash_profile" ''
    # include .profile if it exists
    if [[ -f ~/.profile ]]; then . ~/.profile; fi

    # include .bashrc if it exists — YALNIZ etkileşimli kabukta
    if [[ $- == *i* && -f ~/.bashrc ]]; then . ~/.bashrc; fi
  '');
}
