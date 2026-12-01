local _, ns = ...

-- End to end (A2-18 l1, lead section 1010): the route tracker's title on the
-- whole add-on with a fake client. Steps that wait or cannot be placed are
-- counted in the title, only when there are some; while the route is being
-- worked out, a busy note takes the count's place. Made-up quests and
-- places; not tested in game.

local tests = {}

local MAP = 1436

local function questie()
    local quests = {
        [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } },
    }
    local npcs = {
        [9101] = { name = "Boar", spawns = { [40] = { { 55, 50 } } } },
    }
    local db = {}
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    return db, zones
end

local BOARS = { id = 401, title = "Boars", objectives = { { text = "Boars called: 0/4" } } }
-- No place known anywhere: a step that can't be placed.
local LOST = { id = 403, title = "Lost Thing", objectives = { { text = "Lost thing: 0/1" } } }

local function boot(log)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog(log)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    c.slashes[ns.id.slash]("route")
    c.advance(2, 10)
    return c, addon
end

local function title(c)
    local w = c.kitWindows()[ns.RouteTracker.ID]
    return w and w.title
end

tests["tracker title e2e: a step that can't be placed is counted"] = function(t)
    local c = boot({ BOARS, LOST })
    t.eq(title(c), ns.id.title .. ": Route  1 on hold", "one step on hold")
end

tests["tracker title e2e: nothing on hold, no count"] = function(t)
    local c = boot({ BOARS })
    t.eq(title(c), ns.id.title .. ": Route", "the plain title")
end

tests["tracker title e2e: while the route is worked out, the busy note replaces the count"] = function(t)
    local c, addon = boot({ BOARS, LOST })
    local route = addon.use("tripRoute")
    t.ok(type(route) == "table", "the route module is up")
    local busy = true
    route.Busy = function() return busy end
    c.advance(2, 10)
    t.eq(title(c), ns.id.title .. ": Route  working out the route...", "busy")
    busy = false
    c.advance(2, 10)
    t.eq(title(c), ns.id.title .. ": Route  1 on hold", "the count is back")
end

return tests
