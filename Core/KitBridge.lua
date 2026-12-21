-- ---------------------------------------------------------------------------
-- Kit bridge: the contract the shared files in Core/Shared/ (Env, EUI, Theme; synced from BeautifulSkins, never edited
-- here) expect from their host addon. BeautifulRogue keeps its own widgets and app shell; only the colours come from
-- the shared theme kit. What the shared files ask for:
--   ns.L              the texts (Init.lua)
--   ns.name           the addon name (EllesmereUI skin registration)
--   ns.OnReady(fn)    fn() once the saved variables exist (here: at DB_READY)
--   ns.db.settings    theme, accent, font, ownThemes, statusScheme -> a thin layer over ns.Acct() (below)
--   ns.Fonts          Current() / File(key), an adapter on FontCatalog.lua
--   ns.PACKAGE        optional: defaultTheme
--   ns.IsSecret(v)    Util.lua already has it, same meaning (true when v is a secret value): nothing to bridge
-- Must load before Shared/EUI.lua (it calls ns.OnReady at load) and Shared/Theme.lua.
-- ---------------------------------------------------------------------------
local _, ns = ...

ns.name = ns.ADDON

ns.PACKAGE = {
    title = ns.TITLE,
    db = "BeautifulRogueDB",
    defaultTheme = "graphite",   -- the neutral dark kit theme that is closest to the former dark mode
}

-- Kit themes BeautifulRogue does not offer: Classic needs Blizzard frame art and Parchment parchment tones, which
-- ns.Skin cannot draw. A saved or requested one is replaced by the plain theme of the same mode.
ns.THEME_HIDDEN = { classic = "graphite", parchment = "light" }

-- accent of a fresh install and after a reset: the former default teal, as an own colour of the kit
local DEFAULT_ACCENT_HEX = "29bdac"
local function DefaultAccent()
    local h = DEFAULT_ACCENT_HEX
    return {
        mode = "custom",
        r = tonumber(h:sub(1, 2), 16) / 255, g = tonumber(h:sub(3, 4), 16) / 255, b = tonumber(h:sub(5, 6), 16) / 255,
    }
end

-- ---------------------------------------------------------------------------
-- ns.db.settings: the kit's keys, stored in the account saved variable under these names. (The key "theme" of the
-- account table is the former { mode, accent } pair; Database.lua moves it away once, the kit's theme key lives in
-- "kitTheme".) Nothing is copied: every read and write goes straight to ns.Acct().
-- ---------------------------------------------------------------------------
local STORE = { theme = "kitTheme", accent = "accent", ownThemes = "ownThemes", statusScheme = "statusScheme", font = "font" }

local settings = setmetatable({}, {
    __index = function(_, k)
        local field = STORE[k]
        if field then return ns.Acct()[field] end
        return nil
    end,
    __newindex = function(t, k, v)
        local field = STORE[k]
        if not field then rawset(t, k, v) return end
        if k == "theme" and type(v) == "string" and ns.THEME_HIDDEN[v] then v = ns.THEME_HIDDEN[v] end
        ns.Acct()[field] = v
    end,
})
ns.db = { settings = settings }

-- fn() once the saved variables exist: at DB_READY (or at once when that has happened)
local ready, pending = false, {}
function ns.OnReady(fn)
    if ready then ns.SafeCall(fn) else pending[#pending + 1] = fn end
end

-- Registered here, before Core/Theme.lua's own DB_READY handler: the kit settles first, then the tokens are computed.
ns.On("DB_READY", function()
    local a = ns.Acct()
    if type(a.kitTheme) ~= "string" or ns.THEME_HIDDEN[a.kitTheme] then
        a.kitTheme = ns.THEME_HIDDEN[a.kitTheme or ""] or ns.PACKAGE.defaultTheme
    end
    if type(a.accent) ~= "table" then a.accent = DefaultAccent() end
    ready = true
    for i = 1, #pending do ns.SafeCall(pending[i]) end
    pending = {}
end)

-- the appearance settings back to their defaults (reset page); the font applies after a reload
function ns.ResetAppearance()
    local a = ns.Acct()
    a.kitTheme, a.accent, a.font, a.kitLast = ns.PACKAGE.defaultTheme, DefaultAccent(), nil, nil
    ns.Theme.RefreshAccent()
end

-- ---------------------------------------------------------------------------
-- ns.Fonts: the kit asks for the current font key and the file of a key. The font choice stays Core/FontCatalog.lua's:
-- the key is the catalog key, the file comes from the catalog (nil when the client cannot load it).
-- ---------------------------------------------------------------------------
local Fonts = {}
ns.Fonts = Fonts

function Fonts.Default() return ns.FONT_CHOICE_DEFAULT end
function Fonts.Current() return ns.FontChoice() end
function Fonts.File(key)
    local path = ns.FontPath(key)
    if path and ns.FontUsable(path) then return path end
    return nil
end
function Fonts.Name(key)
    local f = ns.FontEntry(key)
    return f and f.name or tostring(key)
end
function Fonts.Usable(file) return not file or ns.FontUsable(file) end

-- ---------------------------------------------------------------------------
-- Theme choices for the appearance page: the kit's list without the hidden themes
-- ---------------------------------------------------------------------------
function ns.ThemeChoices()
    local out = {}
    for _, entry in ipairs(ns.Theme.List()) do
        if not ns.THEME_HIDDEN[entry.key] then out[#out + 1] = entry end
    end
    return out
end
