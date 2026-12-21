-- ---------------------------------------------------------------------------
-- Look and feel. The colours come from the shared theme kit (Core/Shared/Theme.lua, via Core/KitBridge.lua); this file
-- turns the kit theme into the token table T and repaints.
--
-- Every color lives in the table T. The tables inside T never change identity:
-- a theme switch rewrites their values in place and repaints everything that
-- registered with ns.Paint / ns.Color / ns.Skin. Code that colors something
-- during a render just reads T again on the next refresh.
--
-- The combat frame (HUD) keeps its own dark tiles in both modes so it stays
-- readable over the game world; only the accent follows the theme there.
-- ---------------------------------------------------------------------------
local _, ns = ...

ns.WHITE = "Interface\\Buttons\\WHITE8X8"

-- Addon text uses Fira Sans SemiBold by default (ns.FONT_CHOICE_DEFAULT). The player can pick
-- another full text font or the old Arial Narrow instead (account setting, applied by ns.ResolveFont once the
-- saved variables exist); ns.FONT is the font in use. FONT_DEFAULT is Arial Narrow
-- (nil on clients whose script it lacks): the fallback when a font file is missing. The client language counts,
-- not the language chosen for the addon: spell and item names come from the client.
ns.FONT_DEFAULT = not ({ koKR = true, zhCN = true, zhTW = true, ruRU = true })[ns.CLIENT_LOCALE] and "Fonts\\ARIALN.TTF" or nil
ns.FONT = ns.FONT_DEFAULT
ns.FONT_CHOICE_DEFAULT = "firaSansSemi"   -- catalog key; also the damage numbers' default
-- the fonts themselves are listed in Core/FontCatalog.lua

local function RGB(hex, a)
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a or 1 }
end

-- Surfaces, text and the accent come from the shared kit theme (ns.Theme.Get(), Core/Shared/Theme.lua, wired up by
-- Core/KitBridge.lua). What the kit has no token for is derived from the theme's mode here: hover, shadow and the
-- tag palette.
local MODES = {
    dark = {
        hover = { 1, 1, 1, 0.05 }, shadow = 0.9,
        tags = { "f7857d", "f39762", "e6b55d", "79c77c", "5cc6b9", "74a6ef", "b199f4", "ee8dbd", "98a0a3", "5fc0dd" },
    },
    light = {
        hover = { 0, 0, 0, 0.04 }, shadow = 0,
        tags = { "c92f33", "c85d00", "a87600", "308639", "00867a", "3370c7", "7b57c8", "c04688", "5d6567", "007f9e" },
    },
}
-- tag order: red, orange, amber, green, teal, blue, violet, pink, gray, cyan

-- the three quick accents of the appearance page (stored as an own colour of the kit)
local ACCENTS = {
    teal  = { brand = "29bdac" },
    amber = { brand = "efa831" },
    blue  = { brand = "3d84ea" },
}
ns.THEME_MODES = { "dark", "light" }
ns.THEME_ACCENTS = { "teal", "amber", "blue" }
ns.ACCENT_SAMPLES = {}
for k, v in pairs(ACCENTS) do ns.ACCENT_SAMPLES[k] = RGB(v.brand) end

-- the token tables (identity stays, values change with the theme)
local T = {
    -- app surfaces
    window = {}, background = {}, panel = {}, popover = {}, control = {}, sidebar = {},
    line = {}, input = {}, divider = {}, hover = {},
    text = {}, muted = {}, alert = {}, good = {},
    accent = {}, accentFg = {}, accentText = {}, accentSoft = {}, accentRing = {},
    mark = {},   -- a second accent that stands apart from the selection (template macros)
    tags = {},
    -- combat frame: dark in every mode
    hudPanel = { 0.055, 0.058, 0.07, 0.85 },
    hudBackdrop = { 0.03, 0.035, 0.045, 0.72 },   -- the optional background behind the frame
    hudTrack = { 0.085, 0.09, 0.105, 0.90 },
    hudLine  = { 0, 0, 0, 1 },
    hudText  = { 0.94, 0.95, 0.97, 1 },
    hudMuted = { 0.55, 0.58, 0.64, 1 },
    hudAlert = { 1.00, 0.36, 0.36, 1 },
    hudGood  = { 0.45, 0.85, 0.55, 1 },   -- tooltips of HUD parts: what is on the weapon; range ruler: the working range
    hudReach = { 0.30, 0.78, 0.92, 1 },   -- range ruler: a second range you can also use right now (cyan, apart from hudNoPower)
    hudNoPower  = { 0.35, 0.50, 1.00, 1 },   -- cooldown icon tint: too little resource
    hudUnusable = { 0.45, 0.45, 0.50, 1 },   -- cooldown icon tint: not usable
    sheen    = { 1, 1, 1, 0.08 },
    health   = { 0x37 / 255, 0xC9 / 255, 0x71 / 255, 1 },   -- #37C971
    combo    = { 0.92, 0.24, 0.30, 1 },
    comboMax = { 1.00, 0.80, 0.22, 1 },
    danger   = { 0.90, 0.12, 0.18, 1 },
    -- threat states 0-3: low, high (about to pull), tanking insecure, tanking
    threatLow      = { 0.22, 0.80, 0.45, 1 },
    threatHigh     = { 1.00, 0.80, 0.22, 1 },
    threatInsecure = { 1.00, 0.55, 0.20, 1 },
    threatTanking  = { 0.92, 0.24, 0.30, 1 },
}
for i = 1, 10 do T.tags[i] = {} end
ns.T = T
ns.HEX = {}

