local _, ns = ...
-- Tests for ZFlow/Spells/ClassQuests.lua (lead section 242, DRUID-2): the
-- pure parts, the class-quest spells of a pack, the quests that left the
-- log and the words shown.
local tests = {}
local function M() return ns.ClassQuests or {} end

tests["class quests: the spells a pack marks as class quests, lowest level first"] = function(t)
    local pack = { spells = {
        ["Aquatic Form"] = { level = 16, note = "class quest" },
        ["Bear Form"] = { level = 10, note = "class quest" },
        ["Moonfire"] = { level = 4 },
        ["No Level"] = { note = "class quest" },
    } }
    local spells = M().Spells or function() return nil end
    t.eq(spells(pack), { { name = "Bear Form", level = 10 }, { name = "Aquatic Form", level = 16 } })
    t.eq(spells(nil), {})
end

tests["class quests: the rows that left the log"] = function(t)
    local gone = M().Gone or function() return nil end
    local before = { { id = 1, title = "A" }, { id = 2, title = "B" }, { id = 3, title = "C" } }
    local now = { { id = 2, title = "B" } }
    t.eq(gone(before, now), { { id = 1, title = "A" }, { id = 3, title = "C" } })
    t.eq(gone(nil, now), {})
    t.eq(gone(before, nil), {}, "a log not read says nothing left")
end

tests["class quests: the words for one spell"] = function(t)
    local text = M().Text or function() return nil end
    local spell = { name = "Bear Form", level = 10 }
    t.eq(text(spell, {}, {}), "You can learn Bear Form from your class trainer at level 10.")
    local kept = { [7] = { title = "Q", spell = "Bear Form" }, [8] = { title = "R", spell = "Aquatic Form" } }
    t.eq(text(spell, kept, {}), "Bear Form: ask your class trainer for Q")
    t.eq(text(spell, kept, { [7] = true }), "Finish the quest \"Q\" to learn Bear Form.")
    t.eq(text({ name = "Cat Form", level = 20 }, kept, {}), "You can learn Cat Form from your class trainer at level 20.")
end

-- FLOW-PARITY C-07 (lead section 1034; Flow ClassQuests.lua:185-200, CQ.Open
-- :38-50): with no quest kept for the spell, the prompt names the class
-- quest you have not done that is newest for your level, from your own
-- Questie (Spells/ClassQuestList.lua L.Quests rows), with its giver and
-- zone when known. No Questie: today's words. Fails before: the prompt
-- never named a quest it had not seen in your log.
tests["class quests C-07: the open quests, newest for your level first"] = function(t)
    if type(M().Open) ~= "function" then return t.ok(false, "no M.Open") end
    local rows = {
        { id = 1, name = "Old One", minLevel = 4, state = "not done" },
        { id = 2, name = "Done One", minLevel = 10, state = "done" },
        { id = 3, name = "Logged", minLevel = 10, state = "in log" },
        { id = 4, name = "Newest", minLevel = 10, state = "not known" },
        { id = 5, name = "Too High", minLevel = 20, state = "not done" },
        { id = 6, name = "Held Now", minLevel = 8, state = "not done" },
    }
    local open = M().Open(rows, 10, { [6] = true })
    local names = {}
    for i, q in ipairs(open) do names[i] = q.name end
    t.eq(names, { "Newest", "Old One" }, "not done or not known, at your level, not in the log; newest first")
    t.eq(M().Open(nil, 10, {}), {})
    t.eq(M().Open(rows, nil, {}), {}, "level not known: none")
end

