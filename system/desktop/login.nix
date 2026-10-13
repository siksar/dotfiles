# SDDM — Ryoku'nun giriş yöneticisi (upstream lockscreen/sddm/setup'ın NixOS karşılığı).
# Tema "ryoku" (qylock, /var/lib/ryoku/sddm-theme) Ryoku modülünden; burada greeter düzeni.
# Varsayılan oturum configuration.nix'te; Ryoku oturumları ryoku.nix'te.
{ config, inputs, lib, pkgs, ... }:

let
  sddm = config.services.displayManager.sddm;
  ryokuSrc = inputs.ryoku;

  # Upstream betikleri olduğu gibi; yalnız PATH ve imleç yolu sarılır.
  # Klavye düzenini /etc/X11/xorg.conf.d/00-keyboard.conf'tan okur (xserver açık → var).
  wrapUpstream = name: src: path: extraArgs:
    pkgs.runCommand name { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
      install -Dm755 ${src} $out/libexec/${name}
      patchShebangs $out/libexec/${name}
      makeWrapper $out/libexec/${name} $out/bin/${name} \
        --prefix PATH : ${lib.makeBinPath path} ${extraArgs}
    '';

  # weston kiosk: her çıkış en yüksek modunda (eDP 165 Hz), numlock + dokun-tıkla,
  # NVIDIA paneli sürüyorsa (MUX dGPU) pixman — aksi halde imleç görünmez (upstream #184).
  # modetest de -D'siz ilk kartı (NVIDIA) açar; mod taraması panel kartından yapılsın.
  # -D PCI bus kimliği ister (pci:0000:65:00.0), düğüm yolu değil.
  modetestPanel = pkgs.writeShellScriptBin "modetest" ''
    card=$(${pkgs.coreutils}/bin/readlink -f /dev/dri/gpu-primary)
    bus=$(${pkgs.coreutils}/bin/readlink -f "/sys/class/drm/''${card##*/}/device")
    exec ${pkgs.libdrm.bin}/bin/modetest -D "pci:''${bus##*/}" "$@"
  '';
  greeter = wrapUpstream "ryoku-greeter" "${ryokuSrc}/ryoku/lockscreen/sddm/ryoku-greeter"
    (with pkgs; [ weston modetestPanel gawk gnused gnugrep coreutils ])
    "--set-default XCURSOR_PATH /run/current-system/sw/share/icons";

  # weston varsayılan olarak boot_vga=1 kartı alır; iGPU'da boot_vga dosyası yok → ilk kart
  # NVIDIA (card0, bağlı çıkış yok) → "Could not enable any output", siyah ekran (9 Eki).
  # Paneli süren kart aero-mux-detect'in symlink'i (arch/aerox16/mux.nix, DM'den önce koşar).
  greeterOnPanel = pkgs.writeShellScript "ryoku-greeter-panel" ''
    card=$(${pkgs.coreutils}/bin/readlink -f /dev/dri/gpu-primary)
    if [ -e "$card" ]; then
      exec ${greeter}/bin/ryoku-greeter --drm-device="''${card##*/}" "$@"
    fi
    exec ${greeter}/bin/ryoku-greeter "$@"
  '';

  # Oturum komutu: weston DRM'i bırakmadan compositor kart taramasın (hibrit GPU'da
  # iGPU düşüp siyah ekran, upstream #174). Sonra SDDM'in kendi wayland-session'ı.
  sessionSettle = wrapUpstream "ryoku-wayland-session" "${ryokuSrc}/ryoku/lockscreen/sddm/ryoku-wayland-session"
    (with pkgs; [ procps coreutils ])
    "--set RYOKU_WAYLAND_SESSION_DEFAULT ${sddm.package.unwrapped}/share/sddm/scripts/wayland-session";

  # Seçicide gösterilmeyenler: düz Hyprland (HM servisleri UWSM hedefine bağlı, gelmez),
  # düz niri ve upstream "Niri (Ryoku)" (katmansız, gerçek ~/.config'e yazar).
  hiddenSessions = [ "hyprland" "niri" "ryoku-niri" ];
  sessionDir = pkgs.runCommand "sddm-wayland-sessions" { } ''
    mkdir -p $out
    for f in ${config.services.displayManager.sessionData.desktops}/share/wayland-sessions/*.desktop; do
      case "$(basename "$f" .desktop)" in
        ${lib.concatStringsSep "|" hiddenSessions}) ;;
        *) ln -s "$f" $out/ ;;
      esac
    done
  '';
in
{
  services.displayManager.sddm = {
    enable = true;
    wayland = {
      enable = true;
      compositorCommand = "${greeterOnPanel}";
    };
    settings = {
      General.GreeterEnvironment = lib.concatStringsSep "," [
        "QT_QPA_PLATFORM=wayland"
        "XCURSOR_THEME=Bibata-Modern-Ice"
        "XCURSOR_SIZE=24"
        "XCURSOR_PATH=/run/current-system/sw/share/icons"
        "QML_XHR_ALLOW_FILE_READ=1"
      ];
      Wayland = {
        SessionCommand = "${sessionSettle}/bin/ryoku-wayland-session";
        SessionDir = "${sessionDir}";
      };
    };
  };
}
