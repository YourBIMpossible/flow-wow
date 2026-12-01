local _, ns = ...

-- FLOW-PARITY B-03 (a) (lead section 1094; Zen-3's PLAN B-03, from-zen
-- RESULTS ~:13063-13067; Flow Modules/Nav/Crossings.lua b657e6e5:205-225
-- C.Waiting and :333-347 the crossings word and its forget): the
-- `crossings` word says the crossings you know from your own trips (how,
-- from <-> to, and the wait you stood through), the steps of yours waiting
-- over the sea (the crossings module's api.Waiting(), from the last ways it
-- gave), or that nothing waits; `crossings forget` empties the crossings
-- learned from your trips and says how many. Whole add-on on a fake client;
-- made-up places, quests and crossings. Not tested in game.
-- Fails before: the module had no word and no Waiting.

local tests = {}
local N = ns.Nav

local function questie()
    local db = {}
    function db.GetQuest(id)
        if id == 303 then return { ObjectiveData = { { Type = "monster", Id = 9002 } } } end
        if id == 304 then return { ObjectiveData = { { Type = "monster", Id = 9003 } } } end
    end
    function db.GetNPC(id)
        if id == 9002 then return { name = "Far Wolf", spawns = { [40] = { { 50, 50 } } } } end
        if id == 9003 then return { name = "Near Boar", spawns = { [12] = { { 50, 30 } } } } end
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [12] = 1411, [40] = 1420 })[area] end
    return db, zones
end

-- A boat taken twice; the player stood 180 seconds on the Durotar dock.
local function boat()
    return { key = "boat", how = "boat", seen = 2,
             a = { cont = 1, map = 1411, x = 0.5, y = 0.1, name = "Durotar dock", wait = 180 },
             b = { cont = 0, map = 1420, x = 0.6, y = 0.6, name = "Tirisfal dock" } }
end

local function wolves() return { id = 303, title = "Wolves", objectives = { { text = "Wolves slain: 0/4" } } } end
local function boars() return { id = 304, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } } end

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    local saved = opts.saved or { learned = { places = { crossings = { boat() } } } }
    saved.settings = { nav = { routeWalk = false } }
    c.setSaved(ns.id.accountDB, saved)
    c.setZone(1, 1411); c.setPosition(1411, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(1411, 1000, 500); c.setMapCont(1411, 1)
    c.setMapSize(1420, 1000, 1000); c.setMapCont(1420, 0)
    c.setMapCorners(1411, { cont = 1, ox = 1000, oy = 2000, ex = 0, ey = -1000, sx = -500, sy = 0 })
    c.setMapCorners(1420, { cont = 0, ox = 1000, oy = 1000, ex = 0, ey = -1000, sx = -1000, sy = 0 })
    c.setClass("WARRIOR"); c.setFaction("Horde")
    c.setOnTaxi(false)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog(opts.log or { wolves() })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

-- What the word printed.
local function say(c, rest)
    local before = #c.printed
    c.slashes[ns.id.slash](rest)
    local out = {}
    for i = before + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return out
end

local function has(lines, text)
    for _, l in ipairs(lines) do if l == text then return true end end
    return false
end

local function starts(lines, head)
    for _, l in ipairs(lines) do if l:sub(1, #head) == head then return true end end
    return false
end

local function wordOn() return type(N.Crossings.FORGOT) == "string" end

tests["crossings word B-03: the crossings you know, with the wait you stood, and the step waiting over the sea"] = function(t)
    if not wordOn() then return t.ok(false, "no crossings word") end
    local c, addon = start()
    local lines = say(c, "crossings")
    t.eq(lines[1], ns.id.title .. ": crossings you can use: 1")
    t.ok(has(lines, "  boat: boat Durotar dock <-> Tirisfal dock. " .. N.CrossingWaitLine("boat", 180)),
        "how, from <-> to and the wait: " .. table.concat(lines, " | "))
    t.ok(starts(lines, "  on your route: "), "the Wolves step waits over the sea")
    local mod = addon.use(N.Crossings.NAME)
    t.ok(type(mod) == "table" and type(mod.Waiting) == "function", "the module gives Waiting")
    if type(mod) == "table" and type(mod.Waiting) == "function" then
        local steps = mod.Waiting()
        t.eq(#steps, 1)
        if steps[1] then t.eq(steps[1].toCont, 0) end
    end
end

tests["crossings word B-03: with nothing over the sea it says so"] = function(t)
    if not wordOn() then return t.ok(false, "no crossings word") end
    local c = start({ log = { boars() } })
    local lines = say(c, "crossings")
    t.ok(has(lines, "  nothing of yours waits on another continent"), table.concat(lines, " | "))
    t.ok(not starts(lines, "  on your route: "))
end

tests["crossings word B-03: forget empties your own crossings and says how many"] = function(t)
    if not wordOn() then return t.ok(false, "no crossings word") end
    local c, addon = start()
    local lines = say(c, "crossings forget")
    t.eq(lines[1], ns.id.title .. ": " .. N.Crossings.FORGOT:format(1))
    local kept = addon.store:get("account", N.CROSSING_PLACES)
    t.ok(kept == nil or (type(kept) == "table" and #kept == 0), "none kept")
    lines = say(c, "crossings")
    t.eq(lines[1], ns.id.title .. ": crossings you can use: 0")
    lines = say(c, "crossings forget")
    t.eq(lines[1], ns.id.title .. ": " .. N.Crossings.FORGOT:format(0), "nothing left: it says 0")
end

tests["crossings word B-03: help lists the word"] = function(t)
    if not wordOn() then return t.ok(false, "no crossings word") end
    local c = start()
    local lines = say(c, "help crossings")   -- the help is paged: ask for the word
    local found = false
    for _, l in ipairs(lines) do
        if l:find(N.Crossings.HELP, 1, true) then found = true end
    end
    t.ok(found, "help names the crossings word")
end

return tests
