#!/usr/bin/env bash
# dGPU RTD3 (runtime D3) teşhisi — SALT OKUNUR, nvidia-smi ÇAĞIRMAZ (GPU'yu uyandırır, ölçümü bozar).
#
# Ne söyler:
#   1. Şu an: runtime_status / askı süresi / runtime_usage, HDA ses işlevi (.1), sürücünün RTD3
#      kararı (/proc/driver/nvidia/gpus/*/power), yüklü NVreg_* parametreleri, köprü (00:03.1) durumu.
#   2. Kim tutuyor: /dev/nvidia* ve dGPU DRM düğümlerini (card/render) açık tutan süreçler ile
#      libnvidia/libcuda eşlemiş olanlar (root değilsen yalnız kendi süreçlerin görünür).
#   3. Geçmiş: her boot için çekirdek + RTD3 uyanma sayısı. Vekil ölçü: çekirdeğin
#      quirk_nvidia_hda'sı ("Enabling HDA controller") yalnız GPU gücü kesilip geri gelince
#      basar → runtime resume + s2idle dönüşü. Askı (s2idle) sayısı çıkarılınca kalan ≈ RTD3 uyanması.
#   4. Generation'lar: çekirdek sürümü, nvidia modül sürümü, NVreg_* modprobe satırları.
#   5. İzleme (WATCH=N): N saniye runtime_suspended_time artışı (GPU uyuyor mu).
#
# KULLANIM:
#   bash scripts/dgpu-rtd3-probe.sh                # özet
#   BOOTS=20 GENS=10 bash scripts/dgpu-rtd3-probe.sh
#   WATCH=60 bash scripts/dgpu-rtd3-probe.sh       # 60 s boyunca askı süresi deltası
#   sudo bash scripts/dgpu-rtd3-probe.sh           # tüm süreçlerin tutucularını gör
#
# 21 Eki 2026 bulgusu (bu betikle): 7.2.6/7.2.11 boot'larında RTD3 uyanması onlarca (ör. 7.2.11:
# 38 uyanma / 0 askı), 7.3.0 boot'larında 0. Sürücü (615.71.09), NVreg_DynamicPowerManagement=0x02
# ve ACPI tabloları (SSDT9 override, _PR3 → PG00) iki tarafta aynı → gerileme 7.3 çekirdeği
# (+ ona derlenmiş nvidia-open) ile geldi. Ayrıntı: Documentation/aerox16/power.md 2026-10-21.
set -u
PATH=/run/current-system/sw/bin:$PATH

GPU=${GPU:-0000:64:00.0}
HDA=${HDA:-${GPU%.*}.1}
D=/sys/bus/pci/devices/$GPU
DH=/sys/bus/pci/devices/$HDA
BOOTS=${BOOTS:-12}
GENS=${GENS:-8}
WATCH=${WATCH:-0}

rd() { cat "$1" 2>/dev/null || echo "-"; }

[[ -e $D ]] || { echo "HATA: $D yok (MUX dGPU kipinde mi, GPU adresi değişti mi?)" >&2; exit 1; }
BR=$(basename "$(dirname "$(readlink -f "$D")")")

echo "== 1. Şu an ($(date -Is), çekirdek $(uname -r), AC=$(rd /sys/class/power_supply/ACAD/online))"
for f in control runtime_status runtime_suspended_time runtime_active_time runtime_usage; do
  printf '  %-24s %s\n' "$f" "$(rd "$D/power/$f")"
done
printf '  %-24s %s\n' power_state "$(rd "$D/power_state")" d3cold_allowed "$(rd "$D/d3cold_allowed")"
if [[ -e $DH ]]; then
  printf '  %-24s %s / %s / usage=%s\n' "ses $HDA" "$(rd "$DH/power/runtime_status")" \
    "$(rd "$DH/power_state")" "$(rd "$DH/power/runtime_usage")"
else
  printf '  %-24s %s\n' "ses $HDA" "(yok)"
fi
printf '  %-24s %s / %s / kids=%s\n' "köprü $BR" "$(rd "/sys/bus/pci/devices/$BR/power/runtime_status")" \
  "$(rd "/sys/bus/pci/devices/$BR/power_state")" "$(rd "/sys/bus/pci/devices/$BR/power/runtime_active_kids")"
