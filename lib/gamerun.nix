# gamerun — Steam / Prism (mc-run) / emu-run ortak oyun sarmalayıcısı.
# - Yan etkiler (taskset, game-perf, PRIME) başarısız olursa uyar ve devam et; oyun hep açılır.
# - game-perf.service doğrudan sürülür (gamemoderun'a gerek yok).
# - Ayar sırası: launch options env'i > ~/.config/gamerun/<SteamAppId>.local.env (elle) > <SteamAppId>.env
#   (home/apps/games.nix) > default.env > varsayılan.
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
  mfgctl = "${(import ./mfg.nix { inherit pkgs; }).mfgctl}/bin/mfgctl";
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
  # <appid>.local.env: elle deneme katmanı (HM yönetmez; home/apps/games.nix'teki <appid>.env'i ezer).
  for GR_F in "$GR_CONF/''${SteamAppId:-_}.local.env" "$GR_CONF/''${SteamAppId:-_}.env" "$GR_CONF/default.env"; do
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

  # ---- 2) Vulkan/EGL yalıtımı ve cihaz seçimi (optimus katmanı listeyi filtreler) ----
  #   GR_GPU=auto|nvidia → Hyprland oturum yalıtımını (uwsm/env-hyprland) kaldır, RTX 5060 açılsın
  #   GR_GPU=nvidia      → yalnız dGPU   GR_GPU=igpu → yalnız iGPU (oturum yalıtımı korunur)
  case "''${GR_GPU:-auto}" in
    auto)
      unset VK_LOADER_DRIVERS_DISABLE VK_DRIVER_FILES VK_ICD_FILENAMES __EGL_VENDOR_LIBRARY_FILENAMES
      ;;
    nvidia)
      unset VK_LOADER_DRIVERS_DISABLE VK_DRIVER_FILES VK_ICD_FILENAMES __EGL_VENDOR_LIBRARY_FILENAMES
      export __VK_LAYER_NV_optimus=NVIDIA_only
      ;;
    igpu)
      export __VK_LAYER_NV_optimus=non_NVIDIA_only
      ;;
    *)
      gr_say "UYARI: GR_GPU=''${GR_GPU} tanınmadı (auto|nvidia|igpu) — yok sayıldı"
      unset VK_LOADER_DRIVERS_DISABLE VK_DRIVER_FILES VK_ICD_FILENAMES __EGL_VENDOR_LIBRARY_FILENAMES
      ;;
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

  # Oyunun exe'si (Proton: "proton waitforexitandrun <exe>") — oyun klasörüne dokunan adımlar için.
  GR_EXE=""
  for GR_A in "$@"; do
    case "$GR_A" in *.exe|*.EXE|*.Exe) GR_EXE="$GR_A"; break ;; esac
  done

  # ---- 2b') DLSS 4.5 + MFG: sürücü override'ı (dxvk-nvapi DRS = Windows'ta NVIDIA App override'ı) ----
  #   GR_MFG=          → oyunun kendi FG ayarı        GR_MFG=off → FG kapalı (oyun içi açık kalsa da)
  #   GR_MFG=2..6      → sabit çarpan (RTX 50)        GR_MFG=dyn[:MAX] → dinamik MFG, ≤ MAX kat (vars. 4)
  #   GR_MFG_FPS=N     → dinamikte hedef (vars. 158: VRR tavanı 165'in hemen altı)
  #   GR_DLSS_PRESET   → latest (vars., DLSS 4.5: M/L) | k (DLSS 4, daha ucuz) | m | l | default
  #   GR_DLSS_DRS      → ek ham anahtarlar, ör. ngx_dlss_sr_mode=0 (Performance'a zorla)
  # Oyun kendi DLSS-FG'sini açmış olmalı (yoksa FG override'ı boşa düşer); FG'siz oyunlarda OptiScaler
  # yolu (mfgctl opti install). Proton-CachyOS DRS'yi setdefault'la koyduğu için override bayrakları da
  # burada. DXVK_NVAPI_DRS_SETTINGS elle verilmişse hiçbirine dokunulmaz.
  # 18 Eki 2026 Tsushima (85 W GPU): 2x 85/42 sunulan/gerçek; 4x 120/30 → çarpan arttıkça gerçek kare
  # düşüyor, his ağırlaşıyor. Aynı gece pencere kipi Performance'ta 4x 132/33 (%1 112) ile en iyi denge
  # çıktı (home/apps/games.nix: Tsushima GR_MFG=4); 2x–3x ve dyn:3 daha düşük gecikme isteyen oyunlar için.
  if [ -z "''${DXVK_NVAPI_DRS_SETTINGS:-}" ] && [ "$PROTON_DLSS_UPGRADE" != "0" ]; then
    GR_DRS="ngx_dlss_sr_override=on,ngx_dlss_rr_override=on,ngx_dlss_fg_override=on"
    GR_DRS="$GR_DRS,ngx_dlss_sr_override_render_preset_selection=render_preset_''${GR_DLSS_PRESET:-latest}"
    GR_DRS="$GR_DRS,ngx_dlss_rr_override_render_preset_selection=default"
    case "''${GR_MFG:-}" in
      "") ;;
      off|0|1) GR_DRS="$GR_DRS,ngx_dlssg_mode=off" ;;
      [2-6]) GR_DRS="$GR_DRS,ngx_dlssg_multi_frame_count=$((GR_MFG - 1))" ;;
      dyn|dyn:[2-6])
        GR_M="''${GR_MFG#dyn}"; GR_M="''${GR_M#:}"
        GR_DRS="$GR_DRS,ngx_dlssg_mode=dynamic,ngx_dlssg_dynamic_multi_frame_count_max=$((''${GR_M:-4} - 1))"
        GR_DRS="$GR_DRS,ngx_dlssg_dynamic_target_frame_rate=''${GR_MFG_FPS:-158}"
        ;;
      *) gr_say "UYARI: GR_MFG=''${GR_MFG} tanınmadı (off|2..6|dyn[:N]) — yok sayıldı" ;;
    esac
    [ -n "''${GR_DLSS_DRS:-}" ] && GR_DRS="$GR_DRS,$GR_DLSS_DRS"
    export DXVK_NVAPI_DRS_SETTINGS="$GR_DRS"
  fi

  # Streamline < 2.7 MFG bilmiyor, < 2.11 dinamik MFG'yi: çarpan > 2 istenince oyunun sl.*.dll'leri resmî
  # SDK'yla yükseltilir (yedekli; Steam doğrulaması geri alırsa bir sonraki açılışta yeniden).
  # GR_SL_UPGRADE=0 → hiç dokunma, =force → MFG destekli eski sürümü de en yeniye çek.
  if [ -n "$GR_EXE" ] && [ "''${GR_SL_UPGRADE:-1}" != "0" ]; then
    GR_SLMIN=""
    case "''${GR_MFG:-}" in
      [3-6]) GR_SLMIN=2.7 ;;
      dyn*)  GR_SLMIN=2.11 ;;
    esac
    if [ "''${GR_SL_UPGRADE:-1}" = "force" ]; then
      ${mfgctl} sl-upgrade "$GR_EXE" --force || true
    elif [ -n "$GR_SLMIN" ]; then
      ${mfgctl} sl-upgrade "$GR_EXE" --min "$GR_SLMIN" || true
    fi
  fi

  # OptiScaler (mfgctl opti install): FG'siz oyunda upscaler girdisinden NVIDIA DLSS-G/MFG. Kuruluysa
  # exe'nin yanındaki dxgi.dll'i Wine'a yükletir; GR_MFG çarpanını OptiScaler'ın kendi çıkışına da yazar.
  # Proton-CachyOS'un kendi OptiScaler'ı (PROTON_USE_OPTISCALER, ana proje, FG çıkışı dlssg yok) çakışır.
  if [ -n "$GR_EXE" ] && ${mfgctl} opti active "$GR_EXE"; then
    export WINEDLLOVERRIDES="dxgi=n,b''${WINEDLLOVERRIDES:+;$WINEDLLOVERRIDES}"
    unset PROTON_USE_OPTISCALER
    # OptiScaler.ini'de dinamik MFG için ayrı üst sınır anahtarı yok (DLSSG: ForceDMFG, FramerateTargetDMFG,
    # InterpolationCount); dyn:N → InterpolationCount=N-1. Düz dyn de DRS'in varsayılanıyla (4) hizalı.
    # GR_MFG boşken "on": önceki off ile kapattığımız FrameGen.Enabled geri açılır (elle kapatılana dokunmaz).
    case "''${GR_MFG:-}" in
      "")        ${mfgctl} opti fg "$GR_EXE" on || true ;;
      off|0|1)   ${mfgctl} opti fg "$GR_EXE" off || true
                 gr_say "OptiScaler FG kapatıldı (GR_MFG=$GR_MFG)" ;;
      [2-6])     ${mfgctl} opti fg "$GR_EXE" "$GR_MFG" ''${GR_MFG_FPS:+--target-fps "$GR_MFG_FPS"} || true ;;
      dyn|dyn:[2-6])
        GR_M="''${GR_MFG#dyn}"; GR_M="''${GR_M#:}"
        ${mfgctl} opti fg "$GR_EXE" "dyn:''${GR_M:-4}" ''${GR_MFG_FPS:+--target-fps "$GR_MFG_FPS"} || true
        gr_say "OptiScaler'da dinamik MFG üst sınır anahtarı yok: ≤ ''${GR_M:-4}x için DLSSG.InterpolationCount=$((''${GR_M:-4} - 1)) yazıldı''${GR_MFG_FPS:+ (hedef FPS verildiği için OptiScaler çarpanı kendi seçebilir)}" ;;
    esac
    GR_OPTI=1
  fi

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

  # GR_DLSS5=1 → DLSS 5 Neural Rendering (usr/dlss5.nix): sunulan kare Proton altındaki NGX
  # yardımcısından geçer; hareket vektörü optical flow'dan → DLSS'siz oyunlarda da (Sekiro, KCD).
  # Katman yalnız oyuna açılır (gamescope'un kendi swapchain'ine değil). Yardımcı kapalıysa arka
  # planda başlatılır (ilk açılışta Proton prefix'i ~1 dk), katman 5 sn'de bir yeniden bağlanır;
  # bağlanana dek kareler olduğu gibi geçer. Canlı aç/kapa: Hyprland Super+F9.
  GR_DLSS5="''${GR_DLSS5:-0}"
  GR_DLSS5_OWN=0
  GR_DLSSNR=/run/current-system/sw/bin/dlssnr-helper
  if [ "$GR_DLSS5" = "1" ]; then
    # status, modeli Steam kütüphanesinden bağlama adımını da koşturur (lib/dlssnr.nix).
    GR_DLSS5_ST=""
    [ -x "$GR_DLSSNR" ] && GR_DLSS5_ST=$("$GR_DLSSNR" status 2>/dev/null)
    if [ ! -x "$GR_DLSSNR" ]; then
      gr_say "UYARI: GR_DLSS5=1 ama dlssnr-helper yok (usr/dlss5.nix) — yok sayıldı"
      GR_DLSS5=0
    elif [ ! -e "''${XDG_DATA_HOME:-$HOME/.local/share}/dlssnr/binaries/nvngx_dlssnr.dll" ]; then
      # Model yoksa yardımcı yalnız VRAM ve Proton açılışı harcar, kareye dokunmaz → hiç kurma.
      gr_say "DLSS 5 atlandı: nvngx_dlssnr.dll yok (dlssnr-helper import-binaries <klasör>)"
      GR_DLSS5=0
    fi
  fi
  if [ "$GR_DLSS5" = "1" ]; then
    case "$GR_DLSS5_ST" in
      "helper running"*) ;;
      *)
        ${pkgs.util-linux}/bin/setsid "$GR_DLSSNR" start >/dev/null 2>&1 &
        GR_DLSS5_OWN=1
        gr_say "DLSS 5 yardımcısı başlatılıyor (log: ~/.local/state/dlssnr/helper.log)"
        ;;
    esac
    # GR_DLSS5_SET="style=1 workingscale=0.5" → oyun başına model ayarı (dlssnr-shmctl set). Başlık
    # katman bağlanınca yeniden kurulabildiği için bağlantıyı bekleyip öyle yazar (≤ 3 dk, arka planda).
    if [ -n "''${GR_DLSS5_SET:-}" ]; then
      (
        GR_CTL=/run/current-system/sw/bin/dlssnr-shmctl
        GR_SHMF="/dev/shm/dlssnr-$("$GR_CO/id" -u)/shm.bin"
        for _ in $(${pkgs.coreutils}/bin/seq 1 180); do
          case "$("$GR_CTL" "$GR_SHMF" status 2>/dev/null)" in
            *"layer_composition_up=1"*) break ;;
          esac
          ${pkgs.coreutils}/bin/sleep 1
        done
        for GR_KV in $GR_DLSS5_SET; do
          "$GR_CTL" "$GR_SHMF" set "''${GR_KV%%=*}" "''${GR_KV#*=}" >/dev/null 2>&1
        done
      ) &
    fi
    # Steam'in FHS ortamında da manifest bulunsun (MangoHud'la aynı yol: XDG_DATA_DIRS).
    export XDG_DATA_DIRS="/run/current-system/sw/share''${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}"
    # Yardımcıyla aynı dosya: /tmp değil (Steam FHS'inde özel tmpfs) — lib/dlssnr.nix shmPath.
    export DLSSNR_SHM="/dev/shm/dlssnr-$("$GR_CO/id" -u)/shm.bin"
    # Katmanın "idle repaint"i kapalı: oyun 250 ms kare sunmayınca (Super+F9'daki yeniden kurulum bunu
    # yapıyor) oyunun swapchain'inden kendi görüntüsünü alıp sunuyor. DXVK görüntü sırasını kendi
    # tuttuğu için bu DXVK'nın semaphore zincirini bozuyor; katman leg1 fence'ini sonsuz bekliyor ve
    # oyun donuyor. 18 Eki 2026 KCD + Smooth Motion: F9 sonrası kalıcı donma, gdb'de dxvk-submit
    # layer.cpp:1582 vkWaitForFences'ta, GPU %0. Duraklatılmış video için var, sürekli sunan oyuna gereksiz.
    export DLSSNR_IDLE_REPAINT="''${DLSSNR_IDLE_REPAINT:-0}"
  fi

  # GR_FG=1 → NVIDIA Smooth Motion: sürücünün VK_LAYER_NV_present katmanı (RTX 40/50) iki gerçek kare
  # arasına bir ara kare üretir; oyunun FG desteği gerekmez, DXVK/VKD3D (Vulkan) yolunda çalışır.
  # 17 Eki 2026 (615.71.09, PRIME): NvPresent kaydı "System support: 1. Device support: 1".
  # DLSS 5 ile birlikteyse sıra zorlanır: önce dlssnr gerçek kareyi işler, sonra NV_present ara kareyi
  # üretir (upstream'in önerdiği sıra). Gecikme bir kare kadar artar; düşük FPS'te (<40) artefakt artar.
  # MangoHud da NV_present'in ALTINA alınır: varsayılan sırada üstte kalıp yalnız gerçek kareleri
  # sayıyor. 18 Eki 2026 KCD menü: FG kapalı 124 FPS; FG açık üstte 123, altta 243 (ekrana giden).
  # UYARI: 18 Eki KCD'de Smooth Motion açılışta aralıklı kilitlendi (13 açılışın 8'i; DLSS 5'siz de),
  # FG kapalıyken hiç kilitlenmedi → oyun başına deneyerek aç (home/apps/games.nix fg).
  GR_HUD="''${GR_HUD:-1}"

  # GR_LSFG=N → lsfg-vk (Lossless Scaling FG): hareket vektörü/derinlik İSTEMEZ, sunulan kareden N kat
  # üretir → DLSS'i olmayan her DXVK/VKD3D oyununda MFG (Souls, Sekiro, KCD, Elden Ring). Kalite NVIDIA
  # FG'sinin altında (HUD/kenar artefaktı), maliyeti düşük. Lossless.dll gerekir: Steam'de "Lossless
  # Scaling" (993090) satın alınıp kurulmalı — dosya yoksa atlanır. GR_LSFG_FLOW=0.25–1.0 (vars. 0.75,
  # düşük = ucuz), GR_LSFG_PERF=1 hafif model. Smooth Motion (GR_FG) ile birlikte açılmaz.
  # ÖLÇÜLMEDİ (18 Eki 2026: Lossless.dll yok).
  GR_LSFG="''${GR_LSFG:-0}"
  if [ "$GR_LSFG" != "0" ]; then
    GR_LSDLL="''${LSFGVK_DLL_PATH:-}"
    if [ -z "$GR_LSDLL" ]; then
      # Satır satır okunur: boşluklu kütüphane yolu parçalanmasın.
      GR_LIBS=$(printf '%s\n' "$HOME/.local/share/Steam/steamapps"
          ${pkgs.gnused}/bin/sed -n 's/^\s*"path"\s*"\(.*\)"/\1\/steamapps/p' \
          "$HOME/.local/share/Steam/steamapps/libraryfolders.vdf" 2>/dev/null)
      while IFS= read -r GR_L; do
        [ -e "$GR_L/common/Lossless Scaling/Lossless.dll" ] && { GR_LSDLL="$GR_L/common/Lossless Scaling/Lossless.dll"; break; }
      done <<< "$GR_LIBS"
    fi
    if [ -z "$GR_LSDLL" ] || [ ! -e "$GR_LSDLL" ]; then
      gr_say "lsfg atlandı: Lossless.dll yok (Steam → Lossless Scaling kur ya da LSFGVK_DLL_PATH ver)"
      GR_LSFG=0
    else
      export LSFGVK_DLL_PATH="$GR_LSDLL" LSFGVK_MULTIPLIER="$GR_LSFG"
      export LSFGVK_FLOW_SCALE="''${GR_LSFG_FLOW:-0.75}"
      [ "''${GR_LSFG_PERF:-0}" = "1" ] && export LSFGVK_PERFORMANCE_MODE=1
      if [ "''${GR_FG:-0}" = "1" ]; then
        gr_say "GR_LSFG açık → Smooth Motion (GR_FG) kapatıldı (iki FG üst üste binmez)"
        GR_FG=0
      fi
    fi
  fi

  if [ "''${GR_FG:-0}" = "1" ] || [ "$GR_LSFG" != "0" ]; then
    GR_LAYERS=""
    if [ "''${GR_FG:-0}" = "1" ]; then
      export NVPRESENT_ENABLE_SMOOTH_MOTION=1
      # Manifestte göreli kütüphane adı var (libnvidia-present.so.<sürüm>); NixOS'ta dlopen ancak bu yolla bulur.
      export LD_LIBRARY_PATH="/run/opengl-driver/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      GR_LAYERS="VK_LAYER_NV_present"
    else
      # Explicit manifest usr/steam.nix'te (lib/mfg.nix lsfgLayer); XDG_DATA_DIRS'ten bulunur.
      export XDG_DATA_DIRS="/run/current-system/sw/share''${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}"
      GR_LAYERS="VK_LAYER_LSFGVK_frame_generation"
    fi
    [ "$GR_DLSS5" = "1" ] && GR_LAYERS="VK_LAYER_NV_dlssnr:$GR_LAYERS"
    [ "$GR_HUD" = "1" ] && [ "''${GR_GS:-0}" = "0" ] && GR_LAYERS="$GR_LAYERS:VK_LAYER_MANGOHUD_overlay_64_x86_64"
    export VK_INSTANCE_LAYERS="$GR_LAYERS''${VK_INSTANCE_LAYERS:+:$VK_INSTANCE_LAYERS}"
  fi

  # GR_HUD=1 (varsayılan) → MangoHud yüklü ama GİZLİ başlar; Sağ Shift+F12 aç/kapa.
  # Ayarlar ~/.config/MangoHud/MangoHud.conf (home/apps/games.nix). GR_HUD=0 → hiç yükleme.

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
    # DLSS 5 katmanı gamescope'a değil içindeki oyuna: env -- sonrasına.
    [ "$GR_DLSS5" = "1" ] && set -- ${pkgs.coreutils}/bin/env VKLayer_DLSS5=1 "$@"
    # shellcheck disable=SC2086 — bayrak listesi bilerek bölünür
    set -- ${pkgs.gamescope}/bin/gamescope $GR_GSA ''${GR_GS_ARGS:-} -- "$@"
  else
    [ "$GR_DLSS5" = "1" ] && export VKLayer_DLSS5=1
    [ "$GR_HUD" = "1" ] && set -- ${pkgs.mangohud}/bin/mangohud "$@"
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
    # DLSS 5 yardımcısını biz açtıysak kapat (model + optical flow VRAM tutuyor).
    if [ "$GR_DLSS5_OWN" = "1" ]; then
      "$GR_DLSSNR" stop >/dev/null 2>&1 || true
      gr_say "DLSS 5 yardımcısı durduruldu"
    fi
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

  gr_say "başlıyor — CPU=$GR_CPUS GPU=''${GR_GPU:-auto} perf=$GR_PERF hud=$GR_HUD gs=$GR_GS fps=''${GR_FPS:-yok} wayland=''${GR_WAYLAND:-0} dlss5=$GR_DLSS5 fg=''${GR_FG:-0} mfg=''${GR_MFG:-oyun} opti=''${GR_OPTI:-0} lsfg=$GR_LSFG"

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