local function Set(dst, src, alpha)
    dst[1], dst[2], dst[3], dst[4] = src[1], src[2], src[3], alpha or src[4] or 1
end

local function HexOf(c) return ("%02x%02x%02x"):format(c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5) end

-- a text colour for |cff codes, which have no alpha: a see-through one is mixed with the background it stands on
local function FlatHex(c, bg)
    local a = c[4] or 1
    return HexOf({ c[1] * a + bg[1] * (1 - a), c[2] * a + bg[2] * (1 - a), c[3] * a + bg[3] * (1 - a) })
end

-- WCAG 2.1 contrast of two colour tables
local function Lin(c) return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4 end
local function Lum(c) return 0.2126 * Lin(c[1]) + 0.7152 * Lin(c[2]) + 0.0722 * Lin(c[3]) end
local function Ratio(a, b)
    local x, y = Lum(a), Lum(b)
    if x < y then x, y = y, x end
    return (x + 0.05) / (y + 0.05)
end
ns.ContrastRatio = Ratio

-- A colour as text (the accent, the warning colour): itself while it reads on background and panel (>= 4.5:1), else mixed
-- towards black (light mode) or white (dark mode) until it does.
local function AccentFg(brand, mode, bg, panel)
    local target = mode == "light" and 0 or 1
    local c = { brand[1], brand[2], brand[3], 1 }
    for step = 0, 20 do
        local t = step * 0.05
        c[1], c[2], c[3] = brand[1] + (target - brand[1]) * t, brand[2] + (target - brand[2]) * t, brand[3] + (target - brand[3]) * t
        if Ratio(c, bg) >= 4.5 and Ratio(c, panel) >= 4.5 then break end
    end
    return c
end

local BLACK, WHITE = { 0.03, 0.05, 0.05, 1 }, { 0.97, 0.98, 0.99, 1 }

-- the name of the quick accent the kit's accent setting stands for, else the accent mode ("custom", "class", ...)
local function AccentName()
    local mode = ns.Theme.AccentMode()
    if mode ~= "custom" then return mode end
    local r, g, b = ns.Theme.CustomAccent()
    for name, c in pairs(ns.ACCENT_SAMPLES) do
        if math.abs(c[1] - r) < 0.003 and math.abs(c[2] - g) < 0.003 and math.abs(c[3] - b) < 0.003 then return name end
    end
    return "custom"
end

