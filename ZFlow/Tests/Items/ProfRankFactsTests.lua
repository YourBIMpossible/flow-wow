local _, ns = ...

-- Tests for owner fault F10 (lead section 1164; Items/ProfPlan.lua): at
-- Fishing 150/150 the profession window said "Train the next Fishing rank
-- at the trainer" with no place, but that rank is taught by a book.
--   * A rank not known to be taught by a trainer never says "at the
--     trainer": with no trainer seen and no fact, it says the place is not
--     known yet, and nothing points the arrow at a trainer.
--   * r2 (lead section 1168): a trainer counts only when its window showed
--     that rank (tierSeen); then that trainer is named, with the price.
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

local NPCS = {
    ["Test Far Angler"] = { map = 1, x = 0.9, y = 0.9, roles = { trainer = true }, trains = { Fishing = true } },
    ["Test Near Angler"] = { map = 1, x = 0.5, y = 0.6, roles = { trainer = true }, trains = { Fishing = true } },
    ["Test Smith"] = { map = 1, x = 0.5, y = 0.5, roles = { trainer = true }, trains = { Blacksmithing = true } },
}

-- r2 (lead section 1168), the strict rule: a trainer seen is not enough.
tests["prof rank facts: a trainer seen whose window never showed the rank does not count"] = function(t)
    local s = stepOf(input({ npcs = NPCS }))
    t.eq(s.kind, "train_tier")
    t.eq(s.unknown, true)
    t.eq(s.npc, nil)
    t.eq(s.target, nil)
end

tests["prof rank facts: the trainer whose window showed the rank is named, with its price"] = function(t)
    local s = stepOf(input({ npcs = NPCS, tierSeen = { Fishing = { cap = 150, npc = "Test Far Angler", cost = 900 } } }))
    t.eq(s.kind, "train_tier")
    t.eq(s.confirmed, true)
    t.eq(s.unknown, nil)
    t.eq(s.npc, "Test Far Angler", "the one that showed it, not the nearest")
    t.eq(s.target, { map = 1, x = 0.9, y = 0.9 })
    t.eq(s.cost, 900)
    t.eq(s.text, "Train the next Fishing rank at Test Far Angler (150 of 150)")
end

