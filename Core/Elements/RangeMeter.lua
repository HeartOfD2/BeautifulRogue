-- ---------------------------------------------------------------------------
-- Range meter: the game gives addons no distance to a unit, only yes/no
-- answers from range checks (items, interact distances, spells). Each check
-- marks one distance in yards -- a "step". The meter asks the steps around the
-- last result and reports the bracket the unit is in: [lo, hi] means "farther
-- than lo, within hi" (hi = nil: beyond lo). It never estimates a number in
-- between. The concept (steps, bracket, edge checks) follows GoodRange (MIT),
-- the item IDs come from RangeItems.lua; the code is this addon's own.
--
--   ns.RangeMeter.Steps(hostile)              ascending yards (shared, read-only)
--   ns.RangeMeter.Measure(unit, hostile, now) lo, hi, state
--                                             state: "ok" | "secret" | "none"
--   ns.RangeMeter.Forget(unit)                new target (nil: every unit)
--   ns.RangeMeter.Mode()                      "steps" | "secret" | "none"
--
-- "RANGE_STEPS_CHANGED" is fired after a rebuild that changed the steps.
-- Answers can be secret: they are never compared, the scan ends and the state
-- is "secret" (the display falls back on the band method).
-- ---------------------------------------------------------------------------
local _, ns = ...

local RangeMeter = {}
ns.RangeMeter = RangeMeter

local IsSecret = ns.IsSecret

