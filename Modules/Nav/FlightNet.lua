-- The flight network as the game flies it (0.35.625).
--
-- "Make it work like you were at a flight master ... click on the one, and
-- then they can hover over any other one, and it shows the route that it's
-- going to take from flight master A to B to C to D." Flow's world map drew
-- a straight line between any two flight paths you have (Zoram'gar to Sun
-- Rock), but the game flies that one through the Crossroads. Each time you
-- open a flight map the game says, for every place you can fly to, the stops
-- on the way (GetNumRoutes, TaxiGetNodeSlot). Flow keeps:
--   ns.db.flightRoutes (per character, it depends on the paths you have):
--     [from][to] = { from, stop, ..., to }, the game's own answer;
--   ns.db.flightHops (the whole account, it's the game's map): [a][b] = true
--     for each two flight masters a flight goes between without a stop.
-- From another flight master than the ones you've opened a map at, the route
-- is the shortest way over the connections Flow has seen, through flight
-- paths you have (marked a guess). The world map (MapFlights.lua) draws it,
-- and flight times (Nav.lua N.FlightSeconds) are guessed along it.

local _, ns = ...
local FN = {}
ns.flightNet = FN

ns:OnLoad(function(saved)
    saved.flightHops = saved.flightHops or {}
    saved.flightRoutes = saved.flightRoutes or {}
end)
ns:PerCharacter("flightRoutes")

FN.gen = 0   -- bumped when Flow learns something: the kept answers are worked out again

