-- Tests for the boss loot panel reading the shipped drop research
-- (Nav/BossLootData.lua): a boss the research covers lists its full drop
-- table from the start, before any kill and with nothing seen; the seen
-- book only says how often a listed drop was seen, and still covers the
-- bosses the research does not. A boss with nothing known says so
-- plainly. Made-up bosses and items, except Rethilgore and Shadowfang
-- Keep, which are read from the shipped research itself.
-- Not tested in game.
local _, ns = ...

local B = ns.BossLoot
local tests = {}

-- Made-up research in the shipped shape: ids only.
local function research()
    return { instances = {
        { id = 900, area = 901, bosses = {
            { e = 501, npcs = { 7001 }, items = { 4001, 4002 } },
            { npcs = { 7002 }, items = { 4003 } },
            { npcs = { 7003 }, items = {} },
        } },
    } }
end

local function count(set)
    local n = 0
    if type(set) == "table" then
        for _ in pairs(set) do n = n + 1 end
    end
    return n
end

tests["boss loot research: an encounter entry matches by encounter id, with or without the creature"] = function(t)
    t.ok(type(B.Research) == "function", "BossLoot.Research")
    if type(B.Research) ~= "function" then return end
    local byId = B.Research(research(), { key = "e:501" })
    t.ok(type(byId) == "table", "an entry")
    if type(byId) ~= "table" then return end
    t.eq(byId[4001], true)
    t.eq(byId[4002], true)
    t.eq(count(byId), 2)
    local withNpc = B.Research(research(), { key = "e:501", npc = 7001 })
    t.eq(count(withNpc), 2)
end

tests["boss loot research: a creature entry matches by creature id"] = function(t)
    if type(B.Research) ~= "function" then t.ok(false, "BossLoot.Research") return end
    local set = B.Research(research(), { key = "n:7002", npc = 7002 })
    t.ok(type(set) == "table", "an entry")
    if type(set) ~= "table" then return end
    t.eq(set[4003], true)
    t.eq(count(set), 1)
end

tests["boss loot research: no entry is nil; an entry with no items is an empty set"] = function(t)
    if type(B.Research) ~= "function" then t.ok(false, "BossLoot.Research") return end
    t.eq(B.Research(research(), { key = "n:7999", npc = 7999 }), nil, "no entry")
    t.eq(B.Research(nil, { key = "e:501" }), nil, "no research at all")
    local empty = B.Research(research(), { key = "n:7003", npc = 7003 })
    t.ok(type(empty) == "table", "an entry with no items is still an entry")
    t.eq(count(empty), 0)
end

tests["boss loot research: a researched boss lists its full table on first view, nothing seen"] = function(t)
    local found = B.Lookup({}, nil, { key = "e:501", npc = 7001, name = "Gravelmaw the Unfed" }, research())
    t.eq(found.n, 2, "both researched drops")
    t.eq(found.items[4001], 0, "never seen")
    t.eq(found.items[4002], 0, "never seen")
    t.eq(found.kills, 0, "no kills")
    t.eq(found.name, "Gravelmaw the Unfed")
end

tests["boss loot research: seen counts annotate the researched rows; the research is the list"] = function(t)
    local book = { ["e:501"] = { name = "Gravelmaw the Unfed", kills = 2,
        items = { [4001] = { times = 2 }, [4999] = { times = 1 } } } }
    local found = B.Lookup(book, nil, { key = "e:501", npc = 7001 }, research())
    t.eq(found.kills, 2)
    t.eq(found.items[4001], 2, "seen twice")
    t.eq(found.items[4002], 0, "researched, not seen")
    t.eq(found.items[4999], nil, "seen but not in the research: not listed")
    t.eq(found.n, 2)
end

tests["boss loot research: a boss with no research entry keeps the learned list"] = function(t)
    local book = { ["n:7999"] = { name = "Old Mossback", kills = 1,
        items = { [4001] = { times = 1 } } } }
    local found = B.Lookup(book, nil, { key = "n:7999", npc = 7999 }, research())
    t.eq(found.n, 1)
    t.eq(found.items[4001], 1)
    t.eq(found.kills, 1)
