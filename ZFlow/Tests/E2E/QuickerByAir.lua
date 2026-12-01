local _, ns = ...

-- End to end (FLOW-PARITY A1-19, "Quicker by air"): the whole add-on on a
-- fake client. The flights module remembers the player's last moving speed
-- (its own tick, never on a flight) and, when the way to a far step is a
-- flight with the player's own measured flight time, compares it with the
-- time on foot at that speed (Flights.Compare). Flow: Nav.lua:2352-2357
-- (TravelSpeed), 2841-2851 (AirRoute), 4184-4185 (the line). Measured times
-- only: no flight time of the player's own, or no moving speed yet, and
-- there is no line at all; nothing is estimated. Made-up places and names.
-- Not tested in game. Look only: nothing takes a flight.
-- Red before the code: Flights.Compare and Last().quicker do not exist.

local tests = {}
local Flights = ns.Nav.Flights

local HOME_POST, FAR_POST = "Home Post", "Far Post"
local function nodes()
    return {
        [HOME_POST] = { cont = 1, wx = 700, wy = 250 },
        [FAR_POST] = { cont = 1, wx = 5480, wy = 500 },
    }
end

local function questie()
    local db = {}
    function db.GetQuest(id)
        if id == 303 then return { ObjectiveData = { { Type = "monster", Id = 9002 } } } end
    end
    function db.GetNPC(id)
        if id == 9002 then return { name = "Far Wolf", spawns = { [40] = { { 50, 50 } } } } end
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [12] = 1411, [40] = 1420 })[area] end
    return db, zones
end

-- times: account learned.flights.times, or nil for none flown.
local function start(times)
    local c = ns.make.fakeClient()
    local account = {}
    if times then account = { learned = { flights = { times = times } } } end
    c.setSaved(ns.id.accountDB, account)
    c.setSaved(ns.id.charDB, { learned = { flights = { nodes = nodes() } } })
    c.setZone(1, 1411); c.setPosition(1411, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(1411, 1000, 500); c.setMapCont(1411, 1)
    c.setMapSize(1420, 1000, 1000); c.setMapCont(1420, 1)
    c.setMapCorners(1411, { cont = 1, ox = 0, oy = 0, ex = 1000, ey = 0, sx = 0, sy = 500 })
    c.setMapCorners(1420, { cont = 1, ox = 5000, oy = 0, ex = 6000, ey = 0, sx = 5000, sy = 1000 })
    c.setClass("WARRIOR"); c.setFaction("Horde")
    c.setOnTaxi(false)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({ { id = 303, title = "Wolves", objectives = { { text = "Wolves slain: 0/4" } } } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(4, 16)
    return c, addon
end

-- A short walk west and back at 7 yd a second, ending where it began
-- (map 1411 is 1000 yd wide: 0.007 of it is 7 yd).
local function walk(c)
    c.setPosition(1411, 0.493, 0.5); c.advance(1, 4)
    c.setPosition(1411, 0.5, 0.5); c.advance(1, 4)
    c.advance(2, 8)
end

local function quicker(addon)
    local last = addon.use("flights").Last()
    if type(last) ~= "table" then return nil end
    return last.quicker
end

tests["quicker by air: a measured flight beats the walk at your own speed"] = function(t)
    local c, addon = start({ [HOME_POST .. ">" .. FAR_POST] = 120 })
    walk(c)
    -- Board 200 yd away, land 20 yd from the wolves: 220 / 7 + 120 = about
    -- 151 s (3 min); on foot about 5006 / 7 = 715 s (12 min).
    t.eq(quicker(addon), Flights.QUICKER:format(HOME_POST, FAR_POST, "3 min", "12 min"))
end

tests["quicker by air: the words"] = function(t)
    t.eq(Flights.QUICKER, "Flying is quicker here: %s to %s takes about %s, against about %s on foot.")
    t.eq(Flights.QUICKER:find("Flow", 1, true), nil)
end

tests["quicker by air: no measured flight time, no line"] = function(t)
    local c, addon = start(nil)
    walk(c)
    t.ok(type(addon.use("flights").Last()) == "table", "the flight is still the way (an estimate)")
    t.eq(quicker(addon), nil)
end

tests["quicker by air: no moving speed yet, no line"] = function(t)
    local _, addon = start({ [HOME_POST .. ">" .. FAR_POST] = 120 })
    t.ok(type(addon.use("flights").Last()) == "table", "the flight is the way")
    t.eq(quicker(addon), nil)
end

tests["quicker by air: Compare, pure"] = function(t)
    local pick = { from = "A", to = "B", fly = 100, legs = 70, walk = 7000, measured = true }
    local cmp = Flights.Compare(pick, 7)
    t.ok(type(cmp) == "table", "flying wins")
    if type(cmp) == "table" then
        t.eq(cmp.air, 110)
        t.eq(cmp.foot, 1000)
        t.eq(cmp.text, Flights.QUICKER:format("A", "B", "2 min", "17 min"))
    end
    t.eq(Flights.Compare(pick, nil), nil, "no speed")
    t.eq(Flights.Compare(pick, 0), nil, "standing")
    local guess = { from = "A", to = "B", fly = 100, legs = 70, walk = 7000 }
    t.eq(Flights.Compare(guess, 7), nil, "an estimated flight time")
    local slow = { from = "A", to = "B", fly = 2000, legs = 70, walk = 7000, measured = true }
    t.eq(Flights.Compare(slow, 7), nil, "walking is quicker")
    local long = { from = "A", to = "B", fly = 5000, legs = 70, walk = 70000, measured = true }
    local far = Flights.Compare(long, 7)
    t.eq(far and far.air, 5010, "no cap on the time")
    t.eq(Flights.About(40), "40 s")
    t.eq(Flights.About(89), "1 min")
end

return tests
