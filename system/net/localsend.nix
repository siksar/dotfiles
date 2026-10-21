{ ... }:

let
  # LocalSend: keşif + aktarım 53317 (TCP+UDP). openFirewall tüm arayüzleri açardı;
  # yalnız yerel ağ arayüzlerine (eno1, wlan0) daraltıldı.
  lan = {
    allowedTCPPorts = [ 53317 ];
    allowedUDPPorts = [ 53317 ];
  };
in
{
  programs.localsend = {
    enable = true;
    openFirewall = false;
  };
  networking.firewall.interfaces = {
    eno1 = lan;
    wlan0 = lan;
  };
}
