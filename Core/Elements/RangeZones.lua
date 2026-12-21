-- ---------------------------------------------------------------------------
-- Range zones: where the character can hit or help from, right now. The
-- class pack (Classes/<Class>.lua) lists range bands; this file turns them
-- into zones along the distance axis, for an enemy and for a friendly target:
--
--   primary   the working range of the class (rogue: melee 0-5 yd)
--   secondary another range that only counts while it is usable right now
--             (rogue: Throw / Shoot 8-30 yd; needs the weapon, no cooldown)
--   gap       between zones (rogue: 5-8 yd, nothing reaches)
--   far       beyond the last zone
--
-- A secondary zone that cannot be used right now stays in place but is
-- "dormant": drawn quietly, and it does not count as in range. Limits come
-- from the client (minRange / maxRange of the rank the character knows), the
-- pack's numbers are only the fallback. Nothing here reads a unit: spell
-- usability and cooldown only, so there are no secret values to avoid.
--
--   ns.RangeZones.Get(hostile)                 --> model (shared, read-only)
--   ns.RangeZones.Classify(model, lo, hi)      --> kind, dormant, allIn, allOut
--   ns.RangeZones.KindAt(model, a, b)          --> kind, dormant   (a cell a..b)
--   ns.RangeZones.Tick(elapsed)                -- while a target is there: re-evaluates now and then
--   ns.RangeZones.version                      -- grows whenever a model changed
--   message "RANGE_ZONES_CHANGED"
-- ---------------------------------------------------------------------------
local _, ns = ...

local Zones = { version = 0, MELEE = 5 }
ns.RangeZones = Zones

local HUGE = math.huge
local HELP_REACH = 40     -- yards: friendly spells when the client reports no range
local RECHECK = 0.5       -- seconds: usability is re-read at least this often
local MIN_GAP = 0.1       -- seconds: events never make it re-read faster than this
local GCD_MAX = 1.5       -- a cooldown longer than this is a real one

-- a model: parallel arrays, one entry per zone segment, ascending; the last one always runs to infinity
local function NewModel()
    return { n = 0, lo = {}, hi = {}, kind = {}, dormant = {}, reach = 0, none = true }
end
local models = { hostile = NewModel(), friendly = NewModel() }
local sources = { hostile = {}, friendly = {} }

local structDirty, usableDirty, since = true, false, 0
local edges = {}

local function Plain(v) return v ~= nil and not ns.IsSecret(v) end

-- ---------------------------------------------------------------------------
-- What the client says about one spell
-- ---------------------------------------------------------------------------
local function KnownIds(list)
    local out = {}
    for _, id in ipairs(list or {}) do
        for _, rank in ipairs(ns.KnownRanks(id)) do out[#out + 1] = rank end
    end
    return out
end

-- minimum and maximum range of the rank the character knows (by name first: that resolves to the known rank)
local function ClientRange(id)
    if not (C_Spell and C_Spell.GetSpellInfo) then return nil end
    local info
    local name = ns.SpellName(id)
    if name then
        local ok, r = pcall(C_Spell.GetSpellInfo, name)
        if ok and type(r) == "table" then info = r end
    end
    if not info then
        local ok, r = pcall(C_Spell.GetSpellInfo, id)
        if ok and type(r) == "table" then info = r end
    end
    if not info then return nil end
    local lo, hi = info.minRange, info.maxRange
    if not (Plain(lo) and type(lo) == "number") then lo = nil end
    if not (Plain(hi) and type(hi) == "number") then hi = nil end
    return lo, hi
end

-- the zone a spell covers: the client's numbers, else the band's
local function SpellSpan(id, fallbackLo, fallbackHi)
    local lo, hi = ClientRange(id)
    if not (lo and lo > 0) then lo = fallbackLo or 0 end
    if not (hi and hi > 0) then hi = fallbackHi end
    if hi <= lo then lo = 0 end
    return lo, hi
end

-- (equipped, usable): "equipped" = known and the weapon / form is right (usable, or only short of resource);
-- "usable" = could be used this very moment (resource there, no cooldown of its own).
-- A secret or missing answer counts as yes: the zone must not vanish in combat.
local function SpellState(id)
    local usable, noPower = true, false
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, u, np = pcall(C_Spell.IsSpellUsable, id)
        if ok then
            if Plain(u) then usable = u and true or false end
            if Plain(np) then noPower = np and true or false end
        end
    end
    local ready = true
    if usable and C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, id)
        if ok and type(info) == "table" then
            local active, gcd, duration = info.isActive, info.isOnGCD, info.duration
            if not ns.IsSecret(active) and not ns.IsSecret(gcd) then
                if active == nil then
                    if Plain(duration) and type(duration) == "number" and duration > GCD_MAX then ready = false end
                elseif active == true and gcd ~= true then
                    ready = false
                end
            end
        end
    end
    return (usable or noPower), (usable and ready)
