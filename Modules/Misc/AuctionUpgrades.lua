-- ---------------------------------------------------------------------------
-- Miscellaneous, tab Auction House: the host adapter of the shared Auction House engine
-- (Modules/Misc/AuctionUpgrades/, copied from BeautifulAHUpgrades by its tools/sync_shared.py; never edit
-- those copies here). Pawn upgrades in the browse list: filter, minimum percent, sorting, % and %/gold per row.
-- Off by default; while off, the engine touches nothing of Blizzard's Auction House. The standalone
-- BeautifulAHUpgrades wins: while it is loaded this function pauses, so the list never gets two filters.
-- Settings are account-wide (BeautifulRogueDB.misc.auction).
-- ---------------------------------------------------------------------------
local _, ns = ...
local Misc = ns.Misc

local A = {}
ns.AHU = A
Misc.AuctionUpgrades = A
A.NAME = "BeautifulRogueAHU"   -- prefix for the engine's named frames and fonts
A.LOCALE = ns.LOCALE

local function Store() return Misc.Store("auction") end

-- raw engine settings ("enabled", "minPercent", "sortMode"); the engine validates them
function A.Get(key) return Store()[key] end
function A.Set(key, value) Store()[key] = value end

-- the function's own switch (not an engine setting)
function A.SwitchOn() return Store().on == true end

function A.SetSwitch(on)
    Store().on = on and true or false
    Misc:Apply()
end

function A.StandaloneLoaded()
    return C_AddOns.IsAddOnLoaded("BeautifulAHUpgrades") and true or false
end

-- Pawn rates the items: without it nothing is installed, whatever the switch says
function A.PawnLoaded()
    return type(PawnGetItemData) == "function" and type(PawnIsItemAnUpgrade) == "function"
end

function A.IsActive()
    return Misc:Wanted() and A.SwitchOn() and A.PawnLoaded() and not A.StandaloneLoaded()
end

-- login, reset, module switch and the function's switch all run through Misc:Apply
Misc.OnApply(function()
    if A.Apply then A.Apply() end
end)
