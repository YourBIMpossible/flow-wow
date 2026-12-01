local _, ns = ...
-- Z-Flow outdoor paths (A1-20): the paths the player walks, learned as a
-- trail graph per map (Nav/TrailGraph.lua), and the arrow led along them
-- when a walked way beats the straight line (round a cliff, along a
-- ridge). Learned from the player's own movement only; no route data from
-- anywhere else. A1-20 (b): the player's own walked paths from Flow
-- (nav.graphs, per continent in world yards, imported by
-- Import/FromFlow.lua into account P.IMPORT_PATH) are merged once into the
-- continent graphs (P.FromFlow, P.Merge), each continent marked taken in
-- account P.TAKEN so a second load adds nothing. P.Merge thins first and
-- lands all or nothing, so a continent is marked taken only when every
-- point landed (one that does not fit is tried again a later session).
-- P.IMPORTED is said once when any came in.
--
-- LOOK ONLY. Nothing moves, targets or acts for the player; the arrow
-- only points.
--
-- Learning (a look every P.EVERY seconds while P.SETTING is on): the
-- player's spot in yards on the map (client.position() times
-- client.mapSize()). No look on a taxi, dead, as a ghost, or standing
-- still. A look while flying (client.flying() true) records no point and
-- breaks the stretch; a look while client.moving() is false records no
-- point (an unknown read, nil, is neither). A new point every G.SPACING
-- yards, the same point when one is within G.SNAP; each point joined to
-- the one before, with the seconds the stretch took when that is a walk
-- (G.EdgeSeconds). A move of more than G.MAX_EDGE yards between two looks
-- (a port) or a new map breaks the stretch. Points are
-- learned indoors too, as Flow does (Nav.lua :369-372), and marked indoor
-- when client.indoors() is true, so G.Thin keeps them and G.WorthIt allows
-- the longer cave ways. At 0.8 of G.MAX_NODES the map's graph is thinned
-- (G.Thin), once per map per session (Flow thins once at load); the last
-- point is carried over to the thinned graph so the walk stays joined.
--
-- Saved, account P.PATH: { [key] = graph } (TrailGraph's shape, yards).
--
-- A1-20 (a) (lead section 1088; Flow Modules/Nav/Nav.lua b657e6e5:351-360,
-- graph(p.cont) in world yards): one graph per CONTINENT, key
-- P.ContKey(cont), in world yards through client.mapCorners
-- (Nav/Flights.lua ToWorld / ToShare), so a walk across a zone border is
-- one stretch and a target in the next zone of the same continent can be
-- led to. A map whose corners are not known keeps its own graph, key the
-- map, in map yards, as before. The lead is said on the player's own map
-- (its share may lie past the map's edge near a border).
-- The per-map graphs saved before move into their continent once (the
-- first look of a session that can read their corners), with their links
-- and times; P.MOVED is said once when any moved. A map with no corners
-- stays as it is. The move is tried once a session (Lazy's N1): a map whose
-- corners are not read yet, or a graph that would not fit whole, moves at
-- a later session.
--   P.ContKey(cont) -> key;  P.Frame(map, corners, size) -> frame | nil
--   P.Yards(frame, sx, sy) -> x, y;  P.Share(frame, x, y) -> sx, sy
--   P.Merge(into, grid, from, convert) -> ok, added, graph (convert(x, y)
--     -> x, y in into's yards, or nil to leave the point out). Pure.
--     Lazy's CH1 (lead section 1091): no point is lost to the cap. When
--     the two together would pass G.MAX_NODES * P.THIN_AT, both are thinned
--     first (G.Thin; into's thinned copy is the graph handed back). When
--     they still would not fit under G.MAX_NODES nothing is merged and ok
--     is false: the caller keeps the source as it was. ok is true only
--     when every point of the thinned source landed (Lazy's N1, lead
--     section 1094): a point G.Thin took off a straight run is not one
--     the walk needs, so the source counts as moved whole.
--
-- Following: P.Route(step) via Route (Nav/Trails.lua asks it after its
-- cave rule). A target on the player's map at least G.STRAIGHT yards off,
-- the player within G.START_R of a point, the target within G.END_R of
-- one, a walked way found (G.Search) no longer than G.WorthIt allows, and
-- the lead within G.HEADING degrees: the step points at the lead
-- (G.Carrot) and is marked trail = true. A refused lead keeps that target
-- straight for G.HEADING_OFF seconds; a target with no worthwhile way is
-- not searched again for G.REPLAN seconds. Held targets are let go when
-- their time is up. Off the route by G.OFF_PATH yards,
-- the way is planned again (at most every G.REPLAN seconds). Within
-- G.ARRIVED yards of the route's end the arrow goes straight.
-- Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local G = N.TrailGraph

local P = {}
N.TrailFollow = P

P.NAME = "trailPaths"
P.SETTING = "nav.arrowPaths"
P.PATH = "learned.paths"
P.EVERY = 1
P.THIN_AT = 0.8
P.MOVED = "Your walked paths are now kept for each continent, so a path that crosses a zone border is one path."
P.IMPORT_PATH = "learned.places.trails"
P.TAKEN = "learned.pathsTaken"       -- account: { [cont] = true } once merged
P.IMPORTED = "The paths you walked before are in now: the arrow can lead along them."

local sqrt = math.sqrt

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return sqrt(dx * dx + dy * dy)
end

local function valid(g)
    return type(g) == "table" and type(g.x) == "table" and type(g.y) == "table"
        and type(g.adj) == "table" and type(g.t) == "table" and #g.x == #g.y and #g.adj == #g.x
end

local function sized(size)
    return type(size) == "table" and finite(size.w) and finite(size.h) and size.w > 0 and size.h > 0
end

function P.ContKey(cont) return "cont:" .. tostring(cont) end

function P.Frame(map, corners, size)
    local F = N.Flights
    if type(corners) == "table" and type(F) == "table" and type(F.ToWorld) == "function" then
        local cont = F.ToWorld(corners, 0, 0)
        if cont ~= nil then return { key = P.ContKey(cont), map = map, cont = cont, corners = corners } end
    end
    if sized(size) then return { key = map, map = map, size = size } end
    return nil
end

function P.Yards(f, sx, sy)
    if f.corners then
        local _, wx, wy = N.Flights.ToWorld(f.corners, sx, sy)
        return wx, wy
    end
    return sx * f.size.w, sy * f.size.h
end

function P.Share(f, x, y)
    if f.corners then return N.Flights.ToShare(f.corners, x, y) end
    return x / f.size.w, y / f.size.h
end

-- A1-20 (b), pure: Flow's graph ({ x, y, adj, t = { [a] = { [b] =
-- seconds } } with a < b, indoor = { [i] = true } }, Flow Modules/Nav/Nav.lua
-- b657e6e5:165-270) in TrailGraph's shape, or nil when it is not whole.
function P.FromFlow(fg)
    if type(fg) ~= "table" or type(fg.x) ~= "table" or type(fg.y) ~= "table" or type(fg.adj) ~= "table" then
        return nil
    end
    local n = #fg.x
    if #fg.y ~= n then return nil end
    local g = G.New()
    for i = 1, n do
        if not finite(fg.x[i]) or not finite(fg.y[i]) then return nil end
        g.x[i], g.y[i], g.adj[i] = fg.x[i], fg.y[i], {}
        local list = fg.adj[i]
        if type(list) == "table" then
            for _, j in ipairs(list) do
                if type(j) == "number" and j >= 1 and j <= n and j ~= i then g.adj[i][#g.adj[i] + 1] = j end
            end
        end
        if type(fg.indoor) == "table" and fg.indoor[i] then g.indoor[i] = true end
    end
    if type(fg.t) == "table" then
        for a, row in pairs(fg.t) do
            if type(a) == "number" and type(row) == "table" then
                for b, seconds in pairs(row) do
                    if type(b) == "number" and finite(seconds) and g.x[a] and g.x[b] then G.SetTime(g, a, b, seconds) end
                end
            end
        end
    end
    return g
end

function P.Merge(into, grid, from, convert)
    if not valid(into) or not valid(from) or type(convert) ~= "function" then return false, 0, into end
    if #into.x + #from.x > G.MAX_NODES * P.THIN_AT then
        local thin, dropped = G.Thin(into)
        if dropped > 0 and valid(thin) then into, grid = thin, G.Index(thin) end
        local small = G.Thin(from)
        if valid(small) then from = small end
    end
    if #into.x + #from.x > G.MAX_NODES then return false, 0, into end
    local at, added = {}, 0
    for i = 1, #from.x do
        local x, y = convert(from.x[i], from.y[i])
        if finite(x) and finite(y) then
            local j = G.Nearest(into, grid, x, y, G.SNAP)
            if not j then
                local indoor = type(from.indoor) == "table" and from.indoor[i] == true
                j = G.Add(into, grid, x, y, indoor)
                if j then added = added + 1 end
            end
            at[i] = j
        else
            at[i] = false   -- no place to put it: left out, not lost to the cap
        end
    end
    for i = 1, #from.x do
        local list = from.adj[i]
        if type(list) == "table" then
            for _, nb in ipairs(list) do
                if nb > i and at[i] and at[nb] and at[i] ~= at[nb] then
                    G.Link(into, at[i], at[nb])
                    local seconds = G.Time(from, i, nb)
                    if finite(seconds) then G.SetTime(into, at[i], at[nb], seconds) end
                end
            end
        end
    end
    for i = 1, #from.x do
        if at[i] == nil then return false, added, into end
    end
    return true, added, into
end

function P.Declare(k)
    local api = {}
    local ctx
    local grids = {}          -- map -> grid (not saved)
    local lastLook, lastNode  -- { map, x, y, at }; node index
    local lastNodeAt = 0      -- when lastNode was reached
    local route               -- { key, gx, gy, nodes, at, planned }
    local refused = {}        -- goal key -> until
    local thinned = {}        -- graph key -> true once thinned this session
    local moved = false       -- A1-20 (a): the per-map graphs looked at this session

    local function hold(key, untilAt, t)
        for k2, at in pairs(refused) do
            if at <= t then refused[k2] = nil end
        end
        refused[key] = untilAt
    end

    -- Was the graph under `key` thinned this session (tests; Lazy's N2)?
    function api.thinned(key)
        return thinned[key] == true
    end

    -- How many targets are held now (tests).
    function api.held()
        local n = 0
        for _ in pairs(refused) do n = n + 1 end
        return n
    end

    local function ask(name, ...)
        local client = ctx and ctx.client
        if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
        local ok, v = pcall(client[name], ...)
        if ok then return v end
        return nil
    end

    local function on()
        if not ctx then return false end
        local ok, v = pcall(ctx.settings.get, ctx.settings, P.SETTING)
        return not (ok and v == false)
    end

    local function now()
        local t = ask("now")
        if finite(t) then return t end
        return 0
    end

    local function saved(make)
        if not ctx then return nil end
        local ok, v = pcall(ctx.store.get, ctx.store, "account", P.PATH)
        if ok and type(v) == "table" then return v end
        if not make then return nil end
        ctx.store:set("account", P.PATH, {})
        local ok2, v2 = pcall(ctx.store.get, ctx.store, "account", P.PATH)
        if ok2 and type(v2) == "table" then return v2 end
        return nil
    end

    local function graph(map, make)
        local all = saved(make)
        if not all then return nil end
        local g = all[map]
        if not valid(g) then
            if not make then return nil end
            g = G.New()
            all[map] = g
            grids[map] = nil
        end
        if type(g.indoor) ~= "table" then g.indoor = {} end
        if not grids[map] then grids[map] = G.Index(g) end
        return g, grids[map], all
    end

    local function frameOf(map)
        return P.Frame(map, ask("mapCorners", map), ask("mapSize", map))
    end

    -- The player in the graph's yards, and the frame of the player's map.
    local function here()
        local p = ask("position")
        if type(p) ~= "table" or p.map == nil or not finite(p.x) or not finite(p.y) then return nil end
        local f = frameOf(p.map)
        if not f then return nil end
        local x, y = P.Yards(f, p.x, p.y)
        if not finite(x) or not finite(y) then return nil end
        return { key = f.key, map = p.map, x = x, y = y }, f
    end

    local function tell(line)
        local c = ctx and ctx.client
        if type(c) ~= "table" or type(c.print) ~= "function" then return end
        local id = k.id or ns.id
        pcall(c.print, id.title .. ": " .. tostring(line))
    end

    -- A1-20 (a): the graphs saved per map move into their continent, once.
    local function move()
        local all = saved(false)
        local todo = {}
        if all then
            for key, g in pairs(all) do
                if type(key) == "number" and valid(g) then todo[#todo + 1] = key end
            end
        end
        local any = false
        for _, map in ipairs(todo) do
            local size = ask("mapSize", map)
            local f = frameOf(map)
            if f and f.corners and sized(size) then
                local into, grid, store = graph(f.key, true)
                if into then
                    local ok, _, now = P.Merge(into, grid, all[map],
                        function(x, y) return P.Yards(f, x / size.w, y / size.h) end)
                    if now ~= into then
                        -- P.Merge thinned the continent graph to make room:
                        -- it counts as thinned this session, as a look's
                        -- thinning does (Lazy's N2, lead section 1094).
                        store[f.key] = now
                        grids[f.key] = nil
                        thinned[f.key] = true
                    end
                    -- Only a graph that landed whole is dropped (Lazy's CH1).
                    if ok then
                        all[map] = nil
                        grids[map] = nil
                        any = true
                    end
                end
            end
        end
        if any then tell(P.MOVED) end
        -- A1-20 (b): the paths walked in Flow, once per continent.
        local okI, imported = pcall(ctx.store.get, ctx.store, "account", P.IMPORT_PATH)
        if not okI or type(imported) ~= "table" then return end
        local okT, was = pcall(ctx.store.get, ctx.store, "account", P.TAKEN)
        local taken = {}
        if okT and type(was) == "table" then
            for cont, v in pairs(was) do taken[cont] = v end
        end
        local took = false
        for cont, fg in pairs(imported) do
            if taken[cont] ~= true then
                local from = P.FromFlow(fg)
                local key = P.ContKey(cont)
                local into, grid, store = nil, nil, nil
                if from then into, grid, store = graph(key, true) end
                if into then
                    -- P.Merge thins first and lands all or nothing (Lazy's
                    -- CH1): taken only when every point landed.
                    local ok, _, now = P.Merge(into, grid, from, function(x, y) return x, y end)
                    if now ~= into then
                        store[key] = now
                        grids[key] = nil
                        thinned[key] = true
                    end
                    if ok then
                        taken[cont] = true
                        took = true
                    end
                end
            end
        end
        if took then
            pcall(ctx.store.set, ctx.store, "account", P.TAKEN, taken)
            tell(P.IMPORTED)
        end
    end

    function api.look()
        if not ctx then return end
        if not on() then
            lastLook, lastNode = nil, nil
            return
        end
        if not moved then
            moved = true
            move()
        end
        local p = here()
        if not p or ask("onTaxi") == true or ask("dead") == true or ask("ghost") == true
            or ask("flying") == true then
            lastLook, lastNode = nil, nil
            return
        end
        if ask("moving") == false then return end
        local t = now()
        if lastLook and lastLook.key == p.key and lastLook.x == p.x and lastLook.y == p.y then return end
        -- One continent is one graph: a new map on it keeps the stretch.
        if lastLook and (lastLook.key ~= p.key or dist(lastLook.x, lastLook.y, p.x, p.y) > G.MAX_EDGE) then
            lastNode = nil
        end
        lastLook = { key = p.key, x = p.x, y = p.y, at = t }
        local g, grid, all = graph(p.key, true)
        if not g then return end
        if lastNode and not g.x[lastNode] then lastNode = nil end
        if lastNode and dist(g.x[lastNode], g.y[lastNode], p.x, p.y) < G.SPACING then return end
        local i = G.Nearest(g, grid, p.x, p.y, G.SNAP)
        if not i then i = G.Add(g, grid, p.x, p.y, ask("indoors") == true) end
        if not i then return end
        if lastNode and lastNode ~= i then
            G.Link(g, lastNode, i)
            local seconds = G.EdgeSeconds(G.Dist(g, lastNode, i), t - lastNodeAt)
            if seconds then G.SetTime(g, lastNode, i, seconds) end
        end
        lastNode, lastNodeAt = i, t
        if not thinned[p.key] and #g.x >= G.MAX_NODES * P.THIN_AT then
            thinned[p.key] = true
            local thin, dropped, kept = G.Thin(g)
            if dropped > 0 then
                all[p.key] = thin
                grids[p.key] = nil
                lastNode = kept[lastNode]
                route = nil
            end
        end
    end

    local function plan(g, grid, p, gx, gy, t)
        local s = G.Nearest(g, grid, p.x, p.y, G.START_R)
        local e = G.Nearest(g, grid, gx, gy, G.END_R)
        if not s or not e then return nil end
        local nodes, yards = G.Search(g, s, e)
        if not nodes then return nil end
        local trail = dist(p.x, p.y, g.x[s], g.y[s]) + yards + dist(g.x[e], g.y[e], gx, gy)
        local inside = ask("indoors") == true
        if not G.WorthIt(trail, dist(p.x, p.y, gx, gy), inside) then return nil end
        return { key = p.key, gx = gx, gy = gy, nodes = nodes, at = 1, planned = t }
    end

    -- The step pointed along a walked path, or nil to keep it straight.
    function api.route(step)
        if not ctx or not on() or type(step) ~= "table" or type(step.place) ~= "table" then return nil end
        local place = step.place
        if place.map == nil or not finite(place.x) or not finite(place.y) then return nil end
        local p, f = here()
        if not p then return nil end
        -- A1-20 (a): a target on another map of the same continent too.
        local tf = f
        if place.map ~= p.map then tf = frameOf(place.map) end
        if not tf or tf.key ~= p.key then return nil end
        local gx, gy = P.Yards(tf, place.x, place.y)
        if not finite(gx) or not finite(gy) then return nil end
        if dist(p.x, p.y, gx, gy) < G.STRAIGHT then return nil end
        local g, grid = graph(p.key, false)
        if not g then return nil end
        local t = now()
        local key = tostring(p.key) .. ":" .. math.floor(gx + 0.5) .. ":" .. math.floor(gy + 0.5)
        local heldUntil = refused[key]
        if heldUntil and t < heldUntil then return nil end
        refused[key] = nil
        if route and (route.key ~= p.key or route.gx ~= gx or route.gy ~= gy) then route = nil end
        if route then
            route.at = G.Advance(g, route.nodes, route.at, p.x, p.y)
            local n = route.nodes[route.at]
            if not g.x[n] or dist(g.x[n], g.y[n], p.x, p.y) > G.OFF_PATH then
                if t - route.planned < G.REPLAN then return nil end
                route = nil
            end
        end
        if not route then
            route = plan(g, grid, p, gx, gy, t)
            if not route then
                hold(key, t + G.REPLAN, t)
                return nil
            end
            route.at = G.Advance(g, route.nodes, 1, p.x, p.y)
        end
        local last = route.nodes[#route.nodes]
        if dist(g.x[last], g.y[last], p.x, p.y) <= G.ARRIVED then return nil end
        local lead = route.nodes[G.Carrot(g, route.nodes, route.at, p.x, p.y)]
        local lx, ly = g.x[lead], g.y[lead]
        if not G.HeadingOk(p.x, p.y, lx, ly, gx, gy) then
            hold(key, t + G.HEADING_OFF, t)
            route = nil
            return nil
        end
        -- The lead on the player's own map.
        local sx, sy = P.Share(f, lx, ly)
        if not finite(sx) or not finite(sy) then return nil end
        local out = {}
        for name, v in pairs(step) do out[name] = v end
        out.place = { cont = place.cont, map = p.map, x = sx, y = sy }
        out.trail = true
        return out
    end

    k:Setting({ key = P.SETTING, scope = "account", type = "bool", default = true,
        label = "Arrow follows paths you've walked", group = "travel.route",
        help = "Remembers the paths you walk; when a path you walked is the better way to the arrow's target (round a cliff, along a ridge), the arrow leads along it instead of straight.",
        synonyms = { "path", "trail", "route", "walked", "learn" } })

    k:Module({
        name = P.NAME,
        needs = { "client", "store", "settings" },
        provides = {
            Route = function(step) return api.route(step) end,
        },
        ticks = { { every = P.EVERY, when = "always", run = function() api.look() end } },
        start = function(c) ctx = c end,
        stop = function()
            lastLook, lastNode, route = nil, nil, nil
            grids, refused, thinned, moved = {}, {}, {}, false
        end,
    })
    return api
end

ns.trailPaths = P.Declare(ns)
