local _, ns = ...

-- A1-20 (a) (lead section 1088; Zen-3's PLAN "A1-20 leftovers"; Flow
-- Modules/Nav/Nav.lua b657e6e5:351-360 keeps graph(p.cont) in world yards):
-- one trail graph per continent, in world yards (client.mapCorners and
-- Nav/Flights.lua ToWorld / ToShare), so a path walked across a zone border
-- is one path and the arrow can lead over it. The saved per-map graphs
-- move into their continent once, said once; a map whose corners are not
-- known keeps its own graph. Made-up maps: A (1501) is 700 x 1000 yards at
-- the world's 0,0; B (1502) is 1000 x 1000 yards east of it; C (1503) has
-- no corners. Not tested in game.
-- Fails before: graphs were per map in map yards.

local tests = {}
local function P() return ns.Nav.TrailFollow end
local A, B, C = 1501, 1502, 1503
local CORNERS = {
    [A] = { cont = 1, ox = 0, oy = 0, ex = 700, ey = 0, sx = 0, sy = 1000 },
    [B] = { cont = 1, ox = 700, oy = 0, ex = 1700, ey = 0, sx = 700, sy = 1000 },
}

local function start(saved)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, saved or {})
    c.setSaved(ns.id.charDB, {})
    c.setMapSize(A, 700, 1000); c.setMapSize(B, 1000, 1000); c.setMapSize(C, 1000, 1000)
    c.setMapCorners(A, CORNERS[A]); c.setMapCorners(B, CORNERS[B])
    c.setIndoors(false)
    c.setPosition(A, 0.5, 0.5)
    local k = ns.Kernel({}, c)
    local api = P().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return k, c, api
end

-- The player at world yards (wx, wy): on A west of 700, else on B.
local function at(c, wx, wy)
    if wx < 700 then c.setPosition(A, wx / 700, wy / 1000) else c.setPosition(B, (wx - 700) / 1000, wy / 1000) end
    c.advance(1.1, 2)
end

local function walk(c, corners)
    at(c, corners[1][1], corners[1][2])
    for i = 2, #corners do
        local x0, y0 = corners[i - 1][1], corners[i - 1][2]
        local x1, y1 = corners[i][1], corners[i][2]
        local len = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
        local n = math.max(1, math.ceil(len / 12 - 1e-9))
        for s = 1, n do at(c, x0 + (x1 - x0) * s / n, y0 + (y1 - y0) * s / n) end
    end
end

local function graphs(k)
    local all = k.store:get("account", P().PATH)
    if type(all) ~= "table" then return {} end
    return all
end

local function near(a, b) return type(a) == "number" and math.abs(a - b) < 0.01 end

-- ------------------------------------------------------------------ pure
tests["trail continent A1-20a: a map share to world yards and back"] = function(t)
    if type(P().Frame) ~= "function" then return t.ok(false, "no TrailFollow.Frame") end
    local fa = P().Frame(A, CORNERS[A], { w = 700, h = 1000 })
    t.eq(fa.key, P().ContKey(1))
    local x, y = P().Yards(fa, 0.5, 0.25)
    t.ok(near(x, 350) and near(y, 250), "A's share to world: " .. tostring(x) .. ", " .. tostring(y))
    local sx, sy = P().Share(fa, x, y)
    t.ok(near(sx, 0.5) and near(sy, 0.25), "and back")
    local fb = P().Frame(B, CORNERS[B], { w = 1000, h = 1000 })
    t.eq(fb.key, fa.key, "one continent, one key")
    x, y = P().Yards(fb, 0.1, 0.8)
    t.ok(near(x, 800) and near(y, 800), "B's share to world")
    local fc = P().Frame(C, nil, { w = 1000, h = 1000 })
    t.eq(fc.key, C, "no corners: the map's own key")
    x, y = P().Yards(fc, 0.5, 0.5)
    t.ok(near(x, 500) and near(y, 500), "map yards")
    t.eq(P().Frame(C, nil, nil), nil, "no size either: nothing")
