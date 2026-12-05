# dlssnr — DLSS 5 Neural Rendering (NGX feature 18) için Linux Vulkan katmanı + yardımcı.
# Kaynak: github.com/bmitch87/DLSS5VKLayer (AGPL-3.0), resmî sürüm tarball'ı (public varyant).
# Katman yalnız glibc'ye bağlı → patchelf gerekmez; GUI Qt6 ister (autoPatchelf).
#
# Akış: oyunun sunduğu kare (DXVK/VKD3D → Vulkan swapchain) katmanda yakalanır, /dev/shm/dlssnr-$UID
# paylaşımlı belleğiyle Proton altında koşan dlssnr_helper.exe'ye gider, NGX feature 18 ile işlenip
# geri döner. Hareket vektörü yoksa VK_NV_optical_flow ile sentezlenir → DLSS'siz oyunlarda da
# (Sekiro, KCD) çalışır. Yardımcı yoksa ya da model yüklenemezse katman kareyi olduğu gibi geçirir.
#
# NVIDIA'nın nvngx_dlssnr.dll'i (modelin kendisi) PAKETTE YOK, resmî SDK'da da yok (310.9.16
# yalnız dlss/dlssd/dlssg); yalnız DLSS 5'i resmî destekleyen oyunlarla geliyor. Kullanıcı kendi
# kopyasını içe aktarır: dlssnr-helper import-binaries <klasör>  (ya da dlssnr-gui → dişli).
#
# Proton dışarıdan (Steam'siz) koşuyor: NixOS'ta FHS gerektiği için steam-run ile sarılır.
# Runner = Proton-CachyOS (DXVK-NVAPI + nvofapi64 içinde). Ölçüm 17 Eki 2026: cachyos-11.0-20261005
# → "context ready", RTX 5060 + optical flow + transport import tamam; GE-Proton11-7 → başlangıçta
# yığın taşması (virtual_setup_exception stack overflow), helper exit 1. Valve Proton hedef değil.
# proton: steamcompattool kökü (içinde ./proton betiği). Tüketici: usr/dlss5.nix.
{ pkgs, proton, steam-run ? pkgs.steam-run }:

