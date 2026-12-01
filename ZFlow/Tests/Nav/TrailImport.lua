local _, ns = ...

-- A1-20 (b) (lead section 1088; Zen-3's PLAN "A1-20 leftovers"): the paths
-- the player walked in Flow, imported by Import/FromFlow.lua into account
-- learned.places.trails (Flow's nav.graphs: one graph per continent in world
-- yards, Flow Modules/Nav/Nav.lua b657e6e5:165-270), are merged once into
-- the continent graph, with a saved taken mark so a second load adds
-- nothing. Over-full, the graph is thinned. The player's own data (§611).
-- Made-up continent 1, map A (1501) at the world's 0,0, 1000 x 1000 yards.
-- Fails before: the imported trails were never read.

local tests = {}
local function P() return ns.Nav.TrailFollow end
local G = ns.Nav.TrailGraph
local A = 1501

-- A Flow graph: x, y, adj; times t[a][b] with a < b; indoor by point.
local function flowGraph()
    return { x = { 100, 115, 130 }, y = { 500, 500, 500 }, adj = { { 2 }, { 1, 3 }, { 2 } },
             t = { [1] = { [2] = 2 }, [2] = { [3] = 3 } }, indoor = { [3] = true } }
end

local function start(account)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, account or {})
    c.setSaved(ns.id.charDB, {})
    c.setMapSize(A, 1000, 1000)
    c.setMapCorners(A, { cont = 1, ox = 0, oy = 0, ex = 1000, ey = 0, sx = 0, sy = 1000 })
    c.setIndoors(false)
    c.setPosition(A, 0.9, 0.9)
    local k = ns.Kernel({}, c)
    P().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1.1, 2)
    return k, c
end

local function contGraph(k)
    local all = k.store:get("account", P().PATH)
    if type(all) ~= "table" then return nil end
    return all[P().ContKey(1)]
end

local function said(c, text)
    local n = 0
    for _, l in ipairs(c.printed) do
        if tostring(l):find(text, 1, true) then n = n + 1 end
    end
    return n
end

-- ------------------------------------------------------------------ pure
tests["trail import A1-20b: a Flow graph in our shape"] = function(t)
    if type(P().FromFlow) ~= "function" then return t.ok(false, "no TrailFollow.FromFlow") end
    local g = P().FromFlow(flowGraph())
    t.ok(type(g) == "table", "read")
    if type(g) ~= "table" then return end
    t.eq({ #g.x, g.x[2], g.y[2] }, { 3, 115, 500 })
    t.eq(g.adj[2], { 1, 3 })
    t.eq(G.Time(g, 1, 2), 2, "a stretch's time")
    t.eq(G.Time(g, 3, 2), 3, "either way round")
    t.eq(g.indoor[3], true, "indoor kept")
    t.eq(P().FromFlow({ x = { 1 }, y = {} }), nil, "a broken graph: nothing")
    t.eq(P().FromFlow(nil), nil)
end

-- ------------------------------------------------------------------- e2e
tests["trail import A1-20b: merged once into the continent; a second load adds nothing"] = function(t)
    if type(P().TAKEN) ~= "string" then return t.ok(false, "no TrailFollow.TAKEN") end
    local k, c = start({ learned = { places = { trails = { [1] = flowGraph() } } } })
    local g = contGraph(k)
    t.ok(g ~= nil, "a continent graph")
    if not g then return end
    local n = #g.x
    t.ok(n >= 3, "the imported points are in: " .. n)
    t.eq(G.Time(g, 1, 2), 2, "with their times")
    local taken = k.store:get("account", P().TAKEN)
    local mark = nil
    if type(taken) == "table" then mark = taken[1] end
    t.eq(mark, true, "marked taken")
    t.eq(said(c, P().IMPORTED), 1, "said once")
    -- The same saved data, loaded again.
    local k2, c2 = start(c.saved(ns.id.accountDB))
    t.eq(#contGraph(k2).x, n, "nothing added the second time")
    t.eq(said(c2, P().IMPORTED), 0, "not said again")
    t.ok(not P().IMPORTED:find("Flow", 1, true), "the line does not name Flow")
end

tests["trail import A1-20b: no import, no change; an over-full import is thinned"] = function(t)
    if type(P().TAKEN) ~= "string" then return t.ok(false, "no TrailFollow.TAKEN") end
    local k, c = start()
    t.eq(said(c, P().IMPORTED), 0, "nothing imported, nothing said")
    local g = contGraph(k)
    t.ok(g == nil or #g.x <= 1, "only the player's own look")
    -- A grid of points 10 yards apart, joined along its rows: more than the
    -- graph holds before it thins, and mostly straight runs.
    local big = { x = {}, y = {}, adj = {} }
    local count = math.floor(G.MAX_NODES * P().THIN_AT) + 10
    for i = 1, count do
        big.x[i], big.y[i] = 10 + (i % 90) * 10, 10 + math.floor(i / 90) * 10
        big.adj[i] = {}
        if i > 1 then big.adj[i][#big.adj[i] + 1] = i - 1 end
        if i < count then big.adj[i][#big.adj[i] + 1] = i + 1 end
    end
    local k2 = start({ learned = { places = { trails = { [1] = big } } } })
    local g2 = contGraph(k2)
    t.ok(g2 ~= nil, "merged")
    if g2 then t.ok(#g2.x < count, "thinned: " .. #g2.x .. " of " .. count) end
end

-- Lazy's CH1 on (b) (lead section 1091): an import that cannot land whole
-- is not marked taken, so its points are not lost; the graph never passes
-- the cap. 5000 imported points onto a continent with 3000, none joined, so
-- thinning cannot make room. Fails before: the import was marked taken
-- with 2000 of its points left out.
local function loose(n, oy)
    local g = { x = {}, y = {}, adj = {} }
    for i = 1, n do
        g.x[i], g.y[i], g.adj[i] = 10 + (i % 80) * 10, oy + math.floor(i / 80) * 10, {}
    end
    return g
end

tests["trail import A1-20b CH1: an import of 5000 onto 3000 loses no point"] = function(t)
    if type(P().TAKEN) ~= "string" then return t.ok(false, "no TrailFollow.TAKEN") end
    local have = loose(3000, 10)
    have.indoor, have.t = {}, {}
    local k, c = start({ learned = { paths = { [P().ContKey(1)] = have },
        places = { trails = { [1] = loose(5000, 2000) } } } })
    local g = contGraph(k)
    t.ok(g ~= nil and #g.x <= G.MAX_NODES, "never past the cap")
    local taken = k.store:get("account", P().TAKEN)
    local mark = nil
    if type(taken) == "table" then mark = taken[1] end
    t.ok(mark ~= true, "not marked taken: it did not land whole")
    t.eq(said(c, P().IMPORTED), 0, "and not said")
    t.ok(type(k.store:get("account", P().IMPORT_PATH)) == "table", "the imported trails are still there for later")
end

return tests
