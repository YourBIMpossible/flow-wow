local _, ns = ...

-- End to end (parity row A1-18, the lead's reload plan): the flight under
-- way is kept in the account store ("nav.flightTrip") at take-off, so a
-- reload in the air still has its words and its countdown. A kept trip
-- older than FN.TAXI_MAX (1200 s), or a reload on the ground, gives none,
-- and landing clears it. On the whole add-on with a fake client; made-up
-- places. Not tested in game.
-- Fails before: after a reload in the air there were no flight words.

local tests = {}

local MAP = 1436
local NODES = {
    Stonegate = { cont = 0, wx = 100, wy = 100 },
    Rivermouth = { cont = 0, wx = 2100, wy = 100 },
}
local TIMES = { ["Stonegate>Rivermouth"] = 120 }

-- opts.account: the saved account table (a reload); opts.now; opts.clock
-- (the wall clock, c.clock(); default 1700000000 + now, none with
-- opts.noClock); opts.onTaxi.
local function boot(opts)
    local c = ns.make.fakeClient({ now = opts.now })
    local clock = opts.clock
    if clock == nil and opts.noClock ~= true then clock = 1700000000 + opts.now end
    if clock ~= nil then c.setClock(clock) end
    local account = opts.account
    if account == nil then account = { learned = { flights = { times = TIMES } } } end
    c.setSaved(ns.id.accountDB, account)
    c.setSaved(ns.id.charDB, { learned = { flights = { nodes = NODES } } })
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(0, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    c.setOnTaxi(opts.onTaxi == true); c.setWorldPosition(0, 110, 100)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1, 1)
    return c, addon
end

local function now(addon)
    local mod = addon.use("flightNow")
    if not mod then return nil end
    return mod.Now()
end

-- Flies 30 s of a 120 s path; the clock and the saved account table after.
local function flyThenSave(picked)
    local c = boot({ now = 1000 })
    c.advance(4, 4)
    if picked then c.setTaxiPicked("Rivermouth") end
    c.setOnTaxi(true); c.advance(1, 1)
    c.advance(30, 30)
    return c.now(), c.saved(ns.id.accountDB)
end

tests["flight reload e2e: take-off keeps the trip in the account store"] = function(t)
    local _, account = flyThenSave(true)
    local trip = account.nav and account.nav.flightTrip
    t.ok(type(trip) == "table", "nav.flightTrip saved")
    if type(trip) ~= "table" then return end
    t.eq(trip.from, "Stonegate")
    t.eq(trip.to, "Rivermouth")
    t.eq(trip.start, 1700001000)
end

tests["flight reload e2e: a saved trip resumes after a reload in the air"] = function(t)
    local at, account = flyThenSave(true)
    local _, addon = boot({ now = at + 10, account = account, onTaxi = true })
    local got = now(addon)
    t.ok(got ~= nil, "the flight has words after the reload")
    if not got then return end
    t.eq(got.title, "In the air")
    t.ok(got.sub:find("landing in about", 1, true) ~= nil, got.sub)
end

tests["flight reload e2e: a resumed trip with no pick says Still in the air"] = function(t)
    local at, account = flyThenSave(false)
    local _, addon = boot({ now = at + 10, account = account, onTaxi = true })
    local got = now(addon)
    t.eq(got and got.title, "Still in the air")
    t.eq(ns.Nav.FlightNow.RESUMED, "Still in the air")
end

tests["flight reload e2e: a trip older than 1200 s gives nil"] = function(t)
    t.eq(ns.Nav.FlightNow.TAXI_MAX, 1200)
    local at, account = flyThenSave(true)
    local _, addon = boot({ now = at + 1200, account = account, onTaxi = true })
    t.eq(now(addon), nil)
end

tests["flight reload e2e: a reload on the ground gives nil"] = function(t)
    local at, account = flyThenSave(true)
    local _, addon = boot({ now = at + 10, account = account, onTaxi = false })
    t.eq(now(addon), nil)
end

tests["flight reload e2e: landing clears the saved trip"] = function(t)
    local c = boot({ now = 1000 })
    c.setTaxiPicked("Rivermouth")
    c.setOnTaxi(true); c.advance(5, 5)
    c.setOnTaxi(false); c.advance(5, 5)
    local account = c.saved(ns.id.accountDB)
    t.eq(account.nav and account.nav.flightTrip, nil)
end

-- CH2: a saved time comes from the wall clock (Core/Client.lua c.clock),
-- since now() starts again with the client.
tests["flight reload e2e: the trip start is saved from the wall clock"] = function(t)
    local c = boot({ now = 1000, clock = 1700000000 })
    c.setTaxiPicked("Rivermouth")
    c.setOnTaxi(true); c.advance(1, 1)
    local account = c.saved(ns.id.accountDB)
    local trip = account.nav and account.nav.flightTrip
    t.eq(trip and trip.start, 1700000000)
end

tests["flight reload e2e: a reload resumes on the wall clock when now() restarts"] = function(t)
    local c = boot({ now = 1000, clock = 1700000000 })
    c.setTaxiPicked("Rivermouth")
    c.setOnTaxi(true); c.advance(1, 1)
    local account = c.saved(ns.id.accountDB)
    local _, addon = boot({ now = 5, clock = 1700000030, account = account, onTaxi = true })
    local got = now(addon)
    t.ok(got ~= nil, "the flight has words after the reload")
    if not got then return end
    t.ok(got.sub:find("landing in about 1m 30s", 1, true) ~= nil, got.sub)
end

tests["flight reload e2e: no wall clock: nothing is kept"] = function(t)
    local c = boot({ now = 1000, noClock = true })
    c.setTaxiPicked("Rivermouth")
    c.setOnTaxi(true); c.advance(1, 1)
    local account = c.saved(ns.id.accountDB)
    t.eq(account.nav and account.nav.flightTrip, nil)
end

return tests
