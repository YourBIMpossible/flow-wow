local _, ns = ...
-- Z-Flow: the arrow's words while on a flight (parity row A1-18, lead
-- section 481; ported to Z-Flow 16d71b96 for lead section 982 from
-- zflow-route-a3, where it was parked).
-- KNOWN: the player is on a flight (client.onTaxi()), and the saved flight
--   point nearest where the take-off was seen (FlightTimes.Nearest).
-- KNOWN when read: the flight the player picked on the flight map
--   (client.taxiPicked(), a post-hook read of their own click). It counts
--   for this flight only when the click was at most FN.PICK_AGE seconds
--   before the take-off was seen and names another point than the one
--   left. Then the words say the pick and the time that path took last.
-- ADVICE, not a fact, when there is no such pick (a ride with no flight
--   map, a client without the read): the flight the route advised last
--   (flights Last()), used when its from is the take-off point. It is said
--   as the route's flight, never as where the player is flying. The time a
--   path took last (Nav/FlightTimes.lua) is said whole, as "about ... last
--   time": no countdown for advice, which would read as certain. On the
--   player's own pick the time counts down from the take-off seen
--   (FN.Left): "landing in about ...", then "landing any moment now". A
--   path never flown whole says no time.
-- KEPT across a reload: at take-off {from, to = the pick or nil, start}
--   goes to the account store (FN.TRIP); at start it is taken back only
--   when onTaxi() is true and it is under FN.TAXI_MAX seconds old, else
--   cleared; landing clears it. Taken back with no pick: FN.RESUMED.
--   start is the wall clock (client.clock()), the same clock in every
--   session; with no wall clock nothing is kept and no countdown is said.
-- Nothing is guessed from the distance or from the way the player moves.
--   take-off  client.onTaxi() goes false -> true: from = the nearest saved
--             flight point, advised = the route's flight from there, or nil.
--             picked = the fresh pick, or nil.
--   on board  Now(nextText) -> { title, sub }; on the ground or before a
--             take-off was seen (a flight under way at login): nil.
-- On the quest arrow: UI/Arrow.lua asks Now(nextText) while it builds its
-- step and says the two lines in place of the step (words only).
-- Compared with Flow Modules/Nav/Nav.lua N.FlightWords, N.FlightNow and
-- N.TaxiLeft: Flow reads the picked destination the same way (its
-- TakeTaxiNode hook) and says "Flying to <place>, landing in <time>", a
-- countdown; here the pick is said in our own words with a countdown too. Flow also guesses an unknown time from the distance
-- (N.FlightSeconds) and finds where a ride with no flight map lands
-- (Rides.lua). Neither is done here.
-- LOOK ONLY: nothing is clicked, flown or targeted. Not tested in game.
--
-- Pure:
--   FN.Total(times, from, to) -> seconds that path took last, or nil
--   FN.Left(total, start, now) -> seconds left (>= 0), or nil
--   FN.Words(advised, total, nextText, picked, left, resumed) -> title, sub
-- Module "flightNow" provides Now(nextText) -> { title, sub } or nil.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local FN = {}
N.FlightNow = FN

FN.NAME = "flightNow"
FN.EVERY = 1

-- Our own words (lead section 989, §757). The time is the whole of that
-- path's last flight, beside the route's flight it belongs to.
FN.ON = "In the air"
FN.ADVISED = "The route's flight from here goes to %s"
FN.LAST = "%s (about %s last time)"
FN.PICKED = "You picked %s on the flight map"
FN.UNKNOWN = "no time known for this flight yet"
-- A click on the flight map older than this many seconds at take-off is
-- not this flight (the map was closed, or the flight was not bought).
FN.PICK_AGE = 30
FN.THEN = "%s. Next: %s"
-- The countdown (lead plan for A1-18): only on the player's own pick, from
-- the time that path took last, counted from the take-off seen.
FN.LEFT = "landing in about %s"
FN.SOON = "landing any moment now"
FN.COUNT = "%s, %s"
-- After a reload in the air with no pick kept: still a flight, no place.
FN.RESUMED = "Still in the air"
-- The trip kept across a reload (account store), and how old it may be.
FN.TRIP = "nav.flightTrip"
FN.TAXI_MAX = 1200

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- A whole number of seconds as "50s", "1m 10s", "1h 05m" (FN.LAST says
-- "about").
function FN.Format(sec)
    sec = math.max(1, math.floor(sec + 0.5))
    if sec < 60 then return ("%ds"):format(sec) end
    if sec < 3600 then return ("%dm %02ds"):format(math.floor(sec / 60), sec % 60) end
    return ("%dh %02dm"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60))
end

function FN.Total(times, from, to)
    if type(times) ~= "table" or from == nil or to == nil then return nil end
    local total = times[tostring(from) .. ">" .. tostring(to)]
    if not finite(total) or total <= 0 then return nil end
    return total
end

-- Seconds left of a path that took `total` last, flown since `start`, at
-- `now`: floored at 0; nil when it cannot tell (no time, no clock, or a
-- clock before the start).
function FN.Left(total, start, now)
    if not finite(total) or total <= 0 or not finite(start) or not finite(now) then return nil end
    if now < start then return nil end
    return math.max(0, total - (now - start))
end

