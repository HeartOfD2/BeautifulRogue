-- Shared file: the source is BeautifulAHUpgrades (Shared/AuctionUI.lua); change it there and sync, never here.
-- Auction House integration: filter controls next to the Filter button, a filtered and sorted view of the
-- browse results and an upgrade percentage plus percent per gold on each row.
-- Shared engine (BeautifulAHUpgrades is the source; BeautifulRogue gets a copy through tools/sync_shared.py).
-- Host contract (ns.AHU, set up before the shared files):
--   A.Get(key) / A.Set(key, value)  raw settings "enabled", "minPercent", "sortMode", "scale" (nil = default)
--   A.IsActive()                    the host wants the feature right now (switch, module, ...)
--   A.LOCALE, A.NAME                text language, prefix for named frames
-- The host calls A.Apply() whenever A.IsActive() may have changed. Nothing touches Blizzard's AuctionHouseFrame
-- before the first activation; switching off gives the browse list its own data provider back.
-- Blizzard's frame is only read; the list gets a wrapping data provider through its public SetDataProvider.
local _, ns = ...
local A = ns.AHU
local Txt = A.Text

local REFRESH_DELAY = 0.2
local ROW_INTERVAL = 0.25
local SORT_BUTTON_WIDTH = 62
local SORT_MODES = { "ah", "pct", "gold" }
local SORT_LABELS = { ah = "Sort: AH", pct = "Sort: %", gold = "Sort: /g" }

A.DEFAULTS = { enabled = false, minPercent = 0, sortMode = "ah", scale = "best" }

local results = {}    -- copy of C_AuctionHouse.GetBrowseResults(), Blizzard's sort order
local filtered = {}   -- the own view: results that pass the filter, in the chosen order
local orig = {}       -- Blizzard's original data provider functions
local itemList, browseFrame, searchBar, controls, origSearchWidth
local rowTexts = setmetatable({}, { __mode = "k" })
local refreshPending = false
local installed, wrapped = false, false

-- ---------------------------------------------------------------- settings

function A.ClampPercent(value)
    value = math.floor(tonumber(value) or 0)
    if value < 0 then value = 0 elseif value > 999 then value = 999 end
    return value
end

-- validated setting, default when the host has nothing (or something broken) stored
function A.Setting(key)
    local value = A.Get(key)
    if key == "enabled" then return value == true end
    if key == "minPercent" then return A.ClampPercent(value) end
    if key == "sortMode" then return SORT_LABELS[value] and value or "ah" end
    if key == "scale" then return (type(value) == "string" and value ~= "") and value or "best" end
    return A.DEFAULTS[key]
end

function A.SetEnabled(enabled)
    A.Set("enabled", enabled and true or false)
    if A.OnSettingsChanged then A.OnSettingsChanged(true) end
end

function A.SetMinPercent(value)
    A.Set("minPercent", A.ClampPercent(value))
    if A.OnSettingsChanged then A.OnSettingsChanged(false) end
end

function A.SetSortMode(mode)
    A.Set("sortMode", SORT_LABELS[mode] and mode or "ah")
    if A.OnSettingsChanged then A.OnSettingsChanged(true) end
end

-- a Pawn scale name, or "best" for the biggest upgrade of all visible scales
function A.SetScale(name)
    A.Set("scale", (type(name) == "string" and name ~= "") and name or "best")
    A.RefreshScale()
    if A.OnSettingsChanged then A.OnSettingsChanged(false) end
end

