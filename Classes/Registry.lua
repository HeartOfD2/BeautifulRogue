-- ---------------------------------------------------------------------------
-- Class packs: what the addon knows about each class without any code. One
-- file per class (Classes/<Class>.lua) registers its pack:
--
--   ns.RegisterClass("ROGUE", {
--       comboPoints = true,                 -- shows the combo point part
--       comboPowerType = "ENERGY",           -- optional: dimmed unless the player has this power type (druid forms)
--       cooldowns = { { key, ids = { rank IDs }, dur = buff seconds (optional) } },
--       range = { { yards, spells = { IDs }, interact = CheckInteractDistance index, secondary = true, min = yards } },
--       primary = "melee" | "ranged",       -- optional: the working range (default: "melee" when a band has yards = 0)
--       help = { IDs },                      -- optional: friendly-target spells (the range zone of healers)
--   })
--
-- Range bands feed the range display. Band 0 is the melee zone (0-5 yd). Every other band is a measuring source and,
-- for a ranged pack, a primary zone. A band with secondary = true is a zone of its own that only counts while its
-- spell is usable right now (known, right weapon, resource, no cooldown); min = <yd> is its minimum range, used when
-- the client reports none (Throw: 8). Without those fields a band of a melee pack (Blind, Sap) is only a measuring
-- source. The gap between zones and everything beyond the last zone follow from these fields; nothing else is needed.
--
-- Spell IDs are rank 1; a spell only shows once the character knows it, and
-- every name comes from the client, so all of this works in any language.
-- WoW: Forever spell IDs can differ from Classic; extend the lists when a
-- spell turns out to report another ID in game. Code that belongs to a class
-- (trackers, macros, templates) is a module: Modules/<Name>/, docs/MODULE-BAUEN.md.
-- ---------------------------------------------------------------------------
local _, ns = ...

local PACKS = {}
ns.ClassData = PACKS

function ns.RegisterClass(token, pack)
    PACKS[token] = pack
    return pack
end

-- the pack of the player's class (empty lists for a class without one)
function ns.ClassPack()
    return PACKS[ns.playerClass or ""] or { cooldowns = {}, range = {} }
end
