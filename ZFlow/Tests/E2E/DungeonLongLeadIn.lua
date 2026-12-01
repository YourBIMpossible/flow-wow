-- FLOW-PARITY B-53 (lead section 1029): "dungeons long <name>" turns
-- longer lead-ins on or off for that dungeon, on the whole add-on loaded on
-- a fake client (Flow's run menu "Include long lead-ins", Modules/Nav/
-- Dungeons.lua :1764-1770, D.LONG_STEPS :34). A Deadmines quest behind a
-- four-quest lead-in is "too long" (S.MAX_STEPS 3) until it is chosen;
-- then it is one more quest to pick up before you go. Saved for this
-- character. A made-up Questie; no quest data of any add-on. Not tested in
-- game.
local _, ns = ...
local tests = {}

local MAP = 1436
local DM = 1581

local function questie()
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [301] = { Id = 301, name = "Long Road 1", level = 15, requiredLevel = 10, zoneOrSort = 12,
            Starts = { NPC = { 501 } } },
        [305] = { Id = 305, name = "Long Road End", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } }, preQuestSingle = { 304 } },
    }
    for i = 2, 4 do
        quests[300 + i] = { Id = 300 + i, name = "Long Road " .. i, level = 15, requiredLevel = 10,
            zoneOrSort = 12, Starts = { NPC = { 501 } }, preQuestSingle = { 299 + i } }
    end
    local npcs = { [501] = { name = "Gryan", friendlyToFaction = "A", spawns = { [40] = { { 30, 40 } } } } }
    local db = { QuestPointers = {} }
    for id in pairs(quests) do db.QuestPointers[id] = true end
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    function db.QueryQuestSingle(id, field)
        local q = quests[id]
        if not q then return nil end
        if field == "questLevel" then return q.level end
        return q[field]
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    function zones:GetDungeons()
        return { [DM] = { "The Deadmines", {}, nil, { { 40, 42.5, 71.8 } } } }
    end
    return db, zones
end

local function boot(char)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, char or {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    for _, id in ipairs({ 101, 301, 302, 303, 304, 305 }) do c.setQuestDone(id, false) end
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({})
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon, addon.problems:count()
end

local function typed(c, rest)
    local from = #c.printed
    c.slashes[ns.id.slash](rest)
    local out = {}
    for i = from + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return out
end

-- The first ask starts the quests' read; the second is answered.
local function asked(c, rest)
    typed(c, rest)
    c.advance(3, 30)
    local lines = typed(c, rest)
    c.advance(1, 5)
    return lines
end

local function with(lines, text)
    for _, line in ipairs(lines) do
        if line:find(text, 1, true) then return line end
    end
    return nil
end

tests["dungeons long e2e: the word turns longer lead-ins on, saved for this character, and off again"] = function(t)
    local W = ns.DungeonWindow
    if type(W.LONG_ON) ~= "string" then return t.ok(false, "no W.LONG_ON") end
    local c, addon, base = boot()
    -- Off: only Red Silk to pick up (the long one is left for later).
    local on = asked(c, "dungeons long the deadmines")
    t.ok(with(on, "The Deadmines: " .. W.LONG_ON:format(2)) ~= nil,
        "on: two to pick up now: " .. table.concat(on, " | "))
    local saved = c.saved(ns.id.charDB)
    local set = nil
    if type(saved) == "table" and type(saved.settings) == "table" and type(saved.settings.nav) == "table" then
        set = saved.settings.nav.dungeonLong
    end
    t.eq(set, { [DM] = true }, "saved for this character")
    local off = typed(c, "dungeons long the deadmines")
    t.ok(with(off, "The Deadmines: " .. W.LONG_OFF:format(1)) ~= nil,
        "off: one again: " .. table.concat(off, " | "))
    local none = typed(c, "dungeons long no such place")
    t.ok(with(none, W.NO_SUCH:format("no such place")) ~= nil, "a name not known: " .. table.concat(none, " | "))
    t.eq(addon.problems:count(), base, "nothing went wrong")
end

tests["dungeons long e2e: the choice is kept over a reload"] = function(t)
    local W = ns.DungeonWindow
    if type(W.LONG_ON) ~= "string" then return t.ok(false, "no W.LONG_ON") end
    local c = boot()
    asked(c, "dungeons long the deadmines")
    local c2, addon2 = boot(c.saved(ns.id.charDB))
    -- The booted add-on's own DungeonRead: ns.offline.addon loads the whole
    -- add-on into a fresh table (tools/offline/zflow-run.lua :78-87), so the
    -- runner's ns.DungeonRead is another one (White, lead section 1031).
    local R2 = nil
    if type(addon2) == "table" then R2 = addon2.DungeonRead end
    t.ok(type(R2) == "table" and type(R2.LongOn) == "function", "the booted add-on's DungeonRead")
    if type(R2) ~= "table" or type(R2.LongOn) ~= "function" then return end
    t.eq(R2.LongOn(DM), true, "read back at start")
    -- Turned off again by the word, as the player left it.
    local off = asked(c2, "dungeons long the deadmines")
    t.ok(with(off, "The Deadmines: " .. W.LONG_OFF:format(1)) ~= nil, table.concat(off, " | "))
end

return tests
