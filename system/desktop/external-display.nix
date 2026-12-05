# Harici ekran (HDMI): port muxsuz, dGPU'da (64:00.0). Bayrak iki DRM guard'ını gevşetir; render
# iGPU'da kalır. Kapatmak oturum yeniden başlatma ister (env PAM'den).
{ lib, ... }:

{
  options.desktop.externalDisplay.enable = lib.mkEnableOption ''
    harici ekran (HDMI) — compositor dGPU'nun DRM node'unu da acar.
    HDMI portu bu makinede MUXSUZ ve dogrudan NVIDIA dGPU'ya bagli;
    guard acikken o konektor hic surulemez
  '';
}
