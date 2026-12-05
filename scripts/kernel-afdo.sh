#!/usr/bin/env bash
# Çekirdek AutoFDO profili: topla → üret → depoya koy (system/kernel/linux.nix).
#
# AutoFDO, çekirdeği BU makinedeki gerçek iş yükünden toplanan dal örnekleriyle yeniden derler:
# sıcak yollar bir arada dizilir, soğuk kod ayrılır (-fsplit-machine-functions). Upstream belge:
# Documentation/dev-tools/autofdo.rst. Zen 5'te dal yığını amd_lbr_v2 ile gelir.
#
# Ön koşul: profil TOPLANABİLİR çekirdekle boot edilmiş olmak. linux.nix'te linux/kernel.afdo
# yoksa çekirdek zaten öyle derlenir (AUTOFDO_CLANG=y, profilsiz; çalışma zamanı farkı yok).
#
# KULLANIM
#   scripts/kernel-afdo.sh check                  # LBRv2, AUTOFDO_CLANG, vmlinux = çalışan çekirdek mi
#   sudo scripts/kernel-afdo.sh record [SANİYE]   # sistem geneli örnekleme (vars. 600 s); bu sırada
#                                                 # oyna / derle / masaüstünü kullan
#   sudo scripts/kernel-afdo.sh record -- KOMUT…  # yalnız komut süresince; komut kullanıcı olarak koşar
#   scripts/kernel-afdo.sh profile                # tüm kayıtlar → system/kernel/linux/kernel.afdo + git add
#   nh os build                                   # profille yeniden derleme; switch + reboot sende
#
# Birden çok `record` (oyun oturumu, derleme, gündelik kullanım) ayrı dosyaya yazılır; `profile`
# hepsini birleştirir — tek tip yük profili o yüke aşırı uydurur. Ham veri ~/.cache/kernel-afdo
# altında (diskte; /tmp tmpfs). Profil, onu üreten derlemeye bağlıdır: büyük çekirdek bump'ında
# (7.3 → 7.4) linux/kernel.afdo'yu VE ~/.cache/kernel-afdo/perf-* kayıtlarını sil, profilsiz
# derle, yeniden topla. Her kaydın yanına vmlinux build-id'si (perf-*.data.buildid) yazılır;
# `profile` çalışan çekirdekle uyuşmayan veya yan dosyası olmayan kaydı atlar.
set -euo pipefail

FLAKE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
USER_NAME="${SUDO_USER:-$(id -un)}"
USER_HOME="$(getent passwd "$USER_NAME" | cut -d: -f6)"
DIR="${AFDO_DIR:-$USER_HOME/.cache/kernel-afdo}"
OUT="$FLAKE/system/kernel/linux/kernel.afdo"

# Zen 5 ex_ret_brn_tkn (amdzen5 perf JSON: EventCode 0xc4, "Retired taken branch instructions").
# libpfm 4.13 Zen 5'i tanımıyor → belgedeki RETIRED_TAKEN_BRANCH_INSTRUCTIONS yerine ham kod.
EVENT="${AFDO_EVENT:-r0c4:k}"
PERIOD="${AFDO_PERIOD:-500009}" # asal: örnekleme periyodik döngülerle hizalanmasın (belge önerisi)

die() { echo "kernel-afdo: $*" >&2; exit 1; }

# nix'i her zaman depo sahibi olarak çalıştır: root, kullanıcıya ait git deposunu
# "dubious ownership" diye reddeder.
as_user() {
  if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
    sudo -u "$SUDO_USER" -H "$@"
  else
    "$@"
  fi
}

# Araçlar depodaki nixpkgs pin'inden: perf + çekirdeği derleyen LLVM (linux.nix: llvmPackages_22).
# Profil formatı LLVM sürümüne bağlı; derleyiciyle aynı llvm-profgen şart.
tool() {
  as_user nix build --no-link --print-out-paths "$FLAKE#nixosConfigurations.nixos.pkgs.$1" | tail -n1
}

# Çalışan çekirdeğin dev çıktısı (vmlinux orada). Depo değişmiş olabilir → flake'i değil, boot
# edilen sistemin çekirdeğini izle: /run/booted-system/kernel → türev → dev çıktısı.
booted_vmlinux() {
  local k drv dev
  k="$(readlink -f /run/booted-system/kernel)"
  drv="$(nix-store -q --deriver "$k")"
  [ -e "$drv" ] || die "çalışan çekirdeğin türevi store'da yok ($drv) — nix-collect-garbage silmiş olabilir"
  dev="$(nix-store -q --outputs "$drv" | grep -- '-dev$' || true)"
  [ -n "$dev" ] || die "dev çıktısı bulunamadı"
  [ -e "$dev/vmlinux" ] || as_user nix-store -r "$dev" >/dev/null
  [ -e "$dev/vmlinux" ] || die "$dev/vmlinux yok"
  echo "$dev/vmlinux"
}

# vmlinux'un ELF build-id'si (derleyiciyle aynı llvm-readelf).
buildid() {
  local llvm
  llvm="$(tool llvmPackages_22.llvm)"
  "$llvm/bin/llvm-readelf" -n "$1" | awk '/Build ID/ {print $3}'
}

