local _, ns = ...

-- Tests for ProfPlan.Groups (lead sections 1165 and 1172, F7 data needs):
-- the candidates, pre-grouped for the Professions window. Groups, in order:
-- make now from the bags (most makes first), after one bank trip (a bank
-- seen only), needs materials (fewest missing first). Inside each group sure
-- comes before maybe; a known price breaks only a tie, then the name.
-- Pure: every recipe, item and count is made up. Not tested in game.

local tests = {}

local function P() return ns.ProfPlan end

-- Items: 2 Bronze Bar, 5 Light Leather, 6 Coarse Stone, 7 Heavy Stone.
-- Section 1165's state: skill 121, no prices, yellow recipes the bags make,
-- orange ones short of leather.
local BS = "Blacksmithing"
local BOOK = {
    ["Bronze Mace"] = { profession = BS, makes = 60, mats = { [2] = 3 } },
    ["Coarse Sharpening Stone"] = { profession = BS, makes = 61, mats = { [6] = 1 } },
    ["Heavy Grinding Stone"] = { profession = BS, makes = 62, mats = { [7] = 1, [2] = 1 } },
    ["Bronze Axe"] = { profession = BS, makes = 63, mats = { [2] = 2, [5] = 2 } },
    ["Bronze Greatsword"] = { profession = BS, makes = 64, mats = { [2] = 4, [5] = 4 } },
    ["Bronze Shield"] = { profession = BS, makes = 65, mats = { [5] = 1 } },
}
local ORANGE = { optimal = { lo = 115, hi = 125 } }
local YELLOW = { medium = { lo = 110, hi = 130 } }
local COLOURS = {
    ["Bronze Mace"] = YELLOW, ["Coarse Sharpening Stone"] = YELLOW, ["Heavy Grinding Stone"] = YELLOW,
    ["Bronze Axe"] = ORANGE, ["Bronze Greatsword"] = ORANGE, ["Bronze Shield"] = YELLOW,
}

local function input(over)
    local i = {
        prof = BS, skill = 121, max = 150, book = BOOK, colours = COLOURS,
        bags = { [2] = 6, [6] = 4 }, bank = { [7] = 3 }, bankAt = 1,
        price = function() return nil end,
    }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

-- { key, { recipe ... } } per group, with makes or missing.
local function shape(groups)
    local out = {}
    for _, g in ipairs(groups) do
        local rows = {}
        for _, r in ipairs(g.rows) do
            rows[#rows + 1] = r.recipe .. " " .. tostring(g.key == P().GROUP_NEEDS and r.missing or r.makes)
        end
        out[#out + 1] = { g.key, rows }
    end
    return out
end

tests["prof groups: section 1165 state: what the bags make leads, oranges short of leather last"] = function(t)
    t.eq(type(P().Groups), "function", "ProfPlan.Groups")
    if type(P().Groups) ~= "function" then return end
    t.eq(shape(P().Groups(input())), {
        { P().GROUP_NOW, { "Coarse Sharpening Stone 4", "Bronze Mace 2" } },
        { P().GROUP_BANK, { "Heavy Grinding Stone 3" } },
        { P().GROUP_NEEDS, { "Bronze Axe 2", "Bronze Greatsword 4", "Bronze Shield 1" } },
    })
end

tests["prof groups: with no bank seen there is no bank group"] = function(t)
    if type(P().Groups) ~= "function" then return t.ok(false, "ProfPlan.Groups") end
    local unseen = input()
    unseen.bankAt = nil
    t.eq(shape(P().Groups(unseen)), {
        { P().GROUP_NOW, { "Coarse Sharpening Stone 4", "Bronze Mace 2" } },
        { P().GROUP_NEEDS, { "Bronze Axe 2", "Bronze Greatsword 4", "Bronze Shield 1", "Heavy Grinding Stone 1" } },
    })
end

tests["prof groups: sure before maybe inside a group, before makes"] = function(t)
    if type(P().Groups) ~= "function" then return t.ok(false, "ProfPlan.Groups") end
    local colours = {}
    for k, v in pairs(COLOURS) do colours[k] = v end
    colours["Bronze Mace"] = ORANGE
    local g = P().Groups(input({ colours = colours }))
    t.eq(shape({ g[1] }), { { P().GROUP_NOW, { "Bronze Mace 2", "Coarse Sharpening Stone 4" } } })
end

tests["prof groups: a known price breaks only a tie"] = function(t)
    if type(P().Groups) ~= "function" then return t.ok(false, "ProfPlan.Groups") end
    local prices = { [2] = 50, [6] = 1 }
    -- Mace makes 2 and Sharpening 4: price does not lift the dearer one.
    local g = P().Groups(input({ price = function(i) return prices[i] end }))
    t.eq(shape({ g[1] }), { { P().GROUP_NOW, { "Coarse Sharpening Stone 4", "Bronze Mace 2" } } })
    -- With makes equal, the cheaper comes first, a known price before none.
    g = P().Groups(input({ bags = { [2] = 3, [6] = 1 }, price = function(i) return prices[i] end }))
    t.eq(shape({ g[1] }), { { P().GROUP_NOW, { "Coarse Sharpening Stone 1", "Bronze Mace 1" } } })
    prices = { [2] = 50 }
    g = P().Groups(input({ bags = { [2] = 3, [6] = 1 }, price = function(i) return prices[i] end }))
    t.eq(shape({ g[1] }), { { P().GROUP_NOW, { "Bronze Mace 1", "Coarse Sharpening Stone 1" } } })
end

tests["prof groups: rows are the candidates, nothing else; no reading gives none"] = function(t)
    if type(P().Groups) ~= "function" then return t.ok(false, "ProfPlan.Groups") end
    local n = 0
    for _, g in ipairs(P().Groups(input())) do n = n + #g.rows end
    t.eq(n, #P().Candidates(input()))
    local blind = input()
    blind.skill = nil
    t.eq(P().Groups(blind), {})
    t.eq(P().Groups(nil), {})
end

tests["prof groups: a recipe the window says is not learned is left out"] = function(t)
    if type(P().Groups) ~= "function" then return t.ok(false, "ProfPlan.Groups") end
    local g = P().Groups(input(), { ["Bronze Mace"] = false })
    t.eq(shape({ g[1] }), { { P().GROUP_NOW, { "Coarse Sharpening Stone 4" } } })
end

return tests
