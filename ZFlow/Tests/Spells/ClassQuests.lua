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
    t.eq(text(spell, {}, {}), "Bear Form: ask your class trainer at level 10")
    local kept = { [7] = { title = "Q", spell = "Bear Form" }, [8] = { title = "R", spell = "Aquatic Form" } }
    t.eq(text(spell, kept, {}), "Bear Form: ask your class trainer for Q")
    t.eq(text(spell, kept, { [7] = true }), "Bear Form: Q is in your quest log")
    t.eq(text({ name = "Cat Form", level = 20 }, kept, {}), "Cat Form: ask your class trainer at level 20")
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
        "Bear Form may come from a class quest; one you have not done: Q from G (Z)")
    for _, f in ipairs({ M().OPEN_FROM_IN, M().OPEN_FROM, M().OPEN }) do
        t.ok(not f:lower():find("teach", 1, true), "never says it teaches the spell: " .. f)
    end
    local noZone = { id = 4, name = "Test Bear Quest", giver = "Test Giver", place = { map = 9 } }
    t.eq(M().Text(spell, {}, {}, { noZone }, zoneOf), M().OPEN_FROM:format("Bear Form", "Test Bear Quest", "Test Giver"))
    t.eq(M().Text(spell, {}, {}, { { id = 4, name = "Test Bear Quest" } }, zoneOf),
        M().OPEN:format("Bear Form", "Test Bear Quest"), "no giver known")
    t.eq(M().Text(spell, {}, {}, {}, zoneOf), "Bear Form: ask your class trainer at level 10", "none open: as before")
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
        "Bear Form may come from a class quest; one that may still be open for you: Test Bear Quest from Test Giver (Test Glade)")
    t.eq(M().Text(spell, {}, {}, { { id = 4, name = "Test Bear Quest", state = "not known", giver = "Test Giver" } }, nil),
        "Bear Form may come from a class quest; one that may still be open for you: Test Bear Quest from Test Giver")
    t.eq(M().Text(spell, {}, {}, { { id = 4, name = "Test Bear Quest", state = "not known" } }, nil),
        "Bear Form may come from a class quest; one that may still be open for you: Test Bear Quest")
    t.eq(M().MAY_BE_DONE, nil, "no tail on the name any more")
    local sure = { id = 4, name = "Test Bear Quest", state = "not done" }
    t.eq(M().Text(spell, {}, {}, { sure }, nil), M().OPEN:format("Bear Form", "Test Bear Quest"))
end

return tests
