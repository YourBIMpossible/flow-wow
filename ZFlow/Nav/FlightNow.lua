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
--   time": no countdown, which would read as certain. A path never flown
--   whole says no time. Nothing is guessed from the distance or from the
--   way the player moves.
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
-- countdown; here the pick is said in our own words with the last whole
-- time. Flow also guesses an unknown time from the distance
-- (N.FlightSeconds) and finds where a ride with no flight map lands
-- (Rides.lua). Neither is done here.
-- LOOK ONLY: nothing is clicked, flown or targeted. Not tested in game.
--
-- Pure:
--   FN.Total(times, from, to) -> seconds that path took last, or nil
--   FN.Words(advised, total, nextText, picked) -> title, sub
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

-- advised: where the route's flight from the take-off point goes, or nil;
-- picked: the flight the player picked, or nil (it wins over advised);
-- total: the seconds the said path took last, or nil. The title never
-- names a place, and a time is only said beside the flight it belongs to.
function FN.Words(advised, total, nextText, picked)
    local sub = FN.UNKNOWN
    if type(picked) == "string" and picked ~= "" then
        sub = FN.PICKED:format(picked)
        if finite(total) then sub = FN.LAST:format(sub, FN.Format(total)) end
    elseif type(advised) == "string" and advised ~= "" then
        sub = FN.ADVISED:format(advised)
        if finite(total) then sub = FN.LAST:format(sub, FN.Format(total)) end
    end
    if type(nextText) == "string" and nextText ~= "" then sub = FN.THEN:format(sub, nextText) end
    return FN.ON, sub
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

    local function tick()
        -- Asked on the ground too: the first ask puts the read in place,
        -- which must be before the click.
        local pick = ask("taxiPicked")
        local on = ask("onTaxi")
        if on == nil then return end
        if on and wasOn == false then
            local from = here()
            pick = picked(from)
            trip = { from = from, advised = advised(from), picked = pick }
        elseif not on then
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
        local title, sub = FN.Words(trip.advised, FN.Total(times, trip.from, to), nextText, trip.picked)
        return { title = title, sub = sub }
    end

    k:Module({
        name = FN.NAME,
        needs = { "client", "store" },
        provides = { Now = function(nextText) return api.Now(nextText) end },
        ticks = { { every = FN.EVERY, when = "always", run = function() tick() end } },
        start = function(c) ctx = c end,
        stop = function() ctx = nil; wasOn = nil; trip = nil end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.flightNow = FN.Declare(ns)
