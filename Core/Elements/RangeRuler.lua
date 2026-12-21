-- ---------------------------------------------------------------------------
-- The range ruler: a row of equally wide cells, one per measurable bracket
-- (from step to step), 1 px joints like the combo point bars. Each cell is
-- tinted with the colour of its zone, quietly; the cell the target stands in
-- lights up with a bright lower edge (a hint without colour). A readout on
-- the right says the bracket in the zone's colour. Nothing slides and nothing
-- is guessed: only what was measured is shown.
--
--   local ruler = ns.RangeRuler.New(parentFrame, opaque)   -- opaque: covers what is below (secret layers)
--   ruler:SetTextStyle(size, ownColor)
--   ruler:Configure(width, height, steps, reach)           -- builds the cells; steps = ascending yards
--   ruler:SetZones(model)                                  -- tints the cells (ns.RangeZones model)
--   ruler:ShowIdle(neutral) / ShowBracket(lo, hi, mixed, neutral) / ShowSection(a, b)
--   ruler:SetReadout(text, color, rough)
--
-- Everything is repainted only when something changed, never per tick.
-- The unit label (m / yd) only labels the numbers; there is no conversion.
-- ---------------------------------------------------------------------------
local _, ns = ...
local T = ns.T
local Zones = ns.RangeZones

local Ruler = {}
ns.RangeRuler = Ruler

local HUGE = math.huge
local MIN_CELLS, MAX_CELLS = 6, 24
local JOINT = 1
local DASH = "–"   -- en dash

-- ---------------------------------------------------------------------------
-- Text: one place for the unit and for the shape of every text
-- ---------------------------------------------------------------------------
-- "m" or "yd": the German client itself calls yards "Meter", the numbers stay as they are
function Ruler.UnitLabel()
    local rs = ns.Char().range
    local choice = rs and rs.unit
    if choice == "m" or choice == "yd" then return choice end
    return ns.CLIENT_LOCALE == "deDE" and "m" or "yd"
end

local function Num(n) return ("%g"):format(n) end

-- "10–15 m", or "> 40 m" beyond the last step
function Ruler.Format(lo, hi)
    if hi == nil then return "> " .. Num(lo) .. " " .. Ruler.UnitLabel() end
    return Num(lo) .. DASH .. Num(hi) .. " " .. Ruler.UnitLabel()
end

-- secret fallback: "≤ 30 m" (answer yes) and "> 30 m" (nothing answers yes)
function Ruler.Within(n) return "≤ " .. Num(n) .. " " .. Ruler.UnitLabel() end
function Ruler.Beyond(n) return "> " .. Num(n) .. " " .. Ruler.UnitLabel() end

-- the widest text the readout can need, for its width
local function Sample() return "88" .. DASH .. "100 " .. Ruler.UnitLabel() end

local ZONE_COLOR = {
    primary = "hudGood", secondary = "hudReach", gap = "hudAlert", far = "hudUnusable", neutral = "hudMuted",
}
local function Token(name) return T[name] or T.hudMuted end

-- the colour of the readout text for what the bracket is
function Ruler.TextColor(kind, dormant, neutral, dead)
    if dead then return T.hudMuted end
    if neutral or kind == "mixed" then return T.hudText end
    if kind == "primary" then return T.hudGood end
    if kind == "secondary" then return dormant and T.hudMuted or T.hudReach end
    if kind == "gap" then return T.hudAlert end
    return T.hudMuted
end

-- ---------------------------------------------------------------------------
-- Cells: from step to step up to two steps behind the farthest zone, at least
-- six; everything behind is one end cell
-- ---------------------------------------------------------------------------
local function Edges(steps, reach, ca, cb)
    local count = #steps
    local at = 0
    for i = 1, count do
        if steps[i] <= reach + 0.001 then at = i end
    end
    local e = math.min(count, math.max(at + 2, MIN_CELLS - 1), MAX_CELLS - 1)
    local prev = 0
    for i = 1, e do
        ca[i], cb[i] = prev, steps[i]
        prev = steps[i]
    end
    ca[e + 1], cb[e + 1] = prev, HUGE
    for i = e + 2, #ca do ca[i], cb[i] = nil, nil end
    return e + 1
end

local Meta = {}
Meta.__index = Meta

