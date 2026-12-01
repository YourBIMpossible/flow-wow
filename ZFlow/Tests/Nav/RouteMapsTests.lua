local _, ns = ...
-- FLOW-PARITY A1-24 r1 (lead section 1115; Zen-3's PLAN 1, from-zen RESULTS
-- ~:13450-13474; Flow Modules/Nav/Nav.lua b657e6e5:797-1335 plans every
-- step across zones): the steps on other maps of your continent become
-- stops of the route after this map's, instead of lines under it. Each
-- map's group goes nearest first, the groups nearest first by world yards
-- (client.mapCorners and Nav/Flights.lua ToWorld) from the last stop; a map
-- with no corners, or on another continent, keeps its lines. Made-up maps,
-- corners and quests. Not tested in game.
-- Fails before: there is no Nav/RouteMaps.lua and T.Plan takes no maps.
local tests = {}
local N = ns.Nav

local function RM() return N.RouteMaps end

-- Three maps on continent 0, each 1000 x 1000 world yards, side by side
-- going east: A at 0, B at 1000, C at 2000. D is on continent 1.
local A, B, C, D = 1436, 1437, 1438, 1439
local CORNERS = {
    [A] = { cont = 0, ox = 0, oy = 0, ex = 1000, ey = 0, sx = 0, sy = 1000 },
    [B] = { cont = 0, ox = 1000, oy = 0, ex = 2000, ey = 0, sx = 1000, sy = 1000 },
    [C] = { cont = 0, ox = 2000, oy = 0, ex = 3000, ey = 0, sx = 2000, sy = 1000 },
    [D] = { cont = 1, ox = 0, oy = 0, ex = 1000, ey = 0, sx = 0, sy = 1000 },
}
local function cornersOf(map) return CORNERS[map] end

local function entry(label, map, x, y)
    return { stop = { label = label }, choices = { { map = map, x = x, y = y } } }
end

tests["route maps A1-24: groups go nearest first by world yards, each map nearest first"] = function(t)
    if type(RM()) ~= "table" then return t.ok(false, "no Nav/RouteMaps.lua") end
    local list = {
        entry("C far", C, 0.9, 0.5), entry("B far", B, 0.9, 0.5), entry("C near", C, 0.1, 0.5),
        entry("B near", B, 0.1, 0.5),
    }
    local placed, left = RM().Order(list, { map = A, x = 0.5, y = 0.5 }, cornersOf)
    local labels = {}
    for i, s in ipairs(placed) do labels[i] = s.label end
    t.eq(labels, { "B near", "B far", "C near", "C far" })
    t.eq(#left, 0)
    t.eq(placed[1].place, { map = B, x = 0.1, y = 0.5 }, "the stop gets its place on its own map")
    t.ok(math.abs(placed[1].leg - 600) < 1e-6, "the leg in world yards from where the route left off: "
        .. tostring(placed[1].leg))
    t.eq(placed[1].otherMap, true)
end

tests["route maps A1-24: no corners or another continent keeps the lines; nothing guessed"] = function(t)
    if type(RM()) ~= "table" then return t.ok(false, "no Nav/RouteMaps.lua") end
    local list = { entry("no corners", 1500, 0.5, 0.5), entry("other continent", D, 0.5, 0.5),
        entry("on B", B, 0.5, 0.5) }
    local placed, left = RM().Order(list, { map = A, x = 0.5, y = 0.5 }, cornersOf)
    t.eq(#placed, 1)
    t.eq(placed[1] and placed[1].label, "on B")
    t.eq(#left, 2, "the two stay lines")
    local none, all = RM().Order(list, { map = 1500, x = 0.5, y = 0.5 }, cornersOf)
    t.eq({ #none, #all }, { 0, 3 }, "your own map with no corners: everything stays lines")
    local raised = RM().Order(list, { map = A, x = 0.5, y = 0.5 }, function() error("test: raises") end)
    t.eq(#raised, 0, "corners that raise: nothing placed")
end

tests["route maps A1-24: of a step's places on other maps, the nearest one on this continent"] = function(t)
    if type(RM()) ~= "table" then return t.ok(false, "no Nav/RouteMaps.lua") end
    local e = { stop = { label = "two maps" }, choices = { { map = C, x = 0.5, y = 0.5 }, { map = B, x = 0.5, y = 0.5 },
        { map = D, x = 0.5, y = 0.5 } } }
    local placed = RM().Order({ e }, { map = A, x = 0.5, y = 0.5 }, cornersOf)
    t.eq(placed[1] and placed[1].place.map, B)
end

-- T.Plan with the maps: this map's stops first, then the other maps'.
local function places()
    return {
        [401] = { objectives = { [1] = { points = { { map = A, x = 0.6, y = 0.5 } } } } },
        [405] = { objectives = { [1] = { points = {}, away = { map = B, x = 0.5, y = 0.5 } } } },
    }
end
local ROWS = {
    { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } },
    { id = 405, title = "Far Bear", objectives = { { text = "Bears slain: 0/2" } } },
}

tests["route maps A1-24: the plan takes this map first, then the next map's stops"] = function(t)
    if type(RM()) ~= "table" then return t.ok(false, "no Nav/RouteMaps.lua") end
    local T = N.TripRoute
    local here = { map = A, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }
    local r = T.Plan(ROWS, places(), here, nil, {}, nil, nil, nil, nil, nil, nil, { cornersOf = cornersOf })
    t.ok(type(r) == "table", "a route")
    if type(r) ~= "table" then return end
    t.eq(#r.stops, 2)
    t.eq(r.stops[1].label, "Boars", "this map first")
    t.eq(r.stops[2].label, "Far Bear")
    t.eq(r.stops[2].place.map, B)
    for _, l in ipairs(r.left or {}) do t.ok(l.quest ~= 405, "not a line any more") end
    -- Without the maps (or no corners): the line as before.
    local before = T.Plan(ROWS, places(), here)
    t.eq(#before.stops, 1)
    local line = false
    for _, l in ipairs(before.left or {}) do if l.quest == 405 then line = true end end
    t.ok(line, "a line under the route, as before")
    -- Nothing left on this map: the route goes on with the next map.
    local only = T.Plan({ ROWS[2] }, places(), here, nil, {}, nil, nil, nil, nil, nil, nil, { cornersOf = cornersOf })
    t.ok(type(only) == "table" and only.stops[1].label == "Far Bear", "the next map's stop")
end

return tests
