local _, ns = ...
-- A mob's level range (FLOW-PARITY A2-12, option (a); lead section 989 item
-- 4), for the drop lines on a step with no place (Nav/DropLines.lua
-- DL.Lines' levelOf), as Flow's MobLines (Modules/Nav/Goals.lua:452-478)
-- puts a mob's levels after its name. Read from the player's own Questie at
-- run time (QuestieDB.GetNPC(id): its minLevel and maxLevel fields, the
-- fields Nav/DungeonRead.lua reads with QueryNPCSingle); nothing is copied
-- here. Real data only: a level not given as numbers above 0, or the wrong
-- way round, is no level, and no level is said.
--
--   ML.Of(row) -> min, max | nil      pure: a Questie NPC row
--   ML.From(db) -> levelOf | nil      levelOf(npc id) -> min, max | nil, over
--                                     db.GetNPC through pcall; nil without
--                                     a QuestieDB that has GetNPC. GetNPC(id)
--                                     first, then GetNPC(db, id) when that
--                                     raises or gives no row (a method-style
--                                     GetNPC; Plexy's CHANGES-1, lead
--                                     section 997)
-- The arrow's drop words (UI/Arrow.lua Arrow.DropWords, the lead's) pass
-- ML.From(client.questieModule("QuestieDB")) as DL.Lines' levelOf: a LEAD
-- NEED. Not tested in game.

ns.Nav = ns.Nav or {}
local ML = {}
ns.Nav.MobLevel = ML

local function level(v)
    return type(v) == "number" and v == v and v > 0 and v ~= math.huge
end

function ML.Of(row)
    if type(row) ~= "table" then return nil end
    local lo, hi = row.minLevel, row.maxLevel
    if not level(lo) or not level(hi) or lo > hi then return nil end
    return lo, hi
end

function ML.From(db)
    if type(db) ~= "table" or type(db.GetNPC) ~= "function" then return nil end
    return function(npc)
        if npc == nil then return nil end
        local ok, row = pcall(db.GetNPC, npc)
        if not ok or type(row) ~= "table" then
            ok, row = pcall(db.GetNPC, db, npc)
            if not ok then return nil end
        end
        return ML.Of(row)
    end
end
