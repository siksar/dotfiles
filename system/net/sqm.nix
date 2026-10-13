{ pkgs, ... }:

let
  # SQM: VMG8825-T50'de AQM yok (QoS yalnız öncelik kuyruğu). Darboğazın önünde CAKE ile şekillendir.
  # Ölçüm (10 Eki 2026, eno1): ~56/11.7 Mbit; yük altında ping 19 → ort. 243 / tepe 1363 ms (indirme).
  # Senkron (VDSL2, 64/65B PTM): 58129 / 15358 kbps. Oranlar senkronun ~%90'ı; ek yükü pppoe-ptm sayar.
  # 14000 kbit'te 6 akış yükleme: ping 20.6 ms, Waveform A+ (+2/+1 ms). Evdeki diğer cihazlar CAKE dışında.
  gatewayMac = "08:26:97:9d:2e:10";
  down = "52000kbit";
  up   = "14000kbit";

  sqm = pkgs.writeShellScript "sqm-cake" ''
    IFACE="''${1:-}"; ACTION="''${2:-}"
    case "$IFACE" in eno1|wlan0) ;; *) exit 0 ;; esac
    PATH=${pkgs.lib.makeBinPath [ pkgs.iproute2 pkgs.kmod pkgs.iputils pkgs.gawk ]}
    IFB="ifb4$IFACE"

    clear() {
      tc qdisc del dev "$IFACE" ingress 2>/dev/null
      tc qdisc replace dev "$IFACE" root fq 2>/dev/null
      ip link del "$IFB" 2>/dev/null
      true
    }

    case "$ACTION" in
      up|dhcp4-change) ;;
      down|pre-down) clear; exit 0 ;;
      *) exit 0 ;;
    esac

    # Başka ağda hızı kısmamak için yalnız ev modeminin arkasında.
    GW="''${IP4_GATEWAY:-}"
    [ -n "$GW" ] || { clear; exit 0; }
    ping -c1 -W1 -I "$IFACE" "$GW" >/dev/null 2>&1
    MAC=$(ip neigh show "$GW" dev "$IFACE" | awk '{print $3}')
    [ "$MAC" = "${gatewayMac}" ] || { clear; exit 0; }

    modprobe ifb; modprobe act_mirred
    tc qdisc replace dev "$IFACE" root cake bandwidth ${up} pppoe-ptm nat dual-srchost diffserv4
    ip link show "$IFB" >/dev/null 2>&1 || ip link add "$IFB" type ifb
    ip link set "$IFB" up
    tc qdisc replace dev "$IFB" root cake bandwidth ${down} pppoe-ptm nat dual-dsthost ingress diffserv4
    tc qdisc del dev "$IFACE" ingress 2>/dev/null
    tc qdisc add dev "$IFACE" handle ffff: ingress
    tc filter add dev "$IFACE" parent ffff: matchall action mirred egress redirect dev "$IFB"
  '';
in
{
  networking.networkmanager.dispatcherScripts = [
    { source = sqm; type = "basic"; }
  ];
}
