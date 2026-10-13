# gamerun — Steam / Prism (mc-run) / emu-run ortak oyun sarmalayıcısı.
# - Yan etkiler (taskset, game-perf, PRIME) başarısız olursa uyar ve devam et; oyun hep açılır.
# - game-perf.service doğrudan sürülür (gamemoderun'a gerek yok).
# - Ayar sırası: launch options env'i > ~/.config/gamerun/<SteamAppId>.env > default.env > varsayılan.
# - MangoHud (GR_HUD) ve gamescope (GR_GS) 8 Eki 2026'da bu makinede denendi: çalışıyor.
#   gamescope'un eski "çöküyor" sorunu cihaz seçimiydi — NVIDIA'yı seçince sunum iGPU'ya
#   geçemiyor, siyah ekran; --prefer-vk-device iGPU ile oyun yine dGPU'da çizilir.
# - PRIME GL için __GLX_VENDOR_LIBRARY_NAME şart.
# - Oyun fan kipi (gaming) trap + referans sayacıyla kapanır; sızanı game-perf-reap.service toplar.
# Tüketiciler: usr/steam.nix + home/apps/games.nix — ikisini de build et.
{ pkgs }:

let
  # gamescope'un kompozisyon cihazı = paneli süren iGPU (Radeon 860M).
  igpuVk = "1002:1114";
in

