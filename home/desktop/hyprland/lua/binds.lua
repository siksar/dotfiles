-- Kısayollar. Tam liste: Documentation/desktop.md "Hyprland → Kısayollar".
--
-- `P` = Nix'in ürettiği store yolları (default.nix, nixpaths modülü). Betikler
-- home.packages'a girmez, buradan tam yoluyla çağrılır.
--
-- `app()` uygulamayı `uwsm-app` ile başlatır: her uygulama kendi systemd
-- scope'una (app-graphical.slice) düşer, compositor'ın cgroup'una değil — biri
-- çökerse ya da bellek yerse Hyprland'i sürüklemez. uwsm-app, `uwsm app`'in hızlı
-- istemcisi (Python başlatma gecikmesi yok).

local P   = require("nixpaths")
-- Kor Merkezi (kor.lua → K): ana değiştirici, terminal dizini; kullanıcının eklediği ve
-- kapattığı kısayollar kor.after()'da (hyprland.lua'nın sonunda) uygulanır.
local K   = require("kor").K
local mod = K.binds.mod -- SUPER

-- Her bağ açıklamalı: `hyprctl binds -j` description'ı Kor Merkezi'nin Kısayollar sayfasında.
local function bind(keys, dsp, desc, opts)
    opts = opts or {}
    opts.description = desc
    return hl.bind(keys, dsp, opts)
end

local function app(cmd) return hl.dsp.exec_cmd("uwsm-app -- " .. cmd) end
local function run(cmd) return hl.dsp.exec_cmd(cmd) end
-- Başlatıcı arka planda hazır bekleyen bir süreç, süreç doğmaz. Kipler: apps | power.
-- Kairos adası (kairos.nix): global kısayol. Waybar adası: hypr-launcher'a soket2 olayı.
local function launcher(mode)
    if P.bar == "kairos" then
        return hl.dsp.global("hypr-island:" .. (mode == "apps" and "launcher" or mode))
    end
    return hl.dsp.event("hypr-launcher " .. mode)
end

-------------------------------------------------------------------------------
-- UYGULAMALAR
-------------------------------------------------------------------------------

bind(mod .. " + Return", app("kitty --directory " .. K.term.directory), "Terminal (kitty)")
bind(mod .. " + space", launcher("apps"), "Başlatıcı")           -- ada başlatıcıya dönüşür
bind(mod .. " + E", app(P.files), "Dosyalar")               -- nautilus
bind(mod .. " + B", app("zen-beta"), "Tarayıcı (Zen)")
-- Kor Merkezi: bar, başlatıcı, Hyprland ve Nix ayarları + inşa et/test et (home/apps/kor-center).
bind(mod .. " + comma", app(P.korCenter), "Kor Merkezi")
-- Copilot tuşu = Super+Shift+F23 akoru (desktop.md "Copilot tuşu" ölçümü).
-- Seviye tuzağı COSMIC'tekiyle aynı yönde çözülür: Hyprland bind'leri modifier'sız
-- bir xkb durumundan çözer (KeybindManager.cpp m_xkbTranslationState) → Level 1
-- = "F23". "XF86Assistant" yazılırsa tuş sessizce hiçbir şey yapmaz.
-- Tuş oyundaki DLSS 5'i (OptiScaler fork'u, NR) aç/kapa yapar: Steam oyun penceresine End gönderir
-- (OptiScaler.ini [DlssNr] ToggleKey=0x23). Klavyede Insert/End yok; OptiScaler'ın menüsü (Insert)
-- 18 Eki 2026 Tsushima'da açıldığı anda oyunu kilitledi (GPU %0, log menü satırında kesik) → menü
-- kısayolu INI'de kapalı (ShortcutKey=-1), ayarlar mfgctl opti set ile.
-- Claude sesli asistanı (lua/voice.lua, claude_voice_toggle) bu tuştan kaldırıldı, kısayolsuz.
bind(mod .. " + SHIFT + F23", hl.dsp.send_shortcut({ mods = "", key = "End", window = "class:^(steam_app_.*)$" }),
    "Oyunda DLSS 5 aç/kapa (Copilot tuşu)")

-------------------------------------------------------------------------------
-- OTURUM
-------------------------------------------------------------------------------

bind(mod .. " + L", run("loginctl lock-session"), "Ekranı kilitle") -- → hypridle → hyprlock
bind(mod .. " + Escape", launcher("power"), "Güç menüsü")
-- Pano: Ryoku'nun yüzeyi (ryoku-clip, ryoku-bridge.nix); global kısayol, süreç doğmaz.
bind(mod .. " + V", hl.dsp.global("ryoku-clip:toggle"), "Pano geçmişi")
-- Şarkı sözleri: lyrics yüzeyi (hypr-lyrics, lyrics.nix); çalan şarkı + senkron sözler.
bind(mod .. " + M", hl.dsp.global("hypr-lyrics:toggle"), "Şarkı sözleri kartı")
-- Duvar kağıdı: Ryoku'nun seçicisi (ryogami); palet theme-sync'le her yere yayılır.
bind(mod .. " + W", run(P.ryogami .. " wallpaper ui"), "Duvar kağıdı seçici")
bind(mod .. " + SHIFT + W", run(P.ryogami .. " wallpaper random"), "Rastgele duvar kağıdı")
bind(mod .. " + N", run(P.dnd .. " toggle"), "Rahatsız etme")
bind(mod .. " + SHIFT + N", run(P.nightLight), "Gece ışığı")
bind(mod .. " + SHIFT + C", run(P.colorPicker), "Renk seçici")           -- hyprpicker → pano