-- Tokens from the kit theme in use (ns.Theme.Get()):
--   bg -> window/background, bgAlt -> panel/sidebar, popup -> popover, control, border -> line/divider,
--   text, textDim -> muted, danger -> alert, accent, onAccent -> accentText.
--   input is an outline colour here (Skin(box, T.control, T.input)), so it is the border colour a little stronger.
local function Compute()
    local K = ns.Theme.Get()
    local mode = K.mode == "light" and "light" or "dark"
    local m = MODES[mode]
    local border = K.border
    Set(T.window, K.bg)
    Set(T.background, K.bg, 1)
    Set(T.panel, K.bgAlt)
    Set(T.popover, K.popup or K.bgAlt, 1)
    Set(T.control, K.control)
    Set(T.sidebar, K.bgAlt)
    Set(T.line, border)
    Set(T.input, border, math.min(1, (border[4] or 1) * 1.45))
    Set(T.divider, border)
    Set(T.hover, m.hover)
    Set(T.text, K.text)
    Set(T.muted, K.textDim)
    Set(T.good, RGB(m.tags[4]))
    local brand = { K.accent[1], K.accent[2], K.accent[3], 1 }
    Set(T.accent, brand)
    -- window fills carry a little transparency; contrast is measured on the opaque colours
    Set(T.alert, AccentFg(K.danger, mode, T.background, T.panel))   -- the warning colour must read like the accent text
    Set(T.accentFg, AccentFg(brand, mode, T.background, T.panel))
    -- text on an accent fill: the kit's choice while it reads, else whichever of near-black / near-white is better
    local on = K.onAccent
    if Ratio(on, brand) < 4.5 and Ratio(BLACK, brand) < Ratio(WHITE, brand) then on = WHITE
    elseif Ratio(on, brand) < 4.5 then on = BLACK end
    Set(T.accentText, on, 1)
    Set(T.accentSoft, brand, 0.14)
    Set(T.accentRing, brand, 0.5)
    -- the second accent (template macros) must stand apart from the accent: amber, or blue next to a warm accent
    local warm = brand[1] > brand[3] + 0.2 and brand[2] > brand[3] + 0.1 and brand[1] > 0.6
    Set(T.mark, RGB(warm and ACCENTS.blue.brand or ACCENTS.amber.brand))
    for i, hex in ipairs(m.tags) do Set(T.tags[i], RGB(hex)) end
    T.shadowAlpha = m.shadow
    T.mode, T.accentName = mode, AccentName()
    local H = ns.HEX
    H.accent, H.accentBrand, H.alert, H.good = HexOf(T.accentFg), HexOf(T.accent), HexOf(T.alert), HexOf(T.good)
    H.muted, H.value = FlatHex(T.muted, T.background), FlatHex(T.text, T.background)
    H.hudMuted, H.hudAlert, H.hudValue = HexOf(T.hudMuted), HexOf(T.hudAlert), HexOf(T.hudText)
end
Compute()