tests["class quests C-07: the prompt names the quest, its giver and zone"] = function(t)
    local spell = { name = "Bear Form", level = 10 }
    local zones = { [1438] = "Test Glade" }
    local function zoneOf(map) return zones[map] end
    local q = { id = 4, name = "Test Bear Quest", giver = "Test Giver", place = { map = 1438, x = 0.5, y = 0.5 } }
    t.eq(M().Text(spell, {}, {}, { q }, zoneOf), M().OPEN_FROM_IN:format("Bear Form", "Test Bear Quest", "Test Giver", "Test Glade"))
    -- Plexy's CHANGES-1 (lead section 1038): said as a possibility, never as
    -- the quest that teaches the spell.
    t.eq(M().OPEN_FROM_IN:format("Bear Form", "Q", "G", "Z"),
        "Bear Form may come from a class quest you have not done: \"Q\". Talk to G in Z to start it.")
    for _, f in ipairs({ M().OPEN_FROM_IN, M().OPEN_FROM, M().OPEN }) do
        t.ok(not f:lower():find("teach", 1, true), "never says it teaches the spell: " .. f)
    end
    local noZone = { id = 4, name = "Test Bear Quest", giver = "Test Giver", place = { map = 9 } }
    t.eq(M().Text(spell, {}, {}, { noZone }, zoneOf), M().OPEN_FROM:format("Bear Form", "Test Bear Quest", "Test Giver"))
    t.eq(M().Text(spell, {}, {}, { { id = 4, name = "Test Bear Quest" } }, zoneOf),
        M().OPEN:format("Bear Form", "Test Bear Quest"), "no giver known")
    t.eq(M().Text(spell, {}, {}, {}, zoneOf), "You can learn Bear Form from your class trainer at level 10.", "none open: as before")
    local kept = { [7] = { title = "Q", spell = "Bear Form" } }
    t.eq(M().Text(spell, kept, {}, { q }, zoneOf), "Bear Form: ask your class trainer for Q", "a kept quest still wins")
end

-- Plexy's CHANGES-1 (lead section 1038) and nit (lead section 1047): a
-- quest whose hand-in the client does not say gets its own lead-in, "one
-- that may still be open for you:"; a quest known not done, as it is.
-- Fails before: "one you have not done: ... (may be done)".
tests["class quests C-07: a quest not known to be done has its own lead-in"] = function(t)
    local spell = { name = "Bear Form", level = 10 }
    local zoneOf = function() return "Test Glade" end
    local q = { id = 4, name = "Test Bear Quest", state = "not known", giver = "Test Giver", place = { map = 1 } }
    t.eq(M().Text(spell, {}, {}, { q }, zoneOf),
        "Bear Form may need the class quest \"Test Bear Quest\". Ask Test Giver in Test Glade. You may have done it already.")
    t.eq(M().Text(spell, {}, {}, { { id = 4, name = "Test Bear Quest", state = "not known", giver = "Test Giver" } }, nil),
        "Bear Form may need the class quest \"Test Bear Quest\". Ask Test Giver. You may have done it already.")
    t.eq(M().Text(spell, {}, {}, { { id = 4, name = "Test Bear Quest", state = "not known" } }, nil),
        "Bear Form may need the class quest \"Test Bear Quest\". You may have done it already.")
    t.eq(M().MAY_BE_DONE, nil, "no tail on the name any more")
    local sure = { id = 4, name = "Test Bear Quest", state = "not done" }
    t.eq(M().Text(spell, {}, {}, { sure }, nil), M().OPEN:format("Bear Form", "Test Bear Quest"))
end

-- FLOW-PARITY A2-04 (b) (lead section 1125; Flow ClassQuests.lua
-- b657e6e5): one line per class-quest spell saying where its quest stands,
-- in our own words, from the quest kept for the spell (learned.classQuests),
-- Questie's chain before it (preQuestSingle, preQuestGroup), the log and
-- your level. Red before: M.StateLine does not exist.
local function chainRead(rows)
    return function(id) return rows[id] end
end

local function chainRows()
    return {
        [10] = { id = 10, name = "First Step", minLevel = 10, giver = "Test Giver", state = "done" },
        [11] = { id = 11, name = "Second Step", minLevel = 10, giver = "Test Giver", state = "not done",
                 preSingle = { 10 } },
        [12] = { id = 12, name = "Last Step", minLevel = 14, giver = "Other Giver", state = "not done",
                 preSingle = { 11 } },
    }