pkgs.writeShellScriptBin "gamerun" ''
  # %command% ZORUNLU: yoksa Steam bunu sarmalayıcı saymaz, oyunun argümanı olur.

  set -u

  GR_CO=${pkgs.coreutils}/bin          # mkdir/rm/id — FHS kum havuzunda PATH'e güvenme
  GR_TASKSET=${pkgs.util-linux}/bin/taskset
  GR_SYSTEMCTL=/run/current-system/sw/bin/systemctl   # /nix/store değil: KOŞAN sistemin
                                                      # systemd'siyle konuşmalı (sched.nix
                                                      # aynı gerekçeyle aynı yolu kullanır)

  gr_say() { [ "''${GR_QUIET:-0}" = "1" ] || echo "gamerun: $*" >&2; }

  # ---- %command% unutulmuş mu? ----
  if [ "$#" -eq 0 ]; then
    echo "gamerun: argüman yok. Steam launch options'ta '%command%' EKSİK." >&2
    echo "gamerun: doğrusu → gamerun %command%" >&2
    exit 2
  fi

  # ---- 0) Kalıcı ayar dosyaları: launch options'a dokunmadan oyun başına ayar ----
  # Satır biçimi KEY=değer (# yorum). Önce tanımlanan kazanır → env > appid > default.
  # Değer olduğu gibi alınır (tırnak/genişletme yok).
  GR_CONF="''${XDG_CONFIG_HOME:-$HOME/.config}/gamerun"
  for GR_F in "$GR_CONF/''${SteamAppId:-_}.env" "$GR_CONF/default.env"; do
    [ -r "$GR_F" ] || continue
    gr_say "ayar: $GR_F"
    while IFS= read -r GR_L || [ -n "$GR_L" ]; do
      GR_K="''${GR_L%%=*}"
      [ "$GR_K" != "$GR_L" ] || continue
      case "$GR_K" in ""|[0-9]*|*[!A-Za-z0-9_]*) continue ;; esac
      eval "[ -n \"\''${$GR_K+x}\" ]" || export "$GR_K=''${GR_L#*=}"
    done < "$GR_F"
  done

  # ---- 1) PRIME offload (GL/EGL) — nvidia-offload ile aynı üçlü; Vulkan'a dokunmaz ----
  # Ters yön: __GLX_VENDOR_LIBRARY_NAME=mesa (LIBGL_ALWAYS_SOFTWARE=1 tek başına no-op).
  export __NV_PRIME_RENDER_OFFLOAD="''${__NV_PRIME_RENDER_OFFLOAD:-1}"
  export __NV_PRIME_RENDER_OFFLOAD_PROVIDER="''${__NV_PRIME_RENDER_OFFLOAD_PROVIDER:-NVIDIA-G0}"
  export __GLX_VENDOR_LIBRARY_NAME="''${__GLX_VENDOR_LIBRARY_NAME:-nvidia}"

  # ---- 2) Vulkan cihaz seçimi: varsayılan karışma (optimus katmanı listeyi filtreler) ----
  #   GR_GPU=nvidia → yalnız dGPU   GR_GPU=igpu → yalnız iGPU
  case "''${GR_GPU:-auto}" in
    auto) ;;
    nvidia) export __VK_LAYER_NV_optimus=NVIDIA_only ;;
    igpu)   export __VK_LAYER_NV_optimus=non_NVIDIA_only ;;
    *) gr_say "UYARI: GR_GPU=''${GR_GPU} tanınmadı (auto|nvidia|igpu) — yok sayıldı" ;;
  esac

  # ---- 2b) Sürücü/Proton varsayılanları (hepsi :- → launch options'ta ezilebilir) ----
  # NVIDIA shader önbelleği: varsayılan ~1 GB tavanı ve temizliği büyük oyunlarda (DX12/VKD3D)
  # önbelleği her açılışta söküp takılmayı geri getiriyor → 12 GB, temizlik yok.
  export __GL_SHADER_DISK_CACHE_SIZE="''${__GL_SHADER_DISK_CACHE_SIZE:-12000000000}"
  export __GL_SHADER_DISK_CACHE_SKIP_CLEANUP="''${__GL_SHADER_DISK_CACHE_SKIP_CLEANUP:-1}"
  # DLSS 4 (GE / CachyOS Proton): güncel nvngx_dlss* prefix'in umu/ dizinine iner, dxvk-nvapi
  # DRS override'ıyla yüklenir — oyun dosyalarına dokunmaz. Valve Proton'da / yerel oyunda no-op.
  # Kapatmak: PROTON_DLSS_UPGRADE=0 gamerun %command%
  export PROTON_DLSS_UPGRADE="''${PROTON_DLSS_UPGRADE:-1}"

  # ---- 2c) Katmanlar: Wine-Wayland, MangoHud, gamescope (içten dışa sarılır) ----
  # GR_WAYLAND=1 → Proton'un yerel Wayland sürücüsü (XWayland yok; GE/CachyOS/Proton 10+).
  [ "''${GR_WAYLAND:-0}" = "1" ] && export PROTON_ENABLE_WAYLAND=1

  # GR_FPS=N → DXVK/VKD3D'nin kendi kare sınırlayıcısı (API içinde, düzgün aralık). 1%/0.1% low'u
  # iyileştiren asıl düğme: oyunun sürekli tutabildiği değerin biraz altı, VRR aralığında (≤ 162).
  # Ölçüm (9 Eki 2026, KCD menü + stress-ng): lavd / bpfland / cake / scx yok / Zen5 pin / CPU
  # performance → 1% ≈ 117, 0.1% 104–115 hepsinde; GPU'ya dayalı sahnede CPU tarafı fark yaratmıyor.
  if [ -n "''${GR_FPS:-}" ]; then
    export DXVK_FRAME_RATE="$GR_FPS" VKD3D_FRAME_RATE="$GR_FPS"
  fi

  # GR_HUD=1 (varsayılan) → MangoHud yüklü ama GİZLİ başlar; Sağ Shift+F12 aç/kapa.
  # Ayarlar ~/.config/MangoHud/MangoHud.conf (home/apps/games.nix). GR_HUD=0 → hiç yükleme.
  GR_HUD="''${GR_HUD:-1}"

  # GR_GS=1 → gamescope (yerel çözünürlük)   GR_GS=1920x1200 → o çözünürlükte çiz, FSR ile büyüt
  #   GR_GS_FILTER=fsr|nis|linear|pixel   GR_GS_ARGS="..." → ek bayraklar (ör. -o 30 odak dışı FPS)
  # Nested: Hyprland içinde tam ekran pencere, VRR ve imleç kilidi açık.
  GR_GS="''${GR_GS:-0}"
  if [ "$GR_GS" != "0" ]; then
    GR_GSA="--prefer-vk-device ${igpuVk} -W 2560 -H 1600 -r 165 -f --adaptive-sync --force-grab-cursor"
    case "$GR_GS" in
      *x*) GR_GSA="$GR_GSA -w ''${GR_GS%x*} -h ''${GR_GS#*x} -F ''${GR_GS_FILTER:-fsr}" ;;
    esac
    if [ "$GR_HUD" = "1" ]; then
      GR_GSA="$GR_GSA --mangoapp"                       # gamescope içinde katman değil mangoapp
      export PATH="${pkgs.mangohud}/bin:$PATH"
    fi
    # shellcheck disable=SC2086 — bayrak listesi bilerek bölünür
    set -- ${pkgs.gamescope}/bin/gamescope $GR_GSA ''${GR_GS_ARGS:-} -- "$@"
  elif [ "$GR_HUD" = "1" ]; then
    set -- ${pkgs.mangohud}/bin/mangohud "$@"
  fi

  # ---- 3) CPU maskesi delme (cores.nix maskesi yumuşak; varsayılan 16 CPU) ----
  #   GR_PIN=big → Zen5 + SMT (0,2,..,14)   GR_PIN=fast → 4,6,12,14   GR_PIN=0,2,4 → ham liste
  case "''${GR_PIN:-}" in
    ""|all) GR_CPUS="0-15" ;;
    big)    GR_CPUS="0,2,4,6,8,10,12,14" ;;
    fast)   GR_CPUS="4,6,12,14" ;;
    *)      GR_CPUS="$GR_PIN" ;;
  esac
  # İlke A: maskeyi ÖNCE kuru kuruya dene. Geçersizse oyunu düşürme, uyar geç.
  if [ -x "$GR_TASKSET" ] && "$GR_TASKSET" -c "$GR_CPUS" true 2>/dev/null; then
    set -- "$GR_TASKSET" -c "$GR_CPUS" "$@"
  else
    gr_say "UYARI: taskset -c $GR_CPUS başarısız — CPU maskesi delinmedi (Zen5c'de kalır)"
    GR_CPUS="(uygulanmadı)"
  fi

  # ---- 4) Çalışma-zamanı durumu -------------------------------------------
  GR_RUNTIME="''${XDG_RUNTIME_DIR:-/run/user/$("$GR_CO/id" -u)}"
  GR_STATE="$GR_RUNTIME/gamerun.d"

  # GR_CPUMAX işareti game-perf'ten ÖNCE yazılmalı (game-perf okur: varsa performance, yoksa balanced).
  if [ "''${GR_CPUMAX:-0}" = "1" ]; then
    : > "$GR_RUNTIME/gamerun-cpumax" 2>/dev/null || true
  else
    "$GR_CO/rm" -f "$GR_RUNTIME/gamerun-cpumax" 2>/dev/null || true
  fi

  # ---- 5) game-perf.service — doğrudan, PID dosyalı referans sayacı ----
  GR_PERF=0
  if [ "''${GR_NOPERF:-0}" = "1" ]; then
    gr_say "game-perf ATLANDI (GR_NOPERF=1) — arıza ikilemesi için"
  elif [ ! -x "$GR_SYSTEMCTL" ]; then
    gr_say "UYARI: $GR_SYSTEMCTL yok — perf zinciri atlandı"
  else
    "$GR_CO/mkdir" -p "$GR_STATE" 2>/dev/null || true

    # Sızıntı sıfırlaması: SIGKILL'lenmiş örnek game-perf'i active bırakmışsa (oneshot + RemainAfterExit →
    # start ExecStart'ı yeniden koşturmaz) ölü kayıtları temizle, gerekirse yeniden başlat.
    GR_LIVE=0
    for GR_F in "$GR_STATE"/*; do
      [ -e "$GR_F" ] || continue
      GR_P="''${GR_F##*/}"
      if kill -0 "$GR_P" 2>/dev/null; then
        GR_LIVE=1
      else
        "$GR_CO/rm" -f "$GR_F" 2>/dev/null || true
      fi
    done
    # Sızmış/failed oturumda `restart`: stop + start yarışıyor (scx PartOf ~2 sn sürüyor, start iptal oluyor).
    GR_START_VERB=start
    GR_UNIT_ST=$("$GR_SYSTEMCTL" is-active game-perf.service 2>/dev/null || true)
    if [ "$GR_LIVE" = "0" ]; then
      case "$GR_UNIT_ST" in
        active)
          gr_say "önceki oturum sızmış (game-perf açık, canlı gamerun yok) — sıfırlanıyor"
          GR_START_VERB=restart
          ;;
        failed)
          gr_say "game-perf 'failed' kalmış — sıfırlanıyor"
          GR_START_VERB=restart
          ;;
      esac
    fi

    : > "$GR_STATE/$$" 2>/dev/null || true
    GR_PERF=1
    # --no-block: servis oyunun açılışını geciktirmesin.
    if "$GR_SYSTEMCTL" "$GR_START_VERB" --no-block game-perf.service 2>/dev/null; then
      gr_say "game-perf.service istendi (scx_lavd + AC'de 0xED profil 2 + gaming fan)"
    else
      gr_say "UYARI: game-perf.service başlatılamadı (polkit kuralı? sched.nix'e bak)"
    fi
  fi

  gr_cleanup() {
    trap - EXIT
    [ "$GR_PERF" = "1" ] || return 0
    "$GR_CO/rm" -f "$GR_STATE/$$" 2>/dev/null || true
    for GR_F in "$GR_STATE"/*; do
      [ -e "$GR_F" ] || continue
      GR_OTHER="''${GR_F##*/}"
      if kill -0 "$GR_OTHER" 2>/dev/null; then
        gr_say "başka gamerun örneği ($GR_OTHER) sürüyor — game-perf açık bırakıldı"
        return 0
      fi
      "$GR_CO/rm" -f "$GR_F" 2>/dev/null || true   # ölü kayıt
    done
    "$GR_CO/rm" -f "$GR_RUNTIME/gamerun-cpumax" 2>/dev/null || true
    "$GR_SYSTEMCTL" stop --no-block game-perf.service 2>/dev/null || true
    gr_say "game-perf.service durduruldu (fan/profil boot varsayılanına döner)"
  }

  # ---- 6) Oyunu çalıştır: exec değil, arka plan + wait (temizlik trap'i koşabilsin) ----
  gr_child=0
  gr_forward() { [ "$gr_child" -ne 0 ] && kill -TERM "$gr_child" 2>/dev/null; return 0; }
  trap gr_forward INT TERM HUP     # Steam'in "Durdur" düğmesi oyuna ulaşsın
  trap gr_cleanup EXIT

  gr_say "başlıyor — CPU=$GR_CPUS GPU=''${GR_GPU:-auto} perf=$GR_PERF hud=$GR_HUD gs=$GR_GS fps=''${GR_FPS:-yok} wayland=''${GR_WAYLAND:-0}"

  "$@" &
  gr_child=$!

  # Sinyal trap'i `wait`i >128 ile böler ama çocuk hâlâ yaşıyor olabilir →
  # gerçekten ölene kadar bekle, yoksa oyun ayaktayken fanı düşürürüz.
  gr_rc=0
  while :; do
    wait "$gr_child" && gr_rc=0 || gr_rc=$?
    kill -0 "$gr_child" 2>/dev/null || break
  done

  exit "$gr_rc"
''
