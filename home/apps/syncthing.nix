# ~/StreamripDownloads → telefon. Laptop sendonly, telefon receiveonly.
# Klasör/cihaz bildirimsel: HM syncthing-init her başlangıçta bildirilen nesneleri
# REST ile yeniden POST eder, yani `muzik`/`telefon` için GUI'de yapılan değişiklik
# ezilir. GUI'den eklenen YENİ klasör/cihaz silinmez (override* = false).
# Portlar system/net/syncthing.nix'te.
{ pkgs, ... }:

let
  # GUI/REST parolası: store'a girmez, HM modülü dosyayı her başlangıçta okur ve
  # Syncthing'e bcrypt'leterek verir (config.xml'de yalnız hash kalır). Dosya düz
  # parola ya da bcrypt hash'i olabilir; değiştirmek için dosyayı yaz ve
  # `systemctl --user restart syncthing-init`.
  #
  # Neden: parola yokken `GET /` herkese CSRF çerezi veriyor, çerezle REST tam
  # yetkili (06-ag-guvenlik.md). 127.0.0.1 UID sınırı değil: ağ ad alanını
  # paylaşan her süreç ~ altındaki bir klasörü kendi cihazına paylaştırabilirdi.
  guiPasswordFile = "/etc/nixos/secrets/syncthing-gui";

  # Dosya yoksa ilk açılışta rastgele parola üretilir (600, secrets/ 700) ve
  # journal'a yalnız YOLU yazılır; yoksa syncthing-init `$(<dosya)`'da düşer ve
  # bildirilen klasör/cihaz da uygulanmazdı.
  ensurePassword = pkgs.writeShellScript "syncthing-gui-password" ''
    set -eu
    f=${guiPasswordFile}
    [ -s "$f" ] && exit 0
    umask 077
    ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$f")"
    ${pkgs.coreutils}/bin/tr -dc 'A-Za-z0-9' </dev/urandom | ${pkgs.coreutils}/bin/head -c 32 >"$f.tmp"
    ${pkgs.coreutils}/bin/mv "$f.tmp" "$f"
    echo "syncthing: GUI parolası üretildi: $f (kullanıcı adı zixar)" >&2
  '';
in
{
  services.syncthing = {
    enable = true;
    overrideDevices = false;
    overrideFolders = false;

    guiCredentials = {
      username = "zixar";
      passwordFile = guiPasswordFile;
    };

    settings = {
      options = {
        urAccepted = -1;
        crashReportingEnabled = false;

        # Yalnız ev LAN'ı. Journal'daki tüm telefon bağlantıları (90 gün, 21 Eki
        # 2026) tcp + LAN-P10 (192.168.1.x / fe80::); hiç relay ya da WAN yok.
        # Açık kalınca makine sürekli relays.syncthing.net'e bağlanıyor, STUN ile
        # dış adresini çözüp global discovery'ye ilan ediyordu: kullanılmayan dış
        # yüzey. Telefona dışarıdan senkron gerekirse önce relaysEnabled +
        # globalAnnounceEnabled açılır (NAT/STUN olmadan relay yine çalışır).
        globalAnnounceEnabled = false;
        relaysEnabled = false;
        natEnabled = false;
        stunKeepaliveStartS = 0; # 0 = STUN tamamen kapalı
        localAnnounceEnabled = true;
      };

      devices.telefon.id = "ZOOAH5A-LIZDSPT-MHS6Z2D-XAJZ7JE-NCEOZYW-44Q7V2V-U5P7HQY-UZ4NHQ5";

      folders.muzik = {
        label = "Müzik";
        path = "~/StreamripDownloads";
        type = "sendonly";
        devices = [ "telefon" ];
        fsWatcherEnabled = true;
        rescanIntervalS = 86400;
      };
    };
  };

  systemd.user.services = {
    syncthing.Service = {
      Nice = 19;
      IOSchedulingClass = "idle";
    };
    syncthing-init.Service.ExecStartPre = "${ensurePassword}";
  };
}