-- advised: where the route's flight from the take-off point goes, or nil;
-- picked: the flight the player picked, or nil (it wins over advised);
-- total: the seconds the said path took last, or nil; left: FN.Left for
-- the pick, or nil; resumed: the trip came back after a reload. The title
-- never names a place, and a time is only said beside the flight it
-- belongs to. Only the pick is counted down: the route's flight is advice.
function FN.Words(advised, total, nextText, picked, left, resumed)
    local sub = FN.UNKNOWN
    local title = FN.ON
    if type(picked) == "string" and picked ~= "" then
        sub = FN.PICKED:format(picked)
        if finite(left) and finite(total) then
            if left > 0 then
                sub = FN.COUNT:format(sub, FN.LEFT:format(FN.Format(left)))
            else
                sub = FN.COUNT:format(sub, FN.SOON)
            end
        elseif finite(total) then
            sub = FN.LAST:format(sub, FN.Format(total))
        end
    elseif resumed == true then
        title = FN.RESUMED
    elseif type(advised) == "string" and advised ~= "" then
        sub = FN.ADVISED:format(advised)
        if finite(total) then sub = FN.LAST:format(sub, FN.Format(total)) end
    end
    if type(nextText) == "string" and nextText ~= "" then sub = FN.THEN:format(sub, nextText) end
    return title, sub
end

function FN.Declare(k)
    local api = {}
    local ctx
    local wasOn
    local trip

    local function ask(name)
        local c = ctx and ctx.client
        if type(c) ~= "table" or type(c[name]) ~= "function" then return nil end
        local ok, v = pcall(c[name])
        if ok then return v end
        return nil
    end

    local function flights()
        local F = N.Flights
        local name = "flights"
        if type(F) == "table" and type(F.NAME) == "string" then name = F.NAME end
        local ok, mod = pcall(ctx.use, name)
        if ok and type(mod) == "table" then return mod end
        return nil
    end

    local function here()
        local mod, T = flights(), N.FlightTimes
        if not mod or type(mod.Nodes) ~= "function" or not T then return nil end
        local ok, nodes = pcall(mod.Nodes)
        if not ok then return nil end
        return T.Nearest(nodes, ask("worldPosition"))
    end

    -- The route's advice only: not where the player is flying.
    local function advised(from)
        local mod = flights()
        if not mod or type(mod.Last) ~= "function" or from == nil then return nil end
        local ok, last = pcall(mod.Last)
        if ok and type(last) == "table" and last.from == from and last.to ~= from then return last.to end
        return nil
    end

    -- The pick that belongs to a take-off seen now, or nil.
    local function picked(from)
        local pick, now = ask("taxiPicked"), ask("now")
        if type(pick) ~= "table" or type(pick.name) ~= "string" or pick.name == "" then return nil end
        if not finite(pick.at) or not finite(now) then return nil end
        if now - pick.at > FN.PICK_AGE or now < pick.at then return nil end
        if pick.name == from then return nil end
        return pick.name
    end

    local function keep(value)
        if not ctx or type(ctx.store) ~= "table" then return end
        pcall(ctx.store.set, ctx.store, "account", FN.TRIP, value)
    end

    -- At start: the trip kept by a reload in the air, if still under way.
    local function resume()
        if not ctx or type(ctx.store) ~= "table" then return end
        local ok, saved = pcall(ctx.store.get, ctx.store, "account", FN.TRIP)
        if not ok or type(saved) ~= "table" then return end
        local now = ask("clock")
        local fresh = ask("onTaxi") == true and finite(saved.start) and finite(now)
            and now >= saved.start and now - saved.start < FN.TAXI_MAX
        if not fresh then keep(nil); return end
        local to = nil
        if type(saved.to) == "string" and saved.to ~= "" then to = saved.to end
        trip = { from = saved.from, picked = to, start = saved.start, resumed = true }
        wasOn = true
    end

    local function tick()
        -- Asked on the ground too: the first ask puts the read in place,
        -- which must be before the click.
        ask("taxiPicked")
        local on = ask("onTaxi")
        if on == nil then return end
        if on and wasOn == false then
            local from = here()
            local pick = picked(from)
            local start = ask("clock")
            if not finite(start) then start = nil end
            trip = { from = from, advised = advised(from), picked = pick, start = start }
            if start then keep({ from = from, to = pick, start = start }) end
        elseif not on then
            if trip then keep(nil) end
            trip = nil
        end
        wasOn = on
    end

    function api.Now(nextText)
        if not ctx or not trip or ask("onTaxi") ~= true then return nil end
        local times
        local F = N.Flights
        local path = "learned.flights.times"
        if type(F) == "table" and type(F.TIMES) == "string" then path = F.TIMES end
        local ok, v = pcall(ctx.store.get, ctx.store, "account", path)
        if ok then times = v end
        local to = trip.advised
        if trip.picked then to = trip.picked end
        local total = FN.Total(times, trip.from, to)
        local left = FN.Left(total, trip.start, ask("clock"))
        local title, sub = FN.Words(trip.advised, total, nextText, trip.picked, left, trip.resumed)
        return { title = title, sub = sub }
    end

    k:Module({
        name = FN.NAME,
        needs = { "client", "store" },
        provides = { Now = function(nextText) return api.Now(nextText) end },
        ticks = { { every = FN.EVERY, when = "always", run = function() tick() end } },
        start = function(c) ctx = c; resume() end,
        stop = function() ctx = nil; wasOn = nil; trip = nil end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.flightNow = FN.Declare(ns)