printf '  %-24s %s\n' "köprü ACPI" "$(rd "/sys/bus/pci/devices/$BR/firmware_node/path")"
for p in /sys/bus/pci/devices/"$BR"/firmware_node/power_resources_D3hot/*; do
  [[ -e $p ]] && printf '  %-24s %s (in_use=%s)\n' "_PR3 kaynağı" "$(rd "$p/path")" "$(rd "$p/resource_in_use")"
done
echo "  -- /proc/driver/nvidia/gpus/$GPU/power"
sed 's/^/     /' "/proc/driver/nvidia/gpus/$GPU/power" 2>/dev/null || echo "     (nvidia yüklü değil)"
echo "  -- sürücü: $(head -1 /proc/driver/nvidia/version 2>/dev/null | grep -o '[0-9]\{3\}\.[0-9.]*' | head -1)"
grep -E '^(DynamicPowerManagement|DynamicPowerManagementVideoMemoryThreshold|EnableS0ixPowerManagement|EnableGpuFirmware):' \
  /proc/driver/nvidia/params 2>/dev/null | sed 's/^/     /'
case "$(rd "/proc/driver/nvidia/gpus/$GPU/power" | head -1)" in
  *"Not supported"*)
    echo "  !! Sürücü RTD3'ü probe'da reddetti (mode=NEVER). Tutucu kapatmak tek başına uyutmaz."
    echo "     Nedenin satırı için bir boot'luk: çekirdek satırına nvidia.NVreg_ResmanDebugLevel=0"
    echo "     ekle (Limine'de 'e'), sonra: journalctl -k -b | grep -E 'RTD3|dynamic power|_PR3'" ;;
esac

echo
echo "== 2. Tutucular"

DRM_CARD=""
DRM_RENDER=""
[[ -e /dev/dri/by-path/pci-$GPU-card ]] && DRM_CARD=$(readlink -f "/dev/dri/by-path/pci-$GPU-card" 2>/dev/null || true)
[[ -e /dev/dri/by-path/pci-$GPU-render ]] && DRM_RENDER=$(readlink -f "/dev/dri/by-path/pci-$GPU-render" 2>/dev/null || true)

for fd in /proc/[0-9]*/fd/*; do
  t=$(readlink "$fd" 2>/dev/null) || continue
  if [[ $t == /dev/nvidia* ]] || { [[ -n $DRM_CARD ]] && [[ $t == "$DRM_CARD" ]]; } || { [[ -n $DRM_RENDER ]] && [[ $t == "$DRM_RENDER" ]]; }; then
    pid=${fd#/proc/}; pid=${pid%%/*}
    echo "  fd   pid=$pid $(rd "/proc/$pid/comm") → $t"
  fi
done | sort -u
for m in /proc/[0-9]*/maps; do
  pid=${m#/proc/}; pid=${pid%%/*}
  libs=$(grep -o -E 'lib(cuda|nvcuvid|nvidia-encode|EGL_nvidia|GLX_nvidia)[^ /]*\.so' "$m" 2>/dev/null | sort -u | tr '\n' ' ')
  [[ -n $libs ]] && echo "  map  pid=$pid $(rd "/proc/$pid/comm"): $libs"
done | sort -u | head -20
[[ $EUID == 0 ]] || echo "  (root değil: yalnız kendi süreçlerin)"
echo "  Not: 'map' satırları bilgi (glvnd her EGL sağlayıcısını yükler; 7.2.x'te bunlar varken GPU"
echo "  uyuyordu). Askıyı engelleyen 'fd' satırı: /dev/nvidia* veya dGPU DRM düğümünü açık tutan süreç."

echo
echo "== 3. Boot geçmişi (son $BOOTS): RTD3 uyanma vekili"
printf '  %-5s %-22s %6s %6s %6s\n' boot çekirdek hda askı ~rtd3
for ((b = 1 - BOOTS; b <= 0; b++)); do
  k=$(journalctl -b "$b" -k --no-pager -o cat -g 'Linux version' 2>/dev/null | grep -o 'Linux version [^ ]*' | head -1)
  [[ -n $k ]] || continue
  h=$(journalctl -b "$b" -k --no-pager -o cat -g 'Enabling HDA controller' 2>/dev/null | grep -c .)
  s=$(journalctl -b "$b" -k --no-pager -o cat -g 'PM: suspend entry' 2>/dev/null | grep -c .)
  # İlk satır boot'taki PCI taraması (quirk FINAL); her askı dönüşü bir tane daha.
  r=$((h - s - 1)); ((r < 0)) && r=0
  printf '  %-5s %-22s %6s %6s %6s\n' "$b" "${k#Linux version }" "$h" "$s" "$r"
done

echo
echo "== 4. Generation'lar (son $GENS)"
for p in $(ls -d /nix/var/nix/profiles/system-*-link 2>/dev/null | sort -t- -k2 -n | tail -n "$GENS"); do
  n=${p##*system-}; n=${n%-link}
  kv=$(ls "$p/kernel-modules/lib/modules/" 2>/dev/null | head -1)
  ko=$(find -L "$p/kernel-modules/lib/modules" -name 'nvidia.ko*' 2>/dev/null | grep -v '\.cer$' | head -1)
  nv=-
  [[ -n $ko ]] && nv=$(modinfo -F version "$ko" 2>/dev/null)
  mp=$(cat "$p"/etc/modprobe.d/* 2>/dev/null | grep -o 'NVreg_[A-Za-z]*=[^ ]*' | sort -u | tr '\n' ' ')
  printf '  %-4s %-20s nvidia=%-10s %s\n' "$n" "$kv" "$nv" "$mp"
done
echo "  Ayırmak için: Limine'den eski (7.2.x) generation'ı boot et, bu betiği yeniden koş."

if ((WATCH > 0)); then
  echo
  echo "== 5. İzleme: $WATCH s"
  s0=$(rd "$D/power/runtime_suspended_time")
  exec {NAP}< <(exec tail -f /dev/null)
  read -t "$WATCH" -u "$NAP" _ 2>/dev/null || true
  s1=$(rd "$D/power/runtime_suspended_time")
  echo "  runtime_suspended_time: $s0 → $s1 ms (Δ $((s1 - s0)) ms / $((WATCH * 1000)) ms)"
fi
