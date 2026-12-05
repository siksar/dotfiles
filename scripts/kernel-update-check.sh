#!/usr/bin/env bash
# Kendi çekirdeğimiz (linux.nix) için güncelleme sinyali — yalnız HABER VERİR, hiçbir şeyi değiştirmez.
#
# Kontroller:
#   1. kernel.org releases.json: yapılandırılmış sürümün serisinde (ör. 7.3) daha yeni bir nokta
#      sürüm (7.3.x) var mı; seri EOL mi; yeni bir ana sürüm (7.4) yayımlandı mı (bilgi).
#   2. CachyOS/linux GitHub sürümleri: serinin final etiketi (cachyos-7.3.N-M, rc değil) çıktıysa
#      ve depoda hâlâ elle taşınmış taban yaması (0001-cachyos-base-<seri>.patch) varsa
#      "0001'i sil, CachyOS tarball'ını src yap" uyarısı (system/kernel/linux/README.md).
# Sonuç journal'a yazılır; içerik değiştiyse masaüstü bildirimi (notify-send) gönderilir.
#
# Ortam (systemd birimi linux-update-check.nix'ten verir; elle koşarken varsayılanlar):
#   KERNEL_VERSION  yapılandırılmış sürüm (varsayılan: uname -r'nin sayısal kısmı)
#   HAS_CACHY_BASE  1 = depoda 0001-cachyos-base-<seri>.patch var
#   STATE_DIR       son bildirim özeti (varsayılan $XDG_STATE_HOME/kernel-update-check)
#
# KULLANIM: bash scripts/kernel-update-check.sh   (ağ yoksa sessizce 0 ile çıkar)
set -u

KERNEL_VERSION=${KERNEL_VERSION:-$(uname -r | grep -o '^[0-9]\+\.[0-9]\+\(\.[0-9]\+\)\?' || true)}
HAS_CACHY_BASE=${HAS_CACHY_BASE:-0}
STATE_DIR=${STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/kernel-update-check}

series=$(echo "$KERNEL_VERSION" | grep -o '^[0-9]\+\.[0-9]\+' || true)
[ -n "$series" ] || { echo "sürüm okunamadı: '$KERNEL_VERSION'" >&2; exit 0; }

# x.y → x.y.0 (sort -V karşılaştırması için)
norm() { case $1 in *.*.*) echo "$1" ;; *) echo "$1.0" ;; esac; }
newer() { [ "$(norm "$1")" != "$(norm "$2")" ] && [ "$(printf '%s\n%s\n' "$(norm "$1")" "$(norm "$2")" | sort -V | tail -1)" = "$(norm "$1")" ]; }

msgs=()

rel=$(curl -fsS --max-time 20 https://www.kernel.org/releases.json 2>/dev/null) || rel=""
# HTTP 200 ama JSON değil (captive portal, vekil sayfası): jq errexit ile betiği düşürmesin.
if [ -n "$rel" ] && ! echo "$rel" | jq -e '.releases | arrays' >/dev/null 2>&1; then
  rel=""
fi
if [ -n "$rel" ]; then
  # Serideki en yeni sürüm ve EOL bayrağı
  best=$(echo "$rel" | jq -r --arg s "$series" \
    '[.releases[] | select(.version == $s or (.version | startswith($s + "."))) | .version] | .[]' |
    sort -V | tail -1)
  eol=$(echo "$rel" | jq -r --arg s "$series" \
    '[.releases[] | select(.version == $s or (.version | startswith($s + "."))) | .iseol] | any')
  if [ -n "$best" ] && newer "$best" "$KERNEL_VERSION"; then
    # Kaynak yalnız zixar variant'ında linux.nix; diğerlerinde çekirdek nixpkgs'ten gelir.
    if [ "${KERNEL_VARIANT:-zixar}" = zixar ]; then
      msgs+=("kernel.org: $best çıktı (yapılandırılan $KERNEL_VERSION). linux.nix version + src hash; README bump listesi.")
    else
      msgs+=("kernel.org: $best çıktı (yapılandırılan $KERNEL_VERSION); çekirdek nixpkgs (variant=$KERNEL_VARIANT) — nixpkgs girdisini güncelleyince gelir.")
    fi
  fi
  [ "$eol" = "true" ] && msgs+=("kernel.org: $series serisi EOL — bir sonraki seriye geçişi planla.")
  main=$(echo "$rel" | jq -r '.releases[] | select(.moniker == "mainline") | .version' | head -1)
  mser=$(echo "$main" | grep -o '^[0-9]\+\.[0-9]\+' || true)
  if [ -n "$mser" ] && newer "$mser" "$series" && ! echo "$main" | grep -q -- '-rc'; then
    msgs+=("kernel.org: yeni ana sürüm $main (bilgi; büyük sürümde kernel.afdo silinir, README).")
  fi
else
  echo "kernel.org releases.json alınamadı (ağ yok?)" >&2
fi

if [ "$HAS_CACHY_BASE" = "1" ]; then
  tags=$(curl -fsS --max-time 20 -H 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/CachyOS/linux/releases?per_page=30" 2>/dev/null |
    jq -r '.[].tag_name' 2>/dev/null) || tags=""
  final=$(echo "$tags" | grep -E "^cachyos-${series//./\\.}(\.[0-9]+)?-[0-9]+$" | sort -V | tail -1 || true)
  if [ -n "$final" ]; then
    msgs+=("CachyOS $final yayımlandı: 0001-cachyos-base-$series.patch'i sil, o etiketin tarball'ını src yap (system/kernel/linux/README.md).")
  fi
fi

if [ ${#msgs[@]} -eq 0 ]; then
  echo "çekirdek $KERNEL_VERSION güncel (seri $series)."
  exit 0
fi

body=$(printf '%s\n' "${msgs[@]}")
echo "$body"

mkdir -p "$STATE_DIR"
sum=$(echo "$body" | sha256sum | cut -d' ' -f1)
last=$(cat "$STATE_DIR/last" 2>/dev/null || true)
if [ "$sum" != "$last" ]; then
  if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Çekirdek" -i system-software-update "Çekirdek güncellemesi" "$body" 2>/dev/null || true
  fi
  echo "$sum" > "$STATE_DIR/last"
fi
exit 0
