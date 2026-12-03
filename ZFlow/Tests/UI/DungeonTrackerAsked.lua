-- The in-dungeon tracker (UI/DungeonTracker.lua) under the owner's rule
-- for every Z-Flow window (2026-12-01, the Advisor ruling; the owner
-- again 2026-12-02, over this very window popping up mid-fight and right
-- after a boss died): no window opens on its own. The tracker's lists
-- keep updating as bosses die -- that bookkeeping is wanted -- but the
-- window itself opens only when the player asks, through the tracker's
-- Open (the surface the arrow menu's Flow windows row calls for every
-- other window; that level stands at its row cap, so the row itself is
-- a named need in this build's READY). Closed is where the window
-- starts, and where it stays until asked.
-- A made-up Questie; no quest data of any add-on. Not tested in game.
--
-- Red before the code: entering a dungeon shows the window, a boss kill
-- shows it again after the player closed it, and the tracker has no
-- Open at all.
local _, ns = ...

local tests = {}

local ID = "dungeonTracker"
local DM = 1581

local function questie(opts)
    opts = opts or {}
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [102] = { Id = 102, name = "Collecting Memories", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
    }
    local db = { QuestPointers = { [101] = true, [102] = true } }
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC() return { name = "Gryan", friendlyToFaction = "A" } end
    function db.QueryQuestSingle(id, field)
        local q = quests[id]
        if not q then return nil end
        if field == "questLevel" then return q.level end
        return q[field]
    end
    local zones = {}
    function zones:GetDungeons()
        if opts.badList then error("no list (test)") end
        return { [DM] = { "The Deadmines" } }
    end
    return db, zones
end

local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance")
    c.setLevel(18)
    c.setQuestDone(101, false); c.setQuestDone(102, false)
    c.setQuestLog({ { id = 101, title = "Red Silk", objectives = {} } })
    if opts.outside then
        c.setInstance({ inside = false, kind = "none" })
    else
        c.setInstance({ inside = true, kind = "party" })
        c.setInstanceName(opts.name or "The Deadmines")
    end
    local db, zones = questie(opts)
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(3, 30)
    return c, addon
end

local function shown(c)
    local rec = c.kitWindows()[ID]
    return rec ~= nil and rec.shown == true, rec
end

local function texts(rec)
    local out = {}
    for _, p in ipairs(rec and rec.parts or {}) do
        if p.text ~= nil then out[#out + 1] = tostring(p.text) end
    end
    return table.concat(out, " | ")
end

local function kill(c, id, name)
    c.fire("ENCOUNTER_END", id, name, 1, 5, 1)
    c.advance(0.2, 2)
end

tests["dungeon tracker asked: entering a dungeon does not open it, and its lists are ready"] = function(t)
    local c = boot()
    local on, rec = shown(c)
    t.eq(on, false, "not opened on its own inside")
    t.ok(rec ~= nil, "the window is drawn, shut")
    local words = texts(rec)
    t.ok(words:find("Red Silk", 1, true) ~= nil, "the quest in your log is listed: " .. words)
    t.ok(words:find(ns.DungeonTracker.NO_KILL, 1, true) ~= nil, "no boss yet says so")
end

tests["dungeon tracker asked: a boss kill updates the lists and does not open the window"] = function(t)
    local c = boot()
    kill(c, 1001, "Rhahk'Zor")
    local on, rec = shown(c)
    t.eq(on, false, "the kill does not open it")
    t.ok(texts(rec):find("Rhahk'Zor", 1, true) ~= nil, "the kill is listed: " .. texts(rec))
    t.ok(texts(rec):find(ns.DungeonTracker.KILLS .. " (1)", 1, true) ~= nil, "the count moved")
end

tests["dungeon tracker asked: asked, it shows the kills so far; closed, a kill does not reopen it"] = function(t)
    local c, addon = boot()
    local api = addon.dungeonTracker
    t.eq(type(api), "table", "the tracker api")
    if type(api) ~= "table" then return end
    t.eq(type(api.Open), "function", "the tracker can be asked to open")
    if type(api.Open) ~= "function" then return end
    kill(c, 1001, "Rhahk'Zor")
    t.eq(api.Open(), true, "asked inside a dungeon: it opens")
    local on, rec = shown(c)
    t.eq(on, true, "shown when asked")
    t.ok(texts(rec):find("Rhahk'Zor", 1, true) ~= nil, "the kill so far is in it")
    t.eq(c.kitClose(ID), true, "the player closes it")
    t.eq((shown(c)), false, "closed")
    kill(c, 1002, "Mr. Smite")
    t.eq((shown(c)), false, "a kill while closed does not reopen it")
    t.eq(api.Open(), true, "asked again: it opens")
    local _, rec2 = shown(c)
    t.ok(texts(rec2):find("Mr. Smite", 1, true) ~= nil, "the second kill was kept too")
    if type(api.Close) == "function" then
        api.Close()
        t.eq((shown(c)), false, "the ask can close it too")
    end
end

tests["dungeon tracker asked: opening it outside a dungeon shows nothing"] = function(t)
    local c, addon = boot({ outside = true })
    local api = addon.dungeonTracker
    if type(api) ~= "table" or type(api.Open) ~= "function" then
        t.eq(type(api) == "table" and api.Open, "function", "the tracker can be asked to open")
        return
    end
    t.eq(api.Open(), false, "outside, the ask opens nothing")
    t.eq((shown(c)), false, "nothing shown outside")
end

-- The ask surface the arrow menu's Flow windows row needs is on the
-- module: Open and Close beside Refresh and Shown, in the api the
-- module hands back and in what it provides. (The row itself waits on
-- room in that level -- see this build's READY.)
tests["dungeon tracker asked: the tracker offers the ask on its api"] = function(t)
    local _, addon = boot()
    local api = addon.dungeonTracker
    t.eq(type(api), "table", "the tracker api")
    if type(api) ~= "table" then return end
    t.eq(type(api.Open), "function", "Open is offered")
    t.eq(type(api.Close), "function", "Close is offered")
    t.eq(type(api.Shown), "function", "Shown is offered")
    t.eq(api.Shown(), false, "and it starts shut")
end

return tests
