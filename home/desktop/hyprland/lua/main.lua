-- Hyprland 0.56 — çekirdek: monitör, giriş, davranış.
-- Görünüm look.lua'da, kısayollar binds.lua'da, kurallar rules.lua'da.
--
-- RENK YOK: gölge/arka plan renklerini Stylix yazar; HM'in ürettiği
-- hyprland.lua onu bu dosyaları require ettikten SONRA çağırır. Kenarlık kapalı.
-- Palet değişimi = lib/theme.nix, buraya dokunma.
--
-- API'nin tam tanımı: /run/current-system/sw/share/hypr/stubs/hl.meta.lua
-- (lua dizinindeki .luarc.json editöre bunu gösterir).
--
-- Değerler Kor Merkezi'nden (kor.lua → K, lib/kor/schema.json); yorumlardaki sayılar varsayılan.

local K = require("kor").K
local I = K.input

-------------------------------------------------------------------------------
-- MONİTÖRLER
-------------------------------------------------------------------------------

-- Panel eDP-1 2560x1600@165, ölçek 1 (GNOME'un monitors.xml'iyle aynı seçim).
-- Sabit tavan: fiş tak/çıkar tazelemeye DOKUNMAZ (4 Eki 2026, kullanıcı isteği).
-- Gerçek tazeleme VRR'la içeriğe göre iner (misc.vrr fişe bağlı: power_sync aşağıda).
-- MUX dGPU modunda panel NVIDIA'nın eDP-2'si: kural eşleşmezse catch-all preferred (60 Hz) + ölçek
-- auto (1.6) seçiyordu (28 Eki 2026). Aynı panel, iki konnektör adı.
for _, out in ipairs({ "eDP-1", "eDP-2" }) do
    hl.monitor({
        output   = out,
        mode     = K.display.mode, -- 2560x1600@165
        position = "0x0",
        scale    = K.display.scale,
    })
end

-- Harici ekran (HDMI muxsuz, dGPU'da — external-display.nix): tercih edilen mod,
-- otomatik yerleşim.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-------------------------------------------------------------------------------
-- GİRİŞ
-------------------------------------------------------------------------------

hl.config({
    input = {
        kb_layout    = I.kb_layout, -- system/init/locale.nix ile aynı (us)
        kb_variant   = I.kb_variant,
        kb_options   = I.kb_options,
        numlock_by_default = I.numlock,
        repeat_rate  = I.repeat_rate,  -- 35
        repeat_delay = I.repeat_delay, -- 250
        follow_mouse = I.follow_mouse,
        sensitivity  = I.sensitivity,
        accel_profile = I.accel_profile,
        natural_scroll = I.natural_scroll,
        touchpad = {
            natural_scroll       = I.touchpad.natural_scroll,
            tap_to_click         = I.touchpad.tap_to_click,
            disable_while_typing = I.touchpad.disable_while_typing,
            clickfinger_behavior = I.touchpad.clickfinger, -- iki parmakla bas = sağ tık (bölgeye bakmaz)
            scroll_factor        = I.touchpad.scroll_factor, -- 0.6
        },
    },
    gestures = {
        workspace_swipe_create_new = true,
    },
    cursor = {
        hide_on_key_press = K.hypr.hide_cursor_typing, -- yazarken imleç gizlenir, fareyle geri gelir
    },
    binds = {
        workspace_back_and_forth = K.hypr.workspace_back_and_forth, -- bulunduğun alanın tuşu = bir öncekine dön
        allow_workspace_cycles   = true,
    },
})

-- 3 parmak yatay: çalışma alanı. 3 parmak yukarı: karalama alanı (binds.lua SUPER+`).
if I.gestures then
    hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
    hl.gesture({ fingers = 3, direction = "up", action = "special", workspace_name = "scratch" })
end

-------------------------------------------------------------------------------
-- DAVRANIŞ
-------------------------------------------------------------------------------

hl.config({
    misc = {
        disable_hyprland_logo   = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,   -- duvar kağıdı hyprpaper'dan (Stylix image)

        -- vrr burada YOK: fişe bağlı, aşağıdaki power_sync() yazar.

        -- Uykudaki ekranı herhangi bir girdi uyandırsın (hypridle dpms off sonrası).
        mouse_move_enables_dpms = K.hypr.wake_on_input,
        key_press_enables_dpms  = K.hypr.wake_on_input,

        -- Bağlantıya tıklayınca tarayıcı öne gelsin (xdg-activation).
        focus_on_activate = K.hypr.focus_on_activate,

        -- Terminalden açılan GUI terminali "yutar", kapanınca terminal geri gelir.
        enable_swallow = K.hypr.swallow,
        swallow_regex  = "^(kitty)$",

        -- Kilit ekranı çökerse yeniden başlatılabilsin. Kurtarma (Ctrl+Alt+F3 TTY):
        --   hyprctl --instance 0 dispatch 'hl.dsp.exec_cmd("hyprlock")'
        allow_session_lock_restore = true,
    },
    render = {
        -- Tam ekran oyun/videoda kompozisyonu atla (yalnız içerik türü "game"
        -- bildirenlerde: auto). Gecikme ve güç kazancı.
        direct_scanout = K.hypr.direct_scanout,
    },
    ecosystem = {
        no_update_news    = true,
        no_donation_nag   = true,
    },
})

-------------------------------------------------------------------------------
-- VRR FİŞE BAĞLI (5 Eki 2026, ölçümle)
-------------------------------------------------------------------------------
-- Fişte 0 (18 Eki 2026, settings.json): masaüstünde "hep açık" (1) panelde
-- parlaklık titremesi yaptı; canlı A/B'de vrr=0 ile kesildi. 4 Eki'deki
-- "fişte 1" isteği bununla kalktı. Pilde 3 = yalnız tam ekran video/oyun (içerik türü
-- bildirenler). Neden: VRR açık panelde PSR (panelin kendini tazelemesi) HİÇ
-- devreye girmiyor — psr_state 0 kalıyor, kapatınca 6'ya (PSR_STATE3) iniyor.
-- Pilde statik masaüstünde ölçülen bedel 6.09 → 5.40 W, −0.70 W (boşta
-- tüketimin ~%11'i; scripts/power-ab.sh, ABBA). Documentation/aerox16/power.md.
--
-- Tetikleyici: oturum açılışı/config yüklemesi (bu dosya) + fiş olayı
-- (system/kernel/power-display.nix → power-display-user → `hyprctl eval
-- 'power_sync()'`). Pilde de her zaman açık istenirse: Kor Merkezi'nde "VRR (pilde)" = Hep.
function power_sync()
    local f = io.open("/sys/class/power_supply/ACAD/online")
    local ac = f and f:read("*l") or "1"
    if f then f:close() end
    -- Kor Merkezi → Pencereler → Ekran (varsayılan: fişte 1, pilde 3).
    hl.config({ misc = { vrr = (ac == "0") and K.display.vrr_battery or K.display.vrr_ac } })
end
power_sync()
