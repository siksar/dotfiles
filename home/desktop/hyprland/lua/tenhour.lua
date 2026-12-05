-- 10Hour görünümü (github.com/Zeibytes/10Hour hyprland.lua, 25 Eki 2026) — tenhour.nix.
-- hypr.rice = "10hour" iken hyprland.lua'nın EN SONUNDA, kor.after()'dan sonra koşar:
-- look.lua'nın Kor/Kor Merkezi değerlerini ezer. Kısayollar binds.lua'da aynen kalır.
-- Kenarlık yok, pencereler opak (cam yalnız kitty'nin %70 zemininde), hyprglass yüklenmez.

hl.config({
    general = {
        gaps_in     = 7,
        gaps_out    = 12,
        border_size = 0,
        layout      = "dwindle",
    },

    decoration = {
        rounding       = 9,
        rounding_power = 2,

        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = false,

        shadow = {
            enabled      = true,
            range        = 12,
            render_power = 4,  -- upstream 10; Hyprland aralığı 1–4 (schema.json ile aynı)
            color        = 0xee1a1a1a,
        },

        glow = { enabled = false },

        blur = {
            enabled  = true,
            size     = 12,
            passes   = 2,
            vibrancy = 0.1696,
        },
    },

    animations = { enabled = true },
})

hl.curve("smooth",    { type = "bezier", points = { { 0.22, 1 },    { 0.1, 1.1 } } })
hl.curve("quick",     { type = "bezier", points = { { 0.15, 0.85 }, { 0.25, 1.0 } } })
hl.curve("linearish", { type = "bezier", points = { { 0.3, 0.0 },   { 0.7, 1.0 } } })

hl.animation({ leaf = "windows",          enabled = true, speed = 4, bezier = "smooth", style = "popin 95%" })
hl.animation({ leaf = "windowsIn",        enabled = true, speed = 4, bezier = "smooth", style = "popin 85%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 3, bezier = "quick",  style = "popin 90%" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 3, bezier = "quick" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 5, bezier = "smooth", style = "slidefade 20%" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3, bezier = "smooth", style = "slidefadevert 5%" })
hl.animation({ leaf = "layers",           enabled = true, speed = 3, bezier = "quick",  style = "fade" })
hl.animation({ leaf = "layersIn",         enabled = true, speed = 3, bezier = "quick",  style = "popin 95%" })
hl.animation({ leaf = "layersOut",        enabled = true, speed = 3, bezier = "quick",  style = "popin 95%" })
hl.animation({ leaf = "fadeLayersIn",     enabled = true, speed = 3, bezier = "linearish" })
hl.animation({ leaf = "fadeLayersOut",    enabled = true, speed = 3, bezier = "linearish" })
hl.animation({ leaf = "fade",             enabled = true, speed = 4, bezier = "smooth" })
-- look.lua fadeIn/fadeOut'u ayrıca ayarlıyor; 10Hour'un tek "fade"iyle eşitle.
hl.animation({ leaf = "fadeIn",           enabled = true, speed = 4, bezier = "smooth" })
hl.animation({ leaf = "fadeOut",          enabled = true, speed = 4, bezier = "smooth" })


-- eski waybar adası (legacy-bar/bar.nix, hypr.tenhourIsland = "waybar"): exclusive=false,
-- üst boşluk burada (eski look.lua'daki 40). Ada kendi boyutunu kare kare canlandırır: katman
-- animasyonu yüzeyi esnetiyordu (4 Eki 2026) → no_anim; arkası bulanık cam.
if require("nixpaths").tenhourIsland == "waybar" then
    hl.config({ general = { gaps_out = { top = 40, right = 12, bottom = 12, left = 12 } } })
    hl.layer_rule({ name = "tenhour-waybar-glass", match = { namespace = "^waybar$" }, blur = true, ignore_alpha = 0.2 })
    hl.layer_rule({ name = "tenhour-waybar-noanim", match = { namespace = "^waybar$" }, no_anim = true })
end
