# RPCS3 + shadPS4 + KytyPS5 (PS5); emu-run → gamerun. dGPU: GR_GPU=nvidia emu-run rpcs3.
{ pkgs, ... }:

let
  emu-run = import ../../lib/emu-run.nix { inherit pkgs; };
  kytyps5 = import ../../lib/kytyps5.nix { inherit pkgs; };
in
{
  home.packages = [
    pkgs.rpcs3
    pkgs.shadps4
    emu-run
    kytyps5
  ];

  # Arşiv .desktop getirmiyor; girdi doğrudan emu-run'dan açar → KytyPS5 gamerun zincirinde (dGPU, game-perf).
  xdg.desktopEntries.kytyps5 = {
    name = "KytyPS5";
    genericName = "PlayStation 5 emülatörü";
    exec = "${emu-run}/bin/emu-run kyty";
    icon = "applications-games";
    categories = [ "Game" "Emulator" ];
  };

  # .desktop başlatıcıları PRIME env'i vermez (iGPU); dGPU için terminalden emu-run.
}
