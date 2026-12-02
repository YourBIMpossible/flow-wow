local _, ns = ...

-- Tests for owner fault F7 r2 (lead section 1165; ZFlow/UI/ProfDock.lua):
-- "Why are these the suggestions? This isn't the best move forward." With
-- no prices the list was the orange recipes by name, none of them
-- makeable. Now the panel's order is:
--   1. what the bags make now, most makes first;
--   2. what one bank trip makes;
--   3. the rest, fewest missing materials first;
-- sure before maybe inside each group, a known price only breaking a tie,
-- and headings that say what the group is (never "Cheapest").
-- Every recipe, item and price here is made up.

local tests = {}

local function D() return ns.ProfDock end

local NAMES = { [6] = "Test Leather", [7] = "Test Thread", [8] = "Test Hide" }

-- The owner's state: skill 121, no prices, makeable yellow recipes, orange
-- ones short of leather.
local BOOK = {
    ["Test Orange A"] = { profession = "Leatherworking", makes = 201, mats = { [6] = 4 } },
    ["Test Orange B"] = { profession = "Leatherworking", makes = 202, mats = { [6] = 3, [7] = 1 } },
    ["Test Yellow C"] = { profession = "Leatherworking", makes = 203, mats = { [7] = 1 } },
    ["Test Yellow D"] = { profession = "Leatherworking", makes = 204, mats = { [8] = 1 } },
    ["Test Orange E"] = { profession = "Leatherworking", makes = 205, mats = { [6] = 1 } },
}
local ORANGE, YELLOW = { optimal = { lo = 115, hi = 125 } }, { medium = { lo = 110, hi = 130 } }
local COLOURS = {
    ["Test Orange A"] = ORANGE, ["Test Orange B"] = ORANGE, ["Test Orange E"] = ORANGE,
    ["Test Yellow C"] = YELLOW, ["Test Yellow D"] = YELLOW,
}

local function input(over)
    local i = {
        prof = "Leatherworking", skill = 121, max = 150,
        book = BOOK, colours = COLOURS,
        bags = { [7] = 1, [8] = 3 }, bank = { [6] = 2 },
        price = function() return nil end,
        name = function(item) return NAMES[item] end,
    }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

local function names(rows)
    local out = {}
    for i, r in ipairs(rows) do out[i] = r.recipe end
    return out
end

local function keyed(view, key)
    for _, part in ipairs(view.children) do if part.key == key then return part end end
    return nil
end

tests["prof dock F7 r2: the owner's state: the makeable yellow recipes come first"] = function(t)
    local rows = D().Rows(input())
    -- D makes 3, C makes 1; E after a bank trip (the bank's 2 leather);
    -- then B (3 leather short) before A (4 short).
    t.eq(names(rows), { "Test Yellow D", "Test Yellow C", "Test Orange E", "Test Orange B", "Test Orange A" })
    t.eq(rows[1].group, "now")
    t.eq(rows[3].group, "bank")
    t.eq(rows[3].bankCount, 2, "two from the bank's leather")
    t.eq(rows[4].group, "needs")
end

tests["prof dock F7 r2: the headings say what each group is, never cheapest"] = function(t)
    local i = input()
    local v = D().View({ prof = "Leatherworking", rows = D().Rows(i), next = D().Next({}, "no materials", nil, i) })
    t.eq(keyed(v, "nowHead").text, "You can make now")
    t.eq(keyed(v, "bankHead").text, "After a bank trip")
    t.eq(keyed(v, "needsHead").text, "Needs materials")
    t.eq(keyed(v, "row3").right, string.format(D().CAN_MAKE_BANK, 2))
    t.eq(keyed(v, "row3need").text, "Take from your bank: 1 Test Leather")
    for _, part in ipairs(v.children) do
        t.ok(not tostring(part.text):lower():find("cheapest", 1, true), "never cheapest: " .. tostring(part.text))
    end
    local at = {}
    for n, part in ipairs(v.children) do at[part.key] = n end
    t.ok(at.nowHead < at.bankHead and at.bankHead < at.needsHead, "in that order")
end

tests["prof dock F7 r2: sure before maybe inside a group, then most makes"] = function(t)
    local book = {
        ["Test Yellow Many"] = { profession = "Leatherworking", makes = 210, mats = { [8] = 1 } },
        ["Test Orange One"] = { profession = "Leatherworking", makes = 211, mats = { [7] = 1 } },
    }
    local colours = { ["Test Yellow Many"] = YELLOW, ["Test Orange One"] = ORANGE }
    local rows = D().Rows(input({ book = book, colours = colours, bags = { [7] = 1, [8] = 5 } }))
    t.eq(names(rows), { "Test Orange One", "Test Yellow Many" })
end

tests["prof dock F7 r2: a known price breaks a tie, and only then"] = function(t)
    local book = {
        ["Test P"] = { profession = "Leatherworking", makes = 220, mats = { [7] = 1 } },
        ["Test Q"] = { profession = "Leatherworking", makes = 221, mats = { [8] = 1 } },
    }
    local colours = { ["Test P"] = YELLOW, ["Test Q"] = YELLOW }
    local prices = { [7] = 50, [8] = 10 }
    local rows = D().Rows(input({ book = book, colours = colours, bags = { [7] = 2, [8] = 2 },
        price = function(item) return prices[item] end }))
    t.eq(names(rows), { "Test Q", "Test P" }, "same makes: the cheaper first")
    local more = D().Rows(input({ book = book, colours = colours, bags = { [7] = 3, [8] = 2 },
        price = function(item) return prices[item] end }))
    t.eq(names(more), { "Test P", "Test Q" }, "more makes beats a lower price")
end

tests["prof dock F7 r2: fewest missing first among what needs materials"] = function(t)
    local book = {
        ["Test Two Short"] = { profession = "Leatherworking", makes = 230, mats = { [6] = 1, [8] = 9 } },
        ["Test One Short"] = { profession = "Leatherworking", makes = 231, mats = { [6] = 5 } },
    }
    local colours = { ["Test Two Short"] = ORANGE, ["Test One Short"] = ORANGE }
    local rows = D().Rows(input({ book = book, colours = colours, bags = {}, bank = {} }))
    t.eq(names(rows), { "Test One Short", "Test Two Short" }, "one material short before two")
end

tests["prof dock F7 r2: the height counts the bank heading and its line"] = function(t)
    local rows = D().Rows(input())
    t.eq(D().Height(rows) - D().Height({}), 3 * D().LIST_HEAD + 5 * D().ROW_HEIGHT + 3 * D().LINE_HEIGHT)
end

return tests
