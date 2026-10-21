# Syncthing HM kullanıcı servisi (home/apps/syncthing.nix) → portlar elle.
# 22000 TCP/UDP = eş bağlantısı (TCP + QUIC), 21027 UDP = yerel keşif. Global
# announce/relay/NAT kapalı olduğundan yalnız LAN eşleri bunlarla bağlanır.
_:

{
  networking.firewall = {
    allowedTCPPorts = [ 22000 ];
    allowedUDPPorts = [
      22000
      21027
    ];
  };
}