-- DLSS 5 (usr/dlss5.nix, oyun GR_DLSS5=1 gamerun ile açıkken): canlı aç/kapa ve ayar penceresi
-- (stil, yoğunluk, keskinlik, optical flow kalitesi). Ayar bir sonraki karede işler.
bind(mod .. " + F9", run("/run/current-system/sw/bin/dlss5-toggle"), "DLSS 5 aç/kapa")
bind(mod .. " + SHIFT + F9", app("/run/current-system/sw/bin/dlssnr-gui"), "DLSS 5 ayarları")

-------------------------------------------------------------------------------
-- PENCERE
-------------------------------------------------------------------------------

-- Claude sesli asistanının penceresi odaktaysa kapatmaz, gizler (lua/voice.lua):
-- kapatılan pencereyle arka planda hazır bekleyen sayfa da gider.
bind(mod .. " + Q", function()
    if not claude_voice_close() then hl.dispatch(hl.dsp.window.close()) end
end, "Pencereyi kapat")
bind(mod .. " + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }), "Tam ekran")
bind(mod .. " + SHIFT + F", hl.dsp.window.fullscreen({ mode = "maximized" }), "Büyüt (bar görünür)")  -- bar görünür kalır
bind(mod .. " + T", hl.dsp.window.float({ action = "toggle" }), "Yüzdür / döşe")
-- Ryoku'daki gibi: yüzdür + 1000x660 + ortala; tekrar basınca döşemeye döner.
bind(mod .. " + A", function()
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    hl.dispatch(hl.dsp.window.resize({ x = 1000, y = 660, exact = true }))
    hl.dispatch(hl.dsp.window.center())
end, "Yüzdür, boyutla, ortala")
bind(mod .. " + P", hl.dsp.window.pin({ action = "toggle" }), "Her alanda sabitle")         -- yüzen pencere her alanda
bind(mod .. " + C", hl.dsp.window.center(), "Pencereyi ortala")
bind(mod .. " + J", hl.dsp.layout("togglesplit"), "Bölünme yönünü çevir")                     -- dwindle
bind(mod .. " + G", hl.dsp.group.toggle(), "Sekmeli grup")                            -- sekmeli grup
bind(mod .. " + Tab", hl.dsp.group.next(), "Gruptaki sonraki")
bind("ALT + Tab", hl.dsp.window.cycle_next(), "Sonraki pencere")

-- Odak / taşı / boyut: oklar. (hjkl yok: SUPER+L kilit, GNOME kas hafızası.)
local AD = { left = "sol", right = "sağ", up = "yukarı", down = "aşağı" }
for _, dir in ipairs({ "left", "right", "up", "down" }) do
    bind(mod .. " + " .. dir,             hl.dsp.focus({ direction = dir }), "Odak: " .. AD[dir])
    bind(mod .. " + SHIFT + " .. dir,     hl.dsp.window.move({ direction = dir }), "Pencereyi taşı: " .. AD[dir])
end
local step = 40
bind(mod .. " + CTRL + left", hl.dsp.window.resize({ x = -step, y = 0, relative = true }), "Pencereyi daralt", { repeating = true })
bind(mod .. " + CTRL + right", hl.dsp.window.resize({ x =  step, y = 0, relative = true }), "Pencereyi genişlet", { repeating = true })
bind(mod .. " + CTRL + up", hl.dsp.window.resize({ x = 0, y = -step, relative = true }), "Pencereyi kısalt", { repeating = true })
bind(mod .. " + CTRL + down", hl.dsp.window.resize({ x = 0, y =  step, relative = true }), "Pencereyi uzat", { repeating = true })

-- Fare: SUPER + sol sürükle = taşı, sağ sürükle = boyutlandır
bind(mod .. " + mouse:272", hl.dsp.window.drag(),   "Sürükle: taşı", { mouse = true })
bind(mod .. " + mouse:273", hl.dsp.window.resize(), "Sürükle: boyutlandır", { mouse = true })

-------------------------------------------------------------------------------
-- ÇALIŞMA ALANLARI
-------------------------------------------------------------------------------

-- SUPER+1..0 git, SUPER+SHIFT+1..0 pencereyle git, SUPER+CTRL+1..0 sessizce gönder
for i = 1, 10 do
    local key = tostring(i % 10)
    bind(mod .. " + " .. key,            hl.dsp.focus({ workspace = i }), "Alan " .. i)
    bind(mod .. " + SHIFT + " .. key,    hl.dsp.window.move({ workspace = i }), "Pencereyle alan " .. i)
    bind(mod .. " + CTRL + " .. key,     hl.dsp.window.move({ workspace = i, follow = false }), "Pencereyi alan " .. i .. "'e gönder")
end

bind(mod .. " + grave", hl.dsp.workspace.toggle_special("scratch"), "Karalama alanı")
bind(mod .. " + SHIFT + grave", hl.dsp.window.move({ workspace = "special:scratch" }), "Pencereyi karalama alanına")
bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), "Sonraki alan")
bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }), "Önceki alan")
bind(mod .. " + ALT + right", hl.dsp.focus({ workspace = "r+1" }), "Sağdaki alan")
bind(mod .. " + ALT + left", hl.dsp.focus({ workspace = "r-1" }), "Soldaki alan")

