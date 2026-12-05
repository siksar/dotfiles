# Adam (Apple Music Linux) — FairPlay/ALAC istemcisi.
#
# Apple'ın resmi Linux uygulaması değildir. Sidra/Slipmat'ten farklı olarak
# Widevine yerine Apple'ın Android FairPlay kütüphanelerini kullanıcı hesabında
# indirip ALAC'i libVLC üzerinden çözer; bu yüzden Lossless/Hi-Res mümkün olabilir.
# AppImage ilk çalışmada FairPlay runtime'ını ~/.config/adam/drm/ altına indirir.
# Adam'a verilen Apple parolası ve üçüncü taraf DRM katmanı güven hassasiyetidir;
# AppImage imzasızdır, yalnızca sabit kaynak SHA-256 ile pinlenmiştir.
{ pkgs, ... }:

let
  version = "1.5.0";
  src = pkgs.fetchurl {
    url = "https://github.com/silentone12725/apple-music-linux/releases/download/v${version}/Adam-${version}-x86_64.AppImage";
    hash = "sha256-3ZdyBWhUUs4qcyJj3edb2mjX+00NSymndH+qfDSIEpo=";
  };
  contents = pkgs.appimageTools.extract {
    pname = "adam";
    inherit version src;
  };

  desktopItem = pkgs.makeDesktopItem {
    name = "adam";
    desktopName = "Adam";
    genericName = "Apple Music";
    comment = "Apple Music istemcisi (FairPlay/ALAC)";
    exec = "adam %U";
    icon = "adam";
    categories = [ "AudioVideo" "Audio" "Player" ];
    mimeTypes = [ "x-scheme-handler/adam" ];
    terminal = false;
  };
in
{
  home.packages = [
    (pkgs.appimageTools.wrapType2 {
      pname = "adam";
      inherit version src;

      extraPkgs = pkgs': with pkgs'; [
        alsa-lib
        at-spi2-atk
        cairo
        curl
        dbus
        expat
        glib
        gtk3
        libdrm
        libnotify
        libpulseaudio
        libx11
        libxcb
        libxcomposite
        libxdamage
        libxext
        libxfixes
        libxkbcommon
        libxrandr
        mesa
        nss
        pango
        stdenv.cc.cc
      ];

      extraInstallCommands = ''
        install -Dm444 ${desktopItem}/share/applications/adam.desktop \
          $out/share/applications/adam.desktop
        install -Dm444 ${contents}/usr/share/icons/hicolor/1024x1024/apps/adam.png \
          $out/share/icons/hicolor/1024x1024/apps/adam.png
      '';
    })
  ];
}
