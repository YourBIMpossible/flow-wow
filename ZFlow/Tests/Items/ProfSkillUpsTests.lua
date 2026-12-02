local _, ns = ...

-- Tests for E-new-3 and E-new-4 (ZFlow/Items/ProfPlan.lua, lead section
-- 1158): the recipes that still give skill, cheapest materials first by the
-- prices this account saw (E-new-3), and sure against maybe skill points
-- from the colours the recipe window showed (E-new-4). Every recipe, item
-- and price here is made up.

local tests = {}

local function P() return ns.ProfPlan end

-- Items: 2 Test Bar, 3 Test Cloth, 4 Test Gem (no price seen).
local SEEN = { [2] = 100, [3] = 10 }

local BOOK = {
    ["Test Buckle"] = { profession = "Blacksmithing", makes = 50, mats = { [2] = 2 } },  -- 200
    ["Test Nail"] = { profession = "Blacksmithing", makes = 51, mats = { [3] = 3 } },    -- 30
    ["Test Rivet"] = { profession = "Blacksmithing", makes = 52, mats = { [3] = 1 } },   -- 10
    ["Test Ring"] = { profession = "Blacksmithing", makes = 53, mats = { [4] = 1 } },    -- unpriced
    ["Test Old Rod"] = { profession = "Blacksmithing", makes = 54, mats = { [3] = 1 } },
    ["Test Hook"] = { profession = "Blacksmithing", makes = 55, mats = { [2] = 1, [3] = 10 } }, -- 200
    ["Test Bolt"] = { profession = "Tailoring", makes = 56, mats = { [3] = 1 } },
    ["Test Half"] = { profession = "Blacksmithing", makes = 57, mats = { [3] = 1 }, partial = true },
}
-- At 50: Buckle orange, Nail yellow, Rivet green, Ring orange, Old Rod grey,
-- Hook orange; Bolt is another profession; Half was read in part.
local COLOURS = {
    ["Test Buckle"] = { optimal = { lo = 45, hi = 55 } },
    ["Test Nail"] = { medium = { lo = 48, hi = 60 } },
    ["Test Rivet"] = { easy = { lo = 50, hi = 70 } },
    ["Test Ring"] = { optimal = { lo = 50, hi = 52 } },
    ["Test Old Rod"] = { trivial = { lo = 40, hi = 60 } },
    ["Test Hook"] = { optimal = { lo = 50, hi = 55 } },
    ["Test Bolt"] = { optimal = { lo = 50, hi = 52 } },
    ["Test Half"] = { optimal = { lo = 50, hi = 52 } },
}

-- over: fields to set; drop: names of fields to take away ({ x = nil }
-- in a table constructor sets nothing, so a nil goes through drop).
local function input(over, drop)
    local i = {
        prof = "Blacksmithing", skill = 50, max = 75,
        book = BOOK, colours = COLOURS, bags = {}, bank = {},
        price = function() return 1 end,  -- not the one used: seenPrice is
        seenPrice = function(item) return SEEN[item] end,
        name = function() return nil end,
    }
    for k, v in pairs(over or {}) do i[k] = v end
    for _, k in ipairs(drop or {}) do i[k] = nil end
    return i
end

local function names(list)
    local out = {}
    for n, r in ipairs(list or {}) do out[n] = r.recipe end
    return out
end

-- ------------------------------------------------------------ E-new-3
tests["prof skill ups: the words and colours"] = function(t)
    t.eq(P().COLOUR, { optimal = "orange", medium = "yellow", easy = "green" })
    t.eq(P().UPS_MAX, 3, "as Flow's panel: three rows a list")
    t.eq(P().UPS_WORD, "skillups")
end

tests["prof skill ups: cheapest seen materials first, unpriced last"] = function(t)
    local list = P().SkillUps(input())
    t.eq(names(list), { "Test Rivet", "Test Nail", "Test Buckle", "Test Hook", "Test Ring" })
    t.eq(list[1].cost, 10)
    t.eq(list[3].cost, 200)
    t.eq(list[5].cost, nil, "a material with no price seen")
    t.eq(list[5].unpriced, true)
end

tests["prof skill ups: grey, another profession and a part-read recipe are left out"] = function(t)
    local seen = {}
    for _, r in ipairs(P().SkillUps(input())) do seen[r.recipe] = true end
    t.eq(seen["Test Old Rod"], nil, "grey gives no skill")
    t.eq(seen["Test Bolt"], nil, "Tailoring")
    t.eq(seen["Test Half"], nil, "read in part")
