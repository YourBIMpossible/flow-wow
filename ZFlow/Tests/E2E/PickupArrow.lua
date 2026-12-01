local _, ns = ...

-- End to end (FLOW-PARITY A2-03): with no step of the player's own quests,
-- the arrow points to the nearest quest the player can take, read from the
-- player's Questie (Nav/PickupStep.lua). The whole add-on on a fake client
-- with a made-up Questie. Made-up quests and places; not tested in game.
-- The quest route's own pick-up stops (quest.routePickups) are switched
-- off here, so the only way the quest shows is the arrow's pick-up step.

local tests = {}

local MAP = 1436

local function questie()
    local quests = {
        [601] = { Id = 601, name = "Lost Pages", level = 17, requiredLevel = 12, Starts = { NPC = { 9201 } } },
    }
    local npcs = {
        [9201] = { name = "Marshal", friendlyToFaction = "AH", spawns = { [40] = { { 40, 52 } } } },
    }
    local db = { QuestPointers = {} }
    for id in pairs(quests) do db.QuestPointers[id] = true end
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    return db, zones
end

local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(0, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setCombat(false)
    c.setQuestLog(opts.log or {})
    if opts.most then c.setQuestLogMax(opts.most) end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    addon.settings:set(ns.Nav.TripRoute.PICKUP_SETTING, false)
    if opts.off then addon.settings:set(ns.Nav.PickupStep.SETTING, false) end
    -- Past the pick-up read's own tick (PickupStep.EVERY seconds).
    c.advance(ns.Nav.PickupStep.EVERY + 10, 40)
    return c, addon
end

local function words(c)
    local a = c.arrows and c.arrows[1]
    if not a or a.shown == false or type(a.lines) ~= "table" then return "" end
    local out = {}
    for i, line in ipairs(a.lines) do out[i] = tostring(line) end
    return table.concat(out, " | ")
end

tests["pickup arrow: no quest step, the arrow points to a quest you can take"] = function(t)
    local c = boot()
    local w = words(c)
    t.ok(w:find("Lost Pages", 1, true) ~= nil, w)
    -- The fixture stands on the quest's own continent: no crossing line.
    t.ok(w:find("continent", 1, true) == nil, w)
end

-- Arrow.PICKUP_FROM is not drawn on the arrow: "arrow why" is where it is said.
tests["pickup arrow: arrow why names the quest to take as the source"] = function(t)
    local c = boot()
    local n = #c.printed
    c.slashes[ns.id.slash]("arrow why")
    local line = tostring(c.printed[n + 1])
    t.ok(line:find(ns.Arrow.PICKUP_FROM, 1, true) ~= nil, line)
end

tests["pickup arrow: room left in the quest log, still pointed to"] = function(t)
    local c = boot({ most = 20, log = { { id = 900, title = "Other", complete = false, objectives = {} } } })
    t.ok(words(c):find("Lost Pages", 1, true) ~= nil, words(c))
end

tests["pickup arrow: a full quest log, no new quest pointed to"] = function(t)
    local c = boot({ most = 1, log = { { id = 900, title = "Other", complete = false, objectives = {} } } })
    t.ok(words(c):find("Lost Pages", 1, true) == nil, words(c))
end

tests["pickup arrow: the setting off, no new quest pointed to"] = function(t)
    local c = boot({ off = true })
    t.ok(words(c):find("Lost Pages", 1, true) == nil, words(c))
end

return tests
