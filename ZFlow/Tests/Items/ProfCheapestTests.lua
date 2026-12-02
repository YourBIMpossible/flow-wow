local _, ns = ...

-- Tests for ProfPlan.CheapestToBuy (lead section 1174 item 1, E-56): the
-- open profession's recipes ordered by what their missing materials cost to
-- buy, known prices only. A recipe the bags already make is left out (the
-- "make now" group); an unknown price never guessed, that recipe goes last.
-- Pure: every recipe, item and price here is made up.

local tests = {}

local function P() return ns.ProfPlan end

-- Items: 1 Bar (100), 2 Cloth (10), 3 Thread (5), 4 Gem (no price).
local PRICES = { [1] = 100, [2] = 10, [3] = 5 }
local BOOK = {
    ["Test Buckle"] = { profession = "Blacksmithing", makes = 50, mats = { [1] = 2 } },
    ["Test Nail"] = { profession = "Blacksmithing", makes = 51, mats = { [1] = 1, [3] = 1 } },
    ["Test Ring"] = { profession = "Blacksmithing", makes = 52, mats = { [1] = 1, [4] = 1 } },
    ["Test Hook"] = { profession = "Blacksmithing", makes = 53, mats = { [3] = 1 } },
    ["Test Half"] = { profession = "Blacksmithing", makes = 54, mats = { [3] = 1 }, partial = true },
    ["Test Bolt"] = { profession = "Tailoring", makes = 55, mats = { [2] = 1 } },
}

local function input(over)
    local i = {
        prof = "Blacksmithing", skill = 50, max = 75, book = BOOK,
        bags = { [1] = 1, [3] = 1 }, bank = {},
        price = function(item) return PRICES[item] end,
    }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

local function names(list)
    local out = {}
    for i, r in ipairs(list or {}) do out[i] = r.recipe end
    return out
end

tests["prof cheapest: ordered by the cost of the missing materials, unknown last"] = function(t)
    if type(P()) ~= "table" or type(P().CheapestToBuy) ~= "function" then
        return t.ok(false, "ProfPlan.CheapestToBuy")
    end
    local list = P().CheapestToBuy(input())
    -- Hook and Nail are made from the bags; Half is partial; Bolt is Tailoring.
    t.eq(names(list), { "Test Buckle", "Test Ring" })
    t.eq(list[1] and list[1].cost, 100, "one Bar short")
    t.eq(list[1] and list[1].missing, { [1] = 1 })
    t.eq(list[2] and list[2].cost, nil, "the Gem has no price: never guessed")
    t.eq(list[2] and list[2].missing, { [4] = 1 })
end

tests["prof cheapest: known costs by price, then by name"] = function(t)
    if type(P()) ~= "table" or type(P().CheapestToBuy) ~= "function" then
        return t.ok(false, "ProfPlan.CheapestToBuy")
    end
    local list = P().CheapestToBuy(input({ bags = {} }))
    t.eq(names(list), { "Test Hook", "Test Nail", "Test Buckle", "Test Ring" })
    t.eq(list[1] and list[1].cost, 5)
    t.eq(list[2] and list[2].cost, 105)
    t.eq(list[3] and list[3].cost, 200)
end

tests["prof cheapest: no reading gives an empty list"] = function(t)
    if type(P()) ~= "table" or type(P().CheapestToBuy) ~= "function" then
        return t.ok(false, "ProfPlan.CheapestToBuy")
    end
    t.eq(P().CheapestToBuy(nil), {})
    t.eq(P().CheapestToBuy(input({ book = "x" })), {})
end

tests["prof cheapest: a seen bank counts, an unseen one does not"] = function(t)
    local bank = { [1] = 5, [3] = 5 }
    t.eq(names(P().CheapestToBuy(input({ bank = bank }))),
        { "Test Buckle", "Test Ring" }, "bank not seen: bags only")
    local seen = P().CheapestToBuy(input({ bank = bank, bankAt = 100 }))
    t.eq(names(seen), { "Test Ring" }, "seen bank covers the bars and thread")
    t.eq(seen[1].missing, { [4] = 1 }, "only the gem is left to buy")
end

return tests
