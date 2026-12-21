-- ---------------------------------------------------------------------------
-- Range to the target (the game gives addons no exact distance to enemies).
--
-- Look "ruler" (default): the measured bracket ("10-15 m") on a ruler of
-- cells, tinted by zone (RangeMeter measures, RangeZones names the zones,
-- RangeRuler draws). Look "bands": each class band asks whether one of its
-- spells is in range; every band has an opaque layer, nearest on top, shown
-- only while its check says "in range" -- so the visible layer is the nearest
-- band. Answers can be secret in combat: those are only passed to
-- SetAlphaFromBoolean. The ruler look falls back to exactly that method (with
-- ruler pictures on the layers) while the meter says "secret", and the band
-- look is also used when the meter is not loaded.
--
-- The part can hide itself (alpha 0, its place in the stack stays) by
-- combat, kind of target and range, see range.show in the saved settings;
-- while the layout is edited it is always there.
-- ---------------------------------------------------------------------------
local _, ns = ...
local L, T, HEX = ns.L, ns.T, ns.HEX
local HUD = ns.HUD

local BAND_COLORS = { { 0.22, 0.80, 0.45 }, { 1.00, 0.80, 0.22 }, { 1.00, 0.58, 0.22 }, { 1.00, 0.45, 0.30 } }
local SAMPLE_LO, SAMPLE_HI = 10, 15   -- the example the part shows while edited without a target
local NO_STEPS = {}

local range = HUD:Register({
    key = "range", order = 40, height = 16,
    label = L["Range display"],
    style = { height = 16, textSize = 11, look = "ruler" },
    Build = function(self, parent)
        local r = CreateFrame("Frame", nil, parent)
        ns.Skin(r, T.hudTrack, T.hudLine)
        HUD:AddEdge(r, "range")
        r.base = ns.HudText(r, 11)
        r.base:SetPoint("CENTER", 0, 0)
        self.region = r
        self.layers = {}      -- band look: one layer per band
        self.sl = {}          -- ruler look, secret fallback: one layer per band, each with a ruler picture
        self.elapsed = 0
        self.mode = "—"
        if ns.RangeRuler then
            self.ruler = ns.RangeRuler.New(r)
            self.ruler.frame:Hide()
        end
    end,
})

function range:Bands()
    return ns.ClassPack().range or {}
end

-- the look in use: the saved choice, but "bands" when the pieces of the ruler are not there
function range:Look()
    local want = HUD:Get("range", "look")
    if want == "bands" or not (ns.RangeMeter and ns.RangeZones and ns.RangeRuler and self.ruler) then return "bands" end
    return "ruler"
end

local function OwnColor()
    local own = HUD:Get("range", "textColor")   -- nil: the zone's or band's own color
    if type(own) ~= "table" then return nil end
    return own
end

function range:ApplyStyle()
    self:SyncLook()
    local size = HUD:Get("range", "textSize") or 11
    ns.ApplyFont(self.region.base, size, "")
    local own = OwnColor()
    local base = own or T.hudText
    self.region.base:SetTextColor(base[1], base[2], base[3], base[4] or 1)
    for _, l in ipairs(self.layers) do
        ns.ApplyFont(l.text, size, "")
        local c = own or l.bandColor
        if c then l.text:SetTextColor(c[1], c[2], c[3], own and own[4] or 1) end
    end
    if self.look == "ruler" then
        self.ruler:SetTextStyle(size, own)
        self:RebuildSecret()
        self:RebuildRuler(self.layoutFor ~= false)
        self.layoutDirty = false
    end
end

function range:IsRelevant() return #self:Bands() > 0 end

function range:IsAvailable()
    if #self:Bands() > 0 then return true end
    return false, L["no range checks for this class yet"]
end

-- the look or the unit label changed: switch what is shown (the caller rebuilds)
function range:SyncLook(force)
    local look = self:Look()
    local unit = ns.RangeRuler and ns.RangeRuler.UnitLabel() or nil
    if not force and look == self.look and unit == self.unit then return false end
    self.look, self.unit = look, unit
    self.baseText = nil
    self.layoutDirty, self.repaint = true, true
    self:BuildLayers()
    if self.ruler then self.ruler.frame:SetShown(look == "ruler") end
    self.region.base:SetShown(look == "bands")
    if look == "bands" then
        for _, l in ipairs(self.sl) do l:Hide() end
    end
    return true
