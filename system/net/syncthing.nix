# Syncthing HM kullanıcı servisi (home/apps/syncthing.nix) → portlar elle.
# 22000 TCP/UDP = eş bağlantısı (TCP + QUIC), 21027 UDP = yerel keşif. Global
# announce/relay/NAT kapalı olduğundan yalnız LAN eşleri bunlarla bağlanır.
# Yalnız yerel ağ arayüzlerinde (eno1 kablolu, wlan0 Wi-Fi) açık; Mullvad/tünel arayüzünden
# kapalı. Başka arayüz (USB tethering vb.) eklenirse buraya da ekle.
_:

let
  lan = {
    allowedTCPPorts = [ 22000 ];
    allowedUDPPorts = [ 22000 21027 ];
  };
in
{
  networking.firewall.interfaces = {
    eno1 = lan;
    wlan0 = lan;
  };
}
