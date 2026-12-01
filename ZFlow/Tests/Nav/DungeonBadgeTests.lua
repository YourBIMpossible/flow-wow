local _, ns = ...

-- Tests for ZFlow/Nav/DungeonBadge.lua (FLOW-PARITY B-55): the dungeon key
-- badge's text, tooltip and click, as data. Pure. Made-up dungeons.

local tests = {}

local function B() return ns.DungeonBadge end

tests["dungeon badge: the best run is the one with the highest measured ratio"] = function(t)
    local list = { { key = 1, name = "A", ratio = 1.3, count = 3 }, { key = 2, name = "B", count = 5 },
                   { key = 3, name = "C", ratio = 2.5, count = 4 } }
    t.eq(B().Best(list).key, 3)
    t.eq(B().Best({ { key = 1, name = "A", count = 5 } }), nil, "nothing measured: no suggestion")
    t.eq(B().Best(nil), nil)
end

-- FLOW-PARITY B-54 (lead sections 1029, 1031; Flow Dungeons.lua D.MIN_QUESTS
-- 3, D.THRESHOLD 1.25, :35-36, D:Best :957-963): a run is suggested only
-- with at least B.MIN_QUESTS quests for you now and at least B.THRESHOLD
-- times your questing XP per hour (your own measured ratio). Fails before:
-- any measured ratio above 0 was suggested.
tests["dungeon badge B-54: suggested only with three quests and 1.25 times your rate"] = function(t)
    t.eq(B().MIN_QUESTS, 3)
    t.eq(B().THRESHOLD, 1.25)
    t.eq(B().Best({ { key = 1, name = "A", ratio = 2.0, count = 2 } }), nil, "two quests: not worth it")
    t.eq(B().Best({ { key = 1, name = "A", ratio = 1.2, count = 5 } }), nil, "1.2 times: not enough")
    t.eq(B().Best({ { key = 1, name = "A", ratio = 1.25, count = 3 } }).key, 1, "the edges count")
    t.eq(B().Best({ { key = 1, name = "A", ratio = 3, count = 2.5 } }), nil, "a count that is not whole is not read")
    t.eq(B().Best({ { key = 1, name = "A", ratio = 3 } }), nil, "count not known: not suggested")
    local tie = B().Best({ { key = 2, name = "Bb", ratio = 2, count = 3 }, { key = 1, name = "Aa", ratio = 2, count = 3 } })
    t.eq(tie.key, 1, "a tie goes to the lower name")
end

tests["dungeon badge: no badge inside a dungeon or with no run"] = function(t)
    t.eq(B().Status({ inside = true, prepared = { key = 1, name = "A", ratio = 2 } }), nil)
    t.eq(B().Status({}), nil)
    t.eq(B().Status(nil), nil)
end

tests["dungeon badge: a suggested run shows its ratio and prepares on click"] = function(t)
    local s = B().Status({ best = { key = 3, name = "C", ratio = 2.46 }, solo = false, tip = { "C: 2 of 5 in your log" } })
    t.eq(s.text, "2.5x")
    t.eq(s.tone, "good")
    t.eq(s.action, "prepare"); t.eq(s.key, 3)
    t.eq(s.clickText, B().PREPARE)
    t.eq(s.tip, { "C: 2 of 5 in your log" })
end

