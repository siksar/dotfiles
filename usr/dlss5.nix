# DLSS 5 (Neural Rendering) — lib/dlssnr.nix katmanı + yardımcısı, Proton-CachyOS runner'ıyla.
# Kullanım: Steam launch options → GR_DLSS5=1 gamerun %command%  (ya da ~/.config/gamerun/<appid>.env)
#   gamerun yardımcıyı başlatır, katmanı yalnız oyuna açar, çıkışta yardımcıyı durdurur.
#   Hyprland: Super+F9 canlı aç/kapa, Super+Shift+F9 ayar penceresi (dlssnr-gui).
# Model (nvngx_dlssnr.dll) paketlenmez: dlssnr-helper import-binaries <dll'in olduğu klasör>.
# Ölçüm 17 Eki 2026 (vkcube, RTX 5060, model 310.8.0.0, optical flow açık): model 1264x1536'da
# ~14 ms eval, kare başı toplam ~18 ms; workingscale 0.5 (632x768) → ~5.5 ms. 2560x1600 tam ölçekte
# kabaca ~30 ms beklenir (ölçülmedi) → 5060'ta workingscale 0.5–0.7 mantıklı başlangıç.
{ pkgs, inputs, config, ... }:

let
  dlssnr = import ../lib/dlssnr.nix {
    inherit pkgs;
    proton = inputs.chaotic.packages.${pkgs.stdenv.hostPlatform.system}.proton-cachyos-bin_edge;
    steam-run = config.programs.steam.package.run;
  };
in
{
  # Katman manifestleri /run/current-system/sw/share/vulkan/implicit_layer.d'ye iner (XDG_DATA_DIRS);
  # enable_environment VKLayer_DLSS5=1 olmadan hiçbir sürece yüklenmez.
  environment.systemPackages = [ dlssnr ];
}
