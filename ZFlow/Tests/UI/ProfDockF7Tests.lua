local _, ns = ...

-- Tests for F7 (lead sections 1163 and 1165; ZFlow/UI/ProfDock.lua): the
-- profession window's list is grouped by what the player can do:
--   1. "You can make now" (the bags alone cover it), most makes first;
--   2. "After one bank trip" (the bags plus the bank cover it);
--   3. "Needs materials", by fewest missing materials.
-- Sure comes before maybe in each group; a price only breaks a tie, and
-- only when it is known. "Sure skill point" stands only on a row that can
-- be made now. A row that is short says everything it is short of, in
-- full: never "+N more".
-- And the goal view (owner, 2026-12-01): a saved crafting goal for this
-- profession shows its materials with have and need counts, one level of
-- intermediates, from Items/Plan.lua (ItemPlan) over the same snapshot.
-- Every recipe, item and price here is made up.

local tests = {}

local function D() return ns.ProfDock end

-- Items: 1 Test Ore, 2 Test Bar, 3 Test Cloth, 4 Test Thread, 5 Test Flux.
local NAMES = { [1] = "Test Ore", [2] = "Test Bar", [3] = "Test Cloth", [4] = "Test Thread",
    [5] = "Test Flux", [60] = "Test Belt" }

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

local function view(i, rows)
    return D().View({ prof = "Blacksmithing", rows = rows or D().Rows(i),
        next = D().Next({}, "no materials", nil, i) })
end

local function anySure(v)
    for _, part in ipairs(v.children) do
        if type(part.sub) == "string" and part.sub:find(D().CHANCE_SURE, 1, true) then return part.key end
        if type(part.right) == "string" and part.right:find(D().CHANCE_SURE, 1, true) then return part.key end
        if type(part.text) == "string" and part.text:find(D().CHANCE_SURE, 1, true) then return part.key end
    end
    return nil
end

