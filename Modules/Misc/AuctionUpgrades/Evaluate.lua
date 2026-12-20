-- Shared file: the source is BeautifulAHUpgrades (Shared/Evaluate.lua); change it there and sync, never here.
-- Pawn adapter and evaluation worker: turns AH browse results (item keys) into Pawn upgrade percentages.
-- Shared engine (BeautifulAHUpgrades is the source; BeautifulRogue gets a copy through tools/sync_shared.py).
-- It talks to its host only through ns.AHU (Get, Set, IsActive, LOCALE, NAME), set up before this file.
-- All Pawn calls live here. Pawn already compares one-handed weapons against main and off hand,
-- main-hand-only weapons against the main hand, and skips 1H vs. 2H mismatches.
local _, ns = ...
local A = ns.AHU

local PENDING, DONE = 1, 2
local MAX_TRIES = 15
local RETRY_DELAY = 0.3
local BUDGET_MS = 4

local entries = {}   -- key -> { itemKey, state, pcts, tries, nextTry }
local queue = {}     -- keys still PENDING, in arrival order
local worker = CreateFrame("Frame")
local scanTip

-- Shared texts: own table instead of the host's L, so the hosts' locale checkers stay untouched.
function A.Text(key)
    local texts = A.TEXTS and A.TEXTS[A.LOCALE]
    return texts and texts[key] or key
end

function A.HasPawn()
    return type(PawnGetItemData) == "function" and type(PawnIsItemAnUpgrade) == "function"
end

-- Pawn keeps its initialized flag local; PawnIsReady() is its public accessor.
function A.PawnReady()
    return A.HasPawn() and type(PawnIsReady) == "function" and PawnIsReady() and true or false
end

function A.ItemKeyString(itemKey)
    return itemKey.itemID .. ":" .. (itemKey.itemLevel or 0) .. ":" .. (itemKey.itemSuffix or 0) .. ":"
        .. (itemKey.battlePetSpeciesID or 0)
end

-- Fallback when C_TooltipInfo.GetItemKey is missing: own hidden tooltip (Pawn only hooks GameTooltip).
local function LinkFromScanTooltip(itemKey)
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", A.NAME .. "ScanTooltip", UIParent, "GameTooltipTemplate")
    end
    if not scanTip.SetItemKey then return nil end
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:SetItemKey(itemKey.itemID, itemKey.itemLevel, itemKey.itemSuffix)
    local _, link = scanTip:GetItem()
    scanTip:Hide()
    return link
end

-- Returns a full item link (suffix bonus IDs included), false for "never an upgrade", nil for "try again".
local function LinkForItemKey(itemKey)
    if itemKey.battlePetSpeciesID and itemKey.battlePetSpeciesID ~= 0 then return false end
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(itemKey.itemID)
    if equipLoc == nil then return nil end
    if equipLoc == "" or equipLoc == "INVTYPE_NON_EQUIP_IGNORE" then return false end
    local link
    if C_TooltipInfo and C_TooltipInfo.GetItemKey then
        local data = C_TooltipInfo.GetItemKey(itemKey.itemID, itemKey.itemLevel, itemKey.itemSuffix)
        link = data and data.hyperlink
    else
        link = LinkFromScanTooltip(itemKey)
    end
    -- Recipes can return the crafted item's link; only accept the item we asked for.
    if link and C_Item.GetItemInfoInstant(link) ~= itemKey.itemID then link = nil end
    return link
end

-- ---------------------------------------------------------------- Pawn scales
-- Pawn rates an item for every scale that is visible in Pawn (its tooltip lines). The setting "scale" picks one
-- of them; "best" (default) takes the biggest upgrade of all visible scales.
local effectiveScale   -- nil = best of all visible scales

