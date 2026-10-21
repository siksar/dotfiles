#!/usr/bin/env bash
# Pil affinity maskesinin A/B'si: A = Zen5c (1,3,5,7 + SMT 9,11,13,15; cores.nix + power-display.nix)
# B = maskesiz (0-15). Çalışma anında değişir → tek boot'ta ABBA.
#
# İki ölçü, ikisi de pilde (PPD power-saver, 2 GHz tavan, boost kapalı — power-display'in pil kolu):
#   idle : SETTLE s sakinleşme + N×10 s örnek, MİNİMUM W (pencerede fork yok).
#   load : sabit iş = JOBS paralel sha256sum, tmpfs'teki aynı SIZE MiB veri üstünde (tarayıcı/
#          Electron gibi çok iş parçacıklı hafif yükün vekili). Ölçü: süre (s) ve enerji (J, 1 s
#          örneklerle ∫P dt). Maske "bedava" ise B'nin J'si A'dan düşük olmamalı.
# cpu-hybrid.md'nin iso-frekans ölçümü (Zen5c ×1,10 enerji) tek iş parçacığıydı; bu betik
# sistem düzeyinde (maske + arka plan + paralellik) bakar.
#
# Maske power-display.nix'teki gibi uygulanır (PID1 + tüm süreçler, nix-daemon muaf). Sonda ve
# EXIT tuzağında power-display.service yeniden koşturulur → maskeyi tek otorite geri kurar.
#
# KULLANIM (fişsiz, %40 parlaklık, uygulamalar kapalı, dokunma):
#   sudo bash scripts/battery-mask-ab.sh
#   sudo MODES=idle ORDER="A B B A A B B A" bash scripts/battery-mask-ab.sh
# Değişkenler: MODES="idle load" ORDER="A B B A" SETTLE=60 N=6 JOBS=4 SIZE=768 OUT=/tmp/battery-mask-ab.txt
set -u
PATH=/run/wrappers/bin:/run/current-system/sw/bin:$PATH

[[ $EUID == 0 ]] || { echo "root gerekli (sudo)" >&2; exit 1; }

MODES=${MODES:-"idle load"}
ORDER=${ORDER:-"A B B A"}
SETTLE=${SETTLE:-60}
N=${N:-6}
JOBS=${JOBS:-4}
SIZE=${SIZE:-768}
OUT=${OUT:-/tmp/battery-mask-ab.txt}
BAT=/sys/class/power_supply/BAT1
ZEN5C=1,3,5,7,9,11,13,15

[[ -r $BAT/current_now ]] || { echo "HATA: $BAT yok" >&2; exit 1; }
read -r ac < /sys/class/power_supply/ACAD/online
[[ $ac == 0 ]] || { echo "HATA: fiş takılı — current_now tüketimi göstermez" >&2; exit 1; }
systemctl is-active --quiet game-perf.service && { echo "HATA: game-perf açık (affinity'yi gamerun yönetiyor)" >&2; exit 1; }

DATA=/dev/shm/battery-mask-ab.bin
restore() {
  rm -f "$DATA"
  systemctl start power-display.service 2>/dev/null || true
}
trap restore EXIT

exec {NAP}< <(exec tail -f /dev/null)
nap() { read -t "$1" -u "$NAP" _ 2>/dev/null || true; }

set_mask() {
  local mask=$1 P PID comm
  taskset -a -pc "$mask" 1 >/dev/null 2>&1 || true
  for P in /proc/[0-9]*; do
    PID=${P#/proc/}
    IFS= read -r -d "" _ < "$P/cmdline" 2>/dev/null || continue   # kernel thread'leri atla
    read -r comm < "$P/comm" 2>/dev/null || true
    [[ $comm == nix-daemon ]] && continue
    taskset -a -pc "$mask" "$PID" >/dev/null 2>&1 || true
  done
}

uw() { local c v; read -r c < "$BAT/current_now"; read -r v < "$BAT/voltage_now"; echo $((c * v / 1000000)); }

measure_idle() {
  local -a W; local i x mn
  nap "$SETTLE"
  for ((i = 0; i < N; i++)); do
    local c v; read -r c < "$BAT/current_now"; read -r v < "$BAT/voltage_now"
    W+=($((c * v / 1000000))); nap 10
  done
  mn=${W[0]}; for x in "${W[@]}"; do ((x < mn)) && mn=$x; done
  local mx=${W[0]}; for x in "${W[@]}"; do ((x > mx)) && mx=$x; done
  awk -v a="$mn" -v b="$mx" 'BEGIN{printf "min %.3f W  yayılım %.3f W", a/1e6, (b-a)/1e6}'
}

measure_load() {
  nap "$SETTLE"
  local t0 t1 e=0 pids=() j
  t0=$(date +%s%N)
  for ((j = 0; j < JOBS; j++)); do sha256sum "$DATA" >/dev/null & pids+=($!); done
  # 1 s örneklerle enerji: tüm işler bitene kadar.
  while kill -0 "${pids[@]}" 2>/dev/null; do
    e=$((e + $(uw)))      # µW × 1 s = µJ
    nap 1
  done
  wait
  t1=$(date +%s%N)
  awk -v e="$e" -v d="$(( (t1 - t0) / 1000000 ))" 'BEGIN{printf "süre %.1f s  enerji %.1f J  ort %.2f W", d/1000, e/1e6, (e/1e6)/(d/1000)}'
}

echo "veri hazırlanıyor: $SIZE MiB → $DATA" >&2
head -c "$((SIZE * 1024 * 1024))" /dev/urandom > "$DATA"
sha256sum "$DATA" >/dev/null   # sayfa önbelleği ısınsın

{
  echo "battery-mask-ab $(date -Is)  çekirdek $(uname -r)  profil $(cat /sys/firmware/acpi/platform_profile)"
  echo "maks frek cpu0/cpu1: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq)/$(cat /sys/devices/system/cpu/cpu1/cpufreq/scaling_max_freq)  boost $(cat /sys/devices/system/cpu/cpu0/cpufreq/boost 2>/dev/null || echo -)"
  for mode in $MODES; do
    for arm in $ORDER; do
      if [[ $arm == A ]]; then set_mask "$ZEN5C"; else set_mask 0-15; fi
      taskset -pc "$( [[ $arm == A ]] && echo "$ZEN5C" || echo 0-15)" $$ >/dev/null 2>&1
      printf '%-4s %s  ' "$mode" "$arm"
      case $mode in
        idle) measure_idle ;;
        load) measure_load ;;
      esac
      echo
    done
  done
  echo "Karar: idle Δmin < 0.1 W ve load'da B'nin J'si ≤ A ise pil kolu (power-display.nix MASK) + cores.nix"
  echo "boot maskesi kaldırılabilir. Tersi ise maske kalır; sonucu cores.nix yorumuna tarihli yaz."
} | tee "$OUT"