function Ruler.New(parent, opaque)
    local r = setmetatable({}, Meta)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    r.frame = f
    if opaque then
        local bg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        bg:SetAllPoints()
        bg:SetColorTexture(0.075, 0.08, 0.095, 1)
    end
    r.panel = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    r.panel:SetColorTexture(unpack(T.hudPanel))
    r.joint = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    r.joint:SetColorTexture(unpack(T.hudLine))
    r.lin = CreateFrame("Frame", nil, f)
    r.lin:SetPoint("TOPLEFT")
    r.lin:SetPoint("BOTTOMLEFT")
    r.lin:SetWidth(1)
    r.mark = r.lin:CreateTexture(nil, "OVERLAY", nil, 2)
    r.mark:SetColorTexture(unpack(T.hudText))
    r.mark:Hide()
    r.arrow = ns.HudText(r.lin, 10)
    r.arrow:SetText("›")
    r.arrow:SetTextColor(unpack(T.hudMuted))
    r.text = ns.HudText(f, 11)
    r.text:SetJustifyH("RIGHT")
    r.meas = ns.HudText(f, 11)
    r.meas:SetAlpha(0)
    r.dot = f:CreateTexture(nil, "OVERLAY")
    r.dot:SetSize(2, 2)
    r.dot:SetColorTexture(unpack(T.hudText))
    r.dot:Hide()
    r.cells, r.ca, r.cb, r.kind, r.dormant = {}, {}, {}, {}, {}
    r.n, r.size = 0, 11
    r.mode, r.idle = "zones", true
    return r
end

function Meta:SetTextStyle(size, own)
    self.size = size or 11
    self.own = own
    self.readColor = nil   -- repaint the readout in the new colour
    ns.ApplyFont(self.text, self.size, "")
    ns.ApplyFont(self.meas, self.size, "")
    if self.readText then self:SetReadout(self.readText, self.readBase, self.readRough) end
end

local function Cell(self, i)
    local c = self.cells[i]
    if not c then
        c = {}
        c.fill = self.lin:CreateTexture(nil, "ARTWORK")
        c.strip = self.lin:CreateTexture(nil, "ARTWORK", nil, 1)
        c.strip:Hide()
        self.cells[i] = c
    end
    return c
end

-- builds the cells for the width and height of the part
function Meta:Configure(width, height, steps, reach)
    ns.ApplyFont(self.text, self.size, "")
    ns.ApplyFont(self.meas, self.size, "")
    self.meas:SetText(Sample())
    local rw = math.ceil(self.meas:GetStringWidth() or 0) + 10
    rw = math.max(30, math.min(rw, math.floor(width / 2)))
    local linW = width - rw - JOINT
    local n = Edges(steps or {}, reach or 0, self.ca, self.cb)
    self.n = n
    self.lin:SetWidth(linW)
    local slot = (linW - (n - 1) * JOINT) / n
    for i = 1, n do
        local c = Cell(self, i)
        c.fill:ClearAllPoints()
        c.fill:SetPoint("TOPLEFT", self.lin, "TOPLEFT", (i - 1) * (slot + JOINT), 0)
        c.fill:SetSize(slot, height)
        c.strip:ClearAllPoints()
        c.strip:SetPoint("BOTTOMLEFT", c.fill, "BOTTOMLEFT", 0, 0)
        c.strip:SetSize(slot, 2)
        c.fill:Show()
        self.kind[i], self.dormant[i] = "far", false
    end
    for i = n + 1, #self.cells do
        self.cells[i].fill:Hide()
        self.cells[i].strip:Hide()
    end
    self.joint:ClearAllPoints()
    self.joint:SetPoint("TOPLEFT", self.frame, "TOPLEFT", linW, 0)
    self.joint:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", linW, 0)
    self.joint:SetWidth(JOINT)
    self.panel:ClearAllPoints()
    self.panel:SetPoint("TOPLEFT", self.frame, "TOPLEFT", linW + JOINT, 0)
    self.panel:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", 0, 0)
    self.text:ClearAllPoints()
    self.text:SetPoint("RIGHT", self.frame, "RIGHT", -5, 0)
    self.dot:ClearAllPoints()
    self.dot:SetPoint("LEFT", self.panel, "LEFT", 4, 0)
    self.arrow:ClearAllPoints()
    self.arrow:SetPoint("CENTER", self.cells[n].fill, "CENTER", 1, 0)
    self.ma, self.mb = nil, nil
    self.readColor = nil
    self:Repaint()
