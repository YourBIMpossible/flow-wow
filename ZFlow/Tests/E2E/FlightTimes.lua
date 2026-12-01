local _, ns = ...

-- End to end (lead section 477, parity row A1-32): each flight is timed
-- from take-off to landing and kept per path; `/zflow flights` lists the
-- times flown. A path never flown shows no time. On the whole add-on with
-- a fake client; made-up places and names. Not tested in game.
-- Fails before: nothing times a flight, so no time line is said and
-- account learned.flights.times stays empty.

local tests = {}

local MAP = 1436
local NODES = {
    Stonegate = { cont = 0, wx = 100, wy = 100 },
    Rivermouth = { cont = 0, wx = 2100, wy = 100 },
}

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, { learned = { flights = { nodes = NODES } } })
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    c.setOnTaxi(false); c.setWorldPosition(0, 110, 100)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function fly(c, seconds, landX)
    c.setOnTaxi(true); c.advance(2, 4)
    c.setWorldPosition(0, 1000, 100); c.advance(seconds - 2, 20)
    c.setWorldPosition(0, landX or 2090, 100); c.setOnTaxi(false); c.advance(2, 4)
end

local function said(c)
    local out, prefix = {}, ns.id.title .. ": "
    for _, line in ipairs(c.printed or {}) do
        local s = tostring(line)
        if s:sub(1, #prefix) == prefix then s = s:sub(#prefix + 1) end
        out[#out + 1] = s
    end
    return out
end

local function flights(c)
    c.printed = {}
    c.slashes[ns.id.slash]("flights")
    return said(c)
end

local function has(list, line)
    for _, s in ipairs(list) do if s == line then return true end end
    return false
end

local function times(addon) return addon.store:get("account", "learned.flights.times") end

tests["flight times e2e: a flight is timed and /zflow flights says it"] = function(t)
    local c, addon = boot()
    fly(c, 90)
    local got = times(addon)
    local s = type(got) == "table" and got["Stonegate>Rivermouth"] or nil
    t.ok(type(s) == "number" and s >= 89 and s <= 92, tostring(s))
    local lines = flights(c)
    local T = ns.Nav.FlightTimes
    t.ok(T ~= nil and has(lines, T.HEADER), table.concat(lines, " | "))
    t.ok(T ~= nil and has(lines, T.LINE:format("Stonegate", "Rivermouth", s)), table.concat(lines, " | "))
end

tests["flight times e2e: a path never flown shows no time"] = function(t)
    local c, addon = boot()
    t.eq(times(addon), nil)
    for _, line in ipairs(flights(c)) do
        t.ok(not line:find(" s (your last flight)", 1, true), line)
    end
end

tests["flight times e2e: landing far from any saved point keeps nothing"] = function(t)
    local c, addon = boot()
    fly(c, 90, 1500)
    t.eq(times(addon), nil)
end

tests["flight times e2e: a flight already under way at login is not kept"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, { learned = { flights = { nodes = NODES } } })
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    c.setOnTaxi(true); c.setWorldPosition(0, 1000, 100)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(40, 40)
    c.setWorldPosition(0, 2090, 100); c.setOnTaxi(false); c.advance(2, 4)
    t.eq(addon.store:get("account", "learned.flights.times"), nil)
end

tests["flight times e2e: a newer flight replaces the old time"] = function(t)
    local c, addon = boot()
    fly(c, 90)
    c.setWorldPosition(0, 110, 100); c.advance(2, 4)
    fly(c, 60)
    local s = (times(addon) or {})["Stonegate>Rivermouth"]
    t.ok(type(s) == "number" and s >= 59 and s <= 62, tostring(s))
end

tests["flight times: each line names both ends"] = function(t)
    local T = ns.Nav.FlightTimes
    t.eq(T.Lines({ ["Stonegate>Rivermouth"] = 90 }),
        { T.HEADER, T.LINE:format("Stonegate", "Rivermouth", 90) })
end

-- Zen's review of 3538ccf9 (lead section 609): a time that could not be
-- written is said as a problem, not lost without a word. The store is made
-- to turn the write down (a made-up reason), then to raise.
-- Fails before: the write's answer is not looked at, so nothing is said.
local function timesPath()
    local F = ns.Nav.Flights
    return F and F.TIMES or "learned.flights.times"
end

tests["flight times e2e: a write the store turns down is said as a problem"] = function(t)
    local c, addon = boot()
    local real = addon.store.set
    local asked = 0
    addon.store.set = function(self, scope, path, value)
        if path == timesPath() then
            asked = asked + 1
            return false, "made-up refusal"
        end
        return real(self, scope, path, value)
    end
    local before = addon.problems:count()
    fly(c, 60)
    addon.store.set = real
    t.eq(asked, 1, "the time was handed to the store once")
    t.eq(addon.problems:count(), before + 1, "and its refusal is one problem")
end

tests["flight times e2e: a write that raises is said as a problem too"] = function(t)
    local c, addon = boot()
    local real = addon.store.set
    addon.store.set = function(self, scope, path, value)
        if path == timesPath() then error("made-up failure") end
        return real(self, scope, path, value)
    end
    local before = addon.problems:count()
    fly(c, 60)
    addon.store.set = real
    t.ok(addon.problems:count() > before, "the failure is said")
end

-- A1-32 (lead section 1091; Zen-3's PLAN A1-32; Flow Modules/Nav/Nav.lua
-- b657e6e5:2836-2852 N.Landed): a kept landing also learns how fast
-- flights go: the straight line between the two points over the seconds
-- less the take-off and landing (Flights.OVERHEAD), kept between 5 and 100
-- yards a second, smoothed 0.7 old and 0.3 new, saved at Flights.RATE_PATH.
-- Fails before: the rate was only ever read (and imported), never learned.
local function near(a, b, tol) return type(a) == "number" and math.abs(a - b) <= tol end

tests["flight rate A1-32: T.Rate, Flow's rule"] = function(t)
    local T = ns.Nav.FlightTimes
    if type(T.Rate) ~= "function" then return t.ok(false, "no FlightTimes.Rate") end
    local F = ns.Nav.Flights
    local a, b = { cont = 0, wx = 0, wy = 0 }, { cont = 0, wx = 1800, wy = 0 }
    t.ok(near(T.Rate(a, b, 100, nil), 1800 / (100 - F.OVERHEAD), 1e-6), "the first rate: the flight's own")
    t.ok(near(T.Rate(a, b, 100, 30), 30 * 0.7 + (1800 / (100 - F.OVERHEAD)) * 0.3, 1e-6), "smoothed with the old")
    t.eq(T.Rate(a, { cont = 0, wx = 50, wy = 0 }, 100, 30), 30, "too slow (under 5 yd/s): the old kept")
    t.eq(T.Rate(a, b, F.OVERHEAD + 1, 30), 30, "too fast (100 yd/s or more): the old kept")
    t.eq(T.Rate(a, b, F.OVERHEAD, 30), 30, "no flying time left: the old kept")
    t.eq(T.Rate(a, { cont = 1, wx = 1800, wy = 0 }, 100, 30), 30, "another continent: the old kept")
    t.eq(T.Rate(nil, b, 100, 30), 30, "an end not known: the old kept")
    t.eq(T.Rate(a, b, 100, "x"), 1800 / (100 - F.OVERHEAD), "an old rate that is no number: the new one")
end

tests["flight rate A1-32 e2e: a flight writes its time and the rate"] = function(t)
    local T = ns.Nav.FlightTimes
    if type(T.Rate) ~= "function" then return t.ok(false, "no FlightTimes.Rate") end
    local F = ns.Nav.Flights
    local c = boot()
    fly(c, 100)
    local acct = c.saved(ns.id.accountDB)
    local flown = {}
    if type(acct.learned) == "table" and type(acct.learned.flights) == "table" then flown = acct.learned.flights end
    local secs = nil
    if type(flown.times) == "table" then secs = flown.times["Stonegate>Rivermouth"] end
    t.ok(type(secs) == "number", "the time kept: " .. tostring(secs))
    local rate = flown.rate
    if type(secs) == "number" then
        t.ok(near(rate, 2000 / (secs - F.OVERHEAD), 0.5), "the rate from that flight: " .. tostring(rate))
    end
end

return tests
