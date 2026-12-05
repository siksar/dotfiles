{ pkgs, ... }:

let
  # Kablo takılıyken (eno1 carrier=1) WiFi kapanır. wlan0 olayları yok sayılır (churn).
  ethWifiArbiter = pkgs.writeShellScript "eth-wifi-arbiter" ''
    IFACE="''${1:-}"
    [ -n "$IFACE" ] && [ -d "/sys/class/net/$IFACE/wireless" ] && exit 0
    [ "$IFACE" = "lo" ] && exit 0

    CARRIER=$(${pkgs.coreutils}/bin/cat /sys/class/net/eno1/carrier 2>/dev/null || echo 0)
    if [ "$CARRIER" = "1" ]; then
      ${pkgs.networkmanager}/bin/nmcli radio wifi off 2>/dev/null || true
    else
      ${pkgs.networkmanager}/bin/nmcli radio wifi on 2>/dev/null || true
    fi
  '';
in
{
  networking.hostName = "nixos";
  networking.networkmanager = {
    enable = true;
    wifi.backend = "iwd";

    dns = "systemd-resolved";

    dispatcherScripts = [
      { source = ethWifiArbiter; type = "basic"; }
    ];
  };
  networking.modemmanager.enable = false;

  boot.extraModprobeConfig = ''
    options cfg80211 ieee80211_regdom=TR
  '';

  services.resolved = {
    enable = true;
    settings.Resolve = {
      DNSSEC = "false";
      # DoH dnscrypt-proxy (censorship.nix) üzerinden sağlandığı için resolved DoT kapalı.
      DNSOverTLS = "false";
      LLMNR = "false";
      FallbackDNS = "";
    };
  };

  boot.kernelModules = [ "tcp_bbr" ];
  boot.kernel.sysctl = {
    "net.core.default_qdisc"          = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
    "net.ipv4.tcp_fastopen"           = 3;
    "net.ipv6.conf.all.accept_redirects"     = 0;
    "net.ipv6.conf.default.accept_redirects" = 0;
  };

  # Boot senkronu: kablolu kapatılan WiFi NM'de kalıcı; kablosuz boot'ta eno1 olayı gelmez.
  systemd.services.eth-wifi-arbiter = {
    description = "Kablo takılıysa WiFi'ı kapat (boot ilk senkronu)";
    wantedBy = [ "multi-user.target" ];
    after    = [ "NetworkManager.service" ];
    wants    = [ "NetworkManager.service" ];
    serviceConfig = {
      Type      = "oneshot";
      ExecStart = ethWifiArbiter;
    };
  };

  # Zyxel 2.4 (…:11) ve 5 GHz (…:12) aynı SSID: iwd varsayılan eşiklerde (-70/-76) ikisi arasında
  # dakikada bir gidip geliyordu. Modem eski ilişkiyi PMF ile tutup yeni banda status 30 (comeback
  # ~268 s) dönüyor → her başarısız dolaşım tam kopma (13 Eki: 40 kopma/boot; rtw89 hatası yok).
  # Eşikleri kritik düzeyin hemen üstüne çek: yalnız sinyal gerçekten düşünce dolaş.
  networking.wireless.iwd.settings.General = {
    RoamThreshold     = -78;
    RoamThreshold5G   = -80;
    RoamRetryInterval = 300;
    # MAC her SSID için ayrı ama kalıcı (2.4/5 GHz aynı SSID → aynı MAC, dolaşma bozulmaz).
    # Modemde MAC filtresi/DHCP rezervasyonu varsa bu cihaz yeni MAC görür.
    AddressRandomization = "network";
  };
  # Zayıf olmayan 5 GHz bandını 2.4 GHz'e tercih et.
  networking.wireless.iwd.settings.Rank.BandModifier5Ghz = 2.0;

  # Reddedilen bağlantılar journal'a düşer; NixOS varsayılanı da true, açıkça yazıldı.
  networking.firewall.logRefusedConnections = true;

  # iwd ↔ rtw89 açılış yarışı: iwd wlan0 kaydolmadan phy0'ı görürse arayüzü kendisi yaratıp düşüyor.
  systemd.services.iwd = {
    after = [ "sys-subsystem-net-devices-wlan0.device" ];
    wants = [ "sys-subsystem-net-devices-wlan0.device" ];
  };

  # Kapalı: graphical.target'ı ~49 s kilitliyordu.
  systemd.services.NetworkManager-wait-online.enable = false;
}