end

-- tints the cells with the zone of each
function Meta:SetZones(model)
    for i = 1, self.n do
        self.kind[i], self.dormant[i] = Zones.KindAt(model, self.ca[i], self.cb[i])
    end
    self:Repaint()
end

-- ---------------------------------------------------------------------------
-- Painting. Inactive cells: zone colour, quiet. Active: full, plus the edge.
-- ---------------------------------------------------------------------------
function Meta:Repaint()
    local c0, c1 = self.ma, self.mb
    for i = 1, self.n do
        local c = self.cells[i]
        local active = c0 and i >= c0 and i <= c1
        local col, a, strip
        if self.section then
            if i >= (self.sa or 1) and i <= (self.sb or 0) then col, a = T.hudText, 0.45 else col, a = T.hudMuted, 0.18 end
        elseif self.mode == "neutral" then
            if active then col, a = T.hudText, 0.85 else col, a = T.hudMuted, 0.18 end
        else
            local kind, dormant = self.kind[i], self.dormant[i]
            if kind == "secondary" and dormant then
                if active then
                    col, a = T.hudUnusable, 1
                else
                    col, a, strip = T.hudReach, 0.10, true
                end
            else
                col = Token(ZONE_COLOR[kind])
                if active then a = self.mixed and 0.7 or 1 else a = self.idle and 0.16 or 0.3 end
            end
        end
        c.fill:SetColorTexture(col[1], col[2], col[3], a)
        if strip then
            c.strip:SetColorTexture(T.hudReach[1], T.hudReach[2], T.hudReach[3], 0.55)
            c.strip:Show()
        else
            c.strip:Hide()
        end
    end
    self.arrow:SetShown(self.n > 0)
    if c0 and not self.section then
        self.mark:ClearAllPoints()
        self.mark:SetPoint("BOTTOMLEFT", self.cells[c0].fill, "BOTTOMLEFT", 0, 0)
        self.mark:SetPoint("BOTTOMRIGHT", self.cells[c1].fill, "BOTTOMRIGHT", 0, 0)
        self.mark:SetHeight(1)
        self.mark:Show()
    else
        self.mark:Hide()
    end
end

-- no bracket: zones quietly, nothing lit
function Meta:ShowIdle(neutral)
    self.mode = neutral and "neutral" or "zones"
    self.idle, self.mixed, self.section = true, false, false
    self.ma, self.mb = nil, nil
    self.dot:Hide()
    self:Repaint()
end

-- lights the cells the bracket [lo, hi] touches (hi nil: everything beyond lo)
function Meta:ShowBracket(lo, hi, mixed, neutral)
    self.mode = neutral and "neutral" or "zones"
    self.idle, self.mixed, self.section = false, mixed and true or false, false
    local top = hi or HUGE
    local first, last
    for i = 1, self.n do
        if self.cb[i] > lo and self.ca[i] < top then
            first = first or i
            last = i
        end
    end
    if not first and self.n > 0 then first, last = self.n, self.n end
    self.ma, self.mb = first, last
    self.dot:Hide()
    self:Repaint()
end

-- the part of the ruler a band of the secret fallback covers (cells inside a..b), neutral otherwise
function Meta:ShowSection(a, b)
    self.mode, self.idle, self.mixed, self.section = "neutral", false, false, true
    self.ma, self.mb = nil, nil
    local first, last
    for i = 1, self.n do
        if self.ca[i] >= a - 0.001 and self.cb[i] <= b + 0.001 then
            first = first or i
            last = i
        end
    end
    self.sa, self.sb = first or 1, last or 0
    self:Repaint()
end

-- the readout: only touched when it changes. rough = the little dot (a coarse answer)
function Meta:SetReadout(text, color, rough)
    self.readBase, self.readRough = color, rough
    if text ~= self.readText then
        self.readText = text
        self.text:SetText(text)
    end
    local c = self.own or color
    if c ~= self.readColor then
        self.readColor = c
        self.text:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    end
    self.dot:SetShown(rough and true or false)
end
