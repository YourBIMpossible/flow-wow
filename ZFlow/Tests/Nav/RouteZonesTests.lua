local _, ns = ...
-- FLOW-PARITY A1-24 r2 (lead sections 1132, 1136; Zen-3's PLAN 1 r2; Flow
-- Modules/Nav/Nav.lua b657e6e5:851-991, the zones you pick), on T.Plan's
-- maps (Nav/TripRoute.lua):
--   * maps.off = { [map] = true }: a zone left out keeps its steps as lines;
--     this map's steps are always on the route.
--   * r.zones: each zone of the route, this map first, then by name, with
--     its step count and quest levels (maps.nameOf, maps.levelOf).
--   * maps.first (A2-04 (a)): class quests whose giver is on another map
--     come first among the other maps' stops.
--   * Lazy's N2: a leg into another map says no time (Nav/Travel.lua gives
--     none); a leg within that map keeps its time.
-- And RoutePickups P.GiverPlace: the giver's first spawn on a mapped area.
-- Made-up maps, corners and quests. Not tested in game.
-- Red before: T.Plan read none of off, first, nameOf or levelOf, and timed
-- a leg into another map as a straight walk.
local tests = {}
local N = ns.Nav

local A, B, C = 1436, 1437, 1438
local CORNERS = {
    [A] = { cont = 0, ox = 0, oy = 0, ex = 1000, ey = 0, sx = 0, sy = 1000 },
    [B] = { cont = 0, ox = 1000, oy = 0, ex = 2000, ey = 0, sx = 1000, sy = 1000 },
    [C] = { cont = 0, ox = 2000, oy = 0, ex = 3000, ey = 0, sx = 2000, sy = 1000 },
}
local NAMES = { [A] = "Alpha Vale", [B] = "Bravo Hills", [C] = "Charlie Fen" }
local LEVELS = { [401] = 10, [405] = 20, [406] = 22 }

local function places()
    return {
        [401] = { objectives = { [1] = { points = { { map = A, x = 0.6, y = 0.5 } } } } },
        [405] = { objectives = { [1] = { points = {}, away = { map = B, x = 0.5, y = 0.5 } } } },
        [406] = { objectives = { [1] = { points = {}, away = { map = B, x = 0.6, y = 0.5 } } } },
    }
end
local ROWS = {
    { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } },
    { id = 405, title = "Far Bear", objectives = { { text = "Bears slain: 0/2" } } },
    { id = 406, title = "Far Wolf", objectives = { { text = "Wolves slain: 0/2" } } },
}
local HERE = { map = A, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }

local function maps(extra)
    local m = {
        cornersOf = function(map) return CORNERS[map] end,
        nameOf = function(map) return NAMES[map] end,
        levelOf = function(id) return LEVELS[id] end,
    }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end

local function plan(m)
    return N.TripRoute.Plan(ROWS, places(), HERE, nil, {}, nil, nil, nil, nil, nil, nil, m)
end

local function labels(r)
    local out = {}
    if type(r) ~= "table" or type(r.stops) ~= "table" then return out end
    for i, s in ipairs(r.stops) do out[i] = s.label end
    return out
end

local function isLine(r, quest)
    if type(r) ~= "table" or type(r.left) ~= "table" then return false end
    for _, l in ipairs(r.left) do
        if type(l) == "table" and l.quest == quest then return true end
    end
    return false
end

tests["route zones A1-24 r2: a zone left out keeps its steps as lines; this map stays"] = function(t)
    t.eq(labels(plan(maps())), { "Boars", "Far Bear", "Far Wolf" }, "every zone, as made")
    local r = plan(maps({ off = { [B] = true } }))
    t.eq(labels(r), { "Boars" }, "Bravo Hills left out")
    t.ok(isLine(r, 405) and isLine(r, 406), "its steps listed under the route")
    t.eq(labels(plan(maps({ off = { [A] = true } }))), { "Boars", "Far Bear", "Far Wolf" },
        "this map is always on the route")
end

tests["route zones A1-24 r2: the zones of the route, this map first, with steps and levels"] = function(t)
    local r = plan(maps({ off = { [B] = true } }))
    t.eq(type(r) == "table" and r.zones, {
        { map = A, name = "Alpha Vale", steps = 1, low = 10, high = 10, here = true },
        { map = B, name = "Bravo Hills", steps = 2, low = 20, high = 22, off = true },
    })
end

tests["route zones A1-24 r2: class quests on other maps come first among them"] = function(t)
    local first = { { stop = { kind = "pickup", quest = 501, label = "Pick up Test Calling", classQuest = true },
                      choices = { { map = C, x = 0.5, y = 0.5 } } } }
    local r = plan(maps({ first = first }))
    -- r4 (Lazy's CHANGES 3): after the class stop on Charlie Fen, Bravo
    -- Hills is walked nearest first from there: Far Wolf (0.6) before Far
    -- Bear (0.5).
    t.eq(labels(r), { "Boars", "Pick up Test Calling", "Far Wolf", "Far Bear" },
        "the class quest first, though Bravo Hills is nearer")
    t.eq(labels(plan(maps({ first = first, off = { [C] = true } }))), { "Boars", "Far Bear", "Far Wolf" },
        "its zone left out: not placed")
end

tests["route zones A1-24 r2 (N2): a leg into another map says no time; within it, it does"] = function(t)
    local r = plan(maps())
    local bear, wolf = r.stops[2], r.stops[3]
    t.eq({ bear.secs, bear.noTime }, { nil, true }, "into Bravo Hills: no time, Travel gives none")
    t.ok(type(wolf.secs) == "number", "Bravo Hills to Bravo Hills: timed")
    local lines = N.TripRoute.Lines(r, 1)
    local bearLine = nil
    for _, l in ipairs(lines or {}) do
        if tostring(l):find("Far Bear", 1, true) then bearLine = l end
    end
    t.ok(bearLine ~= nil and not bearLine:find("minute", 1, true), tostring(bearLine))
end

tests["route zones A1-24 r2: the giver's place on its own map, for a class quest elsewhere"] = function(t)
    local P = N.RoutePickups
    if type(P.GiverPlace) ~= "function" then return t.ok(false, "no P.GiverPlace") end
    local zones = { GetUiMapIdByAreaId = function(area) return ({ [41] = B })[area] end }
    t.eq(P.GiverPlace(zones, { [99] = { { 10, 10 } }, [41] = { { 30, 40 } } }, {}), { map = B, x = 0.3, y = 0.4 })
    t.eq(P.GiverPlace(zones, { [99] = { { 10, 10 } } }, {}), nil, "no mapped area: none")
    t.eq(P.GiverPlace(nil, { [41] = { { 30, 40 } } }, {}), nil)
end

return tests