end

tests["boss loot research: Rethilgore resolves in the shipped research"] = function(t)
    local data = ns.BossLootData
    t.ok(type(data) == "table", "the shipped research is loaded")
    if type(data) ~= "table" then return end
    local found = B.Lookup(nil, nil, { key = "n:3914", npc = 3914, name = "Rethilgore" }, data)
    t.eq(found.n, 3, "Rethilgore's researched drops")
    t.eq(found.items[273456], 0)
    t.eq(found.items[5254], 0)
    t.eq(found.items[273457], 0)
    t.eq(found.kills, 0, "on first view")
    -- The same keep by encounter key, the creature not read.
    local byEnc = B.Lookup(nil, nil, { key = "e:97" }, data)
    t.eq(byEnc.n, 3, "the encounter entry's drops")
    t.eq(byEnc.items[6323], 0)
    t.eq(byEnc.items[6321], 0)
    t.eq(byEnc.items[273637], 0)
end

-- The E2E drop set as gear facts (as client.gear answers them), for a
-- paladin in the worn pieces below: a tank helm, healer grips, a weak
-- cloth robe, cloth cuffs a healer would want, a dagger a paladin cannot
-- use, plain plate boots, and a tooth that is not gear.
local STA, DEF = "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"
local INT, HEAL, STR = "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_STRENGTH_SHORT"
local WORN = {
    [1] = { kind = "INVTYPE_HEAD", stats = { [STA] = 5, [INT] = 8 } },
    [10] = { kind = "INVTYPE_HAND", stats = { [STA] = 12, [STR] = 8 } },
    [5] = { kind = "INVTYPE_CHEST", stats = { [STA] = 30, [INT] = 10 } },
    [9] = { kind = "INVTYPE_WRIST", stats = { [STA] = 10 } },
    [8] = { kind = "INVTYPE_FEET", stats = { [STA] = 9 } },
}
local GEAR = {
    [4001] = { kind = "INVTYPE_HEAD", classID = 4, subclassID = 4, minLevel = 50, unmet = {},
               stats = { [STA] = 20, [DEF] = 10 } },
    [4002] = { kind = "INVTYPE_HAND", classID = 4, subclassID = 4, minLevel = 50, unmet = {},
               stats = { [INT] = 15, [HEAL] = 20 } },
    [4003] = { kind = "INVTYPE_ROBE", classID = 4, subclassID = 1, minLevel = 50, unmet = {},
               stats = { [INT] = 2 } },
    [4004] = { kind = "INVTYPE_WRIST", classID = 4, subclassID = 1, minLevel = 50, unmet = {},
               stats = { [INT] = 30, [HEAL] = 40 } },
    [4006] = { kind = "INVTYPE_WEAPON", classID = 2, subclassID = 15, minLevel = 50, unmet = { "Dagger" },
               stats = { [STA] = 50 } },
    [4007] = { kind = "INVTYPE_FEET", classID = 4, subclassID = 4, minLevel = 50, unmet = {},
               stats = { [STA] = 1 } },
    [4008] = {},
}
local NAMES = {
    [4001] = "Thornhelm", [4002] = "Sunward Grips", [4003] = "Moth Robe", [4004] = "Dawnweave Cuffs",
    [4006] = "Needle of Spite", [4007] = "Dull Sabatons", [4008] = "Odd Tooth",
}

local function factsFor(ids)
    local facts = {}
    for i = 1, #ids do
        local id = ids[i]
        local gear = {}
        local src = GEAR[id]
        if type(src) == "table" then
            for k, v in pairs(src) do gear[k] = v end
        end
        gear.worn = WORN
        facts[id] = { name = NAMES[id], loaded = true, quality = 3, gear = gear }
    end
    return facts
end