function A.CycleSortMode()
    local current = A.Setting("sortMode")
    for i, mode in ipairs(SORT_MODES) do
        if mode == current then return SORT_MODES[i % #SORT_MODES + 1] end
    end
    return SORT_MODES[1]
end

function A.SortLabel(mode)
    return Txt(SORT_LABELS[mode] or SORT_LABELS.ah)
end

-- ---------------------------------------------------------------- the view

local function FilterActive()
    return wrapped and A.Setting("enabled")
end

-- The own view replaces Blizzard's list while filtering or while sorting by % or /g.
local function ViewActive()
    return wrapped and A.HasPawn() and (A.Setting("enabled") or A.Setting("sortMode") ~= "ah")
end

local function Passes(pct)
    if not pct then return false end
    if A.IsBigUpgrade(pct) then return true end
    return pct * 100 + 1e-6 >= A.Setting("minPercent")
end

function A.UpgradeText(pct)
    if A.IsBigUpgrade(pct) then return Txt("new") end
    return ("+%d%%"):format(math.floor(pct * 100 + 0.5))
end

-- Upgrade percent per gold of the row's lowest price (minPrice is copper); nil for "new" or unknown price.
function A.ValuePerGold(pct, minPrice)
    if not pct or A.IsBigUpgrade(pct) or type(minPrice) ~= "number" or minPrice <= 0 then return nil end
    return pct * 100 / (minPrice / 10000)
end

-- Compact on purpose: the quantity column is only 60 px wide (Blizzard browse layout), followed by the 29 px star column.
function A.ValueText(value)
    if not value then return nil end
    if value >= 10 then return ("%d/g"):format(math.floor(value + 0.5)) end
    local text = ("%.1f/g"):format(value)
    local separator = Txt("DECIMAL_SEPARATOR")
    if separator ~= "DECIMAL_SEPARATOR" then text = text:gsub("%.", separator) end
    return text
end

-- Sort key, higher first: empty slots ("new") on top, then by % or by %/g, non-upgrades and unchecked rows last.
function A.SortKey(result, mode)
    local pct = A.GetUpgrade(result)
    if not pct then return -1 end
    if A.IsBigUpgrade(pct) then return math.huge end
    if mode == "pct" then return pct * 100 end
    return A.ValuePerGold(pct, result.minPrice) or 0
end

local function SortView(mode)
    if mode ~= "pct" and mode ~= "gold" then return end
    local decorated = {}
    for i, result in ipairs(filtered) do
        decorated[i] = { key = A.SortKey(result, mode), index = i, result = result }
    end
    -- table.sort is not stable; the original (Blizzard) position breaks ties.
    table.sort(decorated, function(a, b)
        if a.key ~= b.key then return a.key > b.key end
        return a.index < b.index
    end)
    for i, entry in ipairs(decorated) do filtered[i] = entry.result end
end

local function RebuildFiltered()
    wipe(filtered)
    local filterOn = FilterActive()
    for _, result in ipairs(results) do
        if not filterOn or Passes(A.GetUpgrade(result)) then filtered[#filtered + 1] = result end
    end
    SortView(A.Setting("sortMode"))
end

function A.GetCounts()
    local checked, passing = 0, 0
    for _, result in ipairs(results) do
        local pct = A.GetUpgrade(result)
        if pct ~= nil then checked = checked + 1 end
        if Passes(pct) then passing = passing + 1 end
    end
    return checked, #results, passing
end

-- Wrapping data provider: the own view while active, Blizzard's own list otherwise.
local function WrappedGetEntry(index)
    if ViewActive() then return filtered[index] end
    return orig.getEntry(index)
end

local function WrappedGetNumEntries()
    if ViewActive() then return #filtered end
    return orig.getNumEntries()
end

local function WrappedHasFullResults()
    local full = orig.hasFullResultsFunc == nil or orig.hasFullResultsFunc()
    if ViewActive() then return full and not A.IsBusy() end
    return full
end

-- Blizzard only pages in more results while the user scrolls its own list; filter and sort need all of them.
local function RequestMore()
    if ViewActive() and #results > 0 and not C_AuctionHouse.HasFullBrowseResults() then
        C_AuctionHouse.RequestMoreBrowseResults()
    end
end

-- ---------------------------------------------------------------- rows

local rowFont
local function RowFont()
    if not rowFont then
        rowFont = CreateFont(A.NAME .. "RowFont")
        rowFont:CopyFontObject(GameFontHighlightSmall)
        local path, _, flags = GameFontHighlightSmall:GetFont()
        if path then rowFont:SetFont(path, 10, flags or "") end
    end
    return rowFont
end

local function RowTexts(row)
    local texts = rowTexts[row]
    if not texts then
        local pctText = row:CreateFontString(nil, "OVERLAY")
        pctText:SetFontObject(RowFont())
        pctText:SetPoint("RIGHT", row, "RIGHT", -26, 5)
        pctText:SetJustifyH("RIGHT")
        pctText:SetTextColor(0.2, 1, 0.2)
        local valueText = row:CreateFontString(nil, "OVERLAY")
        valueText:SetFontObject(RowFont())
        valueText:SetPoint("RIGHT", row, "RIGHT", -26, -5)
        valueText:SetJustifyH("RIGHT")
        valueText:SetTextColor(1, 0.82, 0.3)
        texts = { pct = pctText, value = valueText }
        rowTexts[row] = texts
    end
    return texts
end

local function UpdateRow(row)
    local data = row.rowData
    if not data and row.GetElementData and orig.getEntry then
        local index = row:GetElementData()
        if type(index) == "number" then data = WrappedGetEntry(index) end
    end
    local pct = wrapped and type(data) == "table" and data.itemKey and A.GetUpgrade(data)
    if pct then
        local texts = RowTexts(row)
        local valueText = A.ValueText(A.ValuePerGold(pct, data.minPrice))
        texts.pct:ClearAllPoints()
        texts.pct:SetPoint("RIGHT", row, "RIGHT", -26, valueText and 5 or 0)
        texts.pct:SetText(A.UpgradeText(pct))
        texts.pct:Show()
        texts.value:SetText(valueText or "")
        texts.value:SetShown(valueText ~= nil)
    elseif rowTexts[row] then
        rowTexts[row].pct:Hide()
        rowTexts[row].value:Hide()
    end
end

local function UpdateRows()
    local box = itemList and itemList.ScrollBox
    if not box then return end
    if box.ForEachFrame then
        box:ForEachFrame(UpdateRow)
    elseif box.ScrollTarget then
        for _, row in ipairs({ box.ScrollTarget:GetChildren() }) do UpdateRow(row) end
    end
end

-- ---------------------------------------------------------------- controls

local function StatusLine()
    local checked, total, passing = A.GetCounts()
    return Txt("Checked %d of %d, %d upgrades shown."):format(checked, total, passing)
end

local function ShowTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:SetText(Txt("Only Pawn upgrades"), 1, 0.82, 0.45)
    if not A.HasPawn() then
        GameTooltip:AddLine(Txt("Pawn is not loaded; the filter is unavailable."), 1, 0.3, 0.3, true)
    elseif not A.PawnReady() then
        GameTooltip:AddLine(Txt("Waiting for Pawn to finish loading..."), 1, 0.82, 0.3, true)
    else
        GameTooltip:AddLine(Txt("Shows only items that Pawn rates as an upgrade for you (same check as Pawn's green arrows)."), 1, 1, 1, true)
        GameTooltip:AddLine(Txt("Minimum upgrade in percent (0 = every upgrade). Empty slots always count."), 1, 1, 1, true)
        GameTooltip:AddLine(Txt("One-handed weapons are compared with main and off hand, main-hand-only weapons with the main hand."), 0.7, 0.7, 0.7, true)
        GameTooltip:AddLine(Txt("/g: upgrade percent per gold of the lowest price (higher is better value)."), 1, 0.82, 0.3, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(Txt("Pawn scale: %s"):format(A.ScaleLabel(A.EffectiveScale())), 1, 1, 1)
        if A.Setting("scale") ~= "best" and not A.EffectiveScale() then
            GameTooltip:AddLine(Txt("The chosen scale is hidden in Pawn; the best visible scale is used."), 1, 0.5, 0.3, true)
        end
        GameTooltip:AddLine(StatusLine(), 0.2, 1, 0.2)
        if ViewActive() and #results > 0 and not C_AuctionHouse.HasFullBrowseResults() then
            GameTooltip:AddLine(Txt("Loading more results..."), 0.7, 0.7, 0.7)
        end
    end
    GameTooltip:Show()
end

local function ShowSortTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:SetText(A.SortLabel(A.Setting("sortMode")), 1, 0.82, 0.45)
    GameTooltip:AddLine(Txt("Left-click: AH order, then by upgrade %, then by %/gold (best first)."), 1, 1, 1, true)
    GameTooltip:AddLine(Txt("Right-click: back to the AH order."), 1, 1, 1, true)
    GameTooltip:AddLine(Txt("Empty slots come first; while % or /g is active, the AH column headers do not change the order."), 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

local function ShowScaleTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:SetText(Txt("Pawn scale: %s"):format(A.ScaleLabel(A.EffectiveScale())), 1, 0.82, 0.45)
    GameTooltip:AddLine(Txt("Click: choose the Pawn scale. \"Best visible scale\" takes the biggest upgrade of all scales shown in Pawn."), 1, 1, 1, true)
    GameTooltip:Show()
end

-- choices: "best" first, then every scale visible in Pawn
local function ScaleChoices()
    local list = { { name = "best", label = Txt("Best visible scale") } }
    for _, scale in ipairs(A.VisibleScales()) do list[#list + 1] = scale end
    return list
end
A.ScaleChoices = ScaleChoices

local function OpenScaleMenu(owner)
    local choices = ScaleChoices()
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(Txt("Pawn scale"))
            for _, choice in ipairs(choices) do
                root:CreateRadio(choice.label, function(name) return A.Setting("scale") == name end,
                    function(name) A.SetScale(name) end, choice.name)
            end
        end)
        return
    end
    -- no menu system: each click takes the next choice
    local current, nextIndex = A.Setting("scale"), 1
    for i, choice in ipairs(choices) do
        if choice.name == current then nextIndex = i % #choices + 1 end
    end
    A.SetScale(choices[nextIndex].name)
    ShowScaleTooltip(owner)
end

local function UpdateControls()
    if not controls then return end
    controls.check:SetChecked(A.Setting("enabled"))
    controls.check:SetEnabled(A.HasPawn())
    if not controls.edit:HasFocus() then controls.edit:SetText(tostring(A.Setting("minPercent"))) end
    controls.sort:SetText(A.SortLabel(A.Setting("sortMode")))
    controls.sort:SetEnabled(A.HasPawn())
    local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
    if owner and (owner == controls.check or owner == controls.edit) then ShowTooltip(owner) end
end

local function RefreshList()
    refreshPending = false
    if not wrapped then return end
    RebuildFiltered()
    if ViewActive() then itemList:DirtyScrollFrame() end
    UpdateControls()
end

local function ScheduleRefresh(delay)
    if refreshPending then return end
    refreshPending = true
    C_Timer.After(delay or 0, RefreshList)
end

function A.OnEvaluated()
    ScheduleRefresh(REFRESH_DELAY)
end

function A.OnSettingsChanged(toggled)
    if not installed then return end
    if wrapped then
        RebuildFiltered()
        if toggled and itemList.isInitialized and itemList:IsShown() then
            itemList:Reset()
        else
            itemList:DirtyScrollFrame()
        end
        RequestMore()
    end
    UpdateControls()
end

local function FitSearchBox()
    local searchBox = searchBar and searchBar.SearchBox
    if not (searchBox and controls) then return end
    if not controls.box:IsShown() then
        if origSearchWidth then searchBox:SetWidth(origSearchWidth) end
        return
    end
    local left, right, limit = searchBox:GetLeft(), searchBox:GetRight(), controls.box:GetLeft()
    if left and right and limit and right > limit - 8 then
        searchBox:SetWidth(math.max(100, limit - 8 - left))
    end
end

local function CreateControls()
    local filterButton = searchBar and searchBar.FilterButton
    if not filterButton then return end
    if searchBar.SearchBox then origSearchWidth = searchBar.SearchBox:GetWidth() end

    local box = CreateFrame("Frame", nil, searchBar)
    box:SetHeight(24)
    box:SetPoint("RIGHT", filterButton, "LEFT", -12, 0)

    local check = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("LEFT", box, "LEFT", 0, 0)

    local label = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", check, "RIGHT", 0, 0)
    label:SetText(Txt("Upgrades from"))
    -- the label opens the Pawn scale choice
    local scaleButton = CreateFrame("Button", nil, box)
    scaleButton:SetAllPoints(label)
    scaleButton:SetScript("OnClick", function(self) OpenScaleMenu(self) end)
    scaleButton:SetScript("OnEnter", function(self)
        label:SetTextColor(1, 1, 1)
        ShowScaleTooltip(self)
    end)
    scaleButton:SetScript("OnLeave", function()
        label:SetTextColor(1, 0.82, 0)
        GameTooltip:Hide()
    end)

    local edit = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
    edit:SetSize(30, 18)
    edit:SetPoint("LEFT", label, "RIGHT", 8, 0)
    edit:SetAutoFocus(false)
    edit:SetNumeric(true)
    edit:SetMaxLetters(3)
    edit:SetJustifyH("CENTER")

    local percent = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    percent:SetPoint("LEFT", edit, "RIGHT", 2, 0)
    percent:SetText("%")

    local sort = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    sort:SetSize(SORT_BUTTON_WIDTH, 22)
    sort:SetPoint("LEFT", percent, "RIGHT", 8, 0)
    sort:SetNormalFontObject(GameFontNormalSmall)
    sort:SetHighlightFontObject(GameFontHighlightSmall)
    sort:SetDisabledFontObject(GameFontDisableSmall)
    sort:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    box:SetWidth(24 + label:GetStringWidth() + 8 + 30 + 2 + percent:GetStringWidth() + 8 + SORT_BUTTON_WIDTH + 2)

    check:SetScript("OnClick", function(self) A.SetEnabled(self:GetChecked()) end)
    check:SetScript("OnEnter", ShowTooltip)
    check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput then A.SetMinPercent(self:GetText()) end
    end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEditFocusLost", function(self) self:SetText(tostring(A.Setting("minPercent"))) end)
    edit:SetScript("OnEnter", ShowTooltip)
    edit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    sort:SetScript("OnClick", function(self, button)
        A.SetSortMode(button == "RightButton" and "ah" or A.CycleSortMode())
        ShowSortTooltip(self)
    end)
    sort:SetScript("OnEnter", ShowSortTooltip)
    sort:SetScript("OnLeave", function() GameTooltip:Hide() end)

    box:SetScript("OnShow", function() C_Timer.After(0, FitSearchBox) end)
    box:SetScript("OnHide", function() C_Timer.After(0, FitSearchBox) end)

    controls = { box = box, check = check, edit = edit, sort = sort }
end

-- ---------------------------------------------------------------- install and switch

local function OnSearchStarted()
    if not wrapped then return end
    wipe(results)
    wipe(filtered)
    UpdateControls()
end

-- Runs once, at the first activation while Blizzard_AuctionHouseUI is loaded.
local function Install()
    browseFrame = AuctionHouseFrame and AuctionHouseFrame.BrowseResultsFrame
    local list = browseFrame and browseFrame.ItemList
    if not (list and list.SetDataProvider and list.getEntry and list.getNumEntries) then return false end
    installed = true
    itemList = list
    searchBar = AuctionHouseFrame.SearchBar
    orig.searchStartedFunc = list.searchStartedFunc
    orig.getEntry = list.getEntry
    orig.getNumEntries = list.getNumEntries
    orig.hasFullResultsFunc = list.hasFullResultsFunc

    if AuctionHouseFrame.RegisterCallback and AuctionHouseFrameMixin and AuctionHouseFrameMixin.Event
        and AuctionHouseFrameMixin.Event.BrowseSearchStarted then
        AuctionHouseFrame:RegisterCallback(AuctionHouseFrameMixin.Event.BrowseSearchStarted, OnSearchStarted, A)
    end

    CreateControls()

    -- own child frame: OnUpdate only runs while the browse list is visible
    local ticker = CreateFrame("Frame", nil, browseFrame)
    local elapsedTotal = 0
    ticker:SetScript("OnUpdate", function(_, elapsed)
        elapsedTotal = elapsedTotal + elapsed
        if elapsedTotal >= ROW_INTERVAL then
            elapsedTotal = 0
            UpdateRows()
        end
    end)
    return true
end

-- The host calls this whenever its switch (or module) may have changed.
function A.Apply()
    local on = A.IsActive() and true or false
    if not installed then
        if not (on and C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI")) then return end
        if not Install() then return end
    end
    if on then A.RefreshScale() end
    if on and not wrapped then
        itemList:SetDataProvider(orig.searchStartedFunc, WrappedGetEntry, WrappedGetNumEntries, WrappedHasFullResults)
        wrapped = true
        if AuctionHouseFrame:IsShown() then
            results = C_AuctionHouse.GetBrowseResults() or {}
            A.Enqueue(results)
        end
    elseif not on and wrapped then
        itemList:SetDataProvider(orig.searchStartedFunc, orig.getEntry, orig.getNumEntries, orig.hasFullResultsFunc)
        wrapped = false
        A.ResetEvaluation()
        wipe(results)
        wipe(filtered)
        UpdateRows()
        itemList:DirtyScrollFrame()
    end
    if controls then controls.box:SetShown(on) end
    A.OnSettingsChanged(true)
end

-- ---------------------------------------------------------------- events

local events = {}

function events.ADDON_LOADED(name)
    if name == "Blizzard_AuctionHouseUI" then A.Apply() end
end

local function OnBrowseResults()
    if not wrapped then return end
    results = C_AuctionHouse.GetBrowseResults() or {}
    A.RefreshScale()   -- Pawn's visible scales may have changed since the last search
    A.Enqueue(results)
    ScheduleRefresh(0)
    C_Timer.After(0, RequestMore)
end
events.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = OnBrowseResults
events.AUCTION_HOUSE_BROWSE_RESULTS_ADDED = OnBrowseResults

function events.AUCTION_HOUSE_CLOSED()
    A.ResetEvaluation()
    wipe(results)
    wipe(filtered)
end

function events.PLAYER_EQUIPMENT_CHANGED()
    if not wrapped or #results == 0 then return end
    -- Give Pawn a moment to update its best-item data before re-rating.
    C_Timer.After(0.5, function()
        if not wrapped then return end
        A.ResetEvaluation()
        A.Enqueue(results)
        ScheduleRefresh(0)
    end)
end

function events.GET_ITEM_INFO_RECEIVED()
    A.WakeRetries()
end

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, ...)
    local handler = events[event]
    if handler then handler(...) end
end)
for event in pairs(events) do eventFrame:RegisterEvent(event) end
