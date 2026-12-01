-- Tests for Nav/TrailGraph.lua (A1-20): the outdoor trail graph and its
-- path search, pure, in yards. No client. Compared with Flow
-- Modules/Nav/Nav.lua (graph :165-223, timing :243-276, thinning :281-347,
-- search :382-449, use :3600-3725).
local _, ns = ...

local tests = {}

local function G(t)
    local g = ns.Nav and ns.Nav.TrailGraph
    t.ok(type(g) == "table" and type(g.New) == "function", "Nav/TrailGraph.lua is loaded")
    return g
end

-- A line of points from (x1, y1) to (x2, y2) every step yards, linked in turn.
local function line(TG, g, grid, x1, y1, x2, y2, step, from)
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    local n = math.floor(len / step + 0.5)
    local prev = from
    local ids = {}
    for i = 0, n do
        local id = TG.Add(g, grid, x1 + dx * i / n, y1 + dy * i / n, false)
        if prev and prev ~= id then TG.Link(g, prev, id) end
        prev = id
        ids[#ids + 1] = id
    end
    return ids
end

tests["trail graph: link is undirected and adds no duplicate"] = function(t)
    local TG = G(t); if not TG then return end
    local g = TG.New()
    local grid = TG.Index(g)
    local a = TG.Add(g, grid, 0, 0, false)
    local b = TG.Add(g, grid, 10, 0, false)
    t.eq(TG.Link(g, a, b), true)
    t.eq(TG.Link(g, b, a), false, "the same pair the other way is not added again")
    t.eq(TG.Link(g, a, a), false, "a point is not linked to itself")
    t.eq(#g.adj[a], 1)
    t.eq(#g.adj[b], 1)
    t.eq(g.adj[a][1], b)
    t.eq(g.adj[b][1], a)
end

tests["trail graph: add rounds to 0.1 yd and keeps the indoor mark"] = function(t)
    local TG = G(t); if not TG then return end
    local g = TG.New()
    local grid = TG.Index(g)
    local a = TG.Add(g, grid, 12.345, 6.789, true)
    t.eq(g.x[a], 12.3)
    t.eq(g.y[a], 6.8)
    t.eq(g.indoor[a], true)
end

tests["trail graph: edge seconds kept only at 2 to 40 yd/s"] = function(t)
    local TG = G(t); if not TG then return end
    t.eq(TG.EdgeSeconds(20, 2), 2, "10 yd/s")
    t.eq(TG.EdgeSeconds(20, 10), 10, "2 yd/s, the slowest kept")
    t.eq(TG.EdgeSeconds(40, 1), 1, "40 yd/s, the fastest kept")
    t.eq(TG.EdgeSeconds(20, 11), nil, "under 2 yd/s: a stop, not a walk")
    t.eq(TG.EdgeSeconds(41, 1), nil, "over 40 yd/s: not a walk")
    t.eq(TG.EdgeSeconds(20, 0), nil)
    t.eq(TG.EdgeSeconds(20, nil), nil)
end

tests["trail graph: edge cost is seconds x 7 held to half and four times the yards"] = function(t)
    local TG = G(t); if not TG then return end
    t.eq(TG.EdgeCost(20, nil), 20, "untimed: the yards")
    t.eq(TG.EdgeCost(20, 2), 14, "2 s: 14")
    t.eq(TG.EdgeCost(20, 1), 10, "fast: not under half the yards")
    t.eq(TG.EdgeCost(20, 20), 80, "slow: not over four times the yards")
end

tests["trail graph: the quickest time for a pair is kept"] = function(t)
    local TG = G(t); if not TG then return end
    local g = TG.New()
    local grid = TG.Index(g)
    local a = TG.Add(g, grid, 0, 0, false)
    local b = TG.Add(g, grid, 20, 0, false)
    TG.Link(g, a, b)
    TG.SetTime(g, a, b, 5)
    TG.SetTime(g, b, a, 3)
    TG.SetTime(g, a, b, 4)
    t.eq(TG.Time(g, a, b), 3)
    t.eq(TG.Time(g, b, a), 3)
end

tests["trail graph: nearest finds a point across a grid cell edge"] = function(t)
    local TG = G(t); if not TG then return end
    local g = TG.New()
    local grid = TG.Index(g)
    local a = TG.Add(g, grid, 51, 51, false)
    TG.Add(g, grid, 200, 200, false)
    local i, d = TG.Nearest(g, grid, 49, 49, 8)
    t.eq(i, a, "the point in the next cell")
    t.ok(math.abs(d - math.sqrt(8)) < 1e-6)
    t.eq(TG.Nearest(g, grid, 0, 0, 8), nil, "none within the radius")
    -- An index built again from the saved lists finds the same.
    local again = TG.Index(g)
    t.eq(TG.Nearest(g, again, 49, 49, 8), a)
end

tests["trail graph: search takes the timed-faster of two ways"] = function(t)
    local TG = G(t); if not TG then return end
    local g = TG.New()
    local grid = TG.Index(g)
    local s = TG.Add(g, grid, 0, 0, false)
    local e = TG.Add(g, grid, 100, 0, false)
    -- Short way: straight across, walked slowly (a swamp).
    local short = TG.Add(g, grid, 50, 0, false)
    TG.Link(g, s, short); TG.Link(g, short, e)
    TG.SetTime(g, s, short, 25); TG.SetTime(g, short, e, 25)
    -- Long way: round by a road, ridden.
    local r1 = TG.Add(g, grid, 0, 40, false)
    local r2 = TG.Add(g, grid, 100, 40, false)
    TG.Link(g, s, r1); TG.Link(g, r1, r2); TG.Link(g, r2, e)
    TG.SetTime(g, s, r1, 2); TG.SetTime(g, r1, r2, 5); TG.SetTime(g, r2, e, 2)
    local nodes, yards = TG.Search(g, s, e)
    t.ok(type(nodes) == "table", "a way is found")
    t.eq(#nodes, 4)
    t.eq(nodes[2], r1)
    t.eq(nodes[3], r2)
    t.eq(yards, 180, "the walked length of the way taken")
end

tests["trail graph: search is nil when the way is cut and when the cap is hit"] = function(t)
    local TG = G(t); if not TG then return end
    local g = TG.New()
    local grid = TG.Index(g)
    local ids = line(TG, g, grid, 0, 0, 300, 0, 15)
    local lone = TG.Add(g, grid, 500, 500, false)
    t.eq(TG.Search(g, ids[1], lone), nil, "no link to it")
    local nodes = TG.Search(g, ids[1], ids[#ids])
    t.eq(#nodes, #ids)
    t.eq(TG.Search(g, ids[1], ids[#ids], 5), nil, "the pop cap stops the search")
    local same, yards = TG.Search(g, ids[1], ids[1])
    t.eq(#same, 1)
    t.eq(yards, 0)
end

tests["trail graph: thin drops straight mid points, keeps corners and indoor points, adds times"] = function(t)
    local TG = G(t); if not TG then return end
    local g = TG.New()
    local grid = TG.Index(g)
    local a = TG.Add(g, grid, 0, 0, false)
    local b = TG.Add(g, grid, 15, 0.5, false)     -- on the line: goes
    local c = TG.Add(g, grid, 30, 0, false)       -- the corner: stays
    local d = TG.Add(g, grid, 30, 15, true)       -- indoors: stays
    local e = TG.Add(g, grid, 30, 30, false)
    TG.Link(g, a, b); TG.Link(g, b, c); TG.Link(g, c, d); TG.Link(g, d, e)
    TG.SetTime(g, a, b, 2); TG.SetTime(g, b, c, 3)
    local thin, dropped = TG.Thin(g)
    t.eq(dropped, 1)
    t.eq(#thin.x, 4)
    local ga = TG.Index(thin)
    local na = TG.Nearest(thin, ga, 0, 0, 1)
    local nc = TG.Nearest(thin, ga, 30, 0, 1)
    local nd = TG.Nearest(thin, ga, 30, 15, 1)
    t.ok(na and nc and nd, "the ends, the corner and the indoor point are kept")
    t.eq(TG.Nearest(thin, ga, 15, 0.5, 1), nil, "the straight mid point went")
    t.eq(TG.Time(thin, na, nc), 5, "the two times add")
    t.eq(thin.indoor[nd], true)
    t.eq(#thin.adj[na], 1)
    t.eq(thin.adj[na][1], nc)
end

tests["trail graph: thin keeps a point whose join would pass 45 yd"] = function(t)
    local TG = G(t); if not TG then return end
    local g = TG.New()
    local grid = TG.Index(g)
    local a = TG.Add(g, grid, 0, 0, false)
    local b = TG.Add(g, grid, 30, 0, false)
    local c = TG.Add(g, grid, 60, 0, false)
    TG.Link(g, a, b); TG.Link(g, b, c)
    local thin, dropped = TG.Thin(g)
    t.eq(dropped, 0)
    t.eq(#thin.x, 3)
end

tests["trail graph: worth it at 1.5x outdoors and 20x inside"] = function(t)
    local TG = G(t); if not TG then return end
    t.eq(TG.WorthIt(140, 100, false), true)
    t.eq(TG.WorthIt(160, 100, false), false)
    t.eq(TG.WorthIt(1900, 100, true), true)
    t.eq(TG.WorthIt(2100, 100, true), false)
    t.eq(TG.WorthIt(nil, 100, false), false)
    -- Flow Nav.lua :3609 uses <: a trail exactly at the limit is not worth it.
    t.eq(TG.WorthIt(150, 100, false), false)
    t.eq(TG.WorthIt(2000, 100, true), false)
end

tests["trail graph: heading ok within 60 degrees, or with the lead within 8 yd"] = function(t)
    local TG = G(t); if not TG then return end
    -- here, lead, goal
    t.eq(TG.HeadingOk(0, 0, 30, 0, 100, 50), true, "27 degrees")
    t.eq(TG.HeadingOk(0, 0, 30, 0, 100, 300), false, "72 degrees")
    t.eq(TG.HeadingOk(0, 0, 5, 0, 0, 300), true, "a lead this close always passes")
end

tests["trail graph: the carrot is the furthest route point within 35 yd"] = function(t)
    local TG = G(t); if not TG then return end
    local g = TG.New()
    local grid = TG.Index(g)
    local ids = line(TG, g, grid, 0, 0, 150, 0, 15)
    local at = TG.Advance(g, ids, 1, 31, 1)
    t.eq(at, 3, "the route point nearest the player in the window")
    local carrot = TG.Carrot(g, ids, at, 31, 1)
    t.eq(g.x[ids[carrot]], 60, "60 yd is the last point within 35 yd of 31")
    t.eq(TG.Advance(g, ids, 1, 150, 0), 7, "the window looks only 6 ahead")
end

return tests
