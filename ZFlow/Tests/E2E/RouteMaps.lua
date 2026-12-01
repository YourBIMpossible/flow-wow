local _, ns = ...
-- FLOW-PARITY A1-24 r1 end to end (lead section 1115): the route planned by
-- itself carries on to the next map of your continent. With this map's step
-- done, the arrow's route step is the next map's nearest stop. Whole add-on
-- on a fake client; made-up quests, maps and corners. Not tested in game.
-- Fails before: with this map done the route had nothing; the far step
-- was a line.
local tests = {}

local MAP, NEXT = 1436, 1437

local function questie()
    local quests = {
        [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } },
        [405] = { ObjectiveData = { { Type = "monster", Id = 9105 } } },
    }
    local npcs = {
        [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } },
        [9105] = { name = "Far Bear", spawns = { [41] = { { 30, 50 } } } },
    }
    local db = {}
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP, [41] = NEXT })[area] end
    return db, zones
end

local function log(boarsDone)
    local slain = "0"
    if boarsDone then slain = "4" end
    return {
        { id = 401, title = "Boars", objectives = { { text = "Boars slain: " .. slain .. "/4", done = boarsDone } } },
        { id = 405, title = "Far Bear", objectives = { { text = "Bears slain: 0/2" } } },
    }
end

local function boot(corners)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    c.setMapSize(NEXT, 1000, 1000); c.setMapCont(NEXT, 0)
    if corners ~= false then
        c.setMapCorners(MAP, { cont = 0, ox = 0, oy = 0, ex = 1000, ey = 0, sx = 0, sy = 1000 })
        c.setMapCorners(NEXT, { cont = 0, ox = 1000, oy = 0, ex = 2000, ey = 0, sx = 1000, sy = 1000 })
    end
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog(log(false))
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    -- The first step reaches the arrow one pass later (lead section 1112).
    c.advance(10, 40)
    c.advance(1, 4)
    return c, addon
end

local function trip(addon) return addon.use(ns.Nav.TripRoute.NAME) end

tests["route maps A1-24 e2e: the next map's stops follow this map's on the route"] = function(t)
    if type(ns.Nav.RouteMaps) ~= "table" then return t.ok(false, "no Nav/RouteMaps.lua") end
    local c, addon = boot()
    local view = trip(addon).View()
    t.ok(type(view) == "table", "a route")
    if type(view) ~= "table" then return end
    local labels = {}
    for i, s in ipairs(view.stops) do labels[i] = tostring(s.label) end
    t.eq(labels, { "Boars", "Far Bear" }, "this map first, then the next map")
    -- This map's step done: the route's step is the next map's stop.
    c.setQuestLog(log(true))
    c.advance(10, 40)
    local step = trip(addon).AutoStep()
    t.ok(type(step) == "table", "a route step")
    if type(step) == "table" then
        t.eq(step.label, "Far Bear")
        t.ok(type(step.place) == "table" and step.place.map == NEXT, "on the next map")
    end
end

tests["route maps A1-24 e2e: maps with no corners keep the far step a line"] = function(t)
    if type(ns.Nav.RouteMaps) ~= "table" then return t.ok(false, "no Nav/RouteMaps.lua") end
    local _, addon = boot(false)
    local view = trip(addon).View()
    local n = 0
    if type(view) == "table" then
        for _, s in ipairs(view.stops) do
            if s.label == "Far Bear" then n = n + 1 end
        end
    end
    t.eq(n, 0, "no corners: not a stop")
end

return tests
