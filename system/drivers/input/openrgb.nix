# OpenRGB yalnız paket: services.hardware.openrgb SDK sunucusu boşta döner.
# Dahili klavye (0414:8104) Aorus satıcı protokolünü (0xFF01) konuşur; postPatch PID'i detector'e ekler.
{ lib, pkgs, ... }:

let
  # Kor Merkezi → Aydınlatma → Fare (renk + kip). Boşluklu kip adı tırnaklanır ("Spectrum Cycle").
  mouse = (import ../../../lib/kor { inherit lib; }).v.rgb.mouse;
  mouseMode = if lib.hasInfix " " mouse.mode then "'${mouse.mode}'" else mouse.mode;
  mouseColor = lib.optionalString (lib.elem mouse.mode [ "Custom" "Breathing" ])
    " -c ${lib.toUpper (lib.removePrefix "#" mouse.color)}";

  # Bu ''…'' bloğunun içi script metni: her düzeltme OpenRGB'yi yeniden derletir.
  openrgb-aero = pkgs.openrgb.overrideAttrs (eski: {
    postPatch = (eski.postPatch or "") + ''
      cat >> Controllers/GigabyteAorusLaptopController/GigabyteAorusLaptopControllerDetect.cpp <<'YAMA'

      /* AERO X16 EG61H (0414:8104) — NixOS yaması, bkz. system/drivers/input/openrgb.nix.
         Aorus laptop protokolüyle birebir aynı: arayüz 3, usage page 0xFF01,
         usage 0x01, 8 baytlık unnumbered feature report. Ölçüm 19 Eyl 2026. */
      REGISTER_HID_DETECTOR_IPU("Gigabyte AERO X16 Keyboard", DetectGigabyteAorusLaptopKeyboardControllers, 0x0414, 0x8104, 3, 0xFF01, 0x01);
      YAMA
    '';
  });
in
{
  environment.systemPackages = [ openrgb-aero ];

  # Glorious Model I (22d4:1503, Laview denetleyicisi): klavyeyle aynı turuncu (kbd-rgb `orange`).
  # Tek renk modu "Custom"; oturum açılışında ve fare takılınca bir kez yazılır.
  systemd.user.services.mouse-rgb = {
    description = "Fare RGB rengini turuncuya ayarla";
    wantedBy = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "oneshot";
      # Fare takılı değilken oturum açılışında "Cannot find device" ile düşmesin;
      # takılınca udev kuralı servisi yeniden tetikler.
      ExecCondition = "${pkgs.bash}/bin/sh -c '${pkgs.gnugrep}/bin/grep -qsx 22d4 /sys/bus/usb/devices/*/idVendor'";
      ExecStart = "${openrgb-aero}/bin/openrgb --noautoconnect -d 'Glorious Model I' -m ${mouseMode}${mouseColor}";
    };
  };

  services.udev.packages = [ openrgb-aero ];

  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="22d4", ATTRS{idProduct}=="1503", \
      TAG+="systemd", ENV{SYSTEMD_USER_WANTS}+="mouse-rgb.service"
  '';

  # i2c-dev yüklü değilse OpenRGB her açılışta uyarı basar.
  hardware.i2c.enable = true;
}
