local _, ns = ...
-- FLOW-PARITY A1-24 r2 end to end (lead sections 1132, 1136): the route
-- zones word on the whole add-on, a fake client and a made-up Questie.
--   route zones                     each zone of the route, steps and levels
--   route zones <zone> on|off       a zone left out keeps its steps as lines
--   route zones all | here          every zone, or only this map
-- Saved per character. Made-up quests, maps and corners; not tested in game.
-- Red before: there was no zones word.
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

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    c.setMapSize(NEXT, 1000, 1000); c.setMapCont(NEXT, 0)
    c.setMapName(MAP, "Home Vale"); c.setMapName(NEXT, "Next Vale")
    c.setMapCorners(MAP, { cont = 0, ox = 0, oy = 0, ex = 1000, ey = 0, sx = 0, sy = 1000 })
    c.setMapCorners(NEXT, { cont = 0, ox = 1000, oy = 0, ex = 2000, ey = 0, sx = 1000, sy = 1000 })
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({
        { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } },
        { id = 405, title = "Far Bear", objectives = { { text = "Bears slain: 0/2" } } },
    })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    c.advance(1, 4)
    return c, addon
end

local function typed(c, rest)
    local from = #c.printed
    c.slashes[ns.id.slash](rest)
    local out = {}
    for i = from + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return out
end

local function has(lines, text)
    for _, l in ipairs(lines) do
        if l:find(text, 1, true) then return true end
    end
    return false
end

local function stopLabels(addon)
    local tr = addon.use(ns.Nav.TripRoute.NAME)
    tr.Plan()
    local view = tr.View()
    local out = {}
    if type(view) == "table" then
        for i, s in ipairs(view.stops) do out[i] = s.label end
    end
    return out
end

tests["route zones A1-24 r2 e2e: the word lists each zone of the route"] = function(t)
    local c, addon = boot()
    stopLabels(addon)
    local lines = typed(c, "route zones")
    t.ok(has(lines, ns.Nav.TripRoute.ZONES_HEAD), "the heading")
    t.ok(has(lines, "  Home Vale: 1 step"), "this map")
    t.ok(has(lines, "  Next Vale: 1 step"), "the next map")
end

tests["route zones A1-24 r2 e2e: a zone off, in any case, then all or here; kept per character"] = function(t)
    local T = ns.Nav.TripRoute
    local c, addon = boot()
    t.eq(stopLabels(addon), { "Boars", "Far Bear" })
    t.ok(has(typed(c, "route zones Next Vale OFF"), T.ZONE_OFF:format("Next Vale")), "said")
    t.eq(stopLabels(addon), { "Boars" }, "its step is a line now")
    local saved = c.saved(ns.id.charDB)
    t.ok(type(saved.nav) == "table" and type(saved.nav.routeZonesOff) == "table"
        and saved.nav.routeZonesOff[NEXT] == true, "kept for this character")
    t.ok(has(typed(c, "route zones all"), T.ZONES_ALL), "all")
    t.eq(stopLabels(addon), { "Boars", "Far Bear" })
    t.ok(has(typed(c, "route zones here"), T.ZONES_HERE), "here")
    t.eq(stopLabels(addon), { "Boars" })
    t.ok(has(typed(c, "route zones next vale on"), T.ZONE_ON:format("Next Vale")), "back on")
    t.eq(stopLabels(addon), { "Boars", "Far Bear" })
end

tests["route zones A1-24 r2 e2e: a zone not on the route is said so, nothing kept"] = function(t)
    local T = ns.Nav.TripRoute
    local c, addon = boot()
    stopLabels(addon)
    t.ok(has(typed(c, "route zones Nowhere off"), T.ZONE_UNKNOWN:format("nowhere", ns.id.slash)), "unknown")
    local saved = c.saved(ns.id.charDB)
    t.ok(type(saved.nav) ~= "table" or saved.nav.routeZonesOff == nil, "nothing kept")
end

return tests
