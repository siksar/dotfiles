# KytyPS5'nin resmî x86_64 Linux arşivi. Sürüm ve SHA-256 GitHub Release
# metadata'sından sabitlenmiştir; runtime dosyaları birlikte kalarak göreli yolları korur.
# Başlatma lib/emu-run.nix'ten (emu-run kyty → gamerun, dGPU); ayarlar ~/.config/Kyty/Kyty.ini.
{ pkgs }:

pkgs.stdenvNoCC.mkDerivation {
  pname = "kytyps5";
  version = "2026-10-23-9dcff95";

  steamworks = pkgs.fetchzip {
    url = "https://web.archive.org/web/20250527013243/https://partner.steamgames.com/downloads/steamworks_sdk_162.zip";
    sha256 = "yDA92nGj3AKTNI4vnoLaa+7mDqupQv0E4YKRRUWqyZw=";
  };

  src = pkgs.fetchurl {
    url = "https://github.com/KytyPS5/KytyPS5/releases/download/KytyPS5-2026-10-23-9dcff95/KytyPS5-2026-10-23-9dcff95-Linux-x86_64.tar.gz";
    sha256 = "794421038cb03e1bed033b0d71d1bbf460c927e9b1fde719dde08414d17ca06b";
  };
  # Arşiv düz ("./kyty_launcher"…): sourceRoot = "." derleme dizinini (env-vars dahil) pakete kopyalıyordu.
  unpackPhase = ''
    mkdir kyty
    tar -xzf "$src" -C kyty
  '';
  sourceRoot = "kyty";

  nativeBuildInputs = with pkgs; [ autoPatchelfHook ];
  buildInputs = with pkgs; [
    stdenv.cc.cc.lib
    vulkan-loader
    libglvnd
    alsa-lib
    libpulseaudio
    libX11
    libXcursor
    libXext
    libXfixes
    libXi
    libXrandr
    libXScrnSaver
    libXtst
    libxcb-util
    libxcb-cursor
    libxcb-image
    libxcb-keysyms
    libxcb-render-util
    libxcb-wm
    libxkbcommon
    wayland
    libdecor
    libdrm
    fontconfig
    freetype
    systemd
    dbus
    # Qt6Network libgssapi_krb5'i ister; 5 Kas 2026 nixpkgs güncellemesinden sonra kendiliğinden gelmiyor.
    krb5
  ];
  # NEEDED'de yok, çalışırken dlopen edilir: Qt TLS eklentisi libssl/libcrypto'yu (uyumluluk listesi HTTPS),
  # SDL Wayland pencere süslemesi için libdecor'u arar.
  runtimeDependencies = map pkgs.lib.getLib [
    pkgs.openssl
    pkgs.libdecor
  ];

  installPhase = ''
    runHook preInstall
    # Başlıklar/statik arşivler/cmake geliştirme artığı; kyty_updater salt-okunur store'a yazamaz.
    rm -rf include lib/*.a lib/pkgconfig lib/cmake kyty_updater
    mkdir -p "$out/libexec/kytyps5" "$out/bin"
    cp -a . "$out/libexec/kytyps5/"
    ln -s ${pkgs.libglvnd}/lib/libGLESv1_CM.so.1 "$out/libexec/kytyps5/lib/libGLES_CM.so.1"
    cp "$steamworks/redistributable_bin/linux64/libsteam_api.so" "$out/libexec/kytyps5/lib/"
    ln -s "$out/libexec/kytyps5/kyty_launcher" "$out/bin/kyty_launcher"
    ln -s "$out/libexec/kytyps5/kyty_emulator" "$out/bin/kyty_emulator"
    runHook postInstall
  '';

  meta = with pkgs.lib; {
    description = "Experimental PlayStation 5 emulator / translation layer";
    homepage = "https://github.com/KytyPS5/KytyPS5";
    license = licenses.gpl2Only;
    platforms = [ "x86_64-linux" ];
    mainProgram = "kyty_launcher";
  };
}