tests["boss loot research: the class filter and the role order hold on researched rows"] = function(t)
    local ids = { 4001, 4002, 4003, 4004, 4006, 4007, 4008 }
    local data = { instances = { { id = 900, area = 901, bosses = {
        { npcs = { 7001 }, items = ids } } } } }
    local found = B.Lookup({}, nil, { key = "n:7001", npc = 7001, name = "Gravelmaw the Unfed" }, data)
    t.eq(found.n, 7, "the whole researched table")
    local who = { pack = ns.Packs.PALADIN, role = "tank", level = 60 }
    local rows = B.Rows(found, factsFor(ids), who)
    local byKey = {}
    for i = 1, #rows do byKey[rows[i].key] = rows[i] end
    t.eq(byKey[4006], nil, "a dagger a paladin cannot use is left out")
    t.eq(byKey[4008], nil, "what is not gear is left out")
    t.eq(byKey[4003], nil, "weak cloth for a plate wearer is left out")
    t.ok(byKey[4001] ~= nil, "the helm is listed")
    if byKey[4001] then t.eq(byKey[4001].state, "top", "the tank upgrade stands on top") end
    if rows[1] then
        t.eq(rows[1].key, 4001, "the chosen role's upgrade is the first row")
    else
        t.ok(false, "a first row")
    end
    t.ok(byKey[4002] ~= nil, "the healer grips are listed")
    if byKey[4002] then t.eq(byKey[4002].state, "other", "another role's upgrade below, faded") end
    t.ok(byKey[4004] ~= nil, "the healer cuffs are listed")
    if byKey[4004] then t.eq(byKey[4004].state, "other") end
    t.ok(byKey[4007] ~= nil, "the plain boots are listed")
    if byKey[4007] then t.eq(byKey[4007].state, "plain") end
    -- And the kit view carries them as item lines.
    local view = B.View(found, rows, who, ns.id)
    local listed = 0
    for i = 1, #view.children do
        if view.children[i].kind == "itemLine" then listed = listed + 1 end
    end
    t.eq(listed, #rows, "one item line a row")
end

tests["boss loot research: a boss with nothing known says no drops are known"] = function(t)
    local found = B.Lookup({}, nil, { key = "n:7999", npc = 7999, name = "Nobody" }, research())
    t.eq(found.n, 0)
    local view = B.View(found, {}, {}, nil)
    local empty
    for i = 1, #view.children do
        if view.children[i].kind == "empty" then empty = view.children[i] end
    end
    t.ok(empty ~= nil, "the empty state")
    if empty then
        t.eq(empty.text, "No drops known for this boss.")
        t.eq(empty.how, "No drops in the researched tables for this boss.")
    end
    t.eq(B.Lines(found, {}, {}, nil), { "Nobody: no drops known for this boss." })
end

tests["boss loot research: the list is headed as what the boss can drop; unseen rows carry no seen count"] = function(t)    local pack = { weights = { tank = {}, heal = {} },
        roles = { tank = { name = "Protection" }, heal = { name = "Holy" } } }
    local who = { pack = pack, role = "tank" }
    local found = { name = "Gravelmaw the Unfed", kills = 0, n = 1, items = { [4001] = 0 } }
    local rows = { { key = 4001, times = 0, name = "Thornhelm", state = "top", role = "tank", delta = 25 } }
    local lines = B.Lines(found, rows, who, nil)
    t.eq(lines[1], "Gravelmaw the Unfed: loot this boss can drop")
    t.eq(lines[2], "|cffffffffThornhelm: upgrade +25 for Protection|r", "no seen count on an unseen drop")
end

tests["boss loot: the panel offers its ask (Open, Close, Shown) and nothing is shown before it"] = function(t)
    local api = ns.bossLoot
    t.ok(type(api) == "table", "the module's api")
    if type(api) ~= "table" then return end
    t.eq(type(api.Open), "function", "Open is the ask")
    t.eq(type(api.Close), "function", "Close")
    t.eq(type(api.Shown), "function", "Shown")
    if type(api.Shown) == "function" then
        t.eq(api.Shown(), false, "nothing shown before any ask")
    end
end

return tests
