# MFG (DLSS 4.5 çoklu kare üretimi) araçları — gamerun'ın oyun dosyasına dokunan kısmı.
#   streamline : NVIDIA Streamline SDK'nın resmî zip'i (github.com/NVIDIA-RTX/Streamline), yalnız
#                bin/x64 üretim DLL'leri (development/ değil). İmzalı, değiştirilmeden kopyalanır.
#   optiscaler : OptiScaler'ın wilsjo2 fork'u (GPL-3.0, CI derlemesi). Ana proje (0.9.4) FG çıkışı
#                olarak yalnız FSR-FG/XeFG veriyor; fork'ta FGOutput=dlssg var → oyunun upscaler
#                girdisinden (DLSS/FSR2+/XeSS) NVIDIA'nın kendi FG/MFG'si. NR (DLSS 5) kapalı kurulur.
#   lsfgLayer  : lsfg-vk (Lossless Scaling FG) manifesti EXPLICIT katman olarak → yalnız gamerun
#                GR_LSFG istediğinde VK_INSTANCE_LAYERS'la yüklenir (paketin kendisi implicit/GLOBAL:
#                sistem geneline koyulsa her Vulkan uygulamasına girerdi).
#   mfgctl     : sl-upgrade (oyunun eski Streamline'ını yedekleyip yükseltir) + opti (fork'u oyuna
#                kurar/kaldırır/ayarlar) + status. Ayrıntı: lib/mfg/mfgctl.py başı.
# Tüketiciler: lib/gamerun.nix (sl-upgrade, opti algılama) + usr/steam.nix (PATH, katman manifesti).
{ pkgs }:

let
  streamlineVersion = "2.14.16";
  optiVersion = "0.8.91";

  streamline = pkgs.stdenvNoCC.mkDerivation {
    pname = "streamline-runtime";
    version = streamlineVersion;
    src = pkgs.fetchurl {
      url = "https://github.com/NVIDIA-RTX/Streamline/releases/download/v${streamlineVersion}/streamline-sdk-v${streamlineVersion}.zip";
      hash = "sha256-MgQeUdsMq3CaJxtyo1IoG2kMKrvWaagngJQBpd0jlWs=";
    };
    nativeBuildInputs = [ pkgs.unzip ];
    unpackPhase = "unzip -q $src 'bin/x64/*' license.txt 3rd-party-licenses.md -x 'bin/x64/development/*'";
    installPhase = ''
      d=$out/share/streamline
      mkdir -p $d
      cp bin/x64/sl.*.dll bin/x64/nvngx_*.dll $d/
      cp license.txt $d/Streamline-LICENSE.txt
      cp 3rd-party-licenses.md $d/Streamline-3rd-party-licenses.md
      cp bin/x64/*.license.txt $d/ 2>/dev/null || true
    '';
  };

  optiscaler = pkgs.stdenvNoCC.mkDerivation {
    pname = "optiscaler-dlssg";
    version = optiVersion;
    src = pkgs.fetchurl {
      url = "https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass/releases/download/v${optiVersion}/OptiScaler-NR-v${optiVersion}.zip";
      hash = "sha256-GaKFK7P4jgkHXjzMZuAxjFLoOlkB2QIKEDhK5J1Z/3c=";
    };
    nativeBuildInputs = [ pkgs.unzip ];
    unpackPhase = "mkdir s && cd s && unzip -q $src";
    installPhase = ''
      sha256sum -c --quiet SHA256SUMS.txt
      d=$out/share/optiscaler
      mkdir -p $d
      cp -r OptiScaler.dll OptiScaler.ini OptiScaler Licenses LICENSE $d/
    '';
  };
in
{
  mfgctl = pkgs.writers.writePython3Bin "mfgctl" { flakeIgnore = [ "E501" "E265" "E741" "W503" ]; }
    (builtins.replaceStrings [ "@STREAMLINE@" "@OPTISCALER@" ]
      [ "${streamline}/share/streamline" "${optiscaler}/share/optiscaler" ]
      (builtins.readFile ./mfg/mfgctl.py));

  lsfgLayer = pkgs.runCommand "lsfg-vk-explicit" { } ''
    d=$out/share/vulkan/explicit_layer.d
    mkdir -p $d
    ${pkgs.jq}/bin/jq 'del(.layer.disable_environment)' \
      ${pkgs.lsfg-vk}/share/vulkan/implicit_layer.d/VkLayer_LSFGVK_frame_generation.json \
      > $d/VkLayer_LSFGVK_frame_generation.json
  '';
}
