-- Pencere, katman ve çalışma alanı kuralları.
-- Sınıf adını doğrulamak için: hyprctl clients | grep -E 'class|title'

-------------------------------------------------------------------------------
-- GENEL
-------------------------------------------------------------------------------

-- Uygulamaların kendini maximize etme isteğini yut: döşeme düzenini bozmasın.
hl.window_rule({
    name  = "suppress-maximize",
    match = { class = ".*" },
    suppress_event = "maximize",
})

-- XWayland sürükle-bırak hayaletleri (upstream örnek config'inden).
hl.window_rule({
    name  = "fix-xwayland-drags",
    match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})

-- Tam ekran bir pencere varken (video, oyun) ekran kilitlenmesin / kararmasın.
-- Wayland idle-inhibit'i kendisi istemeyen uygulamalar için emniyet.
hl.window_rule({
    name  = "idle-inhibit-fullscreen",
    match = { class = ".*" },
    idle_inhibit = "fullscreen",
})

-------------------------------------------------------------------------------
-- YÜZEN PENCERELER — küçük araçlar ve diyaloglar
-------------------------------------------------------------------------------

hl.window_rule({
    name  = "float-tools",
    match = { class = "^(com\\.saivert\\.pwvucontrol|io\\.github\\.kaii_lb\\.Overskride|org\\.gnome\\.Settings|org\\.pulseaudio\\.pavucontrol|nm-connection-editor|blueberry\\.py|org\\.gnome\\.Calculator|com\\.gabm\\.satty|hyprland-share-picker|xdg-desktop-portal-gtk|org\\.gnome\\.FileRoller)$" },
    float  = true,
    center = true,
    size   = "monitor_w*0.45 monitor_h*0.55",
})

-------------------------------------------------------------------------------
-- CAM — pencereler Ryoku gibi hyprglass camı
-------------------------------------------------------------------------------
-- Cam pencereler (13 Eki 2026, Ryoku'dan): her pencere %70 (look.lua) ve
-- arkası hyprglass "glass" preset'i — Ryoku Hub'daki değerler birebir
-- (desktop.json plugins.hyprglass). Eklenti GLOBAL AÇIK; noblur'u kendisi koyar.
-- Paket: home/desktop/hyprland/hyprglass.nix (Hyprland sürümüne kilitli);
-- yüklenemezse blok atlanır, pencereler look.lua blur'unda kalır.
-- Canlı ayar: hyprctl keyword plugin:hyprglass:<ayar> <değer>
-- Değerler Kor Merkezi → Görünüm → Bulanıklık ve cam (varsayılan 2.0 / 0.51 / #3a302922).
local kor = require("kor")
local G = kor.K.hypr.glass
if hl.plugin.hyprglass then
    hl.plugin.hyprglass.config({
        enabled        = G.enabled,
        default_theme  = "dark",
        default_preset = "glass",
        blur_strength  = G.blur_strength,
        glass_opacity  = G.opacity,
        tint_color     = kor.hexnum(G.tint), -- Kor: ılık cizgi tonu (Ryoku'nun mavimsi 0x8899aa22'si yerine)
        brightness     = 1.0,
    })
end

-- Kor Merkezi (Super+,): Quickshell penceresi (sınıf org.quickshell, başlık sabit). Yüzer,
-- ortada; saydamlığı kendisi çizer (%94 zemin) — global %70 üstüne binmesin, cam arkasında.
hl.window_rule({
    name  = "kor-center",
    match = { class = "^(org\\.quickshell)$", title = "^(Kor Merkezi)$" },
    float   = true,
    center  = true,
    size    = "1360 880",
    opacity = "1.0 override 1.0 override",
})

-- Polkit parola penceresi (hyprpolkitagent): yüzer, ortada, her alanda görünür.
-- match alanlarının HEPSİ tutmalı — bu yüzden yalnız sınıf.
hl.window_rule({
    name  = "float-polkit",
    match = { class = ".*[Pp]olkit.*" },
    float  = true,
    center = true,
    pin    = true,
})

-- Dosya seçici / kaydet diyalogları (GTK portal + uygulama içi).
hl.window_rule({
    name  = "float-file-dialogs",
    match = { title = "^(Open File|Save File|Save As|Open Folder|Dosya Aç|Kaydet|Farklı Kaydet).*" },
    float  = true,
    center = true,
    size   = "monitor_w*0.55 monitor_h*0.6",
})

-------------------------------------------------------------------------------
-- RESİM İÇİNDE RESİM — sağ alt köşe, her alanda, oranı korunur
-------------------------------------------------------------------------------

hl.window_rule({
    name  = "pip",
    match = { title = "^(Picture-in-Picture|Resim içinde resim)$" },
    float             = true,
    pin               = true,
    keep_aspect_ratio = true,
    size              = "monitor_w*0.25 monitor_h*0.25",
    move              = "monitor_w*0.75-16 monitor_h*0.75-16",
    no_initial_focus  = true,
})

-------------------------------------------------------------------------------
-- CLAUDE SESLİ ASİSTAN — Copilot tuşu; ekranın altında hap, her alanda
-------------------------------------------------------------------------------
-- İki pencere, aynı sınıf (Chromium app_id'yi --app adresinden türetir):
--   hap    — claude.ai sayfası; pencerenin KENDİSİ koyu kutu (claude-voice/
--            panel.css), köşeleri buradaki rounding. Düğme büyüyüp küçülünce
--            lua/voice.lua pencereyi merkezi sabit kalarak boyutlandırır
--            (116 = sesli mod kapalı; Stop 163, Cancel 178). Yer: monitörün alt
--            ortası, üstü alttan 290px (voice.lua home / LIFT ile aynı). Açılışta
--            yeri Lua yeniden verir; buradaki yalnız doğduğu yer.
--   sohbet — hapın üstündeki about:blank popup (session.js); ilk başlığından
--            ayrılır, boyut değiştirmez.
-- İkisi de gizli alanda doğar (servis Chromium'u arka planda açık tutar).
-- Getirip götürmeyi, kaymayı, solmayı ve hapın genişliğini lua/voice.lua yapar
-- (Hyprland'in kendi animasyonu kapalı — genel ve hızlı). Sabitleme (pin) de
-- orada: gizli alandaki pencere sabitlenemez.
-- Chromium saydam pencere çizmiyor: pencere kutudan geniş olunca kenarlarda
-- koyu şerit kalıyordu, o yüzden pencere = kutu.
-- no_blur / no_shadow: yuvarlatılmış köşelerin dışı temiz kalsın.

hl.window_rule({
    name  = "claude-voice",
    match = { class = "^(chrome-claude\\.ai__new-Default)$" },
    float       = true,
    size        = "116 86",
    move        = "monitor_w*0.5-58 monitor_h-290",
    rounding    = 14,
    workspace   = "special:claude-voice silent",
    border_size = 0,
    no_shadow   = true,
    no_blur     = true,
    no_anim     = true,
    opacity     = "1.0 override 1.0 override", -- global %70 cam hapı soldurmasın
})

-- Sonra gelen kural öncekini ezer: sohbet penceresi kendi boyutunu alır.
hl.window_rule({
    name  = "claude-voice-chat",
    match = { class = "^(chrome-claude\\.ai__new-Default)$", initial_title = "^(about:blank)$" },
    size     = "480 360",
    rounding = 14,
})

-------------------------------------------------------------------------------
-- STEAM — ana pencere döşenir, arkadaş listesi/diyaloglar yüzer
-------------------------------------------------------------------------------

hl.window_rule({
    name  = "steam-dialogs",
    match = { class = "^(steam)$", title = "^(Friends List|Steam Settings|Steam - News.*|Special Offers)$" },
    float = true,
})

-- DLSS 5 ayar penceresi (dlssnr-gui, Super+Shift+F9): oyunun üstünde yüzer, tüm alanlarda görünür.
hl.window_rule({
    name  = "dlssnr-gui",
    match = { class = "^(\\.?dlssnr[-_]gui.*)$" },
    float = true,
    size  = "560 760",
    move  = "monitor_w-580 60",
    pin   = true,
})

-- Oyunlar (Proton → XWayland, sınıf steam_app_<id>): içerik türünü "game" işaretle.
-- direct_scanout = 2 (main.lua) yalnız bu türde kompozisyonu atlar. Kilitlenmeye
-- karşı koruma yukarıdaki idle-inhibit-fullscreen kuralından gelir; pencere
-- kipindeki oyun için gamemode'un inhibit_screensaver'ı var (sched.nix →
-- org.freedesktop.ScreenSaver, sağlayıcısı hypridle).
-- immediate: tam ekranda tearing'e izin (look.lua allow_tearing). VRR aralığında (FPS < 165)
-- yırtılma olmaz; yalnız oyun V-Sync'i kapalı ve FPS tavanı aşınca kare beklemeden basılır.
hl.window_rule({
    name  = "steam-games",
    match = { class = "^(steam_app_.*|gamescope)$" },
    content   = "game",
    immediate = true,
    -- Global %70 saydamlık pencere kipindeki oyunda duvar kağıdını içinden gösteriyordu; kare değiştikçe
    -- bulanık arka plan pırpır gibi görünüyordu (Tsushima pencere kipi, 18 Eki 2026). Tam ekranda zaten opak.
    opacity   = "1.0 override 1.0 override",
    no_blur   = true,
})

-------------------------------------------------------------------------------
-- KATMANLAR — bar, launcher, bildirim: bulanık cam
-------------------------------------------------------------------------------

-- ignore_alpha: tamamen saydam piksellerin arkası bulanıklaştırılmaz → köşe
-- yuvarlamalarının dışında "hayalet dikdörtgen" kalmaz.
hl.layer_rule({
    name  = "glass",
    match = { namespace = "^(waybar|notifications)$" },
    blur         = true,
    ignore_alpha = 0.2,
})

-- Başlatıcı (hypr-launcher) adanın İÇİNDE açılır: zemini, bulanıklığı ve
-- büyüme hareketi waybar adasının; bu katman yalnız içeriği çizer ve kendi
-- solmasını kendisi yapar (launcher/style.css). Bulanıklık olsaydı ada iki kez
-- bulanırdı; Hyprland'in katman animasyonu da içeriği kaydırıp adadan koparırdı.
-- Tam ekranda kendi zeminini çizerken (.solo) de bulanık cam olsun diye blur
-- AÇIK, ama ignore_alpha yüksek: yarı saydam seçim/arama zemini bulanıklık
-- tetiklemesin, yalnız .solo'nun %90'lık zemini.
hl.layer_rule({
    name         = "launcher-island",
    match        = { namespace = "^hypr-launcher$" },
    no_anim      = true,
    blur         = true,
    ignore_alpha = 0.85,
})

-- Waybar adası animasyonsuz: ada kendi boyutunu kare kare canlandırıyor
-- (waybar-island.patch). Katman animasyonu açıkken Hyprland yüzeyi eski/yeni
-- boyut arasında ESNETİYORDU — yazılar büyüyüp küçülüyor, ada seker gibi
-- görünüyordu (4 Eki 2026, karelerle doğrulandı).
hl.layer_rule({
    name  = "no-anim-bar",
    match = { namespace = "^waybar$" },
    no_anim = true,
})

-- Kairos adası ve başlatıcısı (kairos.nix): büyüme hareketi QML'in.
-- Katman animasyonu sabit boyutlu yüzeyi kaydırıp adayı sekerdi. Desen TAM eşleşir: "^hypr-island" başlatıcıyı
-- (hypr-island-launcher) kaçırıyordu → tam ekran yüzey popin + fade'le açılıyor,
-- hap adanın ~40 px altından yarı saydam doğuyordu (13 Eki 2026, karelerle görüldü).
hl.layer_rule({
    name    = "hypr-island",
    match   = { namespace = "^hypr-island.*$" },
    no_anim = true,
})
-- Haplar %82 saydam (kenar çizgisi yerine cam): arkaları bulanık. ignore_alpha
-- 0.6 gölgeyi (en çok %55) ve saydam çevreyi dışarıda tutar, yalnız haplar.
hl.layer_rule({
    name         = "hypr-island-blur",
    match        = { namespace = "^hypr-island.*$" },
    blur         = true,
    ignore_alpha = 0.6,
})

-- Ryoku yüzeyleri (ryoku-bridge.nix): pano kartı (Super+V) ve duvar kağıdı seçicisi
-- (Super+W) tam ekran katmanda yarı saydam kart. Açılış/kapanış hareketi QML'in;
-- Hyprland'inki üstüne binerse kart iki kez kayar. Bulanıklık yalnız kartın arkasında
-- (ignore_alpha saydam çevreyi dışarıda tutar).
hl.layer_rule({
    name         = "ryoku-surfaces",
    match        = { namespace = "^(clipboard|wallpaper-selector-parallel|ryoku-wallpaper-picker)$" },
    no_anim      = true,
    blur         = true,
    ignore_alpha = 0.05,
})

-- Şarkı sözleri kartı (lyrics.nix, Super+M): süzülme hareketi QML'in; cam kartın
-- arkası bulanık, saydam gölge payı dışarıda.
hl.layer_rule({
    name         = "hypr-lyrics",
    match        = { namespace = "^hypr-lyrics$" },
    no_anim      = true,
    blur         = true,
    ignore_alpha = 0.3,
})

-- Ekran görüntüsü seçim katmanı animasyonsuz (yoksa seçim çerçevesi
-- görüntüye girer). grimblast da aynı kuralı çalışırken ekliyor; kalıcı olsun.
hl.layer_rule({
    name  = "no-anim-selection",
    match = { namespace = "^(selection|hyprpicker)$" },
    no_anim = true,
})