local function dist(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

-- Pure: remember what one flight map said. hops, routes: the saved tables;
-- from: the flight master whose map it is; list: { [to] = { from, ..., to } }.
-- The row of `from` is replaced (the game's answer now), connections only
-- added. -> how many connections were new
function FN.Learn(hops, routes, from, list)
    if not (hops and routes and from and type(list) == "table") then return 0 end
    local new = 0
    local function link(a, b)
        if a == b then return end
        hops[a] = hops[a] or {}
        if not hops[a][b] then hops[a][b] = true; new = new + 1 end
    end
    local row = {}
    for to, path in pairs(list) do
        if type(path) == "table" and #path >= 2 and path[1] == from and path[#path] == to then
            local copy = {}
            for i, name in ipairs(path) do copy[i] = name end
            row[to] = copy
            for i = 1, #path - 1 do link(path[i], path[i + 1]); link(path[i + 1], path[i]) end
        end
    end
    routes[from] = row
    return new
end

-- Pure: the stops from one flight master to another.
--   routes, hops: as above; pos(name) -> { cont, wx, wy } of a flight path you
--   have (nil: you don't have it, no route goes through it).
-- -> { from, ..., to }, "game" (what the game said at `from`, or at `to` the
-- other way) | "guess" (the shortest way over the connections seen); or nil.
function FN.Path(from, to, routes, hops, pos)
    if not (from and to) or from == to then return nil end
    local row = routes and routes[from]
    if row and row[to] then return row[to], "game" end
    local back = routes and routes[to] and routes[to][from]
    if back then
        local out = {}
        for i = #back, 1, -1 do out[#out + 1] = back[i] end
        return out, "game"
    end
    if not (hops and pos) then return nil end
    local a, b = pos(from), pos(to)
    if not (a and b and a.cont == b.cont) then return nil end
    -- Dijkstra over the connections between flight paths you have, in yards.
    local best, prev, done = { [from] = 0 }, {}, {}
    while true do
        local u, ud
        for name, d in pairs(best) do
            if not done[name] and (not ud or d < ud) then u, ud = name, d end
        end
        if not u or u == to then break end
        done[u] = true
        local pu = pos(u)
        for v in pairs(hops[u] or {}) do
            local pv = not done[v] and pos(v)
            if pu and pv and pv.cont == pu.cont then
                local d = ud + dist(pu.wx, pu.wy, pv.wx, pv.wy)
                if not best[v] or d < best[v] then best[v], prev[v] = d, u end
            end
        end
    end
    if not best[to] then return nil end
    local out, at = {}, to
    while at do
        table.insert(out, 1, at)
        at = prev[at]
    end
    return out, "guess"
end

-- Pure: the yards flown along a route (each stretch in a straight line), or
-- nil when a stop's place isn't known.
function FN.Yards(path, pos)
    if not (path and #path >= 2) then return nil end
    local total = 0
    for i = 1, #path - 1 do
        local a, b = pos(path[i]), pos(path[i + 1])
        if not (a and b and a.cont == b.cont) then return nil end
        total = total + dist(a.wx, a.wy, b.wx, b.wy)
    end
    return total
end

-- Pure: a flight master's short name ("Crossroads" of "Crossroads, The Barrens").
local function short(name) return (tostring(name or "?"):match("^([^,]+)")) end
FN.Short = short

-- Pure: the stops on the way in words: "direct", "via Crossroads",
-- "via Crossroads and Camp Taurajo", "via Crossroads, Camp Taurajo and Ratchet".
function FN.Via(path)
    if not (path and #path >= 2) then return nil end
    if #path == 2 then return "direct" end
    local mid = {}
    for i = 2, #path - 1 do mid[#mid + 1] = short(path[i]) end
    if #mid == 1 then return "via " .. mid[1] end
    return "via " .. table.concat(mid, ", ", 1, #mid - 1) .. " and " .. mid[#mid]
end

-- Pure: the whole route, "Zoram'gar Outpost > Crossroads > Sun Rock Retreat".
function FN.Line(path)
    local out = {}
    for i, name in ipairs(path or {}) do out[i] = short(name) end
    return table.concat(out, " > ")
end

-- Where a flight path you have is (nil: you don't have it).
local function posNow(name)
    local f = ns.db and ns.db.flights and ns.db.flights[name]
    return (type(f) == "table" and f.wx) and f or nil
end
FN.Pos = posNow

-- The route between two flight paths you have, kept until Flow learns
-- something (the planner asks for the same pairs many times a plan).
local kept, keptGen = {}, nil
function FN.Route(from, to)
    if not (from and to and ns.db) then return nil end
    local gen = tostring(FN.gen) .. ":" .. tostring(ns.nav and ns.nav.flightGen or 0) .. ":" .. tostring(ns.db.flights)
        .. ":" .. tostring(ns.db.flightRoutes) .. ":" .. tostring(ns.db.flightHops)
    if keptGen ~= gen then kept, keptGen = {}, gen end
    local k = from .. ">" .. to
    local c = kept[k]
    if c == nil then
        local path, how = FN.Path(from, to, ns.db.flightRoutes, ns.db.flightHops, posNow)
        c = path and { path = path, how = how, yards = FN.Yards(path, posNow) } or false
        kept[k] = c
    end
    if not c then return nil end
    return c.path, c.how, c.yards
end

-------------------------------------------------------------------------------
-- Reading the open flight map.
-------------------------------------------------------------------------------

-- -> { [to] = { here, ..., to } }, here, why (nil list: the reason, for the log)
-- (0.35.685) Which numbering the game's route questions use. Every flight map read so far gave "0
-- connection(s): 10 didn't add up, e.g. Thunder Bluff (slot 1): 1 hop(s), the game named slots 4":
-- a one-stop flight's stop IS where it goes, so the game counts its places in another order than the
-- one Flow took its names from. The places are numbered three ways (the old flight-map list, the new
-- one's own slot numbers, the new one's order); Flow reads the routes with each and keeps the
-- numbering under which they add up, and says which in the log.
function FN.NameTables()
    local tables, here = {}, nil
    local map = GetTaxiMapID and GetTaxiMapID()
    if C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and map then
        local st = Enum and Enum.FlightPathState
        local ok, list = pcall(C_TaxiMap.GetAllTaxiNodes, map)
        local bySlot, byOrder = {}, {}
        for i, n in ipairs(ok and list or {}) do
            if n.name then
                if n.slotIndex then bySlot[n.slotIndex] = n.name end
                byOrder[i] = n.name
            end
            if st and n.state == st.Current then here = n.name end
        end
        if next(bySlot) then tables[#tables + 1] = { how = "the new flight map's slot numbers", names = bySlot } end
        if next(byOrder) then tables[#tables + 1] = { how = "the new flight map's order", names = byOrder } end
    end
    if NumTaxiNodes and TaxiNodeName then
        local ok, count = pcall(NumTaxiNodes)
        local old = {}
        for i = 1, (ok and tonumber(count)) or 0 do
            local name = TaxiNodeName(i)
            if name then old[i] = name end
            if not here and TaxiNodeGetType and TaxiNodeGetType(i) == "CURRENT" then here = name end
        end
        if next(old) then table.insert(tables, 1, { how = "the old flight-map list", names = old }) end
    end
    return tables, here
end

function FN.ReadRoutes()
    local tables, here = FN.NameTables()
    if not here then return nil, nil, "the flight master you're at isn't on the map" end
    if not (GetNumRoutes and TaxiGetNodeSlot) then return nil, here, "this client has no GetNumRoutes / TaxiGetNodeSlot" end
    local best
    for _, t in ipairs(tables) do
        local out, why, good = FN.ReadWith(t.names, here)
        if not best or good > best.good then best = { out = out, why = why, good = good, how = t.how } end
    end
    if not best then return nil, here, "the flight map lists no places" end
    return best.out, here, best.why .. "; numbered by " .. best.how
end

-- The routes from `here` to every place, with one numbering of the places. -> list, why, how many added up
function FN.ReadWith(names, here)
    local out, bad = {}, 0
    -- (0.35.645) What the game answered, for the diagnostics: the two flight maps read so far gave no
    -- routes at all, and the log had moved on before the reason could be read.
    local seen = { places = 0, routes = 0, example = nil }
    for slot, name in pairs(names) do
        if name ~= here then
            seen.places = seen.places + 1
            local ok, n = pcall(GetNumRoutes, slot)
            n = ok and tonumber(n) or 0
            if n > 0 then
                seen.routes = seen.routes + 1
                local path = { here }
                local hops = {}
                for hop = 1, n do
                    local ok2, s = pcall(TaxiGetNodeSlot, slot, hop, true)
                    hops[#hops + 1] = tostring(ok2 and s)
                    local stop = ok2 and s and names[s]
                    if not stop then path = nil; break end
                    path[#path + 1] = stop
                end
                if path and path[#path] == name then out[name] = path else
                    bad = bad + 1
                    seen.example = seen.example or string.format("%s (slot %s): %d hop(s), the game named slots %s", tostring(name), tostring(slot), n, table.concat(hops, ","))
                end
            elseif not seen.zero then
                seen.zero = string.format("%s (slot %s): GetNumRoutes said %s", tostring(name), tostring(slot), ok and tostring(n) or "an error")
            end
        end
    end
    FN.lastSeen = seen
    local why = string.format("%d place(s) on the map, %d with a route from the game%s%s", seen.places, seen.routes,
        bad > 0 and string.format("; %d didn't add up, e.g. %s", bad, seen.example) or "",
        (seen.routes == 0 and seen.zero) and ("; e.g. " .. seen.zero) or "")
    return out, why, seen.routes - bad
end

-- Pure: the log line of one reading.
function FN.Note(here, list, why, newHops)
    if not list then return string.format("routes at %s: not read (%s)", tostring(here or "?"), tostring(why or "?")) end
    local direct, stops, sample = 0, 0, nil
    local names = {}
    for to in pairs(list) do names[#names + 1] = to end
    table.sort(names)
    for _, to in ipairs(names) do
        local path = list[to]
        if #path == 2 then direct = direct + 1 else
            stops = stops + 1
            sample = sample or (short(to) .. " " .. FN.Via(path))
        end
    end
    return string.format("routes at %s: %d places, %d direct, %d with stops%s; %d new connection(s)%s", short(here),
        direct + stops, direct, stops, sample and (" (" .. sample .. ")") or "", newHops or 0, why and ("; " .. why) or "")
end

ns:On("TAXIMAP_OPENED", function()
    -- (A moment later: the flight map fills its list as it opens.)
    local function read()
        local ok, list, here, why = pcall(FN.ReadRoutes)
        if not ok then local line = "routes: error reading the flight map: " .. tostring(list); ns:Log("flight", line); ns.db.flightReadLast = { at = time(), line = line } return end
        local new = 0
        if list and here then
            new = FN.Learn(ns.db.flightHops, ns.db.flightRoutes, here, list)
            FN.gen = FN.gen + 1
        end
        local line = FN.Note(here, list, why, new)
        ns:Log("flight", line)
        -- (0.35.641) Kept for the diagnostics: the log had moved on before anyone could read it.
        ns.db.flightReadLast = { at = time(), line = line }
    end
    if C_Timer then C_Timer.After(0.1, read) else read() end
end)

-- For the diagnostics: what Flow knows of the network.
function FN.Counts()
    local hops, from = 0, 0
    for _, row in pairs(ns.db.flightHops or {}) do for _ in pairs(row) do hops = hops + 1 end end
    for _ in pairs(ns.db.flightRoutes or {}) do from = from + 1 end
    return hops / 2, from
end

-- (0.35.641) For the diagnostics: what's known of the routes, and the last flight map read.
function FN.Lines()
    local hops, from = FN.Counts()
    local last = ns.db.flightReadLast
    return { string.format("Flow: flight routes: read from %d flight map(s), %d connection(s); last read: %s", from, hops,
        last and string.format("%s %s", date("%d %b %H:%M", last.at or 0), tostring(last.line)) or "none yet (open a flight map at a flight master)") }
end