end

-- ------------------------------------------------------------------- e2e
tests["trail continent A1-20a: a walk across a zone border is one graph, and the arrow leads over it"] = function(t)
    if type(P().ContKey) ~= "function" then return t.ok(false, "no TrailFollow.ContKey") end
    local k, c, api = start()
    walk(c, { { 500, 500 }, { 800, 500 }, { 800, 800 } })
    local all = graphs(k)
    t.ok(all[P().ContKey(1)] ~= nil, "one graph for the continent")
    t.eq(all[A], nil, "none for map A")
    t.eq(all[B], nil, "none for map B")
    at(c, 500, 500)
    local out = api.route({ place = { cont = 1, map = B, x = 0.1, y = 0.8 } })
    t.ok(type(out) == "table" and out.trail == true, "led along the walked way into the next zone")
    if type(out) == "table" then
        t.eq(out.place.map, A, "the lead is said on the player's map")
        local wx = out.place.x * 700
        t.ok(wx > 500 and wx <= 820, "the lead is east along the walked way: " .. tostring(wx))
        t.ok(math.abs(out.place.y * 1000 - 500) < 15, "on the walked line: " .. tostring(out.place.y))
    end
end

tests["trail continent A1-20a: the saved per-map graphs move once, said once; no corners stay"] = function(t)
    if type(P().ContKey) ~= "function" then return t.ok(false, "no TrailFollow.ContKey") end
    local old = {
        x = { 100, 200 }, y = { 500, 500 }, adj = { { 2 }, { 1 } }, indoor = {}, t = { ["1:2"] = 12 },
    }
    local keep = { x = { 10 }, y = { 10 }, adj = { {} }, indoor = {}, t = {} }
    local k, c = start({ learned = { paths = { [A] = old, [C] = keep } } })
    local before = #c.printed
    c.advance(1.1, 2)
    local all = graphs(k)
    local g = all[P().ContKey(1)]
    t.ok(g ~= nil, "moved into the continent")
    t.eq(all[A], nil, "the map's own graph is gone")
    t.ok(all[C] ~= nil, "a map with no corners keeps its own")
    if g then
        t.ok(near(g.x[1], 100) and near(g.y[1], 500), "the points in world yards (A is at 0,0)")
        t.eq(ns.Nav.TrailGraph.Time(g, 1, 2), 12, "the stretch's time kept")
    end
    local said = 0
    for i = before + 1, #c.printed do
        if tostring(c.printed[i]):find(P().MOVED, 1, true) then said = said + 1 end
    end
    t.eq(said, 1, "said once")
    c.advance(3.3, 6)
    local again = 0
    for i = before + 1, #c.printed do
        if tostring(c.printed[i]):find(P().MOVED, 1, true) then again = again + 1 end
    end
    t.eq(again, 1, "not again")
end

tests["trail continent A1-20a: on a map with no corners the graph stays per map"] = function(t)
    if type(P().ContKey) ~= "function" then return t.ok(false, "no TrailFollow.ContKey") end
    local k, c = start()
    c.setPosition(C, 0.2, 0.2)
    c.advance(1.1, 2)
    c.setPosition(C, 0.25, 0.2)
    c.advance(1.1, 2)
    local all = graphs(k)
    t.ok(all[C] ~= nil, "learned per map")
    t.eq(all[P().ContKey(1)], nil, "nothing guessed into a continent")
end

-- Lazy's CH1 (lead section 1091): the cap (G.MAX_NODES) never loses points
-- for good. A per-map graph is dropped only when every point of it landed
-- in the continent graph; the sum is thinned first when it would pass
-- G.MAX_NODES * P.THIN_AT. Two maps of 4000 points on one continent:
-- the points are not joined, so thinning (which drops only points with
-- two links) cannot make room, and the second map must stay as it was.
-- Fails before: the second map's graph was dropped with 2000 points lost.
local function loose(n, ox)
    local g = { x = {}, y = {}, adj = {}, indoor = {}, t = {} }
    for i = 1, n do
        g.x[i], g.y[i], g.adj[i] = ox + (i % 60) * 10, 10 + math.floor(i / 60) * 10, {}
    end
    return g