end

tests["class quests A2-04 (b): the state line walks the chain to the first step not done"] = function(t)
    if type(M().StateLine) ~= "function" then return t.ok(false, "no M.StateLine") end
    local line = M().StateLine
    local bear = { name = "Bear Form", level = 10 }
    local kept = { [12] = { title = "Last Step", spell = "Bear Form" } }
    local rows = chainRows()
    t.eq(line(bear, kept, chainRead(rows), {}, 12), 'Bear Form: pick up "Second Step" from Test Giver',
        "the first step not done, from its giver")
    rows[11].state = "in log"
    t.eq(line(bear, kept, chainRead(rows), { [11] = true }, 12), 'Finish "Second Step" to learn Bear Form.')
    rows[11].state = "done"
    t.eq(line(bear, kept, chainRead(rows), {}, 12), 'Bear Form: "Last Step" needs level 14', "above your level")
    t.eq(line(bear, kept, chainRead(rows), {}, 14), 'Bear Form: pick up "Last Step" from Other Giver')
    t.eq(line(bear, kept, chainRead(rows), {}, nil), 'Bear Form: pick up "Last Step" from Other Giver',
        "your level not known: no level said")
    rows[12].state = "done"
    t.eq(line(bear, kept, chainRead(rows), {}, 14), "Bear Form: done")
    t.eq(line({ name = "Aquatic Form", level = 16 }, kept, chainRead(rows), {}, 20),
        "Aquatic Form comes from a quest this addon does not know yet. Ask your class trainer.", "no quest kept for the spell")
    t.eq(line(bear, {}, chainRead(rows), {}, 20), "Bear Form comes from a quest this addon does not know yet. Ask your class trainer.")
end

tests["class quests A2-04 (b): a state line with no Questie, a group before it, a loop"] = function(t)
    if type(M().StateLine) ~= "function" then return t.ok(false, "no M.StateLine") end
    local line = M().StateLine
    local bear = { name = "Bear Form", level = 10 }
    local kept = { [12] = { title = "Last Step", spell = "Bear Form" } }
    t.eq(line(bear, kept, nil, {}, 20), 'Bear Form: pick up "Last Step"' .. M().UNSURE,
        "no Questie: the kept title, not known whether handed in")
    t.eq(line(bear, kept, nil, { [12] = true }, 20), 'Finish "Last Step" to learn Bear Form.')
    local rows = {
        [20] = { id = 20, name = "Left", state = "done" },
        [21] = { id = 21, name = "Right", giver = "Test Giver", state = "not known" },
        [22] = { id = 22, name = "Joined", state = "not done", preGroup = { 20, 21 } },
    }
    local joined = { [22] = { title = "Joined", spell = "Bear Form" } }
    t.eq(line(bear, joined, chainRead(rows), {}, 20), 'Bear Form: pick up "Right" from Test Giver' .. M().UNSURE,
        "every one of a group comes first")
    local single = {
        [30] = { id = 30, name = "One Way", state = "done" },
        [31] = { id = 31, name = "Other Way", state = "not done" },
        [32] = { id = 32, name = "After", state = "not done", preSingle = { 31, 30 } },
    }
    local after = { [32] = { title = "After", spell = "Bear Form" } }
    t.eq(line(bear, after, chainRead(single), {}, 20), 'Bear Form: pick up "After"', "one of a single list is enough")
    local loop = {
        [40] = { id = 40, name = "Loop A", state = "not done", preSingle = { 41 } },
        [41] = { id = 41, name = "Loop B", state = "not done", preSingle = { 40 } },
    }
    local looped = { [40] = { title = "Loop A", spell = "Bear Form" } }
    t.eq(line(bear, looped, chainRead(loop), {}, 20), 'Bear Form: pick up "Loop B"', "a loop in the chain ends")
    t.eq(line(bear, kept, function() error("questie not ready") end, {}, 20), 'Bear Form: pick up "Last Step"' .. M().UNSURE,
        "a read that raises is as no Questie")
