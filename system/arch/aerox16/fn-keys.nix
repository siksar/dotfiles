# Fn+F4/F7/F9 yalnız klavyenin satıcı sayfası 0xFF02 / Report ID 4'ten gelir, evdev'e çevrilmez.
# Köprü raporu okuyup uinput tuşu üretir ve (--act) eylemi yapar. Fn matrisi EC'de değil,
# klavye denetleyicisinde (0414:8104). Masaüstü bu tuşlara eylem bağlarsa --act kaldırılabilir.
{ config, pkgs, ... }:

let
  fn-bridge = pkgs.writeScriptBin "fn-bridge" (
    builtins.replaceStrings
      [ "#!/usr/bin/env perl" ] [ "#!${pkgs.perl}/bin/perl" ]
      (builtins.readFile ./fn-bridge.pl)
  );

  kbd-rgb = pkgs.callPackage ../../drivers/input/keyboard-rgb/package.nix { };
in
{
  environment.systemPackages = [ fn-bridge ];

  systemd.services.aero-fn-bridge = {
    description = "AERO X16 Fn tuşları — 0xFF02 satıcı raporu → uinput + eylem";
    # wantedBy yok: tetikleyici aşağıdaki udev kuralı.
    serviceConfig = {
      Type = "simple";
      ExecStart = "${fn-bridge}/bin/fn-bridge --act --user zixar";
      Restart = "on-failure";
      RestartSec = 2;
      # Root KALIYOR: touchpad için i2c_hid_acpi bind/unbind (sysfs yazımı) root ister. Ona göre
      # sertleştirme (9.6 UNSAFE'ti). Dosya sistemi salt-okunur; yazılabilen yer yalnız kbd-rgb'nin
      # durum dizini. /sys ve /dev (hidraw, uinput) strict modda da yazılabilir kalır.
      # Açılışta ilk kullanımda doğrula: Fn+F4/F7/F9/Space, `journalctl -u aero-fn-bridge`.
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = "read-only";
      ReadWritePaths = [ "-${config.users.users.zixar.home}/.local/state" ];
      PrivateTmp = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      ProtectClock = true;
      # ProtectClock örtük `DeviceAllow=char-rtc r` ekler → cihaz politikası kapanır, yalnız sözde
      # aygıtlar (null/urandom…) açık kalır. Köprünün okuduğu hidraw (Fn raporu + kbd-rgb LampArray)
      # ve yazdığı uinput açıkça izinli olmalı; yoksa open() EPERM ile ölür, Fn tuşları gider.
      DeviceAllow = [ "char-hidraw rw" "/dev/uinput rw" ];
      ProtectHostname = true;
      LockPersonality = true;
      RestrictRealtime = true;
      RestrictNamespaces = true;
      RestrictSUIDSGID = true;
      MemoryDenyWriteExecute = true;
      SystemCallArchitectures = "native";
      # wpctl/systemctl/dbus unix soket, runuser/PAM audit için netlink; IP ağı yok.
      RestrictAddressFamilies = [ "AF_UNIX" "AF_NETLINK" ];
      Environment = [
        "PATH=${
          pkgs.lib.makeBinPath [
            pkgs.util-linux
            pkgs.wireplumber
            pkgs.systemd
            pkgs.coreutils
            kbd-rgb
          ]
        }"
        # Köprü root koşar ama kbd-rgb durum dosyası $HOME'a bağlı → kullanıcının HOME'u sabitlenir.
        "XDG_STATE_HOME=${config.users.users.zixar.home}/.local/state"
      ];
    };
    startLimitBurst = 3;
    startLimitIntervalSec = 60;
  };

  services.udev.extraRules = ''
    SUBSYSTEM=="hidraw", ATTRS{idVendor}=="0414", ATTRS{idProduct}=="8104", \
      TAG+="systemd", ENV{SYSTEMD_WANTS}+="aero-fn-bridge.service"
  '';
}
