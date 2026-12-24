-- ---------------------------------------------------------------------------
-- Miscellaneous, tab Auction House: the switch of the Pawn upgrade filter and its settings.
-- The same settings also sit in the Auction House itself, next to its Filter button.
-- ---------------------------------------------------------------------------
local _, ns = ...
local L, UI = ns.L, ns.UI
local Misc = ns.Misc
local A = Misc.AuctionUpgrades

local W = 300

Misc.AddTab("auction", L["Auction House"], function(frame, width)
    local widgets, dim = {}, {}
    local function Put(w, y, dimmed, x)
        w:SetPoint("TOPLEFT", x or 0, y)
        widgets[#widgets + 1] = w
        if dimmed then dim[#dim + 1] = w end
        return w
    end
    local switch
    -- without Pawn (or while the standalone addon runs) the switch is locked and everything is dimmed
    local function Dim()
        local usable = A.PawnLoaded() and not A.StandaloneLoaded()
        switch:SetDisabled(not usable)
        local off = not (usable and A.SwitchOn())
        for _, w in ipairs(dim) do
            if w.SetDisabled then w:SetDisabled(off) else w:SetAlpha(off and 0.4 or 1) end
        end
    end

    UI.Label(frame, L["AUCTION HOUSE"], 0, 0)
    switch = Put(UI.CheckRow(frame, L["Pawn upgrades in the Auction House"],
        function() return A.SwitchOn() and A.PawnLoaded() end, function(v) A.SetSwitch(v) Dim() end, W), -20)
    local hint = UI.Hint(frame, L["Shows Pawn's upgrade percent and the percent per gold on every row of the Auction House list, with a filter and sorting next to its Filter button. Needs the addon Pawn."], width)
    hint:SetPoint("TOPLEFT", 0, -50)

    local X = 330   -- second column
    local W2 = width - X
    UI.Label(frame, L["FILTER"], 0, -104)
    Put(UI.CheckRow(frame, L["Only show upgrades"],
        function() return A.Setting("enabled") end, function(v) A.SetEnabled(v) end, W), -126, true)
    Put(UI.ValueSlider(frame, L["Minimum upgrade"], 0, 100, 1,
        function() return math.min(100, A.Setting("minPercent")) end, function(v) A.SetMinPercent(v) end, W2, "%d %%"),
        -126, true, X)
    UI.Label(frame, L["ORDER"], 0, -176)
    Put(UI.Dropdown(frame, {
        { "ah", L["Auction House order"] },
        { "pct", L["Biggest upgrade first"] },
        { "gold", L["Best percent per gold first"] },
    }, function() return A.Setting("sortMode") end, function(v) A.SetSortMode(v) end, W), -198, true)
    -- the scales Pawn shows right now; "best" takes the biggest upgrade of them
    UI.Label(frame, L["PAWN SCALE"], X, -176)
    Put(UI.Dropdown(frame, function()
        local items = {}
        for _, choice in ipairs(A.ScaleChoices()) do items[#items + 1] = { choice.name, choice.label } end
        return items
    end, function() return A.Setting("scale") end, function(v) A.SetScale(v) end, W2), -198, true, X)

    local status = UI.Hint(frame, "", width)
    status:SetPoint("TOPLEFT", 0, -240)

    function frame:Refresh()
        for _, w in ipairs(widgets) do if w.Refresh then w:Refresh() end end
        Dim()
        if A.StandaloneLoaded() then
            status:SetText(L["The addon BeautifulAHUpgrades is loaded and does the same: this function pauses while it runs."])
        elseif not A.PawnLoaded() then
            status:SetText(L["Pawn is not loaded: the function has nothing to rate items with."])
        else
            status:SetText("")
        end
    end
end, 50)
