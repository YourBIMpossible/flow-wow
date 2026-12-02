local _, ns = ...

-- Tests for owner fault F10 (lead section 1164; Items/ProfPlan.lua): at
-- Fishing 150/150 the profession window said "Train the next Fishing rank
-- at the trainer" with no place, but that rank is taught by a book.
--   * A rank not known to be taught by a trainer never says "at the
--     trainer": with no trainer seen and no fact, it says the place is not
--     known yet, and nothing points the arrow at a trainer.
--   * A rank with a trainer seen names the nearest one seen.
--   * A book or quest rank comes from P.RANK_FACTS (filled by research;
--     a stub table here): "Buy the book <name> from <NPC> in <zone>",
--     hedged while firstGuess, as a step the arrow can point at.
-- Every NPC, book, zone and place here is made up.

local tests = {}

local function P() return ns.ProfPlan end

local BOOK = {
    Fishing = { [150] = { how = "book", name = "Test Fishing Book", item = 9001, npc = "Test Angler",
        zone = "Test Port", map = 5, x = 0.4, y = 0.6, cost = 1000, level = 10, skill = 150,
        source = "test", read = "2026-12-02", firstGuess = true } },
}

local function input(over, drop)
    local i = { prof = "Fishing", skill = 150, max = 150, book = {}, bags = {}, bank = {},
        here = { map = 1, x = 0.5, y = 0.5 }, rankFacts = {} }
    for k, v in pairs(over or {}) do i[k] = v end
    for _, k in ipairs(drop or {}) do i[k] = nil end
    return i
end

local function stepOf(i)
    local steps = P().Plan(i)
    return steps[1] or {}
end

tests["prof rank facts: the table for the researched ranks is there, empty until filled"] = function(t)
    t.eq(type(P().RANK_FACTS), "table")
end

tests["prof rank facts: no trainer seen and no fact: the place is not known, never at the trainer"] = function(t)
    local s = stepOf(input())
    t.eq(s.kind, "train_tier")
    t.eq(s.unknown, true)
    t.eq(s.npc, nil)
    t.eq(s.target, nil, "nothing to point the arrow at")
    t.eq(s.text, P().RANK_UNKNOWN:format("Fishing", 150, 150))
    t.ok(not s.text:find("at the trainer", 1, true) and not s.text:find("at a trainer", 1, true), s.text)
end

tests["prof rank facts: a trainer seen teaching it is named, the nearest first"] = function(t)
    local npcs = {
        ["Test Far Angler"] = { map = 1, x = 0.9, y = 0.9, roles = { trainer = true }, trains = { Fishing = true } },
        ["Test Near Angler"] = { map = 1, x = 0.5, y = 0.6, roles = { trainer = true }, trains = { Fishing = true } },
        ["Test Smith"] = { map = 1, x = 0.5, y = 0.5, roles = { trainer = true }, trains = { Blacksmithing = true } },
    }
    local s = stepOf(input({ npcs = npcs }))
    t.eq(s.kind, "train_tier")
    t.eq(s.unknown, nil)
    t.eq(s.npc, "Test Near Angler")
    t.eq(s.target, { map = 1, x = 0.5, y = 0.6 })
    t.eq(s.text, "Train the next Fishing rank at Test Near Angler (150 of 150)")
end

tests["prof rank facts: a book rank, a first guess: should be sold by, and the arrow can point at it"] = function(t)
    local s = stepOf(input({ rankFacts = BOOK }))
    t.eq(s.kind, "rank_book")
    t.eq(s.text, "Buy the book Test Fishing Book: it should be sold by Test Angler in Test Port")
    t.eq(s.npc, "Test Angler")
    t.eq(s.item, 9001)
    t.eq(s.cost, 1000)
    t.eq(s.target, { map = 5, x = 0.4, y = 0.6 })
    t.eq(s.firstGuess, true)
end

tests["prof rank facts: a book rank confirmed by a game read says it plainly"] = function(t)
    local facts = { Fishing = { [150] = {} } }
    for k, v in pairs(BOOK.Fishing[150]) do facts.Fishing[150][k] = v end
    facts.Fishing[150].firstGuess = false
    local s = stepOf(input({ rankFacts = facts }))
    t.eq(s.text, "Buy the book Test Fishing Book from Test Angler in Test Port")
end

tests["prof rank facts: the book beats a trainer seen"] = function(t)
    local npcs = { ["Test Near Angler"] = { map = 1, x = 0.5, y = 0.6, trains = { Fishing = true } } }
    local s = stepOf(input({ rankFacts = BOOK, npcs = npcs }))
    t.eq(s.kind, "rank_book")
end

tests["prof rank facts: a book with no seller known says so, with no place"] = function(t)
    local facts = { Fishing = { [150] = { how = "book", name = "Test Fishing Book", firstGuess = true } } }
    local s = stepOf(input({ rankFacts = facts }))
    t.eq(s.kind, "rank_book")
    t.eq(s.text, P().BOOK_NOBODY:format("Test Fishing Book"))
    t.eq(s.target, nil)
end

tests["prof rank facts: a quest rank"] = function(t)
    local facts = { Cooking = { [225] = { how = "quest", name = "Test Feast", npc = "Test Cook", zone = "Test Isle",
        map = 7, x = 0.2, y = 0.3, firstGuess = true } } }
    local s = stepOf(input({ prof = "Cooking", skill = 225, max = 225, rankFacts = facts }))
    t.eq(s.kind, "rank_quest")
    t.eq(s.text, "Do the quest Test Feast: Test Cook in Test Isle should give it")
    t.eq(s.target, { map = 7, x = 0.2, y = 0.3 })
end

tests["prof rank facts: a researched trainer when none is seen, hedged"] = function(t)
    local facts = { Fishing = { [150] = { how = "trainer", npc = "Test Old Angler", zone = "Test Port",
        map = 5, x = 0.1, y = 0.2, firstGuess = true } } }
    local s = stepOf(input({ rankFacts = facts }))
    t.eq(s.kind, "train_tier")
    t.eq(s.npc, "Test Old Angler")
    t.eq(s.target, { map = 5, x = 0.1, y = 0.2 })
    t.eq(s.text, "Train the next Fishing rank: Test Old Angler in Test Port should teach it (150 of 150)")
end

tests["prof rank facts: nothing places a rank whose teacher is not known"] = function(t)
    local PP = ns.Nav.ProfPlace
    local known = { here = { map = 1, x = 0.5, y = 0.5 },
        npcs = { ["Test Angler"] = { map = 1, x = 0.5, y = 0.6, trains = { Fishing = true } } } }
    t.eq(PP.Pick({ kind = "train_tier", unknown = true }, "Fishing", known), nil)
end

tests["prof rank facts: the panel says the place is not known, or names the trainer"] = function(t)
    local D = ns.ProfDock
    local i = input()
    local text = D.StepText({ kind = "train_tier", unknown = true, text = P().RANK_UNKNOWN:format("Fishing", 150, 150) }, i)
    t.eq(text, D.RANK_UNKNOWN:format("Fishing"))
    t.ok(not text:find("at the trainer", 1, true), text)
    t.eq(D.StepText({ kind = "train_tier", npc = "Test Angler" }, i), "Train the next Fishing rank at Test Angler")
    local book = stepOf(input({ rankFacts = BOOK }))
    t.eq(D.StepText(book, i), book.text, "a book step reads as the plan says it")
end

tests["prof rank facts: the live input reads the real table"] = function(t)
    local i = P().Input(nil, nil, "Fishing")
    t.eq(i.rankFacts, P().RANK_FACTS)
end

return tests
