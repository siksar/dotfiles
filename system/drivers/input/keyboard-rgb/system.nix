{ config, lib, pkgs, ... }:

# Klavye aydınlatması — HID LampArray (0x59), tek bölge RGB. WMBD 0xF6 ışığı sürmüyor.

let
  kbd-rgb = pkgs.callPackage ./package.nix { };
  # Kor Merkezi → Aydınlatma → Klavye: durum dosyası yoksa ilk renk (turuncu ön ayarı = #ff7800).
  kbdColor = (import ../../../../lib/kor { inherit lib; }).v.rgb.kbd.color;
  kbdFallback = if kbdColor == "#ff7800" then "orange" else lib.removePrefix "#" kbdColor;

  kbd-anim = pkgs.writeShellScriptBin "kbd-anim" ''
    set -eu
    mode="''${1:-breathe}"
    unit="kbd-rgb-anim@$mode.service"
    if systemctl --user is-active -q "$unit"; then
      systemctl --user stop "$unit"
    else
      # başka bir mod dönüyorsa önce onu durdur (ExecStopPost kayıtlı durumu geri yazar)
      systemctl --user stop 'kbd-rgb-anim@*.service' >/dev/null 2>&1 || true
      systemctl --user start "$unit"
    fi
  '';
in
{
  environment.systemPackages = [ kbd-rgb kbd-anim ];

  # uaccess SIRALAMA TUZAĞI: extraRules 99-local.rules'a yazar ama etiketi ACL'e çeviren
  # 73-seat-late.rules daha önce koşar → kural 73'ten önce sıralanan kendi dosyasında OLMALI.
  services.udev.packages = [
    (pkgs.writeTextFile {
      name = "kbd-rgb-udev-rules";
      destination = "/etc/udev/rules.d/70-kbd-rgb.rules";
      text = ''
        SUBSYSTEM=="hidraw", ATTRS{idVendor}=="0414", ATTRS{idProduct}=="8104", TAG+="uaccess"
      '';
    })
  ];

  # Oturum açılışında kayıtlı rengi geri yükler; turuncu ön ayarı yalnız durum dosyası yoksa varsayılan
  # (eskiden her oturumda `set` seçilen rengi ezip soluk 8aa3bd'ye — beyaz görünür — döndürüyordu).
  # graphical-session.target: hidraw uaccess ACL'i ancak oturum açıkken var.
  systemd.user.services.kbd-rgb-theme = {
    description = "Klavye RGB rengini geri yükle";
    wantedBy = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${kbd-rgb}/bin/kbd-rgb restore ${kbdFallback}";
      RemainAfterExit = true;
    };
  };

  # Uykudan dönüşte firmware beyaz efektine geçer; root post-resume'da yeniden yazar.
  powerManagement.resumeCommands = ''
    XDG_STATE_HOME=${config.users.users.zixar.home}/.local/state ${kbd-rgb}/bin/kbd-rgb restore || true
  '';

  systemd.user.services."kbd-rgb-anim@" = {
    description = "Klavye RGB animasyonu (%i)";
    serviceConfig = {
      Type = "simple";
      ExecStart = "${kbd-rgb}/bin/kbd-rgb anim %i";
      # Durdurulunca kayıtlı durumu (renk/parlaklık/açık-kapalı) yeniden yaz; firmware beyaz efektine düşmesin.
      # Firmware efektleri isteniyorsa elle `kbd-rgb auto on`.
      ExecStopPost = "${kbd-rgb}/bin/kbd-rgb restore ${kbdFallback}";
      Restart = "no";
      Nice = 10;
    };
  };
}
