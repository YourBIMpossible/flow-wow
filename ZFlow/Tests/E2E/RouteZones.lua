local _, ns = ...
-- FLOW-PARITY A1-24 r3 end to end (lead sections 1139, 1141, 1146): the
-- zones word is Nav/ZoneFilter.lua's (A1-27); its picks (char nav.zonesOn)
-- decide the route's zones. Typed through the real slash path, in mixed
-- case:
--   route zones                     the picked zones, then each zone of the
--                                   route with its steps and levels
--   route zones <zone> on|off       pick a zone, or leave it out (the zone
--                                   you are in always stays picked)
--   route zones all | here          none picked (every zone yours), or only
--                                   the zone you are in
-- Made-up quests, maps and corners; not tested in game.
-- Red before: ZoneFilter's word only listed the picks and took no zone.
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
    c.setMapInfo(MAP, { name = "Home Vale" }); c.setMapInfo(NEXT, { name = "Next Vale" })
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

local function picked(c)
    local saved = c.saved(ns.id.charDB)
    if type(saved.nav) ~= "table" then return nil end
    return saved.nav.zonesOn
end

tests["route zones A1-24 r3 e2e: the zones word lists the route's zones under the picks"] = function(t)
    local c, addon = boot()
    stopLabels(addon)
    local lines = typed(c, "ROUTE Zones")
    t.ok(has(lines, "Home Vale: 1 step"), "this map: " .. table.concat(lines, " / "))
    t.ok(has(lines, "Next Vale: 1 step"), "the next map")
end

tests["route zones A1-24 r3 e2e: a zone off and on, in any case, through the zone filter's picks"] = function(t)
    local ZF = ns.Nav.ZoneFilter
    local c, addon = boot()
    t.eq(stopLabels(addon), { "Boars", "Far Bear" })
    t.ok(has(typed(c, "route zones Next Vale OFF"), ZF.ZONE_OFF:format("Next Vale")), "said")
    t.eq(stopLabels(addon), { "Boars" }, "Next Vale left out")
    t.eq(picked(c), { [MAP] = true }, "the picks, per character")
    t.ok(has(typed(c, "Route Zones next vale On"), ZF.ZONE_ON:format("Next Vale")), "on again")
    t.eq(stopLabels(addon), { "Boars", "Far Bear" })
    t.ok(has(typed(c, "route zones HOME VALE off"), ZF.ZONE_ALWAYS:format("Home Vale")),
        "the zone you are in always stays picked")
    t.eq(picked(c), { [MAP] = true, [NEXT] = true }, "nothing changed")
end

tests["route zones A1-24 r3 e2e: all and here"] = function(t)
    local ZF = ns.Nav.ZoneFilter
    local c, addon = boot()
    t.ok(has(typed(c, "route zones Here"), ZF.ZONES_HERE), "here")
    t.eq(picked(c), { [MAP] = true })
    t.eq(stopLabels(addon), { "Boars" })
    t.ok(has(typed(c, "route zones ALL"), ZF.ZONES_ALL), "all")
    t.eq(picked(c), {}, "none picked: every zone is yours")
    t.eq(stopLabels(addon), { "Boars", "Far Bear" })
end

tests["route zones A1-24 r3 e2e: a zone not on the route is said so, nothing kept"] = function(t)
    local ZF = ns.Nav.ZoneFilter
    local c, addon = boot()
    stopLabels(addon)
    local before = picked(c)
    t.ok(has(typed(c, "route zones Nowhere off"), ZF.ZONE_UNKNOWN:format("nowhere", ns.id.slash)), "unknown")
    t.eq(picked(c), before, "nothing kept")
end

return tests
