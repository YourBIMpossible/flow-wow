local _, ns = ...
-- Z-Flow: learned flight times (parity row A1-32, lead section 477). Each
-- flight is timed from take-off to landing and kept per path, as seconds,
-- in account "learned.flights.times" ({ ["from>to"] = seconds }), the table
-- Nav/Flights.lua and Nav/TaxiMark.lua already read (until now filled only
-- by the import). `<slash> flights` lists them. A path never flown stays
-- unknown: nothing is guessed into the table.
--   take-off  client.onTaxi() goes false -> true: from = the saved flight
--             point (Flights.Nodes) nearest where the player stands, start =
--             client.now().
--   landing   client.onTaxi() goes true -> false: to = the saved point
--             nearest where the player stands.
--   kept      only with both ends known, from ~= to, a take-off seen (not a
--             flight already under way at login, "unknown" first read) and
--             MIN < seconds < MAX; else nothing is written.
-- Compared with Flow Modules/Nav/Nav.lua: flightTimes[from..">"..to] =
-- whole seconds, per account; recorded on PLAYER_CONTROL_GAINED off the
-- taxi, not for a partial trip, elapsed > 5, dropped past TAXI_MAX 1200 s.
-- Flow names its ends from the taxi map pick; here they are the nearest
-- saved points, so a flight with no saved point near an end is not kept.
-- LOOK ONLY: nothing is clicked, flown or targeted. Not tested in game.
--
-- Pure:
--   T.Nearest(nodes, at) -> name or nil   (same continent, within NEAR yards)
--   T.Lines(times)       -> the word's lines, by path name; {} with none
--                           (no time is shown for a path never flown)
-- Module "flightTimes" provides Known() (a copy of the saved times, or nil).
--
-- A1-32 (lead section 1091; Flow Modules/Nav/Nav.lua b657e6e5:2836-2852
-- N.Landed): a kept landing also learns how fast flights go, written to
-- account Flights.RATE_PATH (read by Nav/Flights.lua and Nav/TaxiMark.lua
-- for paths never flown).
--   T.Rate(a, b, elapsed, old) -> rate   a, b: the two points { cont, wx,
--     wy }; the straight line over (elapsed - Flights.OVERHEAD), kept only
--     between RATE_MIN and RATE_MAX yards a second, smoothed RATE_OLD old
--     and the rest new; anything not kept gives old back. Pure.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local T = {}
N.FlightTimes = T

T.NAME = "flightTimes"
T.EVERY = 1         -- seconds between reads of onTaxi
T.MIN = 5           -- seconds: shorter is not a flight (Flow: elapsed > 5)
T.MAX = 1200        -- seconds: longer is dropped (Flow: TAXI_MAX)
T.NEAR = 80         -- yards from a saved point that count as at it
T.SHOWN = 8         -- times listed at most
T.RATE_MIN = 5      -- yards a second: slower is not kept (Flow: rate > 5)
T.RATE_MAX = 100    -- yards a second: faster is not kept (Flow: rate < 100)
T.RATE_OLD = 0.7    -- the old rate's share when smoothing (Flow: 0.7 / 0.3)

T.HEADER = "Flight times you have flown:"
T.LINE = "  %s to %s: %d s (your last flight)"
T.MORE = "  and %d more"

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function T.Nearest(nodes, at)
    if type(nodes) ~= "table" or type(at) ~= "table" or at.cont == nil then return nil end
    if not finite(at.wx) or not finite(at.wy) then return nil end
    local best, bestD
    for name, p in pairs(nodes) do
        if type(p) == "table" and p.cont == at.cont and finite(p.wx) and finite(p.wy) then
            local d = math.sqrt((p.wx - at.wx) ^ 2 + (p.wy - at.wy) ^ 2)
            if d <= T.NEAR and (not bestD or d < bestD or (d == bestD and name < best)) then
                best, bestD = name, d
            end
        end
    end
    return best
end

function T.Rate(a, b, elapsed, old)
    local F = N.Flights
    local overhead = 10
    if type(F) == "table" and finite(F.OVERHEAD) then overhead = F.OVERHEAD end
    if type(a) ~= "table" or type(b) ~= "table" or a.cont == nil or a.cont ~= b.cont then return old end
    if not (finite(a.wx) and finite(a.wy) and finite(b.wx) and finite(b.wy)) then return old end
    if not finite(elapsed) or elapsed <= overhead then return old end
    local rate = math.sqrt((a.wx - b.wx) ^ 2 + (a.wy - b.wy) ^ 2) / (elapsed - overhead)
    if not (rate > T.RATE_MIN and rate < T.RATE_MAX) then return old end
    if finite(old) and old > 0 then return old * T.RATE_OLD + rate * (1 - T.RATE_OLD) end
    return rate
