local _, ns = ...
-- Route maps (FLOW-PARITY A1-24 r1, lead section 1115; Zen-3's PLAN 1; Flow
-- Modules/Nav/Nav.lua b657e6e5:797-1335 plans every step across zones): the
-- steps on other maps of your continent become stops of the route, after
-- this map's (Nav/TripRoute.lua T.Plan), instead of lines under it, so the
-- route carries on once this map is done. The leg into another map is the
-- arrow's own (Nav/Travel.lua: flight, gate, crossing), unchanged.
--
-- Pure: the caller hands in where the route leaves off and a corners reader
-- (client.mapCorners). Places are turned into world yards through
-- Nav/Flights.lua ToWorld. A step's place on a map with no corners, or on
-- another continent than the one the route leaves off on, is not placed:
-- it stays a line. Nothing is guessed.
--
--   RM.Order(entries, from, cornersOf) -> placed, left
--     entries  { { stop = { ...the stop... }, choices = { { map, x, y }, ... } } }
--              choices: the step's places on other maps (Questie's away and
--              aways, the learned spots); the nearest on the continent is used
--     from     { map, x, y }: where the route leaves off (its last stop on
--              this map, else the player)
--     placed   the stops, in order: the maps nearest first (the nearest of a
--              map's stops to where the route stands), each map's stops
--              nearest first from there; each stop gets place = { map, x, y },
--              area = { place }, otherMap = true and leg (world yards from
--              the stop before)
--     left     the entries not placed, as handed in
-- Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local RM = {}
N.RouteMaps = RM

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- A place in world yards { cont, x, y }, or nil.
local function world(cornersOf, p)
    if type(p) ~= "table" or p.map == nil or not finite(p.x) or not finite(p.y) then return nil end
    local F = N.Flights
    if type(F) ~= "table" or type(F.ToWorld) ~= "function" then return nil end
    local ok, c = pcall(cornersOf, p.map)
    if not ok or type(c) ~= "table" then return nil end
    local cont, wx, wy = F.ToWorld(c, p.x, p.y)
    if cont == nil then return nil end
    return { cont = cont, x = wx, y = wy }
end

local function apart(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

function RM.Order(entries, from, cornersOf)
    local placed, left = {}, {}
    if type(entries) ~= "table" then return placed, left end
    local start = nil
    if type(cornersOf) == "function" then start = world(cornersOf, from) end
    if start == nil then
        for _, e in ipairs(entries) do left[#left + 1] = e end
        return placed, left
    end
    -- Each entry's place on this continent nearest to where the route
    -- leaves off; by map.
    local groups, order = {}, {}
    for _, e in ipairs(entries) do
        local best, bestW, bestD = nil, nil, nil
        if type(e) == "table" and type(e.choices) == "table" then
            for _, p in ipairs(e.choices) do
                local w = world(cornersOf, p)
                if w and w.cont == start.cont then
                    local d = apart(start, w)
                    if bestD == nil or d < bestD then best, bestW, bestD = p, w, d end
                end
            end
        end
        if best == nil then
            left[#left + 1] = e
        else
            local g = groups[best.map]
            if g == nil then
                g = {}
                groups[best.map] = g
                order[#order + 1] = best.map
            end
            g[#g + 1] = { entry = e, place = best, at = bestW }
        end
    end
    -- The maps nearest first, each map's stops nearest first.
    local cur = start
    while #order > 0 do
        local pick, pickD = nil, nil
        for i, map in ipairs(order) do
            for _, m in ipairs(groups[map]) do
                local d = apart(cur, m.at)
                if pickD == nil or d < pickD then pick, pickD = i, d end
            end
        end
        local map = table.remove(order, pick)
        local g = groups[map]
        while #g > 0 do
            local j, jd = nil, nil
            for i, m in ipairs(g) do
                local d = apart(cur, m.at)
                if jd == nil or d < jd then j, jd = i, d end
            end
            local m = table.remove(g, j)
            local s = m.entry.stop
            s.place = { map = m.place.map, x = m.place.x, y = m.place.y }
            s.area = { { map = m.place.map, x = m.place.x, y = m.place.y } }
            s.otherMap = true
            s.leg = jd
            placed[#placed + 1] = s
            cur = m.at
        end
    end
    return placed, left
end