-------------------------------------------------------------------------------
-- DÜZEN — Lua fonksiyonu olarak bind (0.56'nın asıl kazancı)
-------------------------------------------------------------------------------

-- dwindle ↔ scrolling (niri tarzı yatay şerit). Yalnız bu oturumda geçerli;
-- `hyprctl reload` look.lua'daki "dwindle"a döndürür.
bind(mod .. " + ALT + space", function()
    local now  = hl.get_config("general.layout")
    local next = (now == "dwindle") and "scrolling" or "dwindle"
    hl.config({ general = { layout = next } })
    hl.exec_cmd(P.notify .. " -a Düzen -e -t 1200 '󰕰  Düzen: " .. next .. "'")
end, "Düzen: dwindle ↔ kaydırmalı")

-- Odak kipi: boşluk/kenarlık/bulanıklık/animasyon kapalı — ekran paylaşımı,
-- sunum ya da düşük güçte ağır iş için. İkinci basış look.lua'ya döner.
local focusMode = false
bind(mod .. " + F1", function()
    focusMode = not focusMode
    if focusMode then
        hl.config({
            general    = { gaps_in = 0, gaps_out = 0 },
            decoration = { rounding = 0, blur = { enabled = false }, shadow = { enabled = false } },
            animations = { enabled = false },
        })
    else
        -- Kor Merkezi değerlerine dön (eskiden sabit 5/10 yazıyordu, look.lua 4/8 iken).
        local H = K.hypr
        hl.config({
            general    = { gaps_in = H.gaps_in, gaps_out = { top = P.bar == "kairos" and H.gaps_out or H.gaps_out + 30,
                                                   right = H.gaps_out, bottom = H.gaps_out, left = H.gaps_out } },
            decoration = { rounding = H.rounding, blur = { enabled = H.blur.enabled }, shadow = { enabled = H.shadow.enabled } },
            animations = { enabled = H.anim.enabled },
        })
    end
    hl.exec_cmd(P.notify .. " -a Hyprland -e -t 1200 '" ..
        (focusMode and "󰈈  Odak kipi açık" or "󰈉  Odak kipi kapalı") .. "'")
end, "Odak kipi")

-------------------------------------------------------------------------------
-- EKRAN GÖRÜNTÜSÜ — ~/Pictures/Screenshots + pano
-------------------------------------------------------------------------------

bind("Print", run(P.screenshot .. " area"), "Ekran görüntüsü: alan")
bind("SHIFT + Print", run(P.screenshot .. " screen"), "Ekran görüntüsü: ekran")
bind("ALT + Print", run(P.screenshot .. " window"), "Ekran görüntüsü: pencere")
bind(mod .. " + Print", run(P.screenshot .. " edit"), "Ekran görüntüsü: işaretle")   -- satty ile işaretle
bind(mod .. " + SHIFT + S", run(P.screenshot .. " area"), "Ekran görüntüsü: alan")   -- Windows kas hafızası

-------------------------------------------------------------------------------
-- DONANIM TUŞLARI — kilit ekranında da çalışır (locked)
-------------------------------------------------------------------------------

bind("XF86AudioRaiseVolume", run(P.osd .. " volume up"),     "Sesi aç", { locked = true, repeating = true })
bind("XF86AudioLowerVolume", run(P.osd .. " volume down"),   "Sesi kıs", { locked = true, repeating = true })
bind("XF86AudioMute", run(P.osd .. " volume mute"),   "Sessiz", { locked = true })
bind("XF86MonBrightnessUp", run(P.osd .. " brightness up"),   "Parlaklık artır", { locked = true, repeating = true })
bind("XF86MonBrightnessDown", run(P.osd .. " brightness down"), "Parlaklık azalt", { locked = true, repeating = true })

-- Fn+F4: mikrofonu fn-bridge çeviriyor (--act), burada YALNIZ gösterge.
-- non_consuming: tuş uygulamalara da iletilsin (bazıları kendi göstergesini çizer).
bind("XF86AudioMicMute", run(P.osd .. " mic"), "Mikrofon göstergesi", { locked = true, non_consuming = true })

bind("XF86AudioPlay", run(P.playerctl .. " play-pause"), "Oynat / duraklat", { locked = true })
bind("XF86AudioPause", run(P.playerctl .. " play-pause"), "Oynat / duraklat", { locked = true })
bind("XF86AudioNext", run(P.playerctl .. " next"),       "Sonraki parça", { locked = true })
bind("XF86AudioPrev", run(P.playerctl .. " previous"),   "Önceki parça", { locked = true })