end

function T.Lines(times)
    local rows = {}
    if type(times) ~= "table" then times = {} end
    for key, s in pairs(times) do
        local from, to
        if type(key) == "string" then from, to = key:match("^(.+)>(.+)$") end
        if from and finite(s) and s > 0 then rows[#rows + 1] = { from = from, to = to, s = s } end
    end
    if #rows == 0 then return {} end
    table.sort(rows, function(a, b)
        if a.from ~= b.from then return a.from < b.from end
        return a.to < b.to
    end)
    local lines = { T.HEADER }
    for i = 1, math.min(#rows, T.SHOWN) do
        local r = rows[i]
        lines[#lines + 1] = T.LINE:format(r.from, r.to, math.floor(r.s + 0.5))
    end
    if #rows > T.SHOWN then lines[#lines + 1] = T.MORE:format(#rows - T.SHOWN) end
    return lines
end

function T.Declare(k)
    local api = {}
    local ctx
    -- nil: not read yet (a flight under way at the first read is partial);
    -- false / true: the last plain read.
    local wasOn
    local trip

    local function ask(name)
        local c = ctx and ctx.client
        if type(c) ~= "table" or type(c[name]) ~= "function" then return nil end
        local ok, v = pcall(c[name])
        if ok then return v end
        return nil
    end

    local function nodes()
        local F = N.Flights
        local name = "flights"
        if F then name = F.NAME end
        local ok, flights = pcall(ctx.use, name)
        if not ok or type(flights) ~= "table" or type(flights.Nodes) ~= "function" then return nil end
        local fine, got = pcall(flights.Nodes)
        if not fine or type(got) ~= "table" then return nil end
        return got
    end

    local function at()
        local got = nodes()
        if not got then return nil end
        return T.Nearest(got, ask("worldPosition"))
    end

    -- A1-32: the rate learned from a kept landing (Flow's N.Landed).
    local function learnRate(from, to, seconds)
        local got = nodes()
        if not got then return end
        local F = N.Flights
        local path = "learned.flights.rate"
        if F and F.RATE_PATH then path = F.RATE_PATH end
        local okR, old = pcall(ctx.store.get, ctx.store, "account", path)
        if not okR then old = nil end
        local rate = T.Rate(got[from], got[to], seconds, old)
        if rate == nil or rate == old then return end
        local okSet, done, why = pcall(ctx.store.set, ctx.store, "account", path, rate)
        if not okSet then
            k.problems:add(T.NAME, "rate", tostring(done))
        elseif done == false then
            k.problems:add(T.NAME, "rate", tostring(why))
        end
    end

    local function path()
        local F = N.Flights
        if F and F.TIMES then return F.TIMES end
        return "learned.flights.times"
    end

    local function keep(from, to, seconds)
        -- A copy written back through store:set, never the stored table
        -- changed in place.
        local ok, times = pcall(ctx.store.get, ctx.store, "account", path())
        local copy = {}
        if ok and type(times) == "table" then
            for k2, v in pairs(times) do copy[k2] = v end
        end
        copy[from .. ">" .. to] = math.floor(seconds + 0.5)
        -- A write that fails is said, never lost without a word (Zen's
        -- review, lead section 609; as Nav/TripRoute.lua keeps its route).
        local okSet, done, why = pcall(ctx.store.set, ctx.store, "account", path(), copy)
        if not okSet then
            k.problems:add(T.NAME, "keep", tostring(done))
        elseif done == false then
            k.problems:add(T.NAME, "keep", tostring(why))
        end
    end

    local function tick()
        local on = ask("onTaxi")
        if on == nil then return end
        if on and wasOn == false then
            local now = ask("now")
            trip = nil
            if finite(now) then trip = { from = at(), start = now } end
        elseif not on and wasOn and trip then
            local now, to = ask("now"), at()
            local seconds = nil
            if finite(now) then seconds = now - trip.start end
            if trip.from and to and to ~= trip.from and seconds and seconds > T.MIN and seconds < T.MAX then
                keep(trip.from, to, seconds)
                learnRate(trip.from, to, seconds)
            end
            trip = nil
        end
        wasOn = on
    end

    function api.Known()
        if not ctx then return nil end
        local ok, times = pcall(ctx.store.get, ctx.store, "account", path())
        if not ok or type(times) ~= "table" then return nil end
        local out = {}
        for key, s in pairs(times) do out[key] = s end
        return out
    end

    k:Module({
        name = T.NAME,
        needs = { "client", "store" },
        provides = { Known = function() return api.Known() end },
        ticks = { { every = T.EVERY, when = "always", run = function() tick() end } },
        start = function(c) ctx = c end,
        stop = function() ctx = nil; wasOn = nil; trip = nil end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.flightTimes = T.Declare(ns)
