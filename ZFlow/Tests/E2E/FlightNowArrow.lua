local _, ns = ...

-- End to end (parity row A1-18, the lead's arrow hook): while on a flight
-- the quest arrow says the flight's words (Nav/FlightNow.lua) in place of
-- its step; on the ground it does not. On the whole add-on with a fake
-- client; made-up places and names. Not tested in game.
-- Fails before: the words were made and nothing drew them.

local tests = {}

local MAP = 1436
local NODES = {
    Stonegate = { cont = 0, wx = 100, wy = 100 },
    Rivermouth = { cont = 0, wx = 2100, wy = 100 },
}

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { learned = { flights = { times = { ["Stonegate>Rivermouth"] = 90 } } } })
    c.setSaved(ns.id.charDB, { learned = { flights = { nodes = NODES } } })
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(0, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    c.setOnTaxi(false); c.setWorldPosition(0, 110, 100)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.setClock(1700000000) -- the wall clock: the pick's countdown runs on it
    c.advance(5, 20)
    local flights = addon.use("flights")
    if flights then flights.Last = function() return { from = "Stonegate", to = "Rivermouth" } end end
    return c, addon
end

local function words(c)
    local a = c.arrows and c.arrows[1]
    if not a or a.shown == false or type(a.lines) ~= "table" then return "" end
    local out = {}
    for i, line in ipairs(a.lines) do out[i] = tostring(line) end
    return table.concat(out, " | ")
end

tests["flight now arrow: on a flight the quest arrow says the flight's words"] = function(t)
    local c = boot()
    c.setOnTaxi(true); c.advance(30, 30)
    local w = words(c)
    t.ok(w:find(ns.Nav.FlightNow.ON, 1, true) ~= nil, w)
    t.ok(w:find("The route's flight from here goes to Rivermouth (about 1m 30s last time)", 1, true) ~= nil, w)
    t.ok(w:find("Flying to", 1, true) == nil, w)
end

tests["flight now arrow: on the ground the arrow does not say them"] = function(t)
    local c = boot()
    c.advance(30, 30)
    t.ok(words(c):find(ns.Nav.FlightNow.ON, 1, true) == nil, words(c))
end

tests["flight now arrow: landed, the words go"] = function(t)
    local c = boot()
    c.setOnTaxi(true); c.advance(30, 30)
    c.setOnTaxi(false); c.advance(10, 10)
    t.ok(words(c):find(ns.Nav.FlightNow.ON, 1, true) == nil, words(c))
end

tests["flight now arrow: arrow why names the flight as the source"] = function(t)
    local c = boot()
    c.setOnTaxi(true); c.advance(30, 30)
    local n = #c.printed
    c.slashes[ns.id.slash]("arrow why")
    local line = tostring(c.printed[n + 1])
    t.ok(line:find(ns.Arrow.FLIGHT_FROM, 1, true) ~= nil, line)
end

tests["flight now arrow: the arrow says the flight the player picked"] = function(t)
    local c = boot()
    c.setTaxiPicked("Rivermouth")
    c.setOnTaxi(true); c.advance(30, 30)
    local w = words(c)
    t.ok(w:find("You picked Rivermouth on the flight map, landing in about ", 1, true) ~= nil, w)
end

return tests
