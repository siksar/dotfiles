-- Görünüm: boşluk, köşe, bulanıklık, gölge, animasyon, düzen.
-- Renk YOK (main.lua başındaki not): gölge = base00, Stylix paletinden.
-- Kenarlık kapalı (border_size = 0) — kullanıcı tercihi, 3 Eki 2026.
-- 13 Eki 2026: boşluk, köşe, saydamlık, gölge, bulanıklık ve animasyonlar
-- Ryoku Hyprland oturumundan birebir (~/.config/ryoku/user_edits/hypr/settings.lua,
-- desktop.json). Ryoku'da Hub değişirse buraya elle taşınır.
-- 17 Eki 2026: Kor (claude.ai "Kor" tasarım sistemi + "Zixar Hyprland" tuvali) —
-- boşluk 4/8, köşe 12, 2 px turuncu gradyan kenarlık (renk kor.nix'te). Kullanıcı tuvalde
-- kenarlıklı tasarımı onayladı (3 Eki'deki "kenarlık yok" tercihinin yerine). Cam %86/%82
-- ve aşmasız açılış denendi; buzlu görünüm ve yumuşaklık kayboldu (kullanıcı, 17 Eki) →
-- Ryoku'nun %70'i ve ryokuBloom geri.

local P = require("nixpaths")
-- Değerler Kor Merkezi'nden (kor.lua, lib/kor/schema.json); varsayılanlar aşağıdaki yorumlardaki gibi.
local kor = require("kor")
local K = kor.K
local H = K.hypr

hl.config({
    general = {
        gaps_in          = H.gaps_in, -- Kor pencere-arasi-bosluk (4)
        -- Üst: Kairos adası dinlenme bandını (6 + 34 px) kendisi ayırır → 8.
        -- Waybar adası exclusive değil → 30 px ada + 8. İkisinde de açılan ada
        -- pencerelerin üstüne düşer, yerleşim oynamaz.
        gaps_out         = { top = P.bar == "kairos" and H.gaps_out or H.gaps_out + 30, right = H.gaps_out, bottom = H.gaps_out, left = H.gaps_out }, -- Kor bosluk-2 (8)
        border_size      = H.border_size, -- Kor: aktif turuncu gradyan, pasif cizgi (#3a3029); renkler kor.after()
        resize_on_border = H.resize_on_border, -- kenardan/boşluktan tutup boyutlandır
        extend_border_grab_area = 8,
        allow_tearing    = H.allow_tearing, -- yalnız "immediate" kurallı pencerelerde (oyunlar, rules.lua)
        layout           = H.layout,
        snap = { enabled = H.snap }, -- yüzen pencereler kenarlara/birbirine yapışır
    },

    decoration = {
        rounding       = H.rounding, -- Kor kenar (12)
        rounding_power = H.rounding_power, -- 2 = daire yayı

        -- Ryoku gibi her pencere %70: arkası hyprglass camı (rules.lua). Tam ekran
        -- (video, oyun) fullscreen_opacity = 1 ile opak kalır.
        active_opacity   = H.active_opacity,   -- 0.7
        inactive_opacity = H.inactive_opacity, -- 0.7
        dim_inactive     = H.dim_inactive,
        dim_strength     = H.dim_strength,
        border_part_of_window = false,

        shadow = {
            enabled      = H.shadow.enabled,
            range        = H.shadow.range, -- Kor golgelendirme (0 1px 14px)
            render_power = H.shadow.render_power,
            color        = 0xd10a0807,
        },

        -- Aktif pencere parıltısı (0.56 glow); Kor Merkezi → Görünüm.
        glow = {
            enabled = H.glow.enabled,
            range   = H.glow.range,
            color   = kor.rgb(H.glow.color),
        },

        -- hyprglass pencerelerin bulanıklığını kendisi yönetir; bu blur katmanlar
        -- (bar, bildirim, başlatıcı) ve eklentisiz yedek için. Ryoku değerleri.
        blur = {
            enabled           = H.blur.enabled,
            size              = H.blur.size,
            passes            = H.blur.passes,
            vibrancy          = H.blur.vibrancy,
            brightness        = 1.0,
            contrast          = 0.8916,
            noise             = H.blur.noise,
            popups            = false,
            new_optimizations = true,
            xray              = false,
        },
    },

    dwindle = {
        preserve_split = H.dwindle.preserve_split,  -- bölünme yönü pencere kapanınca korunsun
        smart_split    = H.dwindle.smart_split,
    },

    master = {
        new_status = H.master.new_status,
    },

    -- SUPER+ALT+Space dwindle ↔ scrolling geçişi (binds.lua). Scrolling: niri
    -- tarzı yatay şerit, her yeni pencere ekranın yarısı.
    scrolling = {
        column_width             = H.scrolling.column_width,
        fullscreen_on_one_column = true,
    },

    group = {
        groupbar = {
            font_size = 11,
            height    = 18,
            rounding  = 6,
            gradients = false,
        },
    },

    animations = {
        enabled = H.anim.enabled,
    },
})

-------------------------------------------------------------------------------
-- ANİMASYONLAR — Ryoku'nun eğrileri ve hızları (settings.lua, 13 Eki 2026).
-- speed birimi desisaniye. ryokuBloom hafif aşmayla açılır, ryokuSettle yerine
-- yumuşak oturur.
--
-- İSTİSNA — workspaces: Ryoku "slide" kullanıyor, ama geçiş yarıda kesilince
-- (hızlı 2→3→2) Hyprland gelen alanı ekranın TAM dışından başlatıyor → ortada
-- duvar kağıdı şeridi açılıyordu (4 Eki 2026). slidefade %15 aynı eğriyle kalır.
-------------------------------------------------------------------------------

hl.curve("ryokuBloom",   { type = "bezier", points = { { 0.16, 1.12 }, { 0.24, 1 } } })
hl.curve("ryokuSettle",  { type = "bezier", points = { { 0.18, 0.86 }, { 0.24, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 },   { 0.75, 1 } } })
hl.curve("quick",        { type = "bezier", points = { { 0.15, 0 },    { 0.1, 1 } } })
hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 },    { 0.32, 1 } } })

