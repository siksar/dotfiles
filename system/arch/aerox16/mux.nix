# MUX (panel iGPU <-> dGPU) BIOS menüsüz: `aero-mux set dgpu|hybrid [--reboot]`. Mekanizma mux.py başında.
# Oturumlar mod-bağımsız: aero-mux-detect açılışta paneli süren kartı /dev/dri/gpu-primary yapar.
{ pkgs, ... }:

let
  aero-mux = pkgs.writers.writePython3Bin "aero-mux" {
    flakeIgnore = [ "E501" ];
  } (builtins.readFile ./mux.py);

  # \ZMXG: EC EDPW bitini acpi_call ile okutan ek SSDT (yeni tablo, override değil).
  aeromuxSsdt = pkgs.runCommand "acpi-ssdt-aeromux"
    { nativeBuildInputs = [ pkgs.acpica-tools pkgs.libarchive ]; } ''
      iasl -p aeromux ${./acpi/aeromux.asl}
      mkdir -p kernel/firmware/acpi "$out"
      cp aeromux.aml kernel/firmware/acpi/
      touch -d @$SOURCE_DATE_EPOCH kernel/firmware/acpi/aeromux.aml
      echo kernel/firmware/acpi/aeromux.aml \
        | bsdtar --uid 0 --gid 0 -cnf - -T - \
        | bsdtar --null -cf - --format=newc @- > "$out/acpi-aeromux.img"
    '';
in
{
  boot.initrd.prepend = [ "${aeromuxSsdt}/acpi-aeromux.img" ];

  environment.systemPackages = [ aero-mux ];

  # acpi_call (wmi.nix → aero-eg61h modülü yükler) + iki DRM kartı; DM'den (SDDM) önce bitmeli.
  systemd.services.aero-mux-detect = {
    description = "MUX modunu algıla, birincil GPU symlink'lerini kur";
    wantedBy = [ "display-manager.service" ];
    before = [ "display-manager.service" ];
    after = [ "systemd-modules-load.service" "systemd-udev-trigger.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${aero-mux}/bin/aero-mux detect";
    };
  };

  systemd.services."aero-mux-set@" = {
    description = "Sonraki açılışın MUX modu: %i";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${aero-mux}/bin/aero-mux set %i";
    };
  };

  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.freedesktop.systemd1.manage-units" &&
          (action.lookup("unit") == "aero-mux-set@dgpu.service" ||
           action.lookup("unit") == "aero-mux-set@hybrid.service") &&
          action.lookup("verb") == "start" &&
          subject.user == "zixar") {
        return polkit.Result.YES;
      }
    });
  '';
}
