# ryoku-session <hyprland|niri> — SDDM'deki "Ryoku" oturumları bununla başlar (ryoku.nix).
#
# Ryoku ~/.config'e hypr, fish, gtk-*, qt6ct, nvim… yazar; bunlar HM/Stylix'in dosyaları.
# Çözüm ayrı bir XDG_CONFIG_HOME katmanı: RYOKU_PRIVATE adları katmanda gerçek dizin,
# kalan her ~/.config girdisi katmanda symlink (uygulama ayarları iki oturumda ortak).
# Ortam Nix'ten: RYOKU_PRIVATE, RYOKU_SHARED, RYOKU_HYPRLAND, RYOKU_NIRI_SESSION.

compositor="${1:-hyprland}"
case "$compositor" in
  hyprland) cmd="$RYOKU_HYPRLAND"; needs=(hypr/hyprland.lua hypr/settings.lua hypr/rebinds.lua) ;;
  niri) cmd="$RYOKU_NIRI_SESSION"; needs=(niri/config.kdl niri/settings.kdl niri/rebinds.kdl) ;;
  *)
    echo "ryoku-session: bilinmeyen compositor: $compositor" >&2
    exit 2
    ;;
esac

real="$HOME/.config"
layer="${XDG_DATA_HOME:-$HOME/.local/share}/ryoku/xdg-config"
run="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/ryoku-session"
read -r -a private <<< "$RYOKU_PRIVATE"
read -r -a shared <<< "$RYOKU_SHARED"

is_private() {
  local p
  for p in "${private[@]}"; do
    [ "$1" = "$p" ] && return 0
  done
  return 1
}

shopt -s nullglob dotglob
mkdir -p "$layer" "$run"

# Ryoku'ya özgü adlar gerçek ~/.config'de durur: bazı betikleri $HOME/.config'i sabit
# okur (qylock, fastfetch amblemi). Katman bunlara da yalnız link verir.
for n in "${shared[@]}"; do
  mkdir -p "$real/$n"
done
# Ryoku modülleri bazı hypr varlıklarını XDG'yi atlayıp $HOME/.config/hypr'den okur
# (Super+N → scripts/ryoku-workspace, ekran shader'ı → shaders/). hypr özel; HM'de bu
# adlar yok, gerçek dizine katmandakilere link verilir.
mkdir -p "$real/hypr"
for n in scripts shaders; do
  [ -e "$real/hypr/$n" ] || [ -L "$real/hypr/$n" ] || ln -s "$layer/hypr/$n" "$real/hypr/$n"
done

# Symlink çiftliği. Önce bayatlar: hedefi gitmiş ya da sonradan özel sayılan linkler.
for e in "$layer"/*; do
  [ -L "$e" ] || continue
  n="${e##*/}"
  [ "$(readlink "$e")" = "$real/$n" ] || continue
  if is_private "$n" || { [ ! -e "$real/$n" ] && [ ! -L "$real/$n" ]; }; then
    rm -f "$e"
  fi
done
for e in "$real"/*; do
  n="${e##*/}"
  is_private "$n" && continue
  [ -e "$layer/$n" ] || [ -L "$layer/$n" ] || ln -s "$real/$n" "$layer/$n"
done

# İlk giriş tohumları; varsa dokunulmaz.
mkdir -p "$layer/gtk-3.0" "$layer/hypr" "$layer/dconf"
# Nautilus yer imleri iki oturumda ortak.
if [ ! -e "$layer/gtk-3.0/bookmarks" ] && [ -e "$real/gtk-3.0/bookmarks" ]; then
  ln -s "$real/gtk-3.0/bookmarks" "$layer/gtk-3.0/bookmarks"
fi
# dconf ayrı (Ryoku gtk-theme/color-scheme/icon-theme yazar); uygulama tercihleri kopyayla gelir.
if [ ! -e "$layer/dconf/user" ] && [ -f "$real/dconf/user" ]; then
  cp "$real/dconf/user" "$layer/dconf/user"
fi
# GPU: Ryoku varsayılanı dGPU'yu birincil sabitler (dizüstünde de). Burada hibrit:
# AQ_DRM_DEVICES oturum ortamından (aero-mux-detect symlink'leri), MUX'a uyar.
# gpu.lua Ryoku'da tohum dosyası → materialize var olanı ezmez. Hub > GPU'dan değişir.
if [ ! -e "$layer/hypr/gpu.lua" ]; then
  printf '%s\n' \
    "-- ryoku-session tohumu: hibrit mod, birincil GPU oturum ortamındaki AQ_DRM_DEVICES." \
    "-- Ryoku Settings > GPU ya da 'ryoku-gpu mode performance' ile dGPU'ya sabitlenir." \
    "-- ryoku-gpu-mode: hybrid" > "$layer/hypr/gpu.lua"
