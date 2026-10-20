-- Kor Merkezi köprüsü (18 Eki 2026): ayarlar + kullanıcı eklemeleri.
--
-- K = require("korsettings"): Nix'in lib/kor'dan ürettiği değer tablosu (iç içe; ör.
-- K.hypr.gaps_in). Kor Merkezi'nde değişip henüz inşa edilmemiş değerler canlı katmandan
-- (~/.local/state/kor/live.lua) gelir; damga etkin nesille tutmazsa inşa edilen kullanılır.
--
-- after(): HM'in hyprland.lua'sında EN SONDA (extraConfig) çağrılır — Stylix'in
-- settings.config'i ondan önce koşar, kenarlık renkleri ve kullanıcının kısayol/kural/açılış
-- eklemeleri onu ezebilsin diye.

local K = require("korsettings")
local P = require("nixpaths")

local M = { K = K }

-- "#d9823f" → "rgb(d9823f)", "#d9823fcc" → "rgba(d9823fcc)"
function M.rgb(hex)
    local h = tostring(hex or ""):gsub("^#", "")
    if #h == 8 then return "rgba(" .. h .. ")" end
    return "rgb(" .. h .. ")"
end

-- "#3a302922" → 0x3a302922 (hyprglass tint_color biçimi, RRGGBBAA). 6 haneli renk tam opak sayılır:
-- "#3a3029" → 0x3a3029ff (yoksa sayı 0x003a3029 olur, kanallar bir bayt kayar).
function M.hexnum(hex)
    local h = tostring(hex or ""):gsub("^#", "")
    if #h == 6 then h = h .. "ff" end
    return tonumber(h, 16) or 0
end

-- Kullanıcı kısayolunun eylemi.
local function dispatcher(b)
    local arg = b.arg or ""
    if b.action == "app" then return hl.dsp.exec_cmd("uwsm-app -- " .. arg) end
    if b.action == "global" then return hl.dsp.global(arg) end
    if b.action == "lua" then
        local chunk = load("return " .. arg, "kor-bind", "t")
        local ok, res = pcall(chunk or function() return nil end)
        if ok and res ~= nil then return res end
        return nil
    end
    return hl.dsp.exec_cmd(arg)
end

local function combo(mods, key)
    if mods and mods ~= "" then return mods .. " + " .. key end
    return key
end

function M.after()
    -- Kenarlık: Kor temasında renkler Kor Merkezi'nden (Ryoku temasında theme-sync yönetir).
    if P.theme == "kor" then
        hl.config({
            general = {
                ["col.active_border"] = {
                    colors = { M.rgb(K.hypr.border.active1), M.rgb(K.hypr.border.active2) },
                    angle  = K.hypr.border.angle,
                },
                ["col.inactive_border"] = M.rgb(K.hypr.border.inactive),
            },
        })
    end

    -- Kapatılan kısayollar (Kor Merkezi → Kısayollar), sonra kullanıcınınkiler.
    for _, c in ipairs(K.binds.disabled or {}) do
        pcall(hl.unbind, c)
    end
    for _, b in ipairs(K.binds.custom or {}) do
        local d = dispatcher(b)
        if d ~= nil then
            -- pcall: hatalı kullanıcı eylemi (ör. dağıtıcı olmayan Lua değeri) kuralları ve
            -- açılışı kesmesin.
            pcall(hl.unbind, combo(b.mods, b.key))
            pcall(hl.bind, combo(b.mods, b.key), d, {
                repeating   = b["repeat"] or nil,
                locked      = b.locked or nil,
                description = (b.desc ~= "" and b.desc) or ("Kor: " .. (b.arg or "")),
            })
        end
    end

    -- Kullanıcının pencere kuralları.
    for i, r in ipairs(K.rules.custom or {}) do
        if r.enabled ~= false and ((r.class or "") ~= "" or (r.title or "") ~= "") then
            local match = {}
            if r.class and r.class ~= "" then match.class = r.class end
            if r.title and r.title ~= "" then match.title = r.title end
            local spec = { name = r.name or ("kor-" .. i), match = match }
            for _, k in ipairs({ "float", "center", "pin", "no_blur", "no_shadow", "no_anim", "fullscreen" }) do
                if r[k] then spec[k] = true end
            end
            for _, k in ipairs({ "size", "move", "opacity", "workspace" }) do
                if r[k] and r[k] ~= "" then spec[k] = r[k] end
            end
            pcall(hl.window_rule, spec)
        end
    end

    -- Oturum açılışında çalışacaklar (yeniden yüklemede tekrar koşmaz).
    local auto = K.autostart or {}
    if #auto > 0 then
        hl.on("hyprland.start", function()
            for _, cmd in ipairs(auto) do hl.exec_cmd(cmd) end
        end)
    end
end

return M
