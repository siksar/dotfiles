-- Görünüm: boşluk, köşe, bulanıklık, gölge, animasyon, düzen.
-- Renk YOK (main.lua başındaki not): gölge = base00, Stylix paletinden.
-- Kenarlık kapalı (border_size = 0) — kullanıcı tercihi, 3 Eki 2026.
-- 13 Eki 2026: boşluk, köşe, saydamlık, gölge, bulanıklık ve animasyonlar
-- Ryoku Hyprland oturumundan birebir (~/.config/ryoku/user_edits/hypr/settings.lua,
-- desktop.json). Ryoku'da Hub değişirse buraya elle taşınır.

local P = require("nixpaths")

hl.config({
    general = {
        gaps_in          = 11,
        -- Üst: Kairos adası dinlenme bandını (6 + 34 px) kendisi ayırır → 10.
        -- Waybar adası exclusive değil → 30 px ada + 10. İkisinde de açılan ada
        -- pencerelerin üstüne düşer, yerleşim oynamaz.
        gaps_out         = { top = P.bar == "kairos" and 10 or 40, right = 14, bottom = 14, left = 14 },
        border_size      = 0, -- kenarlık yok: pencereler yalnız boşluk + gölgeyle ayrışır (bar gibi)
        resize_on_border = true, -- kenardan/boşluktan tutup boyutlandır
        extend_border_grab_area = 11,
        allow_tearing    = true, -- yalnız "immediate" kurallı pencerelerde (oyunlar, rules.lua)
        layout           = "dwindle",
        snap = { enabled = true }, -- yüzen pencereler kenarlara/birbirine yapışır
    },

    decoration = {
        rounding       = 26,
        rounding_power = 2, -- 2 = daire yayı

        -- Ryoku gibi her pencere %70: arkası hyprglass camı (rules.lua). Tam ekran
        -- (video, oyun) fullscreen_opacity = 1 ile opak kalır.
        active_opacity   = 0.7,
        inactive_opacity = 0.7,
        dim_inactive     = false,
        border_part_of_window = false,

        shadow = {
            enabled      = true,
            range        = 42,
            render_power = 2,
            color        = 0xd10a0807,
        },

        -- hyprglass pencerelerin bulanıklığını kendisi yönetir; bu blur katmanlar
        -- (bar, bildirim, başlatıcı) ve eklentisiz yedek için. Ryoku değerleri.
        blur = {
            enabled           = true,
            size              = 4,
            passes            = 1,
            vibrancy          = 0.17,
            brightness        = 1.0,
            contrast          = 0.8916,
            noise             = 0.01,
            popups            = false,
            new_optimizations = true,
            xray              = false,
        },
    },

    dwindle = {
        preserve_split = true,  -- bölünme yönü pencere kapanınca korunsun
        smart_split    = false,
    },

    master = {
        new_status = "master",
    },

    -- SUPER+ALT+Space dwindle ↔ scrolling geçişi (binds.lua). Scrolling: niri
    -- tarzı yatay şerit, her yeni pencere ekranın yarısı.
    scrolling = {
        column_width             = 0.5,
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
        enabled = true,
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

hl.animation({ leaf = "global",           enabled = true, speed = 3.2, bezier = "ryokuSettle" })
hl.animation({ leaf = "border",           enabled = true, speed = 3.5, bezier = "quick" })
hl.animation({ leaf = "windows",          enabled = true, speed = 3.2, bezier = "ryokuSettle" })
hl.animation({ leaf = "windowsIn",        enabled = true, speed = 3.8, bezier = "ryokuBloom",   style = "popin 78%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 2.4, bezier = "ryokuSettle",  style = "popin 86%" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 3.2, bezier = "ryokuSettle" })
hl.animation({ leaf = "fade",             enabled = true, speed = 3,   bezier = "almostLinear" })
hl.animation({ leaf = "fadeIn",           enabled = true, speed = 3.2, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",          enabled = true, speed = 2.2, bezier = "almostLinear" })
hl.animation({ leaf = "layers",           enabled = true, speed = 7,   bezier = "easeOutQuint", style = "popin 90%" })
hl.animation({ leaf = "fadeLayersIn",     enabled = true, speed = 7,   bezier = "easeOutQuint" })
hl.animation({ leaf = "fadeLayersOut",    enabled = true, speed = 7,   bezier = "easeOutQuint" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 3.5, bezier = "easeOutQuint", style = "slidefade 15%" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 6,   bezier = "easeOutQuint", style = "slidefadevert 20%" })
-- Yakınlaştırma klavye/fareyle sürekli sürülür; Ryoku'da yok, eskisi kalır.
hl.animation({ leaf = "zoomFactor",       enabled = true, speed = 4,   bezier = "easeOutQuint" })
