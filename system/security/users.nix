{ pkgs, ... }:

{
  programs.fish.enable = true;

  users.users.zixar = {
    isNormalUser = true;
    description  = "zixar";
    extraGroups  = [ "networkmanager" "wheel" ];
    shell        = pkgs.fish;
    # Hermes gateway kapatıldığı ve çok kullanıcılı oturumlarda PipeWire/BT çakışmasını önlemek için kapalı.
    linger       = false;
    packages = with pkgs; [
      bitwarden-desktop
      nautilus
    ];

  };

  # Abla: yalnız macOS temalı Plasma (system/desktop/plasma.nix, home/abla/). sudo (wheel) yok.
  # İlk parola elle: `sudo passwd abla`.
  users.users.abla = {
    isNormalUser = true;
    description  = "Abla";
    extraGroups  = [ "networkmanager" "audio" "video" ];
  };
}
