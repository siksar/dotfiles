#!/usr/bin/env bash
# Lazy RCU'nun reboot'lu A/B'si (pilde, boşta). Boot parametresi olduğu için çalışma anında
# değiştirilemez: her boot bir kol, sonuçlar kalıcı bir TSV'de birikir.
#
#   A = rcu_nocbs=all + rcutree.enable_rcu_lazy=1   (power.nix, 21 Eki 2026'dan beri)
#   B = rcu_nocbs= YOK                               (Limine'de girdiyi 'e' ile aç, rcu_nocbs=all'u sil)
#   (C = rcu_nocbs=all + rcutree.enable_rcu_lazy=0: offload'ın kendi bedelini ayırmak için, isteğe bağlı)
#
# Sıra ABBA (boot'lar arası), kol başına ≥ 2 ölçüm. Koşul: fişsiz, %40 parlaklık, uygulamalar
# kapalı, ekran statik, dokunma. Yöntem idle-baseline.sh ile aynı: SETTLE s sakinleşme, sonra
# N×10 s örnek; pencerede fork yok (bekleme read -t, watt saf bash). Karar MİNİMUM'a bakar.
#
# KULLANIM:
#   bash scripts/rcu-lazy-ab.sh status     # bu boot hangi kol, lazy gerçekten etkin mi
#   bash scripts/rcu-lazy-ab.sh measure    # ölç ve $LOG'a ekle (kol cmdline'dan otomatik)
#   bash scripts/rcu-lazy-ab.sh report     # kol başına özet
# Değişkenler: SETTLE=120 N=6 LOG=~/.local/state/rcu-lazy-ab.tsv
set -u
PATH=/run/current-system/sw/bin:$PATH
# tr_TR gibi yerel ayarlarda bash printf %.3f, awk'ın nokta ondalıklı çıktısını okuyamaz.
export LC_ALL=C

LOG=${LOG:-${XDG_STATE_HOME:-$HOME/.local/state}/rcu-lazy-ab.tsv}
SETTLE=${SETTLE:-120}
N=${N:-6}
BAT=/sys/class/power_supply/BAT1
BL=/sys/class/backlight/amdgpu_bl1

arm() {
  local c lazy
  c=$(< /proc/cmdline)
  lazy=$(cat /sys/module/rcutree/parameters/enable_rcu_lazy 2>/dev/null || echo ?)
  if [[ $c == *rcu_nocbs=* ]]; then
    [[ $lazy == Y ]] && echo A || echo C
  else
    echo B
  fi
}

status() {
  local rcuo off
  rcuo=$(ps -eo comm= | grep -c '^rcuo')
  off=$(journalctl -k -b 0 -o cat --no-pager -g 'Offload RCU callbacks' 2>/dev/null | head -1)
  echo "çekirdek        : $(uname -r)"
  echo "kol             : $(arm)"
  echo "rcu_nocbs       : $(grep -o 'rcu_nocbs=[^ ]*' /proc/cmdline || echo yok)"
  echo "enable_rcu_lazy : $(cat /sys/module/rcutree/parameters/enable_rcu_lazy 2>/dev/null || echo ?)"
  echo "rcuo iş parçacığı: $rcuo"
  echo "boot günlüğü    : ${off:-"(Offload satırı yok)"}"
  if [[ $(arm) == A && $rcuo == 0 ]]; then
    echo "UYARI: rcu_nocbs var ama rcuo yok — offload kurulmamış, lazy yine ölü." >&2
  fi
}

measure() {
  [[ -r $BAT/current_now ]] || { echo "HATA: $BAT yok" >&2; exit 1; }
  local ac; read -r ac < /sys/class/power_supply/ACAD/online
  [[ $ac == 0 ]] || { echo "HATA: fiş takılı — current_now tüketimi göstermez" >&2; exit 1; }
  local a; a=$(arm)
  echo "kol $a; $SETTLE s sakinleşme + ${N}×10 s örnek. DOKUNMA." >&2

  exec {NAP}< <(exec tail -f /dev/null)
  nap() { read -t "$1" -u "$NAP" _ 2>/dev/null || true; }
  nap "$SETTLE"

  local -a W
  local i c v loc0 loc1 f0 f1 x
  # LOC (yerel APIC zamanlayıcı kesmesi) toplamı: lazy RCU'nun düşürmesi beklenen uyanma.
  loc0=0; while read -r x rest; do [[ $x == LOC: ]] && { for v in $rest; do [[ $v =~ ^[0-9]+$ ]] && loc0=$((loc0 + v)); done; }; done < /proc/interrupts
  while read -r x f0 _; do [[ $x == processes ]] && break; done < /proc/stat
  for ((i = 0; i < N; i++)); do
    read -r c < "$BAT/current_now"; read -r v < "$BAT/voltage_now"
    W+=($((c * v / 1000000)))    # µW
    nap 10
  done
  loc1=0; while read -r x rest; do [[ $x == LOC: ]] && { for v in $rest; do [[ $v =~ ^[0-9]+$ ]] && loc1=$((loc1 + v)); done; }; done < /proc/interrupts
  while read -r x f1 _; do [[ $x == processes ]] && break; done < /proc/stat

  local mn=${W[0]} mx=${W[0]} sum=0
  for x in "${W[@]}"; do ((x < mn)) && mn=$x; ((x > mx)) && mx=$x; sum=$((sum + x)); done
  local dur=$((N * 10))
  local row
  row=$(printf '%s\t%s\t%s\t%.3f\t%.3f\t%.3f\t%d\t%d\t%s/%s' \
    "$(date -Is)" "$(uname -r)" "$a" \
    "$(awk -v x="$mn" 'BEGIN{print x/1e6}')" \
    "$(awk -v x="$sum" -v n="$N" 'BEGIN{print x/n/1e6}')" \
    "$(awk -v a="$mx" -v b="$mn" 'BEGIN{print (a-b)/1e6}')" \
    $(((loc1 - loc0) / dur)) $(((f1 - f0) / dur)) \
    "$(cat "$BL/brightness" 2>/dev/null)" "$(cat "$BL/max_brightness" 2>/dev/null)")
  mkdir -p "$(dirname "$LOG")"
  [[ -s $LOG ]] || printf 'tarih\tçekirdek\tkol\tmin_W\tort_W\tyayılım_W\tLOC/s\tfork/s\tparlaklık\n' > "$LOG"
  echo "$row" >> "$LOG"
  echo "$row"
  awk -v s="$(awk -v a="$mx" -v b="$mn" 'BEGIN{print (a-b)/1e6}')" 'BEGIN{ if (s > 1.0) print "KİRLİ koşu (yayılım > 1 W): tekrarla" > "/dev/stderr" }'
}

report() {
  [[ -s $LOG ]] || { echo "kayıt yok: $LOG" >&2; exit 1; }
  awk -F'\t' 'NR > 1 && $6 <= 1.0 { n[$3]++; m[$3] += $4; l[$3] += $7 }
    END { for (k in n) printf "kol %s: %d temiz koşu, ort. MİNİMUM %.2f W, LOC/s %.0f\n", k, n[k], m[k]/n[k], l[k]/n[k] }' "$LOG" | sort
  echo "Δ ≥ 0.15 W ve iki kolda ≥ 2 temiz koşu yoksa karar verme (power.md gürültüsü ±0.08 W)."
}

case ${1:-status} in
  status) status ;;
  measure) status >&2; measure ;;
  report) report ;;
  *) echo "kullanım: $0 status|measure|report" >&2; exit 2 ;;
esac