end

tests["prof skill ups: the same cost puts the sure one first, then the name"] = function(t)
    local book = {
        ["Test B"] = { profession = "Blacksmithing", mats = { [3] = 1 } },
        ["Test A"] = { profession = "Blacksmithing", mats = { [3] = 1 } },
        ["Test C"] = { profession = "Blacksmithing", mats = { [3] = 1 } },
    }
    local colours = {
        ["Test B"] = { optimal = { lo = 50, hi = 51 } },
        ["Test A"] = { medium = { lo = 50, hi = 51 } },
        ["Test C"] = { optimal = { lo = 50, hi = 51 } },
    }
    t.eq(names(P().SkillUps(input({ book = book, colours = colours }))), { "Test B", "Test C", "Test A" })
end

tests["prof skill ups: only prices this account saw, never the estimate"] = function(t)
    local list = P().SkillUps(input({ seenPrice = function() return nil end }))
    for _, r in ipairs(list) do t.eq(r.unpriced, true, r.recipe) end
end

tests["prof skill ups: no reading or no colours gives none"] = function(t)
    t.eq(P().SkillUps(input(nil, { "skill" })), {})
    t.eq(P().SkillUps(input(nil, { "colours" })), {})
    t.eq(P().SkillUps(nil), {})
end

-- ------------------------------------------------------------ E-new-4
tests["prof skill ups: orange is sure, yellow and green maybe"] = function(t)
    local by = {}
    for _, r in ipairs(P().SkillUps(input())) do by[r.recipe] = r end
    t.eq(by["Test Buckle"].sure, true)
    t.eq(by["Test Buckle"].colour, "optimal")
    t.eq(by["Test Nail"].sure, false)
    t.eq(by["Test Rivet"].sure, false)
    t.eq(by["Test Rivet"].colour, "easy")
end

tests["prof make now: what the bags make, sure points before maybe"] = function(t)
    local bags = { [2] = 5, [3] = 7 }
    local list = P().MakeNow(input({ bags = bags }))
    -- Buckle 2 (sure), Hook 0 (needs 10 cloth), Nail 2 (maybe), Rivet 7 (maybe).
    t.eq(names(list), { "Test Buckle", "Test Rivet", "Test Nail" })
    t.eq(list[1].count, 2)
    t.eq(list[1].sure, 2, "orange: every craft a point")
    t.eq(list[1].maybe, 0)
    t.eq(list[2].count, 7)
    t.eq(list[2].sure, 0)
    t.eq(list[2].maybe, 7, "green: up to 7, maybe fewer")
end

-- Lead section 1160 item 2: orange lasts to the end of its span; the
-- crafts after it are maybe.
local CAPPED_BOOK = { ["Test Spike"] = { profession = "Blacksmithing", mats = { [3] = 1 } } }
local CAPPED = { ["Test Spike"] = { optimal = { lo = 45, hi = 50 }, medium = { lo = 51, hi = 60 } } }