check() {
  # grep -q boruda erken çıkar → yazan taraf SIGPIPE (141) alır, pipefail tüm hattı düşürür.
  grep -qw amd_lbr_v2 /proc/cpuinfo || die "amd_lbr_v2 yok: dal yığını örneklenemez"
  zcat /proc/config.gz | grep -x 'CONFIG_AUTOFDO_CLANG=y' >/dev/null \
    || die "çalışan çekirdek AUTOFDO_CLANG=y değil: linux.nix'le derleyip boot et"

  local vml want
  vml="$(booted_vmlinux)"
  want="$(buildid "$vml")"
  [ -n "$want" ] || die "vmlinux'ta build-id yok"
  # /sys/kernel/notes ham ELF notları; build-id baytları içinde geçmeli.
  od -An -v -tx1 /sys/kernel/notes | tr -d ' \n' | grep "$want" >/dev/null \
    || die "vmlinux ($want) çalışan çekirdekle eşleşmiyor"
  echo "tamam: amd_lbr_v2, AUTOFDO_CLANG=y, build-id $want"
  echo "vmlinux: $vml"
  find "$DIR" -maxdepth 1 -name 'perf-*.data' -printf 'kayıt: %p (%s bayt)\n' 2>/dev/null || true
}

record() {
  [ "$(id -u)" -eq 0 ] || die "record root ister (sistem geneli -a ve :k olayları): sudo ile çalıştır"
  check >/dev/null
  local perf data bid
  perf="$(tool perf)/bin/perf"
  bid="$(buildid "$(booted_vmlinux)")"
  install -d -o "$USER_NAME" -m 0755 "$DIR"
  data="$DIR/perf-$(date +%Y%m%d-%H%M%S).data"
  # Ctrl-C yalnız perf'i bitirsin: işleyici kurulu trap'te bash çocuğu bekleyip devam eder
  # (trap '' olsaydı perf de SIGINT'i yok sayardı). Yoksa chown atlanır, dosya root'ta kalır.
  trap 'echo "kernel-afdo: kayıt erken bitirildi"' INT

  if [ "${1:-}" = "--" ]; then
    shift
    [ $# -gt 0 ] || die "record -- KOMUT: komut eksik"
    # Örnekleme root'ta, komut asıl kullanıcıda: root'un nix/git'i depoyu reddeder.
    "$perf" record -e "$EVENT" -c "$PERIOD" -a -N -b -o "$data" -- runuser -u "$USER_NAME" -- "$@" || true
  else
    local secs="${1:-600}"
    [[ "$secs" =~ ^[0-9]+$ ]] || die "süre tam sayı saniye olmalı: '$secs'"
    echo "kernel-afdo: $secs s örnekleniyor → $data (Ctrl-C erken bitirir)"
    "$perf" record -e "$EVENT" -c "$PERIOD" -a -N -b -o "$data" -- sleep "$secs" || true
  fi
  echo "$bid" > "$data.buildid"
  chown "$USER_NAME" "$data" "$data.buildid"
  ls -lh "$data"
}

profile() {
  [ "$(id -u)" -ne 0 ] || die "profile'ı kullanıcı olarak çalıştır (çıktı depoya yazılır)"
  shopt -s nullglob
  local files=("$DIR"/perf-*.data)
  [ ${#files[@]} -gt 0 ] || die "$DIR altında kayıt yok: önce sudo $0 record"
  for f in "${files[@]}"; do
    [ -r "$f" ] || die "$f okunamıyor (root'ta kalmış): sudo chown $USER_NAME '$f'"
  done

  local vml llvm perf parts=() f p bid
  vml="$(booted_vmlinux)"
  bid="$(buildid "$vml")"
  llvm="$(tool llvmPackages_22.llvm)"
  perf="$(tool perf)"
  # llvm-profgen kayıtları `perf script` ile okur → perf PATH'te olmalı.
  export PATH="$perf/bin:$llvm/bin:$PATH"

  for f in "${files[@]}"; do
    # Kayıt, çalışan çekirdeğin vmlinux'uyla aynı derlemeden mi? Değilse llvm-profgen yanlış
    # adresleri eşler ya da eski .afdo yeni profile karışır.
    if [ "$(cat "$f.buildid" 2>/dev/null || true)" != "$bid" ]; then
      echo "kernel-afdo: UYARI: $f çalışan çekirdekle ($bid) eşleşmiyor ya da .buildid yok; atlandı" >&2
      continue
    fi
    p="${f%.data}.afdo"
    if [ ! -s "$p" ] || [ "$p" -ot "$f" ]; then
      echo "kernel-afdo: $f → $p"
      llvm-profgen --kernel --format=extbinary --binary="$vml" --perfdata="$f" -o "$p"
    fi
    parts+=("$p")
  done

  [ ${#parts[@]} -gt 0 ] || die "çalışan çekirdekle eşleşen kayıt yok: sudo $0 record"
  llvm-profdata merge --sample --extbinary -o "$OUT" "${parts[@]}"
  llvm-profdata show --sample "$OUT" 2>/dev/null | head -n 8 || true
  ls -lh "$OUT"
  # Flake yalnız git'in izlediği dosyayı görür.
  git -C "$FLAKE" add "$OUT"
  echo "kernel-afdo: profil hazır ve git'e eklendi → nh os build ile profilli çekirdeği derle"
}

case "${1:-}" in
  check)   check ;;
  record)  shift; record "$@" ;;
  profile) profile ;;
  *) sed -n '2,26p' "$0"; exit 1 ;;
esac
