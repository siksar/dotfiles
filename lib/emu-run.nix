# emu-run — dGPU PRIME offload zincirine emülatör delegesi (RPCS3 / shadPS4 / KytyPS5).
# home/apps/emu.nix ve home/apps/lutris.nix paylaşır; drv'si taşımadan önceki emu.nix ile aynı.
{ pkgs }:

let
  # PATH'e değil store yoluna bağlı: PATH'teki başka bir `gamerun` (ya da yokluğu) sarmalayıcıyı bozmasın.
  gamerun = "${import ./gamerun.nix { inherit pkgs; }}/bin/gamerun";
  kytyps5 = import ./kytyps5.nix { inherit pkgs; };
in
pkgs.writeShellScriptBin "emu-run" ''
  # emu-run — dGPU PRIME offload zincirine emülatör delegesi
  # Kullanım: emu-run {rpcs3|shadps4|kyty} [argümanlar...]
  # PRIME env gamerun'dan miras (exec eder; gamemode kullanılmaz, bkz. lib/gamerun.nix). Proton env'leri native
  # Vulkan emülatörlerinde no-op → RPCS3/shadps4'de zararsız.
  case "$1" in
    rpcs3)   shift; exec ${gamerun} ${pkgs.rpcs3}/bin/rpcs3 "$@" ;;
    shadps4) shift; exec ${gamerun} ${pkgs.shadps4}/bin/shadps4 "$@" ;;
    # Launcher kyty_emulator'ı alt süreç açar; PRIME/gamerun env'i ona miras kalır.
    kyty)    shift; exec ${gamerun} ${kytyps5}/bin/kyty_launcher "$@" ;;
    *)
      echo "emu-run: bilinmeyen emülatör: $1" >&2
      echo "Kullanım: emu-run {rpcs3|shadps4|kyty} [argümanlar...]" >&2
      exit 2
      ;;
  esac
''