end

local function BandLabel(band)
    if band.yards == 0 then return L["MELEE"] end
    return L["WITHIN %d YD"]:format(band.yards)
end

-- one opaque layer per band; bands come from the class, so build at login
function range:BuildLayers()
    local bands = self:Bands()
    local show = self.look ~= "ruler"
    for i, band in ipairs(bands) do
        local l = self.layers[i]
        if not l then
            l = CreateFrame("Frame", nil, self.region)
            l:SetAllPoints()
            l.bg = l:CreateTexture(nil, "BACKGROUND", nil, -7)
            l.bg:SetAllPoints()
            l.bg:SetColorTexture(0.075, 0.08, 0.095, 1)
            l.tint = l:CreateTexture(nil, "BACKGROUND", nil, -6)
            l.tint:SetAllPoints()
            l.edge = l:CreateTexture(nil, "ARTWORK")
            l.edge:SetPoint("TOPLEFT")
            l.edge:SetPoint("BOTTOMLEFT")
            l.edge:SetWidth(3)
            l.text = ns.HudText(l, 11)
            l.text:SetPoint("CENTER", 0, 0)
            self.layers[i] = l
        end
        -- bands run far -> near: nearer ones sit higher and get the greener color
        l:SetFrameLevel(self.region:GetFrameLevel() + i)
        local c = BAND_COLORS[#bands - i + 1] or BAND_COLORS[#BAND_COLORS]
        l.tint:SetColorTexture(c[1], c[2], c[3], 0.16)
        l.edge:SetColorTexture(c[1], c[2], c[3], 1)
        l.bandColor = c
        local own = HUD:Get("range", "textColor")
        if type(own) == "table" then c = own end
        l.text:SetTextColor(c[1], c[2], c[3])
        l.text:SetText(BandLabel(band))
        l:SetAlpha(0)
        l:SetShown(show)
    end
    for i = #bands + 1, #self.layers do self.layers[i]:Hide() end
end

-- the distance a band stands for (the melee band 0 reaches 5 yd)
local function BandYards(band)
    if band.yards == 0 then return ns.RangeZones and ns.RangeZones.MELEE or 5 end
    return band.yards
end

-- ---------------------------------------------------------------------------
-- Ruler look: the cells, and the layers of the secret fallback
-- ---------------------------------------------------------------------------
function range:RebuildRuler(hostile)
    local ruler = self.ruler
    if not ruler then return end
    hostile = hostile ~= false
    local model = ns.RangeZones.Get(hostile)
    ruler:Configure(HUD.WIDTH, HUD:Height(self), ns.RangeMeter.Steps(hostile) or NO_STEPS, model.reach)
    ruler:SetZones(model)
    self.layoutFor, self.zonesVersion = hostile, ns.RangeZones.version
    self.repaint = true
end

-- every band of the class gets a layer showing the ruler with its own stretch and "≤ N m"; built from what is
-- known, never from an answer (answers may be secret)
function range:RebuildSecret()
    if self.look ~= "ruler" then return end
    local bands = self:Bands()
    local height, size, own = HUD:Height(self), HUD:Get("range", "textSize") or 11, OwnColor()
    local steps = ns.RangeMeter.Steps(true) or NO_STEPS
    local model = ns.RangeZones.Get(true)
    for i, band in ipairs(bands) do
        local l = self.sl[i]
        if not l then
            l = CreateFrame("Frame", nil, self.region)
            l:SetAllPoints()
            l:SetFrameLevel(self.region:GetFrameLevel() + 10 + i)   -- before the ruler is made: it takes the level from here
            l.ruler = ns.RangeRuler.New(l, true)
            l:SetAlpha(0)
            self.sl[i] = l
        end
        local upper = BandYards(band)
        local nearer = bands[i + 1]
        local lower = nearer and BandYards(nearer) or 0
        local r = l.ruler
        r:SetTextStyle(size, own)
        r:Configure(HUD.WIDTH, height, steps, model.reach)
        r:ShowSection(lower, upper)
        r:SetReadout(ns.RangeRuler.Within(upper), T.hudText, true)
        l:Show()
    end
    for i = #bands + 1, #self.sl do self.sl[i]:Hide() end
    -- dark until the next update asks the bands again: a layer left lit would cover the ruler
    for _, l in ipairs(self.sl) do l:SetAlpha(0) end
    self.secretShown = false
end

-- ---------------------------------------------------------------------------
-- Asking a band
-- ---------------------------------------------------------------------------
-- what a band asks with: every learned rank of each spell as ID, then its localized name
-- (that resolves to the known rank). Rebuilt when the spellbook changes.
local candidates = {}
local function Candidates(band)
    local list = candidates[band]
    if list then return list end
    list = {}
    for _, id in ipairs(band.spells) do
        local ranks = ns.KnownRanks(id)
        for _, rank in ipairs(ranks) do list[#list + 1] = rank end
        local name = ranks[1] and ns.SpellName(id)
        if name then list[#list + 1] = name end
    end
    candidates[band] = list
    return list
end
ns.RegisterEvent("SPELLS_CHANGED", function() wipe(candidates) end)

-- a band's answer: value + "plain" | "secret", or nil when nothing can tell
local function Ask(band)
    if C_Spell and C_Spell.IsSpellInRange then
        for _, spell in ipairs(Candidates(band)) do
            local ok, r = pcall(C_Spell.IsSpellInRange, spell, "target")
            if ok then
                if ns.IsSecret(r) then return r, "secret" end
                if r ~= nil then return (r == true or r == 1), "plain" end
            end
        end
    end
    -- no melee spell answers: the 5 yd range item does (also in combat, enemies only)
    if band.yards == 0 and ns.RangeMeter and UnitCanAttack then
        local ok, enemy = pcall(UnitCanAttack, "player", "target")
        if ok and not ns.IsSecret(enemy) and enemy then
            local r, kind = ns.RangeMeter.AskItemStep(BandYards(band), "target")
            if kind then return r, kind end
        end
    end
    -- interact distances are restricted on enemies in combat: out of combat only
    if band.interact and CheckInteractDistance and not ns.InCombat() then
        local ok, r = pcall(CheckInteractDistance, "target", band.interact)
        if ok then
            if ns.IsSecret(r) then return r, "secret" end
            if r ~= nil then return r and true or false, "plain" end
        end
    end
end

-- is the target an enemy, is it dead? Plain answers only; a secret one counts as "enemy, alive".
local function TargetFacts()
    local hostile, dead = true, false
    if UnitCanAttack then
        local ok, v = pcall(UnitCanAttack, "player", "target")
        if ok and not ns.IsSecret(v) then hostile = v and true or false end
    end
    if UnitIsDead then
        local ok, v = pcall(UnitIsDead, "target")
        if ok and not ns.IsSecret(v) then dead = v and true or false end
    end
    return hostile, dead
end

-- ---------------------------------------------------------------------------
-- Visibility: alpha 0 hides the part, its place in the stack stays
-- ---------------------------------------------------------------------------
function range:IsEditing()
    return (HUD.preview or not HUD:IsLocked()) and true or false
end

-- hasTarget, hostile: about the target; ranged: "ok" when the range answers are plain and trustworthy;
-- inR / outR: every stretch the bracket touches is in / out of range
function range:ApplyVisibility(hasTarget, hostile, ranged, inR, outR)
    local hide = false
    if not self:IsEditing() then
        local rs = ns.Char().range
        local show = rs and rs.show
        if show then
            if UnitAffectingCombat("player") then
                hide = show.combat == false
            else
                hide = show.outOfCombat == false
            end
            if not hide and hasTarget then
                if hostile then hide = show.enemies == false else hide = show.friends == false end
            end
            if not hide and ranged then
                if inR and show.inRange == false then hide = true
                elseif outR and show.outRange == false then hide = true end
            end
        end
    end
    if hide ~= self.hidden then
        self.hidden = hide
        self.region:SetAlpha(hide and 0 or 1)
    end
end

-- ---------------------------------------------------------------------------
-- Update
-- ---------------------------------------------------------------------------
function range:Update()
    self:SyncLook()
    if self.look == "ruler" then return self:UpdateRuler() end
    return self:UpdateBands()
end

-- the band look, as it was before the ruler
function range:UpdateBands()
    if not UnitExists("target") then
        self.mode = L["no target"]
        self:SetBase(ns.Colorize(HEX.hudMuted, L["NO TARGET"]))
        for _, l in ipairs(self.layers) do l:SetAlpha(0) end
        self:ApplyVisibility(false, true, false, false, false)
        return
    end
    local farthest, mode, anyTrue, anySecret
    for i, band in ipairs(self:Bands()) do
        local layer = self.layers[i]
        local answer, kind = Ask(band)
        if kind == "secret" then
            mode = L["secret values"]
            anySecret = true
            if not (layer.SetAlphaFromBoolean and pcall(layer.SetAlphaFromBoolean, layer, answer, 1, 0)) then
                layer:SetAlpha(0)
                mode = L["secret values, but SetAlphaFromBoolean is missing"]
            end
        elseif kind == "plain" then
            mode = mode or L["plain values"]
            layer:SetAlpha(answer and 1 or 0)
            if answer then anyTrue = true end
        else
            layer:SetAlpha(0)
        end
        if kind and not farthest then farthest = { band = band, first = (i == 1) } end
    end
    self.mode = mode or L["no range data for this target"]
    local text
    if not farthest then
        text = ns.Colorize(HEX.hudMuted, "—")
    elseif farthest.first and farthest.band.yards > 0 then
        text = ns.Colorize(HEX.hudAlert, L["OUT OF RANGE"])
    elseif farthest.band.yards > 0 then
        text = ns.Colorize(HEX.hudAlert, L["BEYOND %d YD"]:format(farthest.band.yards))
    else
        text = ns.Colorize(HEX.hudAlert, L["BEYOND MELEE"])
    end
    self:SetBase(text)
    -- the two range switches need plain answers: in range = a band says yes, out = bands answer and none says yes
    local plain = farthest and not anySecret
    local hostile = TargetFacts()
    self:ApplyVisibility(true, hostile, plain, plain and anyTrue or false, plain and not anyTrue or false)
end

-- the text under the layers, only touched when it changes
function range:SetBase(text)
    if text == self.baseText then return end
    self.baseText = text
    self.region.base:SetText(text)
end

-- the ruler look
function range:UpdateRuler()
    local Zones = ns.RangeZones
    local editing = self:IsEditing()
    local hasTarget = UnitExists("target") and true or false
    self.hasTarget = hasTarget
    local state, lo, hi, hostile, dead = "idle", nil, nil, true, false
    if hasTarget then
        hostile, dead = TargetFacts()
        local ok, l, h, st = pcall(ns.RangeMeter.Measure, "target", hostile, GetTime())
        if ok and st == "ok" and type(l) == "number" then
            state, lo, hi = "ok", l, h
        elseif ok and st == "secret" then
            state = "secret"
        else
            state = "none"
        end
    elseif editing then
        state, lo, hi = "ok", SAMPLE_LO, SAMPLE_HI
    end
    if self.layoutDirty or Zones.version ~= self.zonesVersion then
        self.layoutDirty = false
        self:RebuildSecret()
        self:RebuildRuler(hostile)
    elseif hostile ~= self.layoutFor then
        self:RebuildRuler(hostile)
    end
    if self.repaint or state ~= self.pState or lo ~= self.pLo or hi ~= self.pHi or dead ~= self.pDead
        or hostile ~= self.pHostile or self.secretOk ~= self.pSecretOk then
        self.repaint = false
        self.pState, self.pLo, self.pHi, self.pDead, self.pHostile, self.pSecretOk = state, lo, hi, dead, hostile, self.secretOk
        self:PaintRuler(state, lo, hi, hostile, dead)
    end
    if state == "secret" then
        self:UpdateSecretLayers()
    elseif self.secretShown then
        self.secretShown = false
        for _, l in ipairs(self.sl) do l:SetAlpha(0) end
        self.secretOk = nil
    end
    self:ApplyVisibility(hasTarget, hostile, state == "ok" and hasTarget, self.inR, self.outR)
end

function range:PaintRuler(state, lo, hi, hostile, dead)
    local ruler, Ruler = self.ruler, ns.RangeRuler
    self.inR, self.outR = false, false
    if state == "ok" then
        local kind, dormant, allIn, allOut = ns.RangeZones.Classify(ns.RangeZones.Get(hostile), lo, hi)
        local neutral = dead or kind == "neutral"
        self.inR, self.outR = allIn, allOut
        ruler:ShowBracket(lo, hi, kind == "mixed", neutral)
        ruler:SetReadout(Ruler.Format(lo, hi), Ruler.TextColor(kind, dormant, neutral, dead), false)
        self.mode = L["measured in steps"]
    elseif state == "secret" then
        -- the layers on top say it; the ruler below only carries "> N m" for the case no band says yes
        local bands = self:Bands()
        local far = bands[1]
        ruler:ShowIdle(true)
        if self.secretOk == false or not far then
            ruler:SetReadout("—", T.hudMuted, false)
            self.mode = L["secret values, but SetAlphaFromBoolean is missing"]
        else
            ruler:SetReadout(Ruler.Beyond(BandYards(far)), T.hudMuted, true)
            self.mode = L["secret values, bands"]
        end
    elseif state == "none" then
        ruler:ShowIdle(false)
        ruler:SetReadout("?", T.hudMuted, false)
        self.mode = L["no range data for this target"]
    else
        ruler:ShowIdle(false)
        ruler:SetReadout("—", T.hudMuted, false)
        self.mode = L["no target"]
    end
end

-- secret answers: every layer shows only while its band says "in range"; nothing is compared
function range:UpdateSecretLayers()
    self.secretShown = true
    local ok = true
    for i, band in ipairs(self:Bands()) do
        local layer = self.sl[i]
        if layer then
            local answer, kind = Ask(band)
            if kind == "secret" then
                if not (layer.SetAlphaFromBoolean and pcall(layer.SetAlphaFromBoolean, layer, answer, 1, 0)) then
                    layer:SetAlpha(0)
                    ok = false
                end
            elseif kind == "plain" then
                layer:SetAlpha(answer and 1 or 0)
            else
                layer:SetAlpha(0)
            end
        end
    end
    self.secretOk = ok
end

function range:OnUpdate(elapsed)
    if self.look == "ruler" and (self.hasTarget or self:IsEditing()) then ns.RangeZones.Tick(elapsed) end
    self.elapsed = self.elapsed + elapsed
    if self.elapsed >= (ns.Char().range.interval or 0.05) then
        self.elapsed = 0
        self:Update()
    end
end

function range:Refresh()
    self:SyncLook(true)
    self:ApplyStyle()
    if self:IsAvailable() then self:Update() end
end

ns.RANGE_RATES = { { 0.05, "20/s" }, { 0.1, "10/s" }, { 0.2, "5/s" }, { 0.5, "2/s" }, { 1, "1/s" } }

-- ---------------------------------------------------------------------------
-- Reactions: a new target starts over; the rest repaints at once
-- ---------------------------------------------------------------------------
local function UpdateNow()
    if range.shown then range:Update() end
end

ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
    if ns.RangeMeter and ns.RangeMeter.Forget then ns.RangeMeter.Forget("target") end
    range.repaint = true
    UpdateNow()
end)
ns.RegisterEvent("PLAYER_REGEN_DISABLED", UpdateNow)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", UpdateNow)
ns.On("HUD_PREVIEW_CHANGED", UpdateNow)
ns.On("HUD_SETTINGS_CHANGED", UpdateNow)
ns.On("RANGE_STEPS_CHANGED", function() range.layoutDirty = true end)