end

local function widthOf(map)
    if map == A then return 700 end
    return 1000
end

tests["trail continent A1-20a CH1: two maps of 4000 on one continent lose no point at the cap"] = function(t)
    if type(P().ContKey) ~= "function" then return t.ok(false, "no TrailFollow.ContKey") end
    local G = ns.Nav.TrailGraph
    local ga, gb = loose(4000, 10), loose(4000, 10)
    local k, c = start({ learned = { paths = { [A] = ga, [B] = gb } } })
    -- The move runs at the first look (P.EVERY), not at boot (lead section
    -- 1094: White saw no continent graph because no look had run yet).
    c.advance(P().EVERY + 0.1, 2)
    local all = graphs(k)
    local cont = all[P().ContKey(1)]
    t.ok(cont ~= nil, "a continent graph")
    if not cont then return end
    t.ok(#cont.x <= G.MAX_NODES, "never past the cap: " .. #cont.x)
    -- Each map either moved whole, or is still saved as it was.
    for _, map in ipairs({ A, B }) do
        local kept = all[map]
        if kept ~= nil then
            t.eq(#kept.x, 4000, "map " .. map .. " kept whole")
        else
            local w = widthOf(map)
            local f = P().Frame(map, CORNERS[map], { w = w, h = 1000 })
            local src = gb
            if map == A then src = ga end
            for _, i in ipairs({ 1, 4000 }) do
                local x, y = P().Yards(f, src.x[i] / w, src.y[i] / 1000)
                local grid = G.Index(cont)
                t.ok(G.Nearest(cont, grid, x, y, G.SNAP) ~= nil, "map " .. map .. " point " .. i .. " landed")
            end
        end
    end
    t.ok(all[A] ~= nil or all[B] ~= nil, "both cannot fit: one map stays saved per map")
end

-- Lazy's N2 (lead section 1094): when the move thinned the continent graph
-- to make room, that graph counts as thinned this session, as one look's
-- thinning does (api.look :331), so it is not thinned again at once.
-- A saved continent graph of 4000 points in one straight line (thinnable)
-- and a map of 1000 loose points: 5000 passes G.MAX_NODES * P.THIN_AT.
-- Fails before: move() never set thinned[key] (no api.thinned either).
local function line(n, y)
    local g = { x = {}, y = {}, adj = {}, indoor = {}, t = {} }
    for i = 1, n do
        g.x[i], g.y[i], g.adj[i] = 5000 + i * 10, y, {}
        if i > 1 then
            g.adj[i][#g.adj[i] + 1] = i - 1
            g.adj[i - 1][#g.adj[i - 1] + 1] = i
        end
    end
    return g
end

tests["trail continent A1-20a N2: a move that thinned the continent graph marks it thinned"] = function(t)
    if type(P().ContKey) ~= "function" then return t.ok(false, "no TrailFollow.ContKey") end
    local key = P().ContKey(1)
    local k, c, api = start({ learned = { paths = { [key] = line(4000, 2000), [A] = loose(1000, 10) } } })
    if type(api.thinned) ~= "function" then return t.ok(false, "no api.thinned") end
    t.eq(api.thinned(key), false, "nothing thinned before the first look")
    c.advance(P().EVERY + 0.1, 2)
    local all = graphs(k)
    t.eq(all[A], nil, "the map moved whole")
    local cont = all[key]
    t.ok(cont ~= nil and #cont.x < 5000, "the continent graph was thinned to make room")
    t.eq(api.thinned(key), true, "and counts as thinned this session")
end

return tests
