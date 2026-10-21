# OpenCode + NVIDIA NIM. API anahtarı secrets/opencode.env'de (store'a sır yazma).
# Model listesi burada TUTULMAZ: plugins/nvidia-nim-catalog.js canlı NIM listesine keser;
# config override'ları kancadan sonra uygulanır, `models` eklemek zinciri bozar.
#
# Anahtar YALNIZ opencode sürecine girer: sarmalayıcı dosyayı çalışma anında okur
# ve exec eder. Eskiden `programs.bash.profileExtra` ile ihraç ediliyordu;
# hm-setup-env (`bash -el`) oturum ortamını oradan kurduğu için anahtar
# `systemctl --user show-environment`'a ve oradan her uygulamaya (tarayıcı, ajan
# kabukları) miras kalıyordu (06-ag-guvenlik.md, 21 Eki 2026'da doğrulandı).
# Store'a yalnız dosyanın YOLU girer, içeriği değil.
{ pkgs, lib, ... }:

let
  envFile = "/etc/nixos/secrets/opencode.env";

  # Aynı adlı sistem paketi (configuration.nix) de PATH'te; per-user profil
  # /run/current-system/sw/bin'den önce geldiği için bu sarmalayıcı kazanır.
  opencode = pkgs.writeShellScriptBin "opencode" ''
    if [ -r ${envFile} ]; then
      set -a
      # shellcheck disable=SC1091
      . ${envFile}
      set +a
    else
      echo "opencode: ${envFile} yok; NVIDIA NIM anahtarsız açılıyor" >&2
    fi
    exec ${lib.getExe pkgs.opencode} "$@"
  '';
in
{
  home.packages = [ opencode ];

  xdg.configFile = {
    "opencode/opencode.json".text = builtins.toJSON {
      "$schema" = "https://opencode.ai/config.json";
      provider.nvidia = {
        npm = "@ai-sdk/openai-compatible";
        name = "NVIDIA NIM";
        options = {
          baseURL = "https://integrate.api.nvidia.com/v1";
          apiKey = "{env:NVIDIA_API_KEY}";
        };
      };
      # Seçenekler: opencode models | grep '^nvidia/'
      model = "nvidia/nvidia/nemotron-3-super-120b-a12b";
    };

    # Dizin adı ÇOĞUL (plugins/); tekil plugin/ yüklenmiyor.
    "opencode/plugins/nvidia-nim-catalog.js".text = builtins.readFile ./opencode-nim-catalog.js;
  };
}
