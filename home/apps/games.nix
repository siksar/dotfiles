# gamerun PATH'te (elle/Heroic için); mc-run ve emu-run store yoluyla çağırır. Seçenekleri lib/gamerun.nix başında;
# oyun başına kalıcı ayar: ~/.config/gamerun/<SteamAppId>.env (KEY=değer satırları).
# Heroic (Epic/GOG/Amazon): oyun ayarı → "Wrapper command" = gamerun; Proton olarak
# Steam'in compatibilitytools.d'deki GE/CachyOS seçilebilir.
# Lutris (home/apps/lutris.nix): wine/linux runner'larında prefix_command=gamerun varsayılan; Steam oyunları launch
# options'tan gamerun alır, steam runner'da prefix BOŞ (çift sarma yok); emülatörler lutris-rpcs3/lutris-shadps4 → emu-run.
{ config, pkgs, ... }:

{
  home.packages = [
    (import ../../lib/gamerun.nix { inherit pkgs; })
    pkgs.heroic
    pkgs.samrewritten           # başarım aç/kapat (Steam Achievement Manager); Steam açıkken
  ];

  # DLSS 5 (usr/dlss5.nix): hedef oyunlarda açık. Model DLL'i yoksa gamerun sessizce atlar, oyun
  # normal açılır. Tsushima'nın kendi DLSS'i (SR/FG) ayrıca PROTON_DLSS_UPGRADE ile güncel sürümde;
  # KCD ve Sekiro'da DLSS yok → hareket vektörü optical flow'dan sentezlenir.
  # Launch options "gamerun %command%" olmalı (üçünde de var, 17 Eki).
  xdg.configFile = builtins.listToAttrs (map
    (g: {
      name = "gamerun/${g.id}.env";
      value.text = "# ${g.name} — home/apps/games.nix (elle değiştirme; launch options ezer)\n"
        + "GR_DLSS5=${g.dlss5 or "1"}\nGR_DLSS5_SET=${g.set}\n" + "GR_FG=${g.fg}\n" + (g.extra or "");
    })
    # set: model ayarı. KCD ölçümü 17 Eki 2026 (2560x1600, aynı sahne, MangoHud): DLSS 5 kapalı 54 FPS;
    # workingscale 0.5 → 33, 0.6 → 30, 0.75 → 25, 1.0 → 19. 0.5 ile 0.75 arasında görsel fark kırpmada
    # seçilmiyor → 0.5. Stil: Natural ahşap/zemine sıcak ışık veriyor, Default/Cinematic sahneyi gri-
    # soluk bırakıyor → style=1. Sekiro (17 Eki): 0.5 ile oyunun 60 FPS tavanında, kayıpsız.
    # fg: Smooth Motion (GR_FG). KCD/Sekiro'nun kendi FG'si yok → açık. Tsushima'nın kendi DLSS FG'si var
    # (oyun içi seçenek, PROTON_DLSS_UPGRADE güncel dlssg) → Smooth Motion üst üste binmesin, kapalı.
    # KCD 18 Eki 2026: Smooth Motion açılışta aralıklı siyah ekran (ilk karede Main/RenderThread d3d11'de
    # %100 CPU, GPU %0). FG açık 13 açılışın 8'i takıldı (DLSS 5'le 7/6, tek başına 6/2); FG kapalı hiç.
    # Katman sırası, IDLE_REPAINT, yardımcıyı önceden başlatmak değiştirmedi → KCD'de FG kapalı.
    #
    # Tsushima: DLSS 4.5 DLL'leri + sürücü override'ı (gamerun GR_MFG / GR_DLSS_PRESET → dxvk-nvapi DRS).
    # MFG için oyun klasöründeki sl.*.dll elle 2.4 → 2.14.16 yapıldı (eskileri sl-2.4-yedek/); Steam
    # doğrulaması geri alırsa GR_MFG ≥ 3 / dyn açılışta mfgctl sl-upgrade yeniden yapar.
    # 18 Eki 2026 gece, pencere kipi, Performance + preset K, oyun içi FG AÇIK, ormanda ısınmış oyun
    # (MangoHud CSV, sunulan / gerçek, kare zamanı sd, %1 low):
    #   FG yok 48 · 3x 109/36 sd 0,57 %1 82 · 4x 136/34 sd 0,49 %1 97 · 5x 155/31 sd 0,47 %1 105 (karelerin
    #   %10'u 165 Hz aralığından kısa) · dyn:6 hedef 158 → 158 ama sd 1,09 %1 76, %33'ü 165 Hz üstü.
    # Her çarpan adımı gerçek kareden yalnız 2–3 FPS alıyor; kullanıcı gecikme fark etmedi. 4x: ağır
    # sahnede 136, hafif sahnede gerçek ~40 → ~160 ile panel içinde kalıyor; 5x hafifte 165'i aşar.
    # Elle deneme: ~/.config/gamerun/2215430.local.env (GR_MFG=…) bu dosyayı ezer. Unutulmasın: 21 Eki
    # 2026'da buradaki eski bir local.env (GR_MFG=6, "OptiScaler NR açıkken" denemesi; NR kurulumu artık
    # yok, DLSS 5 kapalı) sessizce 4x'i eziyordu → .bak yapıldı. Kalıcı karar yalnız bu dosyada.
    # 18 Eki 2026, aynı kayıt noktası, tam ekran, MangoHud (sunulan kare / gerçek kare):
    #   Quality: FG yok 45 · 2x 76/38 · 4x 120/30 (270–300 sıçramalı) · 6x 154/26 · dinamik 162/27
    #   Performance (sr_mode=0, 1280x800): FG yok 54 · 2x 85/42 (frametime sd 0,2 ms)
    #   Pencere kipi, Performance: 2x 85 · 4x 132/33 (%1 112) · dinamik ≤6x 164 (%1 146)
    # GPU 85 W tavanında (sw_power_cap) → çarpan arttıkça gerçek kare düşüyor; 4x+ sayıyı büyütüp
    # gecikmeyi ağırlaştırıyor (kullanıcı: "150 görünüyor, 40 FPS KCD'den ağır"). Kullanıcının elle
    # karşılaştırmasında en akıcısı FG KAPALI Performance çıkmıştı (18 Eki öğleden sonra, pencere/tam
    # ekran karışık ölçümler); aynı gece temiz ölçümle MFG 4x'e geçildi (yukarıda). Preset M FG'siz K'dan
    # pahalı (42 / 45) → K.
    # 28 Eki 2026: dGPU (MUX) modu + OptiScaler NR açılışta kapalı → 4x'te ~150 FPS. Kullanıcı NR'yi
    # (End/Copilot) açınca düşen kareyi telafi için dinamik ≤6x (hedef 158) seçti.
    # DLSS 5 kapalı: katman sunulan her kareyi işlerdi.
    [
      { id = "2215430"; name = "Ghost of Tsushima DIRECTOR'S CUT"; set = "style=1 workingscale=0.5"; fg = "0";
        dlss5 = "0";
        extra = "GR_MFG=dyn:6\nGR_DLSS_PRESET=k\nGR_DLSS_DRS=ngx_dlss_sr_mode=0\n"; }
      { id = "379430";  name = "Kingdom Come: Deliverance";        set = "style=1 workingscale=0.5"; fg = "0"; }
      # Sekiro 1 Kas 2026: DLSS 5 açıkken oyun sürekli çöküyordu (kullanıcı) → kapalı. Smooth Motion açık kaldı.
      { id = "814380";  name = "Sekiro: Shadows Die Twice";        set = "style=1 workingscale=0.5"; fg = "1";
        dlss5 = "0"; }
    ]);

  # gamerun her oyuna yükler, GİZLİ başlar. Renk/yazı Stylix'ten (stylix.targets.mangohud).
  programs.mangohud = {
    enable = true;
    settings = {
      no_display = true;
      toggle_hud = "Shift_R+F12";
      toggle_hud_position = "Shift_R+F10";
      toggle_fps_limit = "Shift_R+F11";        # sırayla: sınırsız → 60 → 82 (165/2) → 120 → 165
      fps_limit = "0,60,82,120,165";
      fps_limit_method = "late";               # düşük gecikme
      toggle_logging = "Shift_L+F2";
      output_folder = "${config.xdg.dataHome}/mangohud";

      pci_dev = "0000:64:00.0";                # yalnız dGPU istatistiği
      position = "top-left";
      round_corners = 10;
      table_columns = 3;

      fps = true;
      frametime = true;
      frame_timing = true;
      gpu_stats = true;
      gpu_temp = true;
      gpu_power = true;
      gpu_core_clock = true;
      vram = true;
      throttling_status = true;
      cpu_stats = true;
      cpu_temp = true;
      cpu_power = true;
      cpu_mhz = true;
      ram = true;
      battery = true;
      battery_watt = true;
      gpu_name = true;
      vulkan_driver = true;
      wine = true;
      engine_version = true;
      fsr = true;                              # gamescope FSR durumu
    };
  };
}