let
  version = "0.3.1-2";

  # Runner yolu config.ini'ye /run/current-system üzerinden yazılır, store yolu değil →
  # rebuild sonrası eski Proton'a takılmaz.
  dlssnrProton = pkgs.writeShellScriptBin "dlssnr-proton" ''
    # dlssnr-helper bunu runner_type=proton olarak "<bu> run dlssnr_helper.exe" diye çağırır.
    # Oturumun iGPU yalıtımını (uwsm/env-hyprland) kaldır: NGX / VK_NV_optical_flow dGPU ister.
    unset VK_LOADER_DRIVERS_DISABLE VK_DRIVER_FILES VK_ICD_FILENAMES __EGL_VENDOR_LIBRARY_FILENAMES
    exec ${steam-run}/bin/steam-run ${proton}/proton "$@"
  '';

  unwrapped = pkgs.stdenv.mkDerivation {
    pname = "dlssnr";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://github.com/bmitch87/DLSS5VKLayer/releases/download/${version}/dlssnr-${version}-linux-x86_64.tar.gz";
      hash = "sha256-Q/0AFyCj4VcEwbuOoDx2i0BuBYyOsoWasOvIs81I+VU=";
    };

    nativeBuildInputs = [ pkgs.autoPatchelfHook pkgs.qt6.wrapQtAppsHook ];
    buildInputs = [ pkgs.qt6.qtbase pkgs.qt6.qtwayland ];
    dontAutoPatchelf = true;   # aşağıda yalnız GUI
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      r=root/usr
      mkdir -p $out/lib $out/bin $out/share/vulkan/implicit_layer.d $out/share/applications
      cp -a $r/lib64/dlssnr $out/lib/dlssnr
      install -m755 $r/bin/dlssnr-helper $out/bin/dlssnr-helper
      install -m755 $r/bin/dlssnr-gui $out/bin/dlssnr-gui
      ln -s ../lib/dlssnr/bin/dlssnr-shmctl $out/bin/dlssnr-shmctl
      ln -s ../lib/dlssnr/bin/runner_probe $out/bin/dlssnr-runner-probe
      for m in $r/share/vulkan/implicit_layer.d/VK_LAYER_NV_dlssnr.*.json; do
        sed "s#/usr/lib64/dlssnr/#$out/lib/dlssnr/#" "$m" \
          > $out/share/vulkan/implicit_layer.d/$(basename "$m")
      done
      cp $r/share/applications/dlssnr.desktop $out/share/applications/
      runHook postInstall
    '';

    # Katman .so'larına dokunma (oyunun glibc'si; 32-bit olanı autoPatchelf zaten bulamaz).
    preFixup = ''
      autoPatchelf $out/bin/dlssnr-gui
    '';

    postFixup = ''
      patchShebangs $out/bin/dlssnr-helper
    '';

    meta = {
      description = "DLSS 5 neural rendering Vulkan layer for Linux / Proton";
      homepage = "https://github.com/bmitch87/DLSS5VKLayer";
      license = pkgs.lib.licenses.agpl3Only;
      platforms = [ "x86_64-linux" ];
    };
  };

  # Paylaşımlı bellek /dev/shm'de, upstream'in /tmp'si değil: NixOS'ta hem steam-run hem Steam'in FHS'i
  # bwrap --tmpfs /tmp ile ÖZEL /tmp açıyor → yardımcı ile oyun iki ayrı dosyaya bakardı. /dev ikisinde
  # de --dev-bind (pressure-vessel de taşır). PID ad alanı paylaşılıyor (unshare-pid yok) → dma-buf yolu
  # (pidfd_getfd) çalışır. Katman, GUI ve dlss5-toggle bu yolu DLSSNR_SHM'den okur.
  shmPath = ''/dev/shm/dlssnr-$(${pkgs.coreutils}/bin/id -u)/shm.bin'';

  # CLI sarmalayıcı: kurulum dizinini sabitle; runner + shm'yi config.ini'de her çağrıda zorla.
  # config.ini salt-okunur YAPILMAZ: helper/GUI ona yazıyor (binaries, dxvk_vendor, ayarlar...).
  helper = pkgs.writeShellScriptBin "dlssnr-helper" ''
    export DLSSNR_INSTALL_DIR=${unwrapped}/lib/dlssnr
    export PATH=${pkgs.lib.makeBinPath [ pkgs.coreutils pkgs.util-linux pkgs.procps pkgs.gnused pkgs.gnugrep pkgs.gawk pkgs.findutils pkgs.curl pkgs.gnutar pkgs.gzip pkgs.file ]}:$PATH
    cfg="''${XDG_CONFIG_HOME:-$HOME/.config}/dlssnr/config.ini"
    runner=/run/current-system/sw/bin/dlssnr-proton
    [ -x "$runner" ] || runner=${dlssnrProton}/bin/dlssnr-proton
    shm="${shmPath}"
    # Proton STEAM_COMPAT_DATA_PATH'in var olmasını ister; yoksa sessizce çıkıyor (log boş kalır).
    mkdir -p "''${cfg%/*}" "''${XDG_DATA_HOME:-$HOME/.local/share}/dlssnr/prefix" "''${shm%/*}"
    chmod 700 "''${shm%/*}"
    touch "$cfg"
    sed -i -e '/^runner_type=/d' -e '/^runner_path=/d' -e '/^shm=/d' "$cfg"
    printf 'runner_type=proton\nrunner_path=%s\nshm=%s\n' "$runner" "$shm" >> "$cfg"
    export DLSSNR_SHM="$shm"

    # Model DLL'i: elle içe aktarılmış gerçek dosya varsa ona dokunma. Yoksa Steam kütüphanelerinde
    # DLSS 5'i resmî taşıyan oyunlarınkini ara (NBA 2K27; Hogwarts Legacy 5 Kas, RE Requiem duyurulu)
    # ve en yenisine symlink ver → oyun güncellenince model de güncellenir.
    bin="''${XDG_DATA_HOME:-$HOME/.local/share}/dlssnr/binaries"
    if [ ! -f "$bin/nvngx_dlssnr.dll" ] || [ -L "$bin/nvngx_dlssnr.dll" ]; then
      steam="''${XDG_DATA_HOME:-$HOME/.local/share}/Steam"
      # Yollar satır satır okunur: boşluklu kütüphane yolu (/mnt/Game Drive/...) parçalanmasın.
      found=$({ printf '%s\n' "$steam"
                sed -n 's/^[[:space:]]*"path"[[:space:]]*"\(.*\)"$/\1/p' "$steam/steamapps/libraryfolders.vdf" 2>/dev/null
              } | while IFS= read -r l; do
                [ -d "$l/steamapps/common" ] && find "$l/steamapps/common" -maxdepth 6 -iname nvngx_dlssnr.dll -printf '%T@ %p\n' 2>/dev/null
              done | sort -rn | sed -n '1s/^[^ ]* //p')
      if [ -n "$found" ]; then
        mkdir -p "$bin"
        [ "$(readlink "$bin/nvngx_dlssnr.dll")" = "$found" ] || {
          ln -sfn "$found" "$bin/nvngx_dlssnr.dll"
          echo "dlssnr: model bağlandı → $found" >&2
        }
      elif [ -L "$bin/nvngx_dlssnr.dll" ] && [ ! -e "$bin/nvngx_dlssnr.dll" ]; then
        rm -f "$bin/nvngx_dlssnr.dll"     # kaynak oyun kaldırılmış
      fi
    fi

    exec ${unwrapped}/bin/dlssnr-helper "$@"
  '';

  gui = pkgs.writeShellScriptBin "dlssnr-gui" ''
    export DLSSNR_SHM="${shmPath}"
    exec ${unwrapped}/bin/dlssnr-gui "$@"
  '';

  # Hyprland kısayolu için (binds.lua Super+F9): oyun açıkken DLSS 5'i canlı aç/kapa.
  # Ayar paylaşımlı bellekte; katman bir sonraki karede okur, oyunu yeniden başlatmak gerekmez.
  toggle = pkgs.writeShellScriptBin "dlss5-toggle" ''
    shm="${shmPath}"
    ctl=${unwrapped}/lib/dlssnr/bin/dlssnr-shmctl
    note() { ${pkgs.libnotify}/bin/notify-send -a "DLSS 5" -e -t 1500 "$1" 2>/dev/null || echo "$1"; }
    [ -f "$shm" ] || { note "DLSS 5: yardımcı çalışmıyor (GR_DLSS5=1 ile oyun aç)"; exit 1; }
    "$ctl" "$shm" toggle enabled >/dev/null
    case "$("$ctl" "$shm" settings | ${pkgs.gnugrep}/bin/grep -m1 '^enabled=')" in
      enabled=1) note "󰢮  DLSS 5 açık" ;;
      *)         note "󰢮  DLSS 5 kapalı" ;;
    esac
  '';
in
pkgs.symlinkJoin {
  name = "dlssnr-${version}";
  # Sarmalayıcılar önce: bin/dlssnr-{helper,gui} onlardan gelsin (GUI helper'ı PATH'ten bulur).
  paths = [ helper gui dlssnrProton toggle unwrapped ];
  passthru = { inherit unwrapped proton; };
}