-- r3 (Twin's CHANGES 1, lead section 1172): only the trainer whose window
-- showed the rank; never the nearest trainer of the profession.
tests["prof rank facts: shown by a trainer with no place saved: no trainer, unknown, nothing placed"] = function(t)
    local s = stepOf(input({ npcs = NPCS, tierSeen = { Fishing = { cap = 150, npc = "Test Unplaced" } } }))
    t.eq(s.kind, "train_tier")
    t.eq(s.npc, nil, "never the nearest Test Near Angler")
    t.eq(s.target, nil)
    t.eq(s.unknown, true)
    t.eq(s.confirmed, true, "the rank is still a trainer's")
    t.eq(ns.Nav.ProfPlace.Pick(s, "Fishing", { here = { map = 1, x = 0.5, y = 0.5 }, npcs = NPCS }), nil,
        "the arrow is not sent to a trainer")
end

tests["prof rank facts: shown by a trainer on another continent: no trainer, unknown"] = function(t)
    local npcs = { ["Test Sea Angler"] = { map = 9, x = 0.5, y = 0.5, trains = { Fishing = true } },
        ["Test Near Angler"] = NPCS["Test Near Angler"] }
    local contOf = function(map) if map == 9 then return 2 end return 1 end
    local s = stepOf(input({ npcs = npcs, contOf = contOf,
        tierSeen = { Fishing = { cap = 150, npc = "Test Sea Angler" } } }))
    t.eq(s.npc, nil)
    t.eq(s.unknown, true)
end

tests["prof rank facts: shown for another cap does not count"] = function(t)
    local s = stepOf(input({ npcs = NPCS, tierSeen = { Fishing = { cap = 75, npc = "Test Far Angler" } } }))
    t.eq(s.unknown, true)
end

tests["prof rank facts: shown, with no trainer named: no trainer, unknown"] = function(t)
    local s = stepOf(input({ npcs = NPCS, tierSeen = { Fishing = { cap = 150 } } }))
    t.eq(s.kind, "train_tier")
    t.eq(s.confirmed, true)
    t.eq(s.unknown, true)
    t.eq(s.npc, nil)
    t.eq(s.text, P().RANK_SEEN:format("Fishing", 150, 150))
end

tests["prof rank facts: a trainer's window beats a researched book"] = function(t)
    local s = stepOf(input({ rankFacts = BOOK, npcs = NPCS, tierSeen = { Fishing = { cap = 150 } } }))
    t.eq(s.kind, "train_tier", "the game's own read wins")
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

tests["prof rank facts: the book beats a trainer seen that never showed the rank"] = function(t)
    local s = stepOf(input({ rankFacts = BOOK, npcs = NPCS }))
    t.eq(s.kind, "rank_book")
end

tests["prof rank facts: a book with no seller known says so, with no place"] = function(t)
    local facts = { Fishing = { [150] = { how = "book", name = "Test Fishing Book", firstGuess = true,
        source = "test", read = "2026-12-02" } } }
    local s = stepOf(input({ rankFacts = facts }))
    t.eq(s.kind, "rank_book")
    t.eq(s.text, P().BOOK_NOBODY:format("Test Fishing Book"))
    t.eq(s.target, nil)
end

tests["prof rank facts: a quest rank"] = function(t)
    local facts = { Cooking = { [225] = { how = "quest", name = "Test Feast", npc = "Test Cook", zone = "Test Isle",
        map = 7, x = 0.2, y = 0.3, firstGuess = true, source = "test", read = "2026-12-02" } } }
    local s = stepOf(input({ prof = "Cooking", skill = 225, max = 225, rankFacts = facts }))
    t.eq(s.kind, "rank_quest")
    t.eq(s.text, "Do the quest Test Feast: Test Cook in Test Isle should give it")
    t.eq(s.target, { map = 7, x = 0.2, y = 0.3 })
end

-- r3 (Twin's CHANGES 2): a researched trainer is only ever a hedged first
-- guess, even when the row says it was confirmed.
tests["prof rank facts: a researched trainer marked confirmed is still a hedged first guess"] = function(t)
    local facts = { Fishing = { [150] = { how = "trainer", npc = "Test Old Angler", zone = "Test Port",
        map = 5, x = 0.1, y = 0.2, firstGuess = false, source = "test", read = "2026-12-02" } } }
    local s = stepOf(input({ rankFacts = facts }))
    t.eq(s.firstGuess, true)
    t.eq(s.text, "Train the next Fishing rank: Test Old Angler in Test Port should teach it (150 of 150)")
end

tests["prof rank facts: a fact with no source, date or firstGuess is refused"] = function(t)
    local base = { how = "book", name = "Test Fishing Book", npc = "Test Angler", zone = "Test Port",
        source = "test", read = "2026-12-02", firstGuess = true }
    for _, missing in ipairs({ "source", "read", "firstGuess" }) do
        local row = {}
        for k, v in pairs(base) do row[k] = v end
        row[missing] = nil
        local s = stepOf(input({ rankFacts = { Fishing = { [150] = row } } }))
        t.eq(s.kind, "train_tier", "no " .. missing .. ": not used")
        t.eq(s.unknown, true)
    end
    local ok = stepOf(input({ rankFacts = { Fishing = { [150] = base } } }))
    t.eq(ok.kind, "rank_book", "all three: used")
end

tests["prof rank facts: a researched trainer when none is seen, hedged"] = function(t)
    local facts = { Fishing = { [150] = { how = "trainer", npc = "Test Old Angler", zone = "Test Port",
        map = 5, x = 0.1, y = 0.2, firstGuess = true, source = "test", read = "2026-12-02" } } }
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

tests["prof rank facts: the live input reads the real table"] = function(t)
    local i = P().Input(nil, nil, "Fishing")
    t.eq(i.rankFacts, P().RANK_FACTS)
    t.eq(i.tierSeen, nil, "no store: nothing shown")
end

return tests