local MELEE = 5            -- the melee step in yards
local MAX_STEP = 100       -- no attack or heal reaches farther than the longest item
local MAX_STEPS = 100
local MAX_SPELLS = 4       -- spell calls per step
-- interact distance index -> yards (the client's duel and follow distances)
local INTERACT = { [3] = 8, [4] = 28 }
local INTERACT_RACE = { Tauren = { [3] = 6, [4] = 25 }, Scourge = { [3] = 7, [4] = 27 } }
-- timing in seconds: edges are asked every call; the steps around the bracket
-- every WINDOW_EVERY, all steps every FULL_EVERY and on a new target; two scans
-- are never closer than SCAN_MIN
local WINDOW_EVERY, FULL_EVERY, SCAN_MIN = 0.2, 0.5, 0.05

local SECRET = {}          -- what a check returns for a secret answer

local built = false
local generation = 0       -- raised by every rebuild: trackers start over
local lists = { [true] = {}, [false] = {} }   -- steps (groups) for enemies / friends
local yards = { [true] = {}, [false] = {} }   -- the same as plain numbers (Steps)
local trackers = {}        -- per unit
local mode = "none"
local scanSecret = false   -- set by a scan that met a secret answer
local requested = {}       -- item IDs already asked for

-- ---------------------------------------------------------------------------
-- Single checks. Every API call runs under pcall; an error counts as no
-- answer. Result: true / false / nil (no answer) / SECRET.
-- ---------------------------------------------------------------------------
local function AskSpell(spell, unit)
    local fn = C_Spell and C_Spell.IsSpellInRange
    if not fn then return nil end
    local ok, r = pcall(fn, spell, unit)
    if not ok then return nil end
    if IsSecret(r) then return SECRET end
    if r == nil then return nil end
    return r == true or r == 1
end

local function AskList(list, unit)
    for i = 1, #list do
        local r = AskSpell(list[i], unit)
        if r ~= nil then return r end
    end
    return nil
end

local function AskItem(item, unit)
    local fn = C_Item and C_Item.IsItemInRange
    if not fn then return nil end
    local ok, r = pcall(fn, item, unit)
    if not ok then return nil end
    if IsSecret(r) then return SECRET end
    return r == true or r == 1   -- items answer "out" with false or nil
end

local function AskInteract(index, unit)
    if not CheckInteractDistance then return nil end
    local ok, r = pcall(CheckInteractDistance, unit, index)
    if not ok then return nil end
    if IsSecret(r) then return SECRET end
    return r and true or false
end

-- One step without the minimum-range and melee rules (item, interact distance,
-- spells of the step).
local function CheckPlain(g, unit, hostile, restricted)
    local item
    if hostile then item = g.harmItem else item = g.friendItem end
    if item and not restricted then
        local r = AskItem(item, unit)
        if r ~= nil then return r end
    end
    if g.interact and not restricted then
        local r = AskInteract(g.interact, unit)
        if r ~= nil then return r end
    end
    local spells
    if hostile then spells = g.harmSpells else spells = g.helpSpells end
    if spells then return AskList(spells, unit) end
    return nil
end

-- Is the unit within max yards? Asks the next steps above g until one answers
-- (a unit closer than a minimum-range spell's minimum is within the step just
-- above it).
local function Within(g, max, list, unit, hostile, restricted)
    local from = g.index + 1
    for i = from, math.min(#list, from + 2) do
        local o = list[i]
        if o.range > max then break end
        local r = CheckPlain(o, unit, hostile, restricted)
        if r ~= nil then return r end
    end
    return nil
end

-- true = within g.range yards, false = farther, nil = no answer, SECRET.
-- Order: minimum-range spells, melee spells (step 5), item, interact
-- distance, spells of the step; the first clear answer counts. In combat a
-- friendly unit leaves only spells (items and interact distances are
-- restricted then).
local function Check(g, tr, list, restricted)
    local unit, hostile = tr.unit, tr.hostile
    if hostile then
        local mins = g.minSpells
        if mins then
            for i = 1, #mins do
                local m = mins[i]
                local r = AskList(m.list, unit)
                if r == SECRET then return SECRET end
                if r == true then return false end   -- past the minimum: not within this step
                if r == false then
                    local w = Within(g, m.max, list, unit, hostile, restricted)
                    if w == SECRET then return SECRET end
                    if w ~= nil then return w end
                end
            end
        end
        if g.melee then
            local r = AskList(g.melee, unit)
            if r == SECRET then return SECRET end
            tr.melee = (r == true)
            if r ~= nil then return r end
        end
    end
    return CheckPlain(g, unit, hostile, restricted)
end

-- ---------------------------------------------------------------------------
-- Scanning
-- ---------------------------------------------------------------------------
-- Steps from..to ascending, up to the first one that says "in range".
-- lo: the largest step reported out below hi, hi: the smallest step reported in,
-- loI / hiI their indexes. A secret answer ends the scan (scanSecret).
local function Scan(tr, list, restricted, from, to)
    local res = tr.res
    local meleeIdx = list.meleeIdx
    local meleeIn = meleeIdx and from <= meleeIdx and to >= meleeIdx
    if meleeIn then tr.melee = false end
    local hi, hiI
    for i = from, to do
        local g = list[i]
        local r = Check(g, tr, list, restricted)
        if r == SECRET then
            scanSecret = true
            return
        end
        res[i] = r
        if r == true then
            hi, hiI = g.range, i
            break
        end
    end
    -- a melee spell that says "in range" decides: melee, whatever an item says
    if meleeIn and tr.melee then return 0, MELEE, nil, meleeIdx end
    local lo, loI = 0, nil
    for i = from, hiI or to do
        local y = list[i].range
        if res[i] == false and (not hi or y < hi) and y > lo then lo, loI = y, i end
    end
    return lo, hi, loI, hiI
end

-- the steps around the last bracket, or all of them
local function Rescan(tr, list, restricted, now)
    local n = #list
    local lo, hi, loI, hiI
    if now < tr.nextFull and (tr.loIdx or tr.hiIdx) then
        local from = math.max(1, (tr.loIdx or 1) - 1)
        local to = math.min(n, (tr.hiIdx or n) + 1)
        lo, hi, loI, hiI = Scan(tr, list, restricted, from, to)
        if scanSecret then return end
        -- the answer may lie outside the window
        local outside = (not hi and to < n) or (hiI == from and from > 1) or (not loI and from > 1)
        if not outside then return lo, hi, loI, hiI end
    end
    lo, hi, loI, hiI = Scan(tr, list, restricted, 1, n)
    if scanSecret then return end
    tr.nextFull = now + FULL_EVERY
    return lo, hi, loI, hiI
end

-- ---------------------------------------------------------------------------
-- Trackers: what is known about one unit
-- ---------------------------------------------------------------------------
local function ResetTracker(tr)
    tr.state = nil             -- "ok" | "none" | "secret", nil: not measured yet
    tr.loIdx, tr.hiIdx = nil, nil
    tr.lastLo, tr.lastHi = 0, nil
    tr.nextWindow, tr.nextFull, tr.lastScan = 0, 0, -100
    tr.melee = false
end

local function NewTracker(unit)
    local tr = { unit = unit, res = {}, gen = -1 }
    ResetTracker(tr)
    trackers[unit] = tr
    return tr
end

local function Done(tr, lo, hi, state)
    tr.state = state
    mode = state
    return lo, hi, state
end

-- a secret answer: no bracket; asked again after FULL_EVERY
local function GoSecret(tr, now)
    tr.loIdx, tr.hiIdx = nil, nil
    tr.lastLo, tr.lastHi = 0, nil
    tr.lastScan = now
    tr.nextFull = now + FULL_EVERY
    return Done(tr, 0, nil, "secret")
end

local function UnitPresent(unit)
    local ok, exists = pcall(UnitExists, unit)
    if not ok or IsSecret(exists) then return true end   -- cannot tell: measure
    return exists and true or false
end

-- ---------------------------------------------------------------------------
-- Interface
-- ---------------------------------------------------------------------------
function RangeMeter.Steps(hostile)
    if not built then RangeMeter.Build() end
    return yards[hostile and true or false]
end

-- One step on its own, asked with its range item only: true / false / nil (no such item) and "plain", or the
-- secret answer and "secret" (to be passed on, never compared).
function RangeMeter.AskItemStep(range, unit)
    if not built then RangeMeter.Build() end
    for _, g in ipairs(lists[true]) do
        if g.range == range and g.harmItem then
            local ok, r = pcall(C_Item.IsItemInRange, g.harmItem, unit)
            if not ok then return nil end
            if IsSecret(r) then return r, "secret" end
            return r == true or r == 1, "plain"
        end
    end
end

function RangeMeter.Mode()
    if mode == "ok" then return "steps" end
    return mode
end

function RangeMeter.Forget(unit)
    mode = "none"
    for u, tr in pairs(trackers) do
        if unit == nil or u == unit then ResetTracker(tr) end
    end
end

function RangeMeter.Measure(unit, hostile, now)
    if not built then RangeMeter.Build() end
    hostile = hostile and true or false
    local tr = trackers[unit] or NewTracker(unit)
    if tr.hostile ~= hostile or tr.gen ~= generation then
        ResetTracker(tr)
        tr.hostile, tr.gen = hostile, generation
    end
    local list = lists[hostile]
    if #list == 0 or not UnitPresent(unit) then return Done(tr, 0, nil, "none") end
    local restricted = ns.InCombat() and not hostile

    if tr.state == "ok" then
        -- the two edges of the last bracket: nothing changed, nothing to scan
        if now < tr.nextWindow then
            local same = true
            if tr.loIdx then
                local r = Check(list[tr.loIdx], tr, list, restricted)
                if r == SECRET then return GoSecret(tr, now) end
                same = (r == false)
            end
            if same and tr.hiIdx then
                local r = Check(list[tr.hiIdx], tr, list, restricted)
                if r == SECRET then return GoSecret(tr, now) end
                same = (r == true)
            end
            if same then return Done(tr, tr.lastLo, tr.lastHi, "ok") end
        end
    elseif tr.state and now < tr.nextFull then
        return Done(tr, 0, nil, tr.state)   -- no answer or secret: ask again later
    end
    if now - tr.lastScan < SCAN_MIN then
        return Done(tr, tr.lastLo, tr.lastHi, tr.state or "none")
    end

    tr.lastScan, tr.nextWindow = now, now + WINDOW_EVERY
    scanSecret = false
    local lo, hi, loI, hiI = Rescan(tr, list, restricted, now)
    if scanSecret then return GoSecret(tr, now) end
    tr.loIdx, tr.hiIdx = loI, hiI
    if not loI and not hiI then
        tr.lastLo, tr.lastHi = 0, nil
        return Done(tr, 0, nil, "none")
    end
    tr.lastLo, tr.lastHi = lo, hi
    return Done(tr, lo, hi, "ok")
end

-- ---------------------------------------------------------------------------
-- Building the steps
-- ---------------------------------------------------------------------------
local function ItemReady(id)
    return C_Item and C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(id) and true or false
end

-- the first item the client knows; the ones before it are asked for once
local function PickItem(ids)
    for _, id in ipairs(ids) do
        if ItemReady(id) then return id end
        if not requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
            requested[id] = true
            pcall(C_Item.RequestLoadItemDataByID, id)
        end
    end
end

-- the Era list first, the modern one as fallback, no ID twice
local function MergeItems(a, b)
    local out = {}
    for _, source in ipairs({ a, b }) do
        for range, ids in pairs(source or {}) do
            local list = out[range]
            if not list then
                list = {}
                out[range] = list
            end
            for _, id in ipairs(ids) do
                if not ns.IndexOf(list, id) then list[#list + 1] = id end
            end
        end
    end
    return out
end

local function Flag(fn, id)
    if not (C_Spell and C_Spell[fn]) then return nil end
    local ok, v = pcall(C_Spell[fn], id)
    if ok and not IsSecret(v) then return v and true or false end
    return nil
end

local function Add(list, value)
    if #list < MAX_SPELLS and not ns.IndexOf(list, value) then list[#list + 1] = value end
end

-- The melee spells of the class package (bands with yards = 0), as ID and as
-- name (the name resolves to the known rank).
local function MeleeCandidates()
    local out = {}
    for _, band in ipairs(ns.ClassPack().range or {}) do
        if band.yards == 0 then
            for _, id in ipairs(band.spells or {}) do
                local ranks = ns.KnownRanks(id)
                for _, rank in ipairs(ranks) do Add(out, rank) end
                local name = ranks[1] and ns.SpellName(id)
                if name then Add(out, name) end
            end
        end
    end
    return out
end

local function SameSteps(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i] ~= b[i] then return false end
    end
    return true
end

function RangeMeter.Build()
    built = true
    local groups = {}
    local function Group(range)
        local g = groups[range]
        if not g then
            g = { range = range }
            groups[range] = g
        end
        return g
    end

    -- (a) items the client knows
    local harm = MergeItems(ns.RangeItems and ns.RangeItems.eraHarm, ns.RangeItems and ns.RangeItems.modernHarm)
    local friend = MergeItems(ns.RangeItems and ns.RangeItems.eraFriend, ns.RangeItems and ns.RangeItems.modernFriend)
    for range, ids in pairs(harm) do
        local id = PickItem(ids)
        if id then Group(range).harmItem = id end
    end
    for range, ids in pairs(friend) do
        local id = PickItem(ids)
        if id then Group(range).friendItem = id end
    end

    -- (b) interact distances
    local _, race = UnitRace("player")
    for index, range in pairs(INTERACT_RACE[race] or INTERACT) do Group(range).interact = index end

    -- (c) spells of the spellbook: the range of the known rank
    if ns.ForEachSpellbookSpell and C_Spell and C_Spell.GetSpellInfo then
        ns.ForEachSpellbookSpell(function(id, _, passive)
            if passive then return end
            local ok, info = pcall(C_Spell.GetSpellInfo, id)
            if not ok or type(info) ~= "table" then return end
            local min, max = info.minRange or 0, info.maxRange or 0
            if IsSecret(min) or IsSecret(max) then return end
            if max > MAX_STEP then max = 0 end
            -- harmful spells ask about enemies, helpful ones about friends
            local harmful, helpful = Flag("IsSpellHarmful", id), Flag("IsSpellHelpful", id)
            local forEnemies = not (helpful and not harmful)
            local forFriends = not (harmful and not helpful)
            if max > 0 and min == 0 then
                local g = Group(max)
                if forEnemies then g.harmSpells = g.harmSpells or {}; Add(g.harmSpells, id) end
                if forFriends then g.helpSpells = g.helpSpells or {}; Add(g.helpSpells, id) end
            end
            -- a minimum range is a step of its own: in range = past the minimum
            if max > min and min > MELEE and forEnemies then
                local g = Group(min)
                g.minSpells = g.minSpells or {}
                if #g.minSpells < MAX_SPELLS then
                    g.minSpells[#g.minSpells + 1] = { list = { id }, max = max }
                end
            end
        end)
    end

    -- melee spells of the class package decide the step 5
    local melee = MeleeCandidates()
    if #melee > 0 then Group(MELEE).melee = melee end

    -- ascending lists per kind of target; steps without a source drop out
    local ranges = {}
    for range in pairs(groups) do ranges[#ranges + 1] = range end
    table.sort(ranges)
    local fresh = { [true] = {}, [false] = {} }
    local freshYards = { [true] = {}, [false] = {} }
    for _, range in ipairs(ranges) do
        local g = groups[range]
        for _, hostile in ipairs({ true, false }) do
            local ok
            if hostile then
                ok = g.harmItem or g.interact or g.harmSpells or g.minSpells or g.melee
            else
                ok = g.friendItem or g.interact or g.helpSpells
            end
            local list = fresh[hostile]
            if ok and #list < MAX_STEPS then
                list[#list + 1] = g
                freshYards[hostile][#freshYards[hostile] + 1] = range
            end
        end
    end
    -- g.index: the place in the list of enemies (the minimum-range rule only exists there)
    for i, g in ipairs(fresh[true]) do
        g.index = i
        if g.melee then fresh[true].meleeIdx = i end
    end

    local changed = generation == 0
        or not SameSteps(freshYards[true], yards[true]) or not SameSteps(freshYards[false], yards[false])
    lists, yards = fresh, freshYards
    generation = generation + 1
    mode = "none"
    if changed then ns.Fire("RANGE_STEPS_CHANGED") end
end

-- ---------------------------------------------------------------------------
-- Rebuild: at login and (at most once a second) when spells, gear or item data
-- change
-- ---------------------------------------------------------------------------
local pending, waited = false, 0
local timer = CreateFrame("Frame")   -- runs only while a rebuild waits
local function OnTimer(self, elapsed)
    waited = waited + elapsed
    if waited < 1 then return end
    self:SetScript("OnUpdate", nil)
    pending = false
    RangeMeter.Build()
end

local function RebuildSoon()
    if pending then return end
    pending, waited = true, 0
    timer:SetScript("OnUpdate", OnTimer)
end

ns.On("LOGIN", function() RangeMeter.Build() end)
ns.RegisterEvent("SPELLS_CHANGED", RebuildSoon)
ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", RebuildSoon)
-- only the items asked for here: browsing an auction house loads hundreds of others
ns.RegisterEvent("GET_ITEM_INFO_RECEIVED", function(_, id)
    if requested[id] then RebuildSoon() end
end)
-- a new target is measured from scratch; secret answers end with the fight
ns.RegisterEvent("PLAYER_TARGET_CHANGED", function() RangeMeter.Forget("target") end)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function() RangeMeter.Forget() end)