end

-- ---------------------------------------------------------------------------
-- Sources: the spans the pack gives, one per spell (ranges differ per spell)
-- ---------------------------------------------------------------------------
local function Add(list, role, lo, hi, ids)
    list[#list + 1] = { role = role, lo = lo, hi = hi, ids = ids, equipped = true, usable = true }
end

local function HostileSources(pack)
    local list = sources.hostile
    wipe(list)
    local bands = pack.range or {}
    local primary = pack.primary
    if not primary then
        primary = "ranged"
        for _, band in ipairs(bands) do
            if band.yards == 0 then primary = "melee" break end
        end
    end
    for _, band in ipairs(bands) do
        local ids = KnownIds(band.spells)
        if band.yards == 0 then
            -- the melee zone: always there for a melee class, otherwise only with a known melee spell
            local role = primary == "melee" and "primary" or "secondary"
            if role == "primary" or #ids > 0 then Add(list, role, 0, Zones.MELEE, ids) end
        else
            local role = band.secondary and "secondary" or (primary == "ranged" and "primary") or nil
            if role then
                for _, id in ipairs(ids) do
                    local lo, hi = SpellSpan(id, band.min, band.yards)
                    Add(list, role, lo, hi, { id })
                end
            end
        end
    end
end

local function FriendlySources(pack)
    local list = sources.friendly
    wipe(list)
    for _, id in ipairs(KnownIds(pack.help)) do
        local lo, hi = SpellSpan(id, 0, HELP_REACH)
        Add(list, "primary", lo, hi, { id })
    end
end

-- re-reads equipped / usable of every secondary source; true when something changed
local function Evaluate(list)
    local changed = false
    for _, s in ipairs(list) do
        if s.role ~= "primary" then
            local eq, use = false, false
            for _, id in ipairs(s.ids) do
                local e, u = SpellState(id)
                eq = eq or e
                use = use or u
            end
            if eq ~= s.equipped or use ~= s.usable then
                s.equipped, s.usable = eq, use
                changed = true
            end
        end
    end
    return changed
end

-- ---------------------------------------------------------------------------
-- Segments: cut the axis at every edge, name each stretch
-- ---------------------------------------------------------------------------
local function Segments(model, list)
    wipe(edges)
    edges[1] = 0
    local maxAll, reach = 0, 0
    for _, s in ipairs(list) do
        edges[#edges + 1] = s.lo
        edges[#edges + 1] = s.hi
        if s.hi > maxAll then maxAll = s.hi end
        if s.equipped and s.hi > reach then reach = s.hi end
    end
    table.sort(edges)
    local n = 0
    local function Push(a, b, kind, dormant)
        if n > 0 and model.kind[n] == kind and model.dormant[n] == dormant and model.hi[n] == a then
            model.hi[n] = b
            return
        end
        n = n + 1
        model.lo[n], model.hi[n], model.kind[n], model.dormant[n] = a, b, kind, dormant
    end
    for i = 2, #edges do
        local a, b = edges[i - 1], edges[i]
        if b > a then
            local mid = (a + b) / 2
            local prim, sec, secUsable = false, false, false
            for _, s in ipairs(list) do
                if s.lo < mid and mid < s.hi then
                    if s.role == "primary" then
                        prim = true
                    else
                        sec = true
                        if s.usable then secUsable = true end
                    end
                end
            end
            if prim then Push(a, b, "primary", false)
            elseif sec then Push(a, b, "secondary", not secUsable)
            else Push(a, b, "gap", false) end
        end
    end
    if maxAll < HUGE then Push(maxAll, HUGE, "far", false) end
    for i = n + 1, #model.lo do
        model.lo[i], model.hi[i], model.kind[i], model.dormant[i] = nil, nil, nil, nil
    end
    model.n, model.reach, model.none = n, reach, #list == 0
end

local function Publish()
    Zones.version = Zones.version + 1
    ns.Fire("RANGE_ZONES_CHANGED")
end

local function Structure()
    structDirty, usableDirty, since = false, false, 0
    local pack = ns.ClassPack()
    HostileSources(pack)
    FriendlySources(pack)
    Evaluate(sources.hostile)
    Segments(models.hostile, sources.hostile)
    Segments(models.friendly, sources.friendly)
    Publish()
end

-- ---------------------------------------------------------------------------
-- Interface
-- ---------------------------------------------------------------------------
function Zones.Get(hostile)
    if structDirty then Structure() end
    return hostile == false and models.friendly or models.hostile
end

-- the zone a bracket [lo, hi] lies in (hi nil = beyond lo): "primary" | "secondary" | "gap" | "far", or "mixed" when
-- it spans several, or "neutral" when the model has no zones (a friendly target without healing spells).
-- allIn: every stretch it touches is in range (primary, or secondary and usable); allOut: none is.
function Zones.Classify(model, lo, hi)
    if model.none then return "neutral", false, false, false end
    local top = hi or HUGE
    local count, allIn, allOut, kind, dormant = 0, true, true, nil, false
    for i = 1, model.n do
        if model.hi[i] > lo and model.lo[i] < top then
            count = count + 1
            local k, d = model.kind[i], model.dormant[i]
            if k == "primary" or (k == "secondary" and not d) then allOut = false else allIn = false end
            if count == 1 then kind, dormant = k, d end
        end
    end
    if count == 0 then return "far", false, false, true end
    if count > 1 then return "mixed", false, allIn, allOut end
    return kind, dormant, allIn, allOut
end

-- the zone of a ruler cell a..b (its middle decides; b = infinity for the last cell)
function Zones.KindAt(model, a, b)
    local mid = (b == HUGE) and (a + 1) or (a + b) / 2
    for i = 1, model.n do
        if mid >= model.lo[i] and mid < model.hi[i] then return model.kind[i], model.dormant[i] end
    end
    return "far", false
end

-- called by the range display on every frame while it has a target (or is being edited)
function Zones.Tick(elapsed)
    since = since + elapsed
    if structDirty then
        Structure()
    elseif (usableDirty and since >= MIN_GAP) or since >= RECHECK then
        since, usableDirty = 0, false
        if Evaluate(sources.hostile) then
            Segments(models.hostile, sources.hostile)
            Publish()
        end
    end
end

local function MarkStructure() structDirty = true end
local function MarkUsable() usableDirty = true end

ns.RegisterEvent("SPELLS_CHANGED", MarkStructure)
ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", MarkUsable)
ns.RegisterEvent("SPELL_UPDATE_USABLE", MarkUsable)
ns.RegisterEvent("SPELL_UPDATE_COOLDOWN", MarkUsable)
ns.On("LOGIN", MarkStructure)
ns.On("SETTINGS_RESET", MarkStructure)