tests["dungeon badge: the prepared run wins, cancels on click; alone it is muted and says it needs a group"] = function(t)
    local s = B().Status({ prepared = { key = 1, name = "A" }, best = { key = 3, name = "C", ratio = 2 }, solo = true })
    t.eq(s.key, 1)
    t.eq(s.text, "?", "not measured")
    t.eq(s.tone, "muted")
    t.eq(s.action, "cancel"); t.eq(s.clickText, B().CANCEL)
    t.eq(s.tip[#s.tip], B().NEEDS_GROUP)
end

-- §639: Build gathers Status's input from the game and the modules.
-- o.suggest: the "Suggest dungeons" setting (B-54; off unless given).
local function fakeK(o)
    local mods = o.mods or {}
    return {
        client = {
            instance = function() return { inside = o.inside == true, kind = o.kind or "none" } end,
            grouped = function() return o.grouped end,
        },
        use = function(name) return mods[name] end,
        settings = { get = function(_, key) if key == "nav.dungeonSuggest" then return o.suggest end end },
    }
end

-- B-54: the quests for you now, per dungeon, as Build is handed them.
local COUNTS = { [1] = 4, [2] = 3, [3] = 0 }
local function countOf(key) return COUNTS[key] end

local ST = { byKey = {
    [1] = { key = 1, name = "A", ids = { 11 }, minQ = 10 },
    [2] = { key = 2, name = "B", ids = { 12 }, minQ = 20 },
    [3] = { key = 3, name = "Empty", ids = {}, minQ = 15 },
} }

local RATIOS = { A = 1.2, B = 2.5 }
local VISIT = { Ratio = function(name) return RATIOS[name] end }

tests["dungeon badge: Build picks the best measured run, grouped, with its rate in the tip"] = function(t)
    local s = B().Build(fakeK({ grouped = true, suggest = true, mods = { dungeonVisit = VISIT } }), ST, countOf)
    t.eq(s.inside, false)
    t.eq(s.solo, false)
    t.eq(s.prepared, nil, "no dungeonRun module: no prepared run")
    t.eq(s.best.key, 2); t.eq(s.best.ratio, 2.5)
    t.eq(s.tip[1], "B")
    t.eq(B().Status(s).text, "2.5x")
end

tests["dungeon badge: Build takes the prepared run from dungeonRun when it is there"] = function(t)
    local run = { State = function() return { key = 1, name = "A" } end }
    local s = B().Build(fakeK({ grouped = false, suggest = true, mods = { dungeonVisit = VISIT, dungeonRun = run } }),
        ST, countOf)
    t.eq(s.prepared.key, 1); t.eq(s.prepared.ratio, 1.2)
    t.eq(s.solo, true)
    t.eq(s.tip[1], "A")
end

tests["dungeon badge: Build inside a dungeon, or with nothing read, gives no badge"] = function(t)
    t.eq(B().Status(B().Build(fakeK({ inside = true, kind = "party", mods = { dungeonVisit = VISIT } }), ST)), nil)
    t.eq(B().Status(B().Build(fakeK({ grouped = true }), nil)), nil)
    t.eq(B().Status(B().Build(nil, nil)), nil)
end

-- B-54 (lead section 1031): "Suggest dungeons" (nav.dungeonSuggest, off
-- by default, Settings/Rows.lua) gates the suggestion, as Flow's badge
-- (Dungeons.lua :1825). Off: no suggested run; the prepared run, the
-- player's own, still shows. Fails before: the setting was not read.
tests["dungeon badge B-54: the suggestion only with Suggest dungeons on"] = function(t)
    t.eq(B().SUGGEST_SETTING, "nav.dungeonSuggest")
    local off = B().Build(fakeK({ grouped = true, mods = { dungeonVisit = VISIT } }), ST, countOf)
    t.eq(off.best, nil, "off: nothing suggested")
    t.eq(B().Status(off), nil, "and no badge")
    local run = { State = function() return { key = 1, name = "A" } end }
    local prepared = B().Build(fakeK({ grouped = true, mods = { dungeonVisit = VISIT, dungeonRun = run } }), ST, countOf)
    t.eq(prepared.prepared.key, 1, "a prepared run still shows")
    t.eq(B().Status(prepared).action, "cancel")
    local raising = fakeK({ grouped = true, mods = { dungeonVisit = VISIT } })
    raising.settings = { get = function() error("no settings") end }
    t.eq(B().Build(raising, ST, countOf).best, nil, "a setting that cannot be read is off")
end

tests["dungeon badge B-54: Build counts the quests for you now; too few is no suggestion"] = function(t)
    local few = function(key) if key == 2 then return 2 end return 4 end
    local s = B().Build(fakeK({ grouped = true, suggest = true, mods = { dungeonVisit = VISIT } }), ST, few)
    t.eq(s.best, nil, "B (2.5x) has two quests; A (1.2x) is below 1.25")
end

-- B-54 through the add-on's own Dungeon Quests reader: the count is the
-- pane's quests you have and can pick up now (DungeonRead R.Pane's log
-- and pickup groups), from a made-up Questie and the fake client.
tests["dungeon badge B-54: the count comes from the Dungeon Quests pane"] = function(t)
    if type(B().CountOf) ~= "function" then return t.ok(false, "no B.CountOf") end
    local DM = 1581
    local quests = {}
    for i = 1, 3 do
        quests[100 + i] = { Id = 100 + i, name = "Quest " .. i, level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } }
    end
    quests[104] = { Id = 104, name = "Later One", level = 30, requiredLevel = 28, zoneOrSort = DM,
        Starts = { NPC = { 501 } } }
    local db = { QuestPointers = {} }
    for id in pairs(quests) do db.QuestPointers[id] = true end
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC() return { name = "Gryan", friendlyToFaction = "A" } end
    function db.QueryQuestSingle(id, field)
        local q = quests[id]
        if not q then return nil end
        if field == "questLevel" then return q.level end
        return q[field]
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId() return nil end
    function zones:GetDungeons() return { [DM] = { "The Deadmines" } } end
    local c = ns.make.fakeClient()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    c.setQuestLog({ { id = 101, title = "Quest 1" } })
    for id = 101, 104 do c.setQuestDone(id, false) end
    local R = ns.DungeonRead
    local st = R.Start(c)
    local guard = 0
    while st.state == "building" and guard < 100 do
        R.Step(st, c, 2)
        guard = guard + 1
    end
    t.eq(B().CountOf(st, c, DM), 3, "one in the log, two to pick up; the level-28 one is for later")
    t.eq(B().CountOf(st, c, 424242), nil, "no such dungeon: not known")
    t.eq(B().CountOf(nil, c, DM), nil, "nothing read: not known")
end

return tests
