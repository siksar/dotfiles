# Hyprland — yalnız sistem katmanı (compositor + UWSM + hyprlock PAM + DRM seçimi); HM: home/desktop/hyprland/.
# Greeter'da doğru girdi "Hyprland (uwsm-managed)"; düz girdide HM servisleri gelmez.
{ config, lib, pkgs, ... }:

let
  cfg = config.desktop.hyprland;
in
{
  options.desktop.hyprland.enable = lib.mkEnableOption
    "Hyprland — tek masaustu oturumu (UWSM, Lua config)";

  config = lib.mkIf cfg.enable {
    # xdg.portal.wlr varsayılan kapalı kalır: global wlr portalı Hyprland ScreenCast isteklerini kapabiliyor.
    programs.hyprland = {
      enable = true;
      withUWSM = true;
    };

    # Kaldırılan eski masaüstü modülünden devralındı (5 Kas 2026): gvfs (dosya yöneticisi: MTP/ağ bağlama) ve
    # Hyprland + GTK portal eşlemesi (dosya seçici).
    services.gvfs.enable = true;
    xdg.portal = {
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
      config.hyprland.default = [ "hyprland" "gtk" ];
    };

    # hyprlock PAM servisi şart; yoksa kilit parolayı hiç kabul etmez.
    programs.hyprlock.enable = true;

    # Modülün sistem hypridle'ı KAPALI: wants-symlink'i greeter oturumuna sızıyordu. Tek sahibi HM (session.nix).
    services.hypridle.enable = lib.mkForce false;

    # AQ_DRM_DEVICES: ':' ile bölünür, her parça DOSYA YOLU (iki nokta içermeyen symlink).
    # İlk kart birincil (render) = paneli süren kart; symlink'ler aero-mux-detect'ten (arch/aerox16/mux.nix),
    # hibritte iGPU, MUX dGPU'dayken NVIDIA. hl.env geç kalır (aquamarine config'ten önce kurulur).
    environment.sessionVariables.AQ_DRM_DEVICES =
      if config.desktop.externalDisplay.enable then
        "/dev/dri/gpu-primary:/dev/dri/gpu-secondary"
      else
        "/dev/dri/gpu-primary";
  };
}