-- Kor Merkezi: süre çarpanı (hypr.anim.scale; 1 = aşağıdaki Ryoku değerleri), açılış
-- aşması (bloom) ve pencere/alan stilleri.
local A = H.anim
local function anim(spec)
    spec.speed = spec.speed * A.scale
    hl.animation(spec)
end

anim({ leaf = "global",           enabled = true, speed = 3.2, bezier = "ryokuSettle" })
anim({ leaf = "border",           enabled = true, speed = 3.5, bezier = "quick" })
anim({ leaf = "windows",          enabled = true, speed = 3.2, bezier = "ryokuSettle" })
anim({ leaf = "windowsIn",        enabled = true, speed = 3.8, bezier = A.bloom and "ryokuBloom" or "ryokuSettle", style = A.windowsIn })
anim({ leaf = "windowsOut",       enabled = true, speed = 2.4, bezier = "ryokuSettle",  style = "popin 86%" })
anim({ leaf = "windowsMove",      enabled = true, speed = 3.2, bezier = "ryokuSettle" })
anim({ leaf = "fade",             enabled = true, speed = 3,   bezier = "almostLinear" })
anim({ leaf = "fadeIn",           enabled = true, speed = 3.2, bezier = "almostLinear" })
anim({ leaf = "fadeOut",          enabled = true, speed = 2.2, bezier = "almostLinear" })
anim({ leaf = "layers",           enabled = true, speed = 7,   bezier = "easeOutQuint", style = "popin 90%" })
anim({ leaf = "fadeLayersIn",     enabled = true, speed = 7,   bezier = "easeOutQuint" })
anim({ leaf = "fadeLayersOut",    enabled = true, speed = 7,   bezier = "easeOutQuint" })
anim({ leaf = "workspaces",       enabled = true, speed = 3.5, bezier = "easeOutQuint", style = A.workspaces })
anim({ leaf = "specialWorkspace", enabled = true, speed = 6,   bezier = "easeOutQuint", style = "slidefadevert 20%" })
-- Yakınlaştırma klavye/fareyle sürekli sürülür; Ryoku'da yok, eskisi kalır.
anim({ leaf = "zoomFactor",       enabled = true, speed = 4,   bezier = "easeOutQuint" })
