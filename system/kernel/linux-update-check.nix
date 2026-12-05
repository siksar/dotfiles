# Çekirdek güncelleme sinyali: günde bir kullanıcı zamanlayıcısı scripts/kernel-update-check.sh'i
# koşar (kernel.org releases.json + CachyOS sürümleri). Yalnız bildirir; derleme/bump kullanıcıda.
# Çekirdek drv'sine dokunmaz: yalnız sürüm DİZGESİNİ okur.
{ config, lib, pkgs, ... }:

let
  kver = config.boot.kernelPackages.kernel.version;
  series = lib.versions.majorMinor kver;
  hasCachyBase =
    config.zixar.kernel.variant == "zixar"
    && builtins.pathExists (./linux + "/0001-cachyos-base-${series}.patch");

  check = pkgs.writeShellApplication {
    name = "kernel-update-check";
    runtimeInputs = with pkgs; [ coreutils curl gnugrep jq libnotify ];
    text = builtins.readFile ../../scripts/kernel-update-check.sh;
  };
in
{
  environment.systemPackages = [ check ];

  systemd.user.services.kernel-update-check = {
    description = "Çekirdek güncelleme sinyali (kernel.org + CachyOS)";
    environment = {
      KERNEL_VERSION = kver;
      HAS_CACHY_BASE = if hasCachyBase then "1" else "0";
      KERNEL_VARIANT = config.zixar.kernel.variant;
    };
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${check}/bin/kernel-update-check";
    };
  };

  systemd.user.timers.kernel-update-check = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "daily";
      Persistent = true;
      RandomizedDelaySec = "1h";
    };
  };
}
