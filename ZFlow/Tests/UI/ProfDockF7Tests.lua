local _, ns = ...

-- Tests for owner fault F7 (lead section 1163; ZFlow/UI/ProfDock.lua): the
-- profession panel listed five recipes as "Sure skill point" that all need
-- materials the player does not have. Now:
--   * "You can make now" comes first: recipes the bags alone cover, with
--     how many;
--   * "Needs materials" holds the rest, each with the FULL list of what is
--     missing (never "+2 more");
--   * "Sure skill point" only on a row that can be made now, and only for
--     the crafts still orange (sure = min(n, optimal.hi - skill + 1)).
-- Every recipe, item and price here is made up.

local tests = {}

local function D() return ns.ProfDock end

local NAMES = { [2] = "Test Bar", [3] = "Test Cloth", [4] = "Test Thread", [5] = "Test Flux" }

-- The screenshot state: five orange recipes, materials missing.
local FIVE_BOOK, FIVE_COLOURS = {}, {}
for n = 1, 5 do
    local name = "Test Orange " .. n
    FIVE_BOOK[name] = { profession = "Blacksmithing", makes = 100 + n, mats = { [2] = n, [5] = 1 } }
    FIVE_COLOURS[name] = { optimal = { lo = 40, hi = 60 } }
end

local function input(over)
    local i = {
        prof = "Blacksmithing", skill = 50, max = 75,
        book = FIVE_BOOK, colours = FIVE_COLOURS, bags = {}, bank = {},
        price = function() return nil end,
        name = function(item) return NAMES[item] end,
    }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

local function keyed(view, key)
    for _, part in ipairs(view.children) do if part.key == key then return part end end
    return nil
end

local function view(i)
    return D().View({ prof = "Blacksmithing", rows = D().Rows(i), next = D().Next({}, "no materials", nil, i) })
end

local function anySure(v)
    for _, part in ipairs(v.children) do
        if type(part.sub) == "string" and part.sub:find(D().CHANCE_SURE, 1, true) then return part.key end
        if type(part.right) == "string" and part.right:find(D().CHANCE_SURE, 1, true) then return part.key end
    end
    return nil
end

tests["prof dock F7: five orange recipes with materials missing: none says sure, all under Needs materials"] = function(t)
    local i = input()
    local rows = D().Rows(i)
    t.eq(#rows, 5)
    for _, r in ipairs(rows) do
        t.eq(r.count, 0, r.recipe)
        t.eq(r.sure, 0, r.recipe .. ": not made now, no sure point")
    end
    local v = view(i)
    t.eq(keyed(v, "nowHead"), nil, "nothing can be made now: no such heading")
    t.eq(keyed(v, "needsHead").text, D().HEAD_NEEDS)
    t.eq(anySure(v), nil, "no row says Sure skill point")
end

tests["prof dock F7: the full list of what is missing, never +N more"] = function(t)
    local i = input({ bags = { [2] = 1 } })
    local v = view(i)
    local found = false
    for _, part in ipairs(v.children) do
        local isRow = type(part.key) == "string" and part.key:sub(1, 3) == "row"
        t.ok(not isRow or not tostring(part.text):find("more", 1, true), "no +N more: " .. tostring(part.text))
        if part.key == "row3need" then
            found = true
            t.eq(part.text, "Need 2 Test Bar, 1 Test Flux", "Orange 3: three bars, one held; the flux")
            t.eq(part.wrap, true, "a long list wraps")
        end
    end
    t.ok(found, "the needs line of the third row")
    local plain = D().Plain({ rows = D().Rows(i), next = D().Next({}, "no materials", nil, i) })
    local line
    for _, p in ipairs(plain) do
        if p.text:find("Test Orange 3", 1, true) then line = p.text end
    end
    t.eq(line, "Test Orange 3: Need 2 Test Bar, 1 Test Flux")
end

tests["prof dock F7: You can make now comes first, with the count"] = function(t)
    -- Bags: 4 bars, 3 flux. Orange 1 (1 bar): 3 now; Orange 2 (2 bars): 2;
    -- Orange 3, 4 (3, 4 bars): 1; Orange 5: none.
    local i = input({ bags = { [2] = 4, [5] = 3 } })
    local rows = D().Rows(i)
    t.eq(rows[1].count, 3)
    t.eq(rows[4].count, 1)
    t.eq(rows[5].count, 0, "the one that cannot be made comes last")
    t.eq(rows[5].recipe, "Test Orange 5")
    local v = view(i)
    t.eq(v.children[#v.children - 2].key, "needsHead", "Needs materials after the make-now rows")
    t.eq(keyed(v, "nowHead").text, D().HEAD_NOW)
    t.eq(keyed(v, "row1").right, string.format(D().CAN_MAKE, 3))
    t.eq(keyed(v, "row1").tone, "good")
    t.ok(keyed(v, "row1").sub:find(D().CHANCE_SURE, 1, true) ~= nil, "made now and orange: sure")
    t.eq(keyed(v, "row5").right, D().ORANGE)
    t.ok(not (keyed(v, "row5").sub or ""):find(D().CHANCE_SURE, 1, true), "not made now: not sure")
    t.eq(keyed(v, "row5need").text, "Need 1 Test Bar")
    local nowAt, needsAt
    for n, part in ipairs(v.children) do
        if part.key == "nowHead" then nowAt = n end
        if part.key == "needsHead" then needsAt = n end
    end
    t.ok(nowAt < needsAt, "make now before needs")
end

tests["prof dock F7: sure only while orange: from 49, orange to 50, five crafts are 2 sure and 3 might"] = function(t)
    local book = { ["Test Spike"] = { profession = "Blacksmithing", makes = 120, mats = { [3] = 1 } } }
    local colours = { ["Test Spike"] = { optimal = { lo = 45, hi = 50 }, medium = { lo = 51, hi = 60 } } }
    local i = input({ skill = 49, book = book, colours = colours, bags = { [3] = 5 } })
    local rows = D().Rows(i)
    t.eq(rows[1].count, 5)
    t.eq(rows[1].sure, 2)
    t.eq(rows[1].maybe, 3)
    local v = view(i)
    t.eq(keyed(v, "row1").sub, string.format(D().CHANCE_SOME, 2))
end

tests["prof dock F7: a yellow recipe made now might give a point; the hover says the same"] = function(t)
    local book = { ["Test Nail"] = { profession = "Blacksmithing", makes = 121, mats = { [3] = 1 } } }
    local colours = { ["Test Nail"] = { medium = { lo = 45, hi = 60 } } }
    local i = input({ book = book, colours = colours, bags = { [3] = 2 } })
    local rows = D().Rows(i)
    t.eq(rows[1].count, 2)
    t.eq(rows[1].sure, 0)
    t.eq(rows[1].maybe, 2)
    t.ok(rows[1].tooltip:find("Your bags make 2 now.", 1, true), rows[1].tooltip)
    local needs = D().Rows(input())
    t.ok(needs[1].tooltip:find(D().ORANGE_LATER, 1, true), needs[1].tooltip)
    t.ok(not needs[1].tooltip:find(D().CHANCE_SURE, 1, true), "not made now: the hover does not say sure")
end

tests["prof dock F7: the height counts both headings and each needs line"] = function(t)
    local i = input({ bags = { [2] = 4, [5] = 3 } })
    local rows = D().Rows(i)
    t.eq(D().Height(rows) - D().Height({}), 2 * D().LIST_HEAD + 5 * D().ROW_HEIGHT + 1 * D().LINE_HEIGHT)
end

return tests