tests["prof make now: orange ending at 50, from 49, five crafts are 2 sure and 3 maybe"] = function(t)
    local list = P().MakeNow(input({ skill = 49, book = CAPPED_BOOK, colours = CAPPED, bags = { [3] = 5 } }))
    t.eq(#list, 1)
    t.eq(list[1].count, 5)
    t.eq(list[1].sure, 2)
    t.eq(list[1].maybe, 3)
    local lines = P().SkillUpLines(input({ skill = 49, book = CAPPED_BOOK, colours = CAPPED, bags = { [3] = 5 } }))
    t.eq(lines[#lines], "  1. Test Spike (orange): make 5, 2 sure points, then up to 3 maybe")
end

tests["prof skill ups: an orange span ending at this skill says it is the last sure point"] = function(t)
    local list = P().SkillUps(input({ skill = 50, book = CAPPED_BOOK, colours = CAPPED }))
    t.eq(list[1].sure, true)
    t.eq(list[1].sureLeft, 1)
    local lines = P().SkillUpLines(input({ skill = 50, book = CAPPED_BOOK, colours = CAPPED }))
    t.eq(lines[2], "  1. Test Spike (orange, " .. P().UPS_SURE_LAST .. "): " .. ns.Prices.Coin(10)
        .. " of materials a craft")
    local before = P().SkillUps(input({ skill = 48, book = CAPPED_BOOK, colours = CAPPED }))
    t.eq(before[1].sureLeft, 3, "48, 49 and 50")
end

tests["prof make now: the bank does not count, nothing in bags gives none"] = function(t)
    t.eq(P().MakeNow(input({ bank = { [2] = 9, [3] = 9 } })), {})
end

tests["prof skill up lines: the two lists in our own words"] = function(t)
    local lines = P().SkillUpLines(input({ bags = { [2] = 2 } }))
    t.eq(lines[1], P().UPS_HEAD:format("Blacksmithing", 50))
    t.eq(lines[2], "  1. Test Rivet (green, maybe a point): " .. ns.Prices.Coin(10) .. " of materials a craft")
    t.eq(lines[3], "  2. Test Nail (yellow, maybe a point): " .. ns.Prices.Coin(30) .. " of materials a craft")
    t.eq(lines[4], "  3. Test Buckle (orange, a sure point): " .. ns.Prices.Coin(200) .. " of materials a craft")
    t.eq(lines[5], P().NOW_HEAD)
    t.eq(lines[6], "  1. Test Buckle (orange): make 1, 1 sure point")
    t.eq(#lines, 6)
end

tests["prof skill up lines: maybe points and an unpriced row"] = function(t)
    local book = { ["Test Ring"] = BOOK["Test Ring"], ["Test Nail"] = BOOK["Test Nail"] }
    local lines = P().SkillUpLines(input({ book = book, bags = { [3] = 6 } }))
    t.eq(lines[2], "  1. Test Nail (yellow, maybe a point): " .. ns.Prices.Coin(30) .. " of materials a craft")
    t.eq(lines[3], "  2. Test Ring (orange, a sure point): " .. P().UNPRICED)
    t.eq(lines[5], "  1. Test Nail (yellow): make 2, up to 2 points, maybe fewer")
end

tests["prof skill up lines: nothing seen giving skill says to open the window"] = function(t)
    t.eq(P().SkillUpLines(input({ colours = {} })), { P().UPS_NONE:format("Blacksmithing", 50) })
    t.eq(P().SkillUpLines(input(nil, { "skill" })), { P().UPS_NONE_READ:format("Blacksmithing") })
end

-- ------------------------------------------------------------ the word
local function start(prices)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { learned = { prices = prices or {
        auction = { [3] = { value = 10, basis = "observed" } },
        vendor = { [2] = { value = 100, basis = "estimated" } },
    } } })
    c.setSaved(ns.id.charDB, { learned = {
        facts = { profSkill = { Blacksmithing = { skill = 50, max = 75 } }, recipeBook = BOOK },
        recipeColors = COLOURS,
    } })
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    P().Declare(k, diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    return k, c, diag
end

tests["prof skill ups word: lists a named profession, the price seen only"] = function(t)
    local _, c, diag = start()
    t.ok(type(diag.commands[P().UPS_WORD]) == "function", "the word is added")
    t.ok(type(diag.help) ~= "table" or diag.help[P().UPS_WORD] == P().UPS_HELP, "with its help")
    local before = #c.printed
    diag.commands[P().UPS_WORD]("BlackSmithing")
    local got = {}
    for i = before + 1, #c.printed do got[#got + 1] = c.printed[i] end
    t.eq(got[1], ns.id.title .. ": " .. P().UPS_HEAD:format("Blacksmithing", 50))
    t.eq(got[2], "  1. Test Rivet (green, maybe a point): " .. ns.Prices.Coin(10) .. " of materials a craft")
    t.eq(got[3], "  2. Test Nail (yellow, maybe a point): " .. ns.Prices.Coin(30) .. " of materials a craft")
    -- Test Bar's price is an estimate only: the Buckle is unpriced, after
    -- the priced ones (sure first among the unpriced, then the name).
    t.eq(got[4], "  3. Test Buckle (orange, a sure point): " .. P().UNPRICED)
    t.eq(#got, 4, "the bags hold nothing: no make-now list")
end

tests["prof skill ups word: a profession you do not have says so and names yours"] = function(t)
    local _, c, diag = start()
    diag.commands[P().UPS_WORD]("Alchemy")
    t.eq(c.printed[#c.printed], ns.id.title .. ": " .. P().UPS_NOT_HELD:format("Alchemy", "Blacksmithing"))
end

tests["prof skill ups word: with no profession read, it says to open one"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    P().Declare(k, diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    diag.commands[P().UPS_WORD]("Alchemy")
    t.eq(c.printed[#c.printed], ns.id.title .. ": " .. P().UPS_NONE_HELD:format("Alchemy"))
end

return tests