-- visible Pawn scales: { { name = "...", label = "..." }, ... } in Pawn's order (empty while Pawn is not ready)
function A.VisibleScales()
    local list = {}
    if not (A.PawnReady() and type(PawnGetAllScalesEx) == "function") then return list end
    local ok, scales = pcall(PawnGetAllScalesEx)
    if not ok or type(scales) ~= "table" then return list end
    for _, scale in ipairs(scales) do
        if scale.IsVisible and scale.Name then
            list[#list + 1] = { name = scale.Name, label = scale.LocalizedName or scale.Name }
        end
    end
    return list
end

-- the scale actually used: the chosen one while Pawn still shows it, else nil (best visible)
function A.RefreshScale()
    local chosen = A.Setting and A.Setting("scale") or "best"
    effectiveScale = nil
    if chosen == "best" then return end
    for _, scale in ipairs(A.VisibleScales()) do
        if scale.name == chosen then effectiveScale = chosen return end
    end
end

function A.EffectiveScale()
    return effectiveScale
end

function A.ScaleLabel(name)
    if not name or name == "best" then return A.Text("Best visible scale") end
    for _, scale in ipairs(A.VisibleScales()) do
        if scale.name == name then return scale.label end
    end
    return name
end

-- Returns "done", pcts ({ [scaleName] = fraction }, nil = no upgrade) or "retry".
local function Evaluate(itemKey)
    local link = LinkForItemKey(itemKey)
    if link == false then return "done", nil end
    if not link then
        C_Item.RequestLoadItemDataByID(itemKey.itemID)
        return "retry"
    end
    local name, _, _, _, minLevel = C_Item.GetItemInfo(link)
    if not name then
        C_Item.RequestLoadItemDataByID(itemKey.itemID)
        return "retry"
    end
    if minLevel and UnitLevel("player") < minLevel then return "done", nil end

    local ok, item = pcall(PawnGetItemData, link)
    if not ok or not item then return "done", nil end
    if not item.Link then return "retry" end -- Pawn has no stats yet

    local ok2, upgrades = pcall(PawnIsItemAnUpgrade, item)
    if not ok2 or type(upgrades) ~= "table" then return "done", nil end
    local pcts, any = {}, false
    for _, info in ipairs(upgrades) do
        local pct = info.PercentUpgrade
        if type(pct) == "number" and info.ScaleName then
            pcts[info.ScaleName] = pct
            any = true
        end
    end
    return "done", any and pcts or nil
end

local function Step()
    if not A.PawnReady() then return false end
    local start = debugprofilestop()
    local now = GetTime()
    local changed = false
    local i = 1
    while i <= #queue do
        if debugprofilestop() - start > BUDGET_MS then break end
        local key = queue[i]
        local entry = entries[key]
        if not entry or entry.state ~= PENDING then
            table.remove(queue, i)
        elseif entry.nextTry > now then
            i = i + 1
        else
            local result, pcts = Evaluate(entry.itemKey)
            if result == "retry" then
                entry.tries = entry.tries + 1
                if entry.tries >= MAX_TRIES then
                    entry.state, entry.pcts = DONE, nil
                    table.remove(queue, i)
                    changed = true
                else
                    entry.nextTry = now + RETRY_DELAY
                    i = i + 1
                end
            else
                entry.state, entry.pcts = DONE, pcts
                table.remove(queue, i)
                changed = true
            end
        end
    end
    return changed
end

worker:SetScript("OnUpdate", function(self)
    local changed = Step()
    if #queue == 0 then self:Hide() end
    if (changed or #queue == 0) and A.OnEvaluated then A.OnEvaluated() end
end)
worker:Hide()

-- Queue every item key that is not known yet; returns true if work was added.
function A.Enqueue(results)
    local added = false
    for _, result in ipairs(results) do
        local key = A.ItemKeyString(result.itemKey)
        if not entries[key] then
            entries[key] = { itemKey = result.itemKey, state = PENDING, tries = 0, nextTry = 0 }
            queue[#queue + 1] = key
            added = true
        end
    end
    if #queue > 0 then worker:Show() end
    return added
end

-- Upgrade fraction for a browse result under the scale in use: number (upgrade), false (checked, no upgrade),
-- nil (not checked yet). Switching the scale needs no new rating: every visible scale's percent is kept.
function A.GetUpgrade(result)
    local entry = entries[A.ItemKeyString(result.itemKey)]
    if not entry or entry.state ~= DONE then return nil end
    local pcts = entry.pcts
    if not pcts then return false end
    if effectiveScale then return pcts[effectiveScale] or false end
    local best
    for _, pct in pairs(pcts) do
        if not best or pct > best then best = pct end
    end
    return best or false
end

function A.IsBigUpgrade(pct)
    return pct >= (PawnBigUpgradeThreshold or 100)
end

function A.IsBusy()
    return #queue > 0
end

-- Forget everything (equipment changed, AH closed, switched off); the caller re-queues current results.
function A.ResetEvaluation()
    wipe(entries)
    wipe(queue)
    worker:Hide()
end

function A.WakeRetries()
    for _, key in ipairs(queue) do
        local entry = entries[key]
        if entry then entry.nextTry = 0 end
    end
end
