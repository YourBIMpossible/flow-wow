local _, ns = ...

-- FLOW-PARITY B-01, option (1) end to end (lead section 1102): on the whole
-- add-on, a crossing a party member sent (Nav/PartyCrossings.lua) gives a
-- fresh account the boat step for a quest over the sea, and the step says
-- who it is from; a crossing of your own that joins the same two maps wins.
-- Quest log -> Questie stand-in -> Travel (crossings) -> the quest arrow.
-- Made-up places, quests, crossings and names. Not tested in game.
-- Fails before: a fresh account had no crossing, so the quest was far.

local tests = {}
local N = ns.Nav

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

local function boat(name)
    return { key = "boat", how = "boat", seen = 2,
             a = { cont = 1, map = 1411, x = 0.5, y = 0.1, name = name or "Durotar dock" },
             b = { cont = 0, map = 1420, x = 0.6, y = 0.6, name = "Tirisfal dock" } }
end

local function start(account)
    local c = ns.make.fakeClient()
    account = account or {}
    account.settings = { nav = { routeWalk = false }, party = { crossingsShare = true } }
    c.setSaved(ns.id.accountDB, account)
    c.setZone(1, 1411); c.setPosition(1411, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(1411, 1000, 500); c.setMapCont(1411, 1)
    c.setMapSize(1420, 1000, 1000); c.setMapCont(1420, 0)
    c.setMapCorners(1411, { cont = 1, ox = 1000, oy = 2000, ex = 0, ey = -1000, sx = -500, sy = 0 })
    c.setMapCorners(1420, { cont = 0, ox = 1000, oy = 1000, ex = 0, ey = -1000, sx = -1000, sy = 0 })
    c.setClass("WARRIOR"); c.setFaction("Horde")
    c.setPlayerName("Bert"); c.setAddonName("Bert")
    c.setGrouped(true); c.setParty({ { unit = "party1", name = "Anna" } })
    c.setOnTaxi(false)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({ { id = 303, title = "Wolves", objectives = { { text = "Wolves slain: 0/4" } } } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(2, 8)
    return c, addon
end

local function annaSays()
    local PC = N.PartyCrossings
    return PC.Encode(PC.Mine({ boat() }, "Horde"), ns.id.commVersion)[1]
end

local function shown(c)
    local a = c.arrows[1]
    if not a.shown then return nil end
    return a.lines
end

tests["party crossings B-01 e2e: a member's boat gives a fresh account the step, saying who it is from"] = function(t)
    if type(N.PartyCrossings) ~= "table" then return t.ok(false, "no Nav/PartyCrossings.lua") end
    local c = start()
    -- The first step is on the arrow one pass after start (lead, run on White).
    c.advance(2, 8)
    local first = shown(c)
    t.eq(first and first[3], ns.Nav.Travel.FAR, "far before")
    c.addonDeliver(N.PartyCrossings.Prefix(), annaSays(), "PARTY", "Anna")
    c.advance(2, 8)
    local l = shown(c)
    t.eq(l and l[1], "Boat to Tirisfal dock")
    t.eq(l and l[2], "Then: Wolves" .. ns.Nav.Travel.FROM:format("Anna"))
    t.eq(c.saved(ns.id.accountDB).learned.places.crossings, nil, "your own list stays empty")
end

tests["party crossings B-01 e2e: your own crossing for the same two maps wins"] = function(t)
    if type(N.PartyCrossings) ~= "table" then return t.ok(false, "no Nav/PartyCrossings.lua") end
    local c = start({ learned = { places = { crossings = { boat("My own dock") } } } })
    c.addonDeliver(N.PartyCrossings.Prefix(), annaSays(), "PARTY", "Anna")
    c.advance(2, 8)
    local l = shown(c)
    t.eq(l and l[2], "Then: Wolves", "no member named: your own crossing")
    t.ok(l ~= nil and l[3] ~= nil and l[3]:find("My own dock", 1, true) ~= nil, "your own dock: " .. tostring(l and l[3]))
end

-- Twin's CH1/CH2 (lead section 1108): with the row off, the crossings members
-- sent earlier and still kept are not used: the way is your own only.
-- Fails before: withParty read the kept list whatever the row said.
tests["party crossings B-01 e2e: the row off: a kept member's crossing is not used"] = function(t)
    if type(N.PartyCrossings) ~= "table" then return t.ok(false, "no Nav/PartyCrossings.lua") end
    local PC = N.PartyCrossings
    local row = PC.Decode(annaSays(), ns.id.commVersion).crossings[1]
    local key = PC.Key(row)
    local stored = { [key] = { key = "party:" .. key, how = row.how, a = row.a, b = row.b, seen = N.CROSSING_SURE,
        from = "Anna", source = "party" } }
    local c, addon = start({ learned = { places = { partyCrossings = stored } } })
    addon.settings:set(PC.SETTING, false)
    c.advance(2, 8)
    local l = shown(c)
    t.ok(l ~= nil, "the arrow shows")
    if l == nil then return end
    for _, line in ipairs(l) do
        t.ok(not tostring(line):find("Anna", 1, true), "no member named: " .. tostring(line))
    end
    t.eq(l[3], ns.Nav.Travel.FAR, "no crossing of your own: far")
end

return tests