fi
# Terminal paleti: Ryoku'nun config.fish'i sözdizimi renklerini conf.d'deki matugen
# paletinden SONRA sabit renklere çekiyor, starship.toml'u sabit "mythos" paletli. user.fish
# en son yüklenir (Ryoku dokunmaz): paleti yeniden uygula, istem HM'in ANSI adlı starship'i
# (kitty'nin matugen paletini izler).
if [ ! -e "$layer/fish/user.fish" ]; then
  mkdir -p "$layer/fish"
  printf '%s\n' \
    "# ryoku-session tohumu: renkler Ryoku paletinden (bkz. nixos-zixar ryoku-session.sh)." \
    "test -r \$__fish_config_dir/conf.d/ryoku-colors.fish; and source \$__fish_config_dir/conf.d/ryoku-colors.fish" \
    "test -r \$HOME/.config/starship.toml; and set -gx STARSHIP_CONFIG \$HOME/.config/starship.toml" \
    > "$layer/fish/user.fish"
fi
# Keyring: NixOS'ta PAM sddm → login substack'i (pam_gnome_keyring orada), Ryoku bunu
# göremez ve "never-ask" sanıp parolasız anahtarlık tohumlar. Doğru mod kayıtlı olsun.
if [ ! -e "$real/ryoku/keyring.json" ]; then
  printf '%s\n' '{"mode":"unlock-on-login"}' > "$real/ryoku/keyring.json"
fi

# matugen çıktı yollarını "~/.config/…" ile yazar ve ~'yi $HOME'dan açar (XDG'yi atlar):
# fish/conf.d, yazi, cava, zathura gerçek config'e düşerdi. matugen sarmalayıcısı
# HOME'u bu sahte eve çevirir: .config → katman, gerisi gerçek eve link.
fakehome="$run/home"
rm -rf "$fakehome"
mkdir -p "$fakehome"
for e in "$HOME"/*; do
  n="${e##*/}"
  [ "$n" = .config ] || ln -s "$e" "$fakehome/$n"
done
ln -s "$layer" "$fakehome/.config"

export XDG_CONFIG_HOME="$layer" RYOKU_SESSION=1 RYOKU_MATUGEN_HOME="$fakehome"
vars=(XDG_CONFIG_HOME RYOKU_SESSION RYOKU_MATUGEN_HOME)

# Compositor'dan ÖNCE yöneticiye: autostart'taki ilk gsettings dconf.service'i
# etkinleştirir; eski ortamla kalkarsa gerçek dconf'a yazar.
dbus-update-activation-environment --systemd "${vars[@]}" || true
systemctl --user stop dconf.service 2>/dev/null || true

cleanup() {
  dbus-update-activation-environment --systemd \
    XDG_CONFIG_HOME= RYOKU_SESSION= RYOKU_MATUGEN_HOME= || true
  systemctl --user unset-environment "${vars[@]}" || true
  systemctl --user stop ryoku-session.target dconf.service 2>/dev/null || true
}

# İlk giriş: config yoksa compositor varsayılan config'le açılır ve Ryoku autostart'ı hiç
# koşmaz (upstream ryoku-niri-session ile aynı kırma noktası). settings/rebinds sağlayıcının
# ürettikleri; materialize yarıda kalırsa yoklar ve niri include'u sert hata verir (9 Eki).
state="${XDG_STATE_HOME:-$HOME/.local/state}/ryoku"
mkdir -p "$state"
rm -f "$layer"/niri/*.ryoku-nix.*
for f in "${needs[@]}"; do
  if [ ! -f "$layer/$f" ]; then
    ryoku-materialize > "$state/session-materialize.log" 2>&1 ||
      echo "ryoku-session: materialize başarısız, bkz. $state/session-materialize.log" >&2
    break
  fi
done

"$cmd" &
pid=$!
trap 'kill -TERM "$pid" 2>/dev/null || true' TERM INT HUP
while :; do
  wait "$pid" && status=0 || status=$?
  kill -0 "$pid" 2>/dev/null || break
done
cleanup
exit "$status"
