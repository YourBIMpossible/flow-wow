local _, ns = ...

-- FLOW-PARITY D-28: the fight type, as Flow b657e6e5
-- Modules/Fight/FightTypes.lua :55-98 has it. Pure: never calls the client.
--
-- ns.FightType.Classify(info) -> "boss" | "aoe" | "elite" | "normal" | nil
--   info.target    true / false: whether the target was read (nil: not read)
--   info.bossUnit  true / false: the boss1 frame is there (nil: not read)
--   info.rank      the target's rank word ("elite", "worldboss", ...) or nil
--   info.level     the target's level, -1 for a skull, or nil
--   info.inside    true / false: in an instance (nil: not read)
--   info.onYou     enemies in a fight with you (nil: not read)
-- First match wins: boss (boss frame, world boss rank, or a skull-level
-- elite or rare elite in an instance), then aoe (three or more on you),
-- then elite (elite or rare elite), then normal. An input that is not read
-- and could change the answer gives nil, never a guess.

local FT = {}

local ELITE = { elite = true, rareelite = true }

local function yes(v) return v == true end
local function known(v) return type(v) == "boolean" end

-- The skull rule: true, false, or nil when it cannot be told.
local function skullBoss(i)
    if not ELITE[i.rank] then return false end
    if type(i.level) ~= "number" then return nil end
    if i.level ~= -1 then return false end
    if not known(i.inside) then return nil end
    return i.inside
end

function FT.Classify(i)
    if type(i) ~= "table" then return nil end
    local skull = skullBoss(i)
    if yes(i.bossUnit) or i.rank == "worldboss" or skull == true then return "boss" end
    if not known(i.bossUnit) or skull == nil then return nil end
    if type(i.onYou) ~= "number" then return nil end
    if i.onYou >= 3 then return "aoe" end
    if ELITE[i.rank] then return "elite" end
    if not known(i.target) then return nil end
    return "normal"
end

ns.FightType = FT
