local _, ns = ...

-- End to end (parity row A1-18, the lead's countdown plan): on a flight
-- the player picked, whose path has a measured time (Nav/FlightTimes.lua),
-- the quest arrow counts down to the landing: "landing in about <time>",
-- then "landing any moment now" once that time is used up; landing clears
-- the words. A path never flown says no time. On the whole add-on with a
-- fake client; made-up places. Not tested in game.
-- Fails before: the arrow said the whole last time, no countdown.

local tests = {}

local MAP = 1436
local NODES = {
    Stonegate = { cont = 0, wx = 100, wy = 100 },
    Rivermouth = { cont = 0, wx = 2100, wy = 100 },
}

local function boot(times)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { learned = { flights = { times = times } } })
    c.setSaved(ns.id.charDB, { learned = { flights = { nodes = NODES } } })
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(0, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    c.setOnTaxi(false); c.setWorldPosition(0, 110, 100)
    ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.setClock(1700000000)
    c.advance(5, 20)
    return c
end

local function words(c)
    local a = c.arrows and c.arrows[1]
    if not a or a.shown == false or type(a.lines) ~= "table" then return "" end
    local out = {}
    for i, line in ipairs(a.lines) do out[i] = tostring(line) end
    return table.concat(out, " | ")
end

local function has(w, text) return w:find(text, 1, true) ~= nil end

-- Flying time: the frames and the wall clock (the countdown's clock) move.
local function fly(c, seconds)
    c.advance(seconds, seconds)
    c.setClock(c.clock() + seconds)
end

-- Take-off: the pick, then the flight seen by the 1 s tick.
local function takeOff(c)
    c.setTaxiPicked("Rivermouth")
    c.setOnTaxi(true); c.advance(1, 1)
end

tests["flight countdown e2e: 120 s path, 30 s in: landing in about 1m 30s"] = function(t)
    local c = boot({ ["Stonegate>Rivermouth"] = 120 })
    takeOff(c)
    fly(c, 30)
    local w = words(c)
    t.ok(has(w, "You picked Rivermouth on the flight map, landing in about 1m 30s"), w)
end

tests["flight countdown e2e: the count goes down while flying"] = function(t)
    local c = boot({ ["Stonegate>Rivermouth"] = 120 })
    takeOff(c)
    fly(c, 30)
    fly(c, 10)
    local w = words(c)
    t.ok(has(w, "landing in about 1m 20s"), w)
end

tests["flight countdown e2e: past the time: landing any moment now"] = function(t)
    local c = boot({ ["Stonegate>Rivermouth"] = 120 })
    takeOff(c)
    fly(c, 30)
    fly(c, 100)
    local w = words(c)
    t.ok(has(w, "landing any moment now"), w)
    t.ok(not has(w, "landing in about"), w)
end

tests["flight countdown e2e: landing clears the words"] = function(t)
    local c = boot({ ["Stonegate>Rivermouth"] = 120 })
    takeOff(c)
    fly(c, 30)
    c.setWorldPosition(0, 2090, 100); c.setOnTaxi(false); c.advance(5, 5)
    local w = words(c)
    t.ok(not has(w, ns.Nav.FlightNow.ON), w)
    t.ok(not has(w, "landing"), w)
end

tests["flight countdown e2e: a path never flown says no time"] = function(t)
    local c = boot({ ["Stonegate>Highpass"] = 120 })
    takeOff(c)
    fly(c, 30)
    local w = words(c)
    t.ok(has(w, "You picked Rivermouth on the flight map"), w)
    t.ok(not has(w, "landing"), w)
end

return tests