end

tests["class quests A2-04 (b): one line per spell, in our own words"] = function(t)
    if type(M().StateLines) ~= "function" then return t.ok(false, "no M.StateLines") end
    local spells = { { name = "Bear Form", level = 10 }, { name = "Aquatic Form", level = 16 } }
    local kept = { [12] = { title = "Last Step", spell = "Bear Form" } }
    t.eq(M().StateLines(spells, kept, chainRead(chainRows()), {}, 12), {
        'Bear Form: pick up "Second Step" from Test Giver',
        "Aquatic Form comes from a quest this addon does not know yet. Ask your class trainer.",
    })
    t.eq(M().StateLines(nil, kept, nil, {}, 12), {})
    for _, f in ipairs({ M().PICK_UP_FROM, M().PICK_UP, M().STATE_IN_LOG, M().STATE_DONE, M().NEEDS_LEVEL,
                         M().NOT_KNOWN, M().UNSURE }) do
        t.ok(type(f) == "string" and not f:find("Flow", 1, true), "no line names the add-on: " .. tostring(f))
        t.ok(type(f) == "string" and not f:lower():find("teach", 1, true), "never says it teaches: " .. tostring(f))
    end
end

-- A2-04 (b) r2 (lead section 1134, Twin's CH1 and N1; Flow b657e6e5
-- Modules/Quests/QuestData.lua:635-664 Q.ChainStep): the quest that teaches
-- the spell is checked first (done, then in your log) before any step
-- before it; a single list's step for your race or class is preferred,
-- the lowest id only when none is. Red before: an earlier step not done
-- was named though the teaching quest was done or in the log, and the
-- lowest id was always taken.
tests["class quests A2-04 (b) r2: the teaching quest is checked first"] = function(t)
    if type(M().StateLine) ~= "function" then return t.ok(false, "no M.StateLine") end
    local bear = { name = "Bear Form", level = 10 }
    local kept = { [2] = { title = "B", spell = "Bear Form" } }
    local rows = {
        [1] = { id = 1, name = "A", giver = "G", state = "not done" },
        [2] = { id = 2, name = "B", state = "done", preGroup = { 1 } },
    }
    t.eq(M().StateLine(bear, kept, chainRead(rows), {}, 20), "Bear Form: done", "done, whatever came before")
    rows[2].state = "in log"
    t.eq(M().StateLine(bear, kept, chainRead(rows), {}, 20), 'Finish "B" to learn Bear Form.',
        "in the log, whatever came before")
    rows[2].state = "not done"
    t.eq(M().StateLine(bear, kept, chainRead(rows), { [2] = true }, 20), 'Finish "B" to learn Bear Form.',
        "in the log as the log says")
    t.eq(M().StateLine(bear, kept, chainRead(rows), {}, 20), 'Bear Form: pick up "A" from G', "else the step before")
end

tests["class quests A2-04 (b) r2: a single list's step for your race or class first"] = function(t)
    if type(M().StateLine) ~= "function" then return t.ok(false, "no M.StateLine") end
    local bear = { name = "Bear Form", level = 10 }
    local kept = { [52] = { title = "Teach", spell = "Bear Form" } }
    local rows = {
        [50] = { id = 50, name = "Other Race", state = "not done", mine = false },
        [51] = { id = 51, name = "My Race", state = "not done", mine = true },
        [52] = { id = 52, name = "Teach", state = "not done", preSingle = { 50, 51 } },
    }
    t.eq(M().StateLine(bear, kept, chainRead(rows), {}, 20), 'Bear Form: pick up "My Race"', "yours first")
    rows[51].mine = nil
    t.eq(M().StateLine(bear, kept, chainRead(rows), {}, 20), 'Bear Form: pick up "Other Race"',
        "none known to be yours: the lowest id")
end

tests["class quests A2-04 (b) r2: one string for a hand-in not known"] = function(t)
    t.eq(ns.ClassQuestList.UNKNOWN_DONE, M().UNSURE)
end

return tests
