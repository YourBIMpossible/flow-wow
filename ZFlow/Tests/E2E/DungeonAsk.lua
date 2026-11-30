-- FLOW-PARITY B-51: "Ask my group in chat who has its quests", end to end on
-- the whole add-on loaded on a fake client. Flow's Modules/Nav/Dungeons.lua
-- D:AskParty (:1711) sent the line itself; Z-Flow never sends: the word
-- says the line for the player to type in chat. The run asked about is the
-- prepared one, else the dungeon you are in. A made-up Questie; no quest
-- data of any add-on. Offline: the reads are the fake client's, not the
-- game's. Not tested in game.
local _, ns = ...
local tests = {}

local DM = 1581

local function questie()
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
    function zones:GetDungeons() return { [DM] = { "The Deadmines" } } end
    return db, zones
end

local function row(id, title)
    return { id = id, title = title, objectives = { { text = "x 0/1", done = false } } }
end

-- opts: outside, log, grouped
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    c.setQuestDone(101, false); c.setQuestDone(102, false)
    c.setQuestLog(opts.log or { row(101, "Red Silk") })
    c.setGrouped(opts.grouped)
    if opts.outside then
        c.setInstance({ inside = false, kind = "none" })
    else
        c.setInstance({ inside = true, kind = "party" })
        c.setInstanceName("The Deadmines")
    end
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(3, 30)
    return c, addon
end

local function typed(c, rest)
    local from = #c.printed
    c.slashes[ns.id.slash](rest)
    local out = {}
    for i = from + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return out
end

local function has(lines, text)
    for _, line in ipairs(lines) do
        if line == text then return true end
    end
    return false
end

local T = ns.id.title .. ": "

tests["dungeon ask: inside, the line asks for the quests you still need, for you to type"] = function(t)
    local c = boot({ grouped = true })
    local lines = typed(c, "dungeon ask")
    t.ok(has(lines, T .. ns.DungeonVisit.ASK_INTRO), "the intro line: " .. tostring(lines[1]))
    t.ok(has(lines, "  The Deadmines quests I still need: Collecting Memories. Can anyone share them?"),
        "the line to type: " .. tostring(lines[2]))
end

tests["dungeon ask: every quest in your log: the line offers them"] = function(t)
    local c = boot({ grouped = true, log = { row(101, "Red Silk"), row(102, "Collecting Memories") } })
    local lines = typed(c, "dungeon ask")
    t.ok(has(lines, "  The Deadmines quests I can share: Collecting Memories, Red Silk. Say if you need one."),
        "the offer: " .. tostring(lines[2]))
end

tests["dungeon ask: alone, the line is still given and says you are not in a group"] = function(t)
    local c = boot({ grouped = false })
    local lines = typed(c, "dungeon ask")
    t.ok(has(lines, "  " .. ns.DungeonVisit.ASK_ALONE), "the alone note: " .. table.concat(lines, " | "))
end

tests["dungeon ask: the prepared run is asked about, even outside"] = function(t)
    local c, addon = boot({ outside = true, grouped = true })
    typed(c, "dungeon ask")
    c.advance(3, 30)
    addon.use("dungeonRun").Prepared(DM, "The Deadmines", nil, 4)
    local lines = typed(c, "dungeon ask")
    t.ok(has(lines, "  The Deadmines quests I still need: Collecting Memories. Can anyone share them?"),
        "the prepared run's line: " .. table.concat(lines, " | "))
end

tests["dungeon ask: outside with no run prepared: says so"] = function(t)
    local c = boot({ outside = true })
    typed(c, "dungeon ask")
    c.advance(3, 30)
    local lines = typed(c, "dungeon ask")
    t.ok(has(lines, T .. ns.DungeonVisit.ASK_NONE:format(ns.id.slash)), "the none line: " .. table.concat(lines, " | "))
end

tests["dungeon ask: pure, the line is cut to what the chat box takes"] = function(t)
    local V = ns.DungeonVisit
    t.eq(V.AskText("X", {}, {}), nil, "nothing to ask")
    local long = {}
    for i = 1, 40 do long[i] = "Quest number " .. i end
    local text = V.AskText("X", long, {})
    t.eq(#text, V.ASK_MAX, "cut to the most the box takes")
    t.eq(text:sub(-3), "...", "and ends in dots")
end

return tests