tests["prof dock F7: five orange recipes with materials missing: none says sure, all under Needs materials"] = function(t)
    local i = input()
    local rows = D().Rows(i)
    t.eq(#rows, 5)
    for _, r in ipairs(rows) do
        t.eq(r.group, 3, r.recipe)
        t.eq(r.count, 0, r.recipe)
        t.eq(r.sure, 0, r.recipe .. ": not made now, no sure point")
    end
    local v = view(i, rows)
    t.eq(keyed(v, "nowHead"), nil, "nothing can be made now: no such heading")
    t.eq(keyed(v, "bankHead"), nil, "no bank trip heading either")
    t.eq(keyed(v, "needsHead").text, D().HEAD_NEEDS)
    t.eq(anySure(v), nil, "no row says Sure skill point")
end

tests["prof dock F7: the full list of what is missing, never +N more"] = function(t)
    local i = input({ bags = { [2] = 1 } })
    local v = view(i)
    local found = false
    for _, part in ipairs(v.children) do
        t.ok(not tostring(part.text):find("+%d+ more"), "no +N more anywhere: " .. tostring(part.key))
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

tests["prof dock F7: You can make now comes first, most makes first, with the count"] = function(t)
    -- Bags: 4 bars, 3 flux. Orange 1 (1 bar): 3 now; Orange 2 (2 bars): 2;
    -- Orange 3, 4 (3, 4 bars): 1; Orange 5: none.
    local i = input({ bags = { [2] = 4, [5] = 3 } })
    local rows = D().Rows(i)
    t.eq(rows[1].count, 3)
    t.eq(rows[1].group, 1)
    t.eq(rows[4].count, 1)
    t.eq(rows[5].count, 0, "the one that cannot be made comes last")
    t.eq(rows[5].recipe, "Test Orange 5")
    t.eq(rows[5].group, 3)
    local v = view(i, rows)
    t.eq(keyed(v, "nowHead").text, D().HEAD_NOW)
    t.eq(keyed(v, "row1").right, string.format(D().CAN_MAKE, 3))
    t.eq(keyed(v, "row1").tone, "good")
    t.ok(keyed(v, "row1").sub:find(D().CHANCE_SURE, 1, true) ~= nil, "made now and orange: sure")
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
    local v = view(i, rows)
    t.eq(keyed(v, "row1").sub, string.format(D().SURE_MIGHT, 2, 3))
end

tests["prof dock F7: after one bank trip: the bank covers what the bags lack"] = function(t)
    local book = { ["Test Banked"] = { profession = "Blacksmithing", makes = 130, mats = { [2] = 3 } } }
    local colours = { ["Test Banked"] = { optimal = { lo = 40, hi = 60 } } }
    local seen = input({ book = book, colours = colours, bags = { [2] = 1 }, bank = { [2] = 9 }, bankAt = 100 })
    local rows = D().Rows(seen)
    t.eq(rows[1].group, 2, "bags short, bank covers, bank seen: one trip")
    t.eq(rows[1].count, 0)
    local v = view(seen, rows)
    t.eq(keyed(v, "bankHead").text, D().HEAD_BANK)
    t.eq(keyed(v, "row1need").text, "From your bank: 2 Test Bar")
    t.eq(anySure(v), nil, "not made now: no Sure skill point anywhere")
    local unseen = input({ book = book, colours = colours, bags = { [2] = 1 }, bank = { [2] = 9 } })
    t.eq(D().Rows(unseen)[1].group, 3, "bank never seen: not a bank-trip row")
end

tests["prof dock F7: the rest are by fewest missing, sure before maybe, price only breaks ties"] = function(t)
    local book = {
        ["Test Far Yellow"] = { profession = "Blacksmithing", makes = 140, mats = { [2] = 5 } },
        ["Test Near Yellow"] = { profession = "Blacksmithing", makes = 141, mats = { [2] = 2 } },
        ["Test Mid Orange"] = { profession = "Blacksmithing", makes = 142, mats = { [2] = 3 } },
    }
    local colours = {
        ["Test Far Yellow"] = { medium = { lo = 40, hi = 60 } },
        ["Test Near Yellow"] = { medium = { lo = 40, hi = 60 } },
        ["Test Mid Orange"] = { optimal = { lo = 40, hi = 60 } },
    }
    local rows = D().Rows(input({ book = book, colours = colours, bags = { [2] = 1 } }))
    t.eq(rows[1].recipe, "Test Mid Orange", "sure before maybe in the group")
    t.eq(rows[2].recipe, "Test Near Yellow", "then fewest missing")
    t.eq(rows[3].recipe, "Test Far Yellow")
    -- Same group, same missing, same chance: a known price comes first,
    -- the cheaper of two known prices first.
    local priced = {
        ["Test Priced Dear"] = { profession = "Blacksmithing", makes = 143, mats = { [3] = 2 } },
        ["Test Priced Cheap"] = { profession = "Blacksmithing", makes = 144, mats = { [4] = 2 } },
        ["Test Unpriced"] = { profession = "Blacksmithing", makes = 145, mats = { [5] = 2 } },
    }
    local pcolours = {}
    for name in pairs(priced) do pcolours[name] = { medium = { lo = 40, hi = 60 } } end
    local prices = { [3] = 50, [4] = 10 }
    local prows = D().Rows(input({ book = priced, colours = pcolours,
        price = function(item) return prices[item] end }))
    t.eq(prows[1].recipe, "Test Priced Cheap")
    t.eq(prows[2].recipe, "Test Priced Dear")
    t.eq(prows[3].recipe, "Test Unpriced")
end

tests["prof dock F7: the height counts each heading and each needs line"] = function(t)
    local i = input({ bags = { [2] = 4, [5] = 3 } })
    local rows = D().Rows(i)
    t.eq(D().Height(rows) - D().Height({}), 2 * D().LIST_HEAD + 5 * D().ROW_HEIGHT + 1 * D().LINE_HEIGHT)
    local v = view(i, rows)
    t.eq(v.height, D().Height(rows), "the view stands as tall as the height says")
end

-- ---------------------------------------------------------------- goal view

local GOAL_BOOK = {
    ["Test Belt"] = { profession = "Blacksmithing", makes = 60, mats = { [2] = 2, [5] = 1 } },
    ["Smelt Test Bar"] = { profession = "Mining", makes = 2, mats = { [1] = 2 } },
}
local GOALS = { { item = 60, count = 3, recipe = "Test Belt" } }

local function goalInput(over)
    local i = input({ book = GOAL_BOOK, colours = {}, bags = { [2] = 1, [1] = 5 }, bank = {}, bankAt = 100 })
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

local function matOf(goal, item)
    for _, r in ipairs(goal.rows) do if r.item == item then return r end end
    return nil
end

tests["prof dock F7 goal: a saved goal shows its materials, have and need, one level of intermediates"] = function(t)
    local goal = D().Goal(goalInput(), GOALS)
    t.ok(goal ~= nil, "the goal for this profession is found")
    t.eq(goal.recipe, "Test Belt")
    t.eq(goal.count, 3)
    t.eq(goal.have, 0)
    local bar = matOf(goal, 2)
    t.eq(bar.need, 6, "three belts at two bars")
    t.eq(bar.bags, 1)
    t.eq(bar.missing, 5)
    t.ok(bar.craft ~= nil, "the bars short are made, not just missing")
    t.eq(bar.craft.recipe, "Smelt Test Bar")
    t.eq(bar.craft.times, 5)
    local ore = matOf(goal, 1)
    t.eq(ore.need, 10, "the intermediate's own materials, one level down")
    t.eq(ore.bags, 5)
    t.eq(ore.missing, 5)
    local flux = matOf(goal, 5)
    t.eq(flux.need, 3)
    t.eq(flux.missing, 3)
end

tests["prof dock F7 goal: changing the count recalculates the materials"] = function(t)
    local one = D().Goal(goalInput(), GOALS, 1)
    t.eq(one.count, 1)
    t.eq(matOf(one, 2).need, 2)
    t.eq(matOf(one, 2).missing, 1)
    t.eq(matOf(one, 1).need, 2, "one smelt for the one bar short")
    local held = D().Goal(goalInput({ bags = { [2] = 1, [1] = 5, [60] = 3 } }), GOALS)
    t.eq(held.have, 3)
    t.eq(held.done, true, "the goal item already held: nothing to make")
    t.eq(#held.rows, 0)
end

tests["prof dock F7 goal: the window shows the goal, its stepper and its materials"] = function(t)
    local i = goalInput()
    local goal = D().Goal(i, GOALS)
    goal.onChange = function() end
    local v = D().View({ prof = "Blacksmithing", rows = {}, goal = goal,
        next = D().Next({}, "no recipe", nil, i) })
    t.eq(keyed(v, "goalHead").text, D().HEAD_GOAL)
    local stepper = keyed(v, "goalCount")
    t.eq(stepper.kind, "row")
    t.eq(stepper.control.kind, "number")
    t.eq(stepper.control.value, 3)
    local barLine
    for _, part in ipairs(v.children) do
        if type(part.text) == "string" and part.text:find("Test Bar", 1, true) then barLine = part end
    end
    t.ok(barLine ~= nil, "a material line for the bars")
    t.eq(barLine.right, "1 of 6")
    t.ok(barLine.sub:find("Smelt Test Bar", 1, true) ~= nil, "the intermediate is named: " .. tostring(barLine.sub))
    t.ok(ns.Kit.Window(v) ~= nil, "the kit takes the view with a goal")
end

tests["prof dock F7 goal: a goal of another profession is not this window's"] = function(t)
    local tailor = { { item = 60, count = 2, recipe = "Test Belt" } }
    local i = goalInput({ prof = "Tailoring" })
    t.eq(D().Goal(i, tailor), nil)
    t.eq(D().Goal(goalInput(), {}), nil, "no goals: no goal view")
    t.eq(D().Goal(goalInput(), nil), nil)
end

return tests