-- ---------------------------------------------------------------------------
-- Painting: register a function that colors something; it runs now and again
-- after every theme change
-- ---------------------------------------------------------------------------
local painters = {}
function ns.Paint(fn)
    painters[#painters + 1] = fn
    fn()
end

-- colors a texture or a font string from a token (optionally with own alpha)
function ns.Color(region, color, alpha)
    ns.Paint(function()
        if region.SetTextColor and not region.SetColorTexture then
            region:SetTextColor(color[1], color[2], color[3], alpha or color[4] or 1)
        else
            region:SetColorTexture(color[1], color[2], color[3], alpha or color[4] or 1)
        end
    end)
end

-- one-off color (render code): no repaint registration
function ns.SetColor(region, color, alpha)
    if region.SetTextColor and not region.SetColorTexture then
        region:SetTextColor(color[1], color[2], color[3], alpha or color[4] or 1)
    else
        region:SetColorTexture(color[1], color[2], color[3], alpha or color[4] or 1)
    end
end

-- { mode = "dark" | "light", accent = "teal" | "amber" | "blue" | "custom" | "class" | ... } of the theme in use
-- (computed from the kit; nothing is stored under this shape any more)
function ns.ThemeSettings()
    return { mode = T.mode, accent = T.accentName }
end

function ns.ApplyTheme()
    Compute()
    for i = 1, #painters do ns.SafeCall(painters[i]) end
    ns.Fire("THEME_CHANGED")
end

-- Is this kit theme one BeautifulRogue offers?
function ns.ThemeAllowed(key) return key ~= nil and not ns.THEME_HIDDEN[key] end

-- Picks a kit theme (false for an unknown or hidden one).
function ns.SetThemeKey(key)
    if not ns.ThemeAllowed(key) or not ns.Theme.Tokens(key) then return false end
    return ns.Theme.Set(key)
end

-- Dark / light and the three quick accents (the appearance page until it offers the full choice). A mode change
-- picks the theme last used in that mode (kitLast), else the plain one; an accent is an own colour of the kit.
function ns.SetTheme(mode, accent)
    local K = ns.Theme
    if mode == "dark" or mode == "light" then
        local cur = K.Get()
        if cur.mode ~= mode then
            local a = ns.Acct()
            a.kitLast = type(a.kitLast) == "table" and a.kitLast or {}
            a.kitLast[cur.mode] = K.Current()
            local key = a.kitLast[mode]
            local tok = key and ns.ThemeAllowed(key) and K.Tokens(key)
            if not (tok and tok.mode == mode) then key = mode == "light" and "light" or ns.PACKAGE.defaultTheme end
            K.Set(key)
        end
    end
    local c = accent and ns.ACCENT_SAMPLES[accent]
    if c then K.SetCustomAccent(c[1], c[2], c[3]) end
end

-- whenever the kit changes the theme, the accent, the host's accent (EllesmereUI) or the saved settings
ns.Theme.OnChange(function() ns.ApplyTheme() end)

-- the saved theme arrives with the saved variables
ns.On("DB_READY", function() ns.ApplyTheme() end)

function ns.Colorize(hex, s) return "|cff" .. hex .. tostring(s) .. "|r" end
function ns.Muted(s) return "|cff" .. ns.HEX.muted .. tostring(s) .. "|r" end
-- commands and placeholders inside help texts (accent as text: ns.HEX.accent = accentFg; ns.HEX.accentBrand = the plain accent, for dark tooltips and chat)
function ns.Code(s) return "|cff" .. ns.HEX.accent .. tostring(s) .. "|r" end

-- resource colors by power token (the game's own table wins when present)
local POWER = {
    MANA = { 0.25, 0.50, 1.00 }, RAGE = { 0.90, 0.20, 0.22 }, FOCUS = { 1.00, 0.55, 0.25 },
    ENERGY = { 1.00, 0.80, 0.22 }, RUNIC_POWER = { 0.00, 0.82, 1.00 },
}
local ENERGY_COLOR = { 0xCD / 255, 0xDD / 255, 0 }   -- #CDDD00, the resource bar's default for energy
function ns.PowerColor(token)
    if token == "ENERGY" then return ENERGY_COLOR end
    local c = PowerBarColor and token and PowerBarColor[token]
    if type(c) == "table" and c.r then return { c.r, c.g, c.b } end
    return POWER[token or ""] or POWER.MANA
end

-- vertical gradient (bottom color -> top color) on a white texture
-- (file: an optional shape texture to tint instead of plain white)
function ns.Gradient(tex, r1, g1, b1, a1, r2, g2, b2, a2, file)
    tex:SetTexture(file or ns.WHITE)
    if CreateColor and pcall(tex.SetGradient, tex, "VERTICAL",
            CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2)) then
        return
    end
    if tex.SetGradientAlpha and pcall(tex.SetGradientAlpha, tex, "VERTICAL", r1, g1, b1, a1, r2, g2, b2, a2) then
        return
    end
    tex:SetVertexColor((r1 + r2) / 2, (g1 + g2) / 2, (b1 + b2) / 2, (a1 + a2) / 2)
end

-- background fill plus a 1px outline just outside the frame (four edge strips,
-- so translucent fills stay translucent). fill/edge are color tables; T tokens
-- follow the theme.
function ns.Skin(frame, fill, edge)
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    bg:SetAllPoints()
    local e = {}
    for i = 1, 4 do e[i] = frame:CreateTexture(nil, "BACKGROUND", nil, -6) end
    e[1]:SetPoint("TOPLEFT", -1, 1)     e[1]:SetPoint("TOPRIGHT", 1, 1)     e[1]:SetHeight(1)
    e[2]:SetPoint("BOTTOMLEFT", -1, -1) e[2]:SetPoint("BOTTOMRIGHT", 1, -1) e[2]:SetHeight(1)
    e[3]:SetPoint("TOPLEFT", -1, 0)     e[3]:SetPoint("BOTTOMLEFT", -1, 0)  e[3]:SetWidth(1)
    e[4]:SetPoint("TOPRIGHT", 1, 0)     e[4]:SetPoint("BOTTOMRIGHT", 1, 0)  e[4]:SetWidth(1)
    frame.skinBg, frame.edges = bg, e
    frame.skinFill, frame.edgeColor, frame.baseEdge = fill or T.panel, edge or T.line, edge or T.line
    ns.Paint(function()
        local f = frame.skinFill
        bg:SetColorTexture(f[1], f[2], f[3], f[4] or 1)
        local c = frame.edgeColor
        for _, t in ipairs(e) do t:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end
    end)
    return frame
end

-- c: a color table, or nil for the frame's own outline color
function ns.SetEdgeColor(frame, c)
    c = c or frame.baseEdge or T.line
    frame.edgeColor = c
    for _, e in ipairs(frame.edges) do e:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end
end

function ns.SetFill(frame, c)
    frame.skinFill = c
    frame.skinBg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end

-- ---------------------------------------------------------------------------
-- Fonts. Arial Narrow has no Korean, Chinese or Cyrillic letters, but player
-- names and notes can contain them. A font family (as the game's own fonts
-- use) takes Arial Narrow for Latin letters and the game's fonts for the
-- other scripts. Without CreateFontFamily the plain font is used.
-- ---------------------------------------------------------------------------
local OTHER_SCRIPTS = {
    { "korean", "Fonts\\2002.TTF" },
    { "simplifiedchinese", "Fonts\\ARKai_T.ttf" },
    { "traditionalchinese", "Fonts\\blei00d.TTF" },
    { "russian", "Fonts\\FRIZQT___CYR.TTF" },
}
local families = {}
local fontGeneration = 0   -- bumped when ns.FONT changes: family names must stay unique

local function Family(size, flags)
    if type(CreateFontFamily) ~= "function" then return nil end
    local key = size .. "|" .. flags .. "|" .. fontGeneration
    if families[key] == nil then
        local members = { { alphabet = "roman", file = ns.FONT, height = size, flags = flags } }
        for _, s in ipairs(OTHER_SCRIPTS) do
            members[#members + 1] = { alphabet = s[1], file = s[2], height = size, flags = flags }
        end
        local name = ("BeautifulRogueFont%d%s_%d"):format(size, (flags:gsub("%W", "")), fontGeneration)
        local ok, fam = pcall(CreateFontFamily, name, members)
        families[key] = (ok and fam) or false
    end
    return families[key] or nil
end

-- can the client load this font file? (SetFont answers false for a missing one)
local usableCache = {}
function ns.FontUsable(path)
    if usableCache[path] ~= nil then return usableCache[path] end
    local ok, res = pcall(function() return CreateFont("BeautifulRogueFontProbe"):SetFont(path, 12, "") end)
    usableCache[path] = ok and res ~= false
    return usableCache[path]
end

function ns.FontChoice()
    local c = ns.Acct().font
    return ns.FontIsGlobal(c) and c or ns.FONT_CHOICE_DEFAULT   -- nothing saved (or a display font) = the default
end

function ns.SetFontChoice(key) ns.Acct().font = key end

-- the chosen font if its file loads, else the default (never an error)
function ns.ResolveFont()
    local path = ns.FontPath(ns.FontChoice())
    local font = (path and ns.FontUsable(path)) and path or ns.FONT_DEFAULT
    if font ~= ns.FONT then
        ns.FONT = font
        fontGeneration = fontGeneration + 1
    end
end
ns.On("DB_READY", ns.ResolveFont)

-- app text gets a shadow only in dark mode: on light surfaces a black shadow
-- smears dark letters. Regions marked uerThemed keep this through re-fonting.
function ns.ThemeShadow(region)
    local a = T.shadowAlpha or 1
    region:SetShadowColor(0, 0, 0, a)
    if a > 0 then region:SetShadowOffset(1, -1) else region:SetShadowOffset(0, 0) end
end

-- the addon font on a font string or edit box (clients of the other scripts
-- keep their own default font)
function ns.ApplyFont(region, size, flags)
    if ns.FONT then
        size, flags = size or 12, flags or ""
        local fam = Family(size, flags)
        if not (fam and pcall(region.SetFontObject, region, fam)) then region:SetFont(ns.FONT, size, flags) end
    end
    -- a font object brings its own shadow: put the theme's back
    if region.uerThemed then ns.ThemeShadow(region) end
end

local function NewText(parent, size, flags, layer, themed)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY", "GameFontHighlight")
    fs.uerThemed = themed
    ns.ApplyFont(fs, size or 12, flags or "")
    if not themed then fs:SetShadowOffset(1, -1) end
    return fs
end

-- app text: follows the theme (text color, shadow only in dark mode)
function ns.Text(parent, size, flags, layer)
    local fs = NewText(parent, size, flags, layer, true)
    ns.Paint(function()
        if fs.uerThemed then ns.ThemeShadow(fs) end
        fs:SetTextColor(T.text[1], T.text[2], T.text[3], 1)
    end)
    return fs
end

-- edit boxes: the same rule (they start from GameFontHighlight's shadow)
function ns.ThemeEdit(e)
    e.uerThemed = true
    ns.Paint(function() ns.ThemeShadow(e) end)
end

-- combat frame text: always light with a dark shadow
function ns.HudText(parent, size, flags, layer)
    local fs = NewText(parent, size, flags, layer)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetTextColor(T.hudText[1], T.hudText[2], T.hudText[3], 1)
    return fs
end
