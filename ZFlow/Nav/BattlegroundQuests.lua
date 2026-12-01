local _, ns = ...
-- Battleground quests on the pick-ups route (row A2-06; the rule of legacy
-- Flow's Goals.lua routeKind "battlegrounds" and IsBattleground, no text of
-- it). A quest is a battleground quest when Questie files it (its
-- zoneOrSort, Database/QuestieDB.lua:1543) under a battleground zone or
-- under the "Battlegrounds" sort: Database/Constants.lua:10
-- (BATTLEGROUNDS = -25); the zones Alterac Valley 2597, Warsong Gulch 3277,
-- Arathi Basin 3358 (Localization/lookups/lookupZones.lua:3053-3055).
-- With the setting off (default) they stay off the route; on, they are
-- offered like any other pick-up.
-- A2-06 for the quests in the log (lead section 967 item 3), as Flow's
-- Goals.lua :904-908: a battleground quest already in the log is held off
-- the route too while the setting is off (TripRoute T.Held). Its kind is
-- read from the player's Questie (zoneOrSort); not known holds nothing.
--
-- Pure:
--   B.Is(q) -> true when q.zoneOrSort marks a battleground quest
--   B.Facts(db, id) -> true | false | nil (not known): B.Is of Questie's
--     zoneOrSort for the quest
--   B.Why(isBg, on) -> B.WHY when isBg is true and on is not true, else nil
-- With the add-on running:
--   B.On() -> the setting (false unless turned on)
--   B.ForQuest(id[, modeOn]) -> B.WHY or nil: a quest of the log held now;
--     the kind is kept for the session once Questie knew it. Not held when
--     the setting is on OR modeOn (the route mode's battleground flag, the
--     "Everything" route): the same OR as RoutePickups P.BattlegroundsOn, so
--     a quest offered as a pick-up is not then held in the log.
-- Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local B = {}
N.BattlegroundQuests = B

B.NAME = "battlegroundQuests"
B.SETTING = "nav.battlegroundQuests"
B.SORT = -25
B.ZONES = { [2597] = true, [3277] = true, [3358] = true }
B.WHY = "a battleground quest (the setting is off)"

function B.Is(q)
    if type(q) ~= "table" then return false end
    local z = tonumber(q.zoneOrSort)
    if not z then return false end
    return z == B.SORT or B.ZONES[z] == true
end

function B.Facts(db, id)
    if type(db) ~= "table" or type(db.QueryQuestSingle) ~= "function" then return nil end
    local ok, z = pcall(db.QueryQuestSingle, id, "zoneOrSort")
    if not ok or type(z) ~= "number" then return nil end
    return B.Is({ zoneOrSort = z })
end

function B.Why(isBg, on)
    if isBg == true and on ~= true then return B.WHY end
    return nil
end

local current
local kinds = {}   -- [quest id] = true | false, once Questie knew it

function B.On()
    local s = current and current.settings
    if type(s) ~= "table" or type(s.get) ~= "function" then return false end
    local ok, v = pcall(s.get, s, B.SETTING)
    return ok and v == true
end

function B.ForQuest(id, modeOn)
    if id == nil or modeOn == true or B.On() then return nil end
    local isBg = kinds[id]
    if isBg == nil then
        local c = nil
        if current then c = current.client end
        if type(c) ~= "table" or type(c.questieModule) ~= "function" then return nil end
        local ok, db = pcall(c.questieModule, "QuestieDB")
        if not ok then return nil end
        isBg = B.Facts(db, id)
        if isBg == nil then return nil end
        kinds[id] = isBg
    end
    return B.Why(isBg, false)
end

function B.Declare(k)
    k:Setting({ key = B.SETTING, scope = "account", type = "bool", default = false,
        label = "Battleground quests on the route", group = "travel.route",
        help = "Quests filed under a battleground (Warsong Gulch, Arathi Basin, Alterac Valley)."
            .. " Off: they stay off the route, those to pick up and those in your log."
            .. " On: they are routed like other quests.",
        synonyms = { "battleground", "bg", "pvp", "warsong", "arathi", "alterac", "route", "quest" } })
    k:Module({
        name = B.NAME,
        needs = { "settings", "client" },
        provides = { On = B.On, Is = B.Is, ForQuest = B.ForQuest },
        start = function(c) current = c end,
        stop = function()
            current = nil
            kinds = {}
        end,
    })
end

B.Declare(ns)
