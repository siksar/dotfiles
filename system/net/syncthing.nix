# Syncthing HM kullanıcı servisi (home/apps/syncthing.nix) → portlar elle.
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
