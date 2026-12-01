local _, ns = ...
-- Z-Flow outdoor paths (A1-20): the paths the player walks, learned as a
-- trail graph per map (Nav/TrailGraph.lua), and the arrow led along them
-- when a walked way beats the straight line (round a cliff, along a
-- ridge). Learned from the player's own movement only; no route data from
-- anywhere else. Flow's learned graphs (nav.graphs, per continent) are
-- imported by Import/FromFlow.lua but not read here.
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
-- Saved, account P.PATH: { [map] = graph } (TrailGraph's shape, yards).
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

local sqrt = math.sqrt

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function dist(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return sqrt(dx * dx + dy * dy)
end

function P.Declare(k)
    local api = {}
    local ctx
    local grids = {}          -- map -> grid (not saved)
    local lastLook, lastNode  -- { map, x, y, at }; node index
    local lastNodeAt = 0      -- when lastNode was reached
    local route               -- { map, gx, gy, nodes, at, planned }
    local refused = {}        -- goal key -> until
    local thinned = {}        -- map -> true once thinned this session

    local function hold(key, untilAt, t)
        for k2, at in pairs(refused) do
            if at <= t then refused[k2] = nil end
        end
        refused[key] = untilAt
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

    local function valid(g)
        return type(g) == "table" and type(g.x) == "table" and type(g.y) == "table"
            and type(g.adj) == "table" and type(g.t) == "table" and #g.x == #g.y and #g.adj == #g.x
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

    local function here()
        local p = ask("position")
        if type(p) ~= "table" or p.map == nil or not finite(p.x) or not finite(p.y) then return nil end
        local size = ask("mapSize", p.map)
        if type(size) ~= "table" or not (finite(size.w) and finite(size.h) and size.w > 0 and size.h > 0) then
            return nil
        end
        return { map = p.map, x = p.x * size.w, y = p.y * size.h }, size
    end

    function api.look()
        if not ctx then return end
        if not on() then
            lastLook, lastNode = nil, nil
            return
        end
        local p = here()
        if not p or ask("onTaxi") == true or ask("dead") == true or ask("ghost") == true
            or ask("flying") == true then
            lastLook, lastNode = nil, nil
            return
        end
        if ask("moving") == false then return end
        local t = now()
        if lastLook and lastLook.map == p.map and lastLook.x == p.x and lastLook.y == p.y then return end
        if lastLook and (lastLook.map ~= p.map or dist(lastLook.x, lastLook.y, p.x, p.y) > G.MAX_EDGE) then
            lastNode = nil
        end
        lastLook = { map = p.map, x = p.x, y = p.y, at = t }
        local g, grid, all = graph(p.map, true)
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
        if not thinned[p.map] and #g.x >= G.MAX_NODES * P.THIN_AT then
            thinned[p.map] = true
            local thin, dropped, kept = G.Thin(g)
            if dropped > 0 then
                all[p.map] = thin
                grids[p.map] = nil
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
        return { map = p.map, gx = gx, gy = gy, nodes = nodes, at = 1, planned = t }
    end

    -- The step pointed along a walked path, or nil to keep it straight.
    function api.route(step)
        if not ctx or not on() or type(step) ~= "table" or type(step.place) ~= "table" then return nil end
        local place = step.place
        if place.map == nil or not finite(place.x) or not finite(place.y) then return nil end
        local p, size = here()
        if not p or p.map ~= place.map then return nil end
        local gx, gy = place.x * size.w, place.y * size.h
        if dist(p.x, p.y, gx, gy) < G.STRAIGHT then return nil end
        local g, grid = graph(p.map, false)
        if not g then return nil end
        local t = now()
        local key = p.map .. ":" .. math.floor(gx + 0.5) .. ":" .. math.floor(gy + 0.5)
        local heldUntil = refused[key]
        if heldUntil and t < heldUntil then return nil end
        refused[key] = nil
        if route and (route.map ~= p.map or route.gx ~= gx or route.gy ~= gy) then route = nil end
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
        local out = {}
        for name, v in pairs(step) do out[name] = v end
        out.place = { cont = place.cont, map = place.map, x = lx / size.w, y = ly / size.h }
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
            grids, refused, thinned = {}, {}, {}
        end,
    })
    return api
end

ns.trailPaths = P.Declare(ns)
