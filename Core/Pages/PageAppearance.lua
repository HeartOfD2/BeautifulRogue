-- ---------------------------------------------------------------------------
-- Settings page "Appearance" (Addon section): how BeautifulRogue itself looks. Theme and accent
-- (mode, own color), the font, the language and the minimap button. All of it is account-wide.
-- ---------------------------------------------------------------------------
local _, ns = ...
local L, T, UI, App = ns.L, ns.T, ns.UI, ns.App

local appearancePage   -- set at the end of the file; filled in while building

local function BuildAppearance(p)
    local COLW = 400

    -- colors --------------------------------------------------------------------
    -- Theme (the kit's themes without Classic and Parchment) and accent mode (theme / EllesmereUI / class colour / own
    -- colour). Both apply live: the kit calls ns.ApplyTheme on every change. The three quick accents and the colour
    -- swatch only show while the accent mode is "own colour".
    UI.Label(p, L["COLORS"], 0, 0)
    local themeLabel = UI.Hint(p, L["Theme"], 80)
    themeLabel:SetPoint("TOPLEFT", 0, -23)
    local themeBox = UI.Dropdown(p, function()
        local items = {}
        for _, e in ipairs(ns.ThemeChoices()) do items[#items + 1] = { e.key, e.label } end
        return items
    end, function() return ns.Theme.Current() end, function(key)
        ns.SetThemeKey(key)
    end, 200)
    themeBox:SetPoint("TOPLEFT", 90, -18)

    local accentLabel = UI.Hint(p, L["Accent"], 80)
    accentLabel:SetPoint("TOPLEFT", 0, -51)
    local accentBox = UI.Dropdown(p, function()
        local values, order = ns.Theme.AccentModes()
        local items = {}
        for _, key in ipairs(order) do items[#items + 1] = { key, values[key] } end
        return items
    end, function() return ns.Theme.AccentMode() end, function(key)
        ns.Theme.SetAccentMode(key)
    end, 200)
    accentBox:SetPoint("TOPLEFT", 90, -46)

    local quickBtns = {}
    local ACCENT_LABEL = { teal = L["Teal"], amber = L["Amber"], blue = L["Blue"] }
    local quick = CreateFrame("Frame", nil, p)
    quick:SetPoint("TOPLEFT", 90, -74)
    quick:SetSize(300, 24)
    local function RefreshQuick()
        local custom = ns.Theme.AccentMode() == "custom"
        quick:SetShown(custom)
        for key, b in pairs(quickBtns) do
            local on = custom and T.accentName == key
            b:SetAccent(on)
            ns.SetColor(b.text, on and T.accentFg or T.text)
        end
    end
    for i, key in ipairs(ns.THEME_ACCENTS) do
        local b = UI.Button(quick, 72, ACCENT_LABEL[key], function()
            ns.SetTheme(nil, key)
            RefreshQuick()
        end)
        b:SetPoint("TOPLEFT", (i - 1) * 78, 0)
        b.text:ClearAllPoints()
        b.text:SetPoint("CENTER", 6, 0)
        b.swatch = b:CreateTexture(nil, "ARTWORK")
        b.swatch:SetSize(8, 8)
        b.swatch:SetPoint("RIGHT", b.text, "LEFT", -5, 0)
        local c = ns.ACCENT_SAMPLES[key]
        b.swatch:SetColorTexture(c[1], c[2], c[3], 1)
        quickBtns[key] = b
    end
    local ownSwatch = UI.ColorSwatch(quick, L["Own color"], function()
        local r, g, b = ns.Theme.CustomAccent()
        return { r, g, b }
    end, function(c)
        ns.Theme.SetCustomAccent(c[1], c[2], c[3])
        RefreshQuick()
    end, { 0.24, 0.61, 1 })
    ownSwatch:SetPoint("TOPLEFT", 3 * 78 + 4, -2)
    local function RefreshColors()
        themeBox:Refresh()
        accentBox:Refresh()
        ownSwatch:Refresh()
        RefreshQuick()
    end
    -- changes from elsewhere (/brogue theme, the window's mode toggle, EllesmereUI) keep the page current
    ns.On("THEME_CHANGED", function()
        if p:IsVisible() then RefreshColors() end
    end)
    local themeHint = UI.Hint(p, L["The combat frame keeps its dark tiles in every theme; the accent color applies everywhere."], COLW)
    themeHint:SetPoint("TOPLEFT", 0, -106)

    -- font ------------------------------------------------------------------------
    UI.Label(p, L["FONT"], 0, -156)
    local fontBox = UI.Dropdown(p, function()
        return ns.FontsFor("global")   -- full coverage and meant for text
    end, ns.FontChoice, function(key)
        if key == ns.FontChoice() then return end
        ns.SetFontChoice(key)
        -- the font only changes on a fresh load: offer the reload right away. ReloadUI is
        -- protected: it only runs as the click handler itself (4th entry = direct), not
        -- when called from our own function.
        UI.MessageBox(L["Font changed"], L["The new font applies after a reload. Reload the interface now?"],
            { { L["Later"] }, { L["Reload now"], ReloadUI, true, true } })
    end, 200)
    fontBox:SetPoint("TOPLEFT", 0, -174)
    local fontHint = UI.Hint(p, L["Applies to all BeautifulRogue texts after /reload."], COLW)
    fontHint:SetPoint("TOPLEFT", 0, -202)

    -- language --------------------------------------------------------------------
    -- The names of the languages stay as they are in every language. Without the helper addon the choice
    -- cannot be kept: the box is dimmed and the hint says what is missing.
    UI.Label(p, L["LANGUAGE"], 0, -242)
    local canChoose = ns.CanChooseLanguage()
    local langBox = UI.Dropdown(p, {
        { "auto", L["Automatic (game language)"] },
        { "enUS", "English" },
        { "deDE", "Deutsch" },
    }, ns.LanguageChoice, function(key)
        if key == ns.LanguageChoice() or not ns.SetLanguageChoice(key) then return end
        UI.MessageBox(L["Language changed"], L["The new language applies after a reload. Reload the interface now?"],
            { { L["Later"] }, { L["Reload now"], ReloadUI, true, true } })
    end, 200)
    langBox:SetPoint("TOPLEFT", 0, -260)
    langBox:SetAlpha(canChoose and 1 or 0.4)
    local langHint = UI.Hint(p, canChoose
        and L["Applies after /reload. Spell, item and zone names stay in the language of the game."]
        or L["Needs the addon \"BeautifulRogue Language\" (part of the package): enable it in the addon list and reload."], COLW)
    langHint:SetPoint("TOPLEFT", 0, -288)

    -- minimap button -----------------------------------------------------------------
    UI.Label(p, L["MINIMAP"], 0, -338)
    local mmRow = UI.CheckRow(p, L["Minimap button"],
        function() return ns.IsMinimapButtonShown() end,
        function(v) ns.SetMinimapButtonShown(v) end)
    mmRow:SetPoint("TOPLEFT", 0, -356)
    local mmHint = UI.Hint(p, ns.MinimapHint(), COLW)
    mmHint:SetPoint("TOPLEFT", 0, -380)

    appearancePage.Refresh = function()
        RefreshColors()
        fontBox:Refresh()
        langBox:Refresh()
        mmRow:Refresh()
        mmHint:SetText(ns.MinimapHint())
    end
end

appearancePage = App:AddPage({
    key = "appearance", section = "addon", label = L["Appearance"], order = 920,
    Build = function(_, frame) BuildAppearance(frame) end,
})
