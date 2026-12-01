local _, ns = ...

-- E-53 r3 (lead section 1124, Twin's CH1 ruled (a)): a recipe's yield that
-- was not read stays nil all the way up, never 1. The recipe book keeps it
-- nil (Items/RecipeBook.lua); the item planner (Items/Plan.lua) plans the
-- crafts of such a recipe as the most it could take (one each) and marks
-- them yieldUnknown, with no extra made; the words say "some" or leave the
-- figure out (Items/Present.lua), and the goals row has no craft count
-- (Items/Goals.lua). Made-up items and recipes.
-- Fails before: every unread yield was taken as 1.
local tests = {}

local BAR, NAIL, ORE = 2, 51, 1

tests["yield unread E-53 r3: the recipe book keeps an unread yield nil"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, { learned = { facts = { recipeBook = {
        ["Test Nail"] = { makes = NAIL, mats = { [BAR] = 1 }, profession = "Blacksmithing" },
        ["Test Bar"] = { makes = BAR, yield = 2, mats = { [ORE] = 1 }, profession = "Mining" },
    } } } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN")
    local r = ns.RecipeBook.Recipes(addon)
    t.ok(r["Test Nail"] ~= nil, "read")
    if r["Test Nail"] then t.eq(r["Test Nail"].yield, nil, "not read: nil, not 1") end
    if r["Test Bar"] then t.eq(r["Test Bar"].yield, 2, "read: as read") end
end

local function plan(recipes, goal)
    return ns.ItemPlan.Build(goal, { recipes = recipes, snapshot = { bags = {}, bank = {}, bankKnown = true } })
end

tests["yield unread E-53 r3: the planner takes a nil yield; its crafts are marked, no extra guessed"] = function(t)
    local p = plan({ nail = { makes = NAIL, mats = { [BAR] = 1 } } }, { recipe = "nail", count = 3 })
    t.eq(p.ok, true, "a nil yield is planned")
    local c = p.crafts and p.crafts[1]
    t.ok(c ~= nil, "a craft")
    if c then
        t.eq({ c.times, c.yieldUnknown, c.extra }, { 3, true, nil }, "at most 3 crafts; the extra not known")
    end
    t.eq(p.yieldUnknown, true)
    local known = plan({ nail = { makes = NAIL, yield = 2, mats = { [BAR] = 1 } } }, { recipe = "nail", count = 3 })
    t.eq({ known.crafts[1].times, known.crafts[1].extra, known.crafts[1].yieldUnknown }, { 2, 1, nil },
        "a read yield: as before")
    t.eq(known.yieldUnknown, nil)
    -- An inner craft with an unread yield adds nothing it may not make.
    local inner = plan({ nail = { makes = NAIL, yield = 1, mats = { [BAR] = 3 } }, bar = { makes = BAR, mats = { [ORE] = 1 } } },
        { recipe = "nail", count = 1 })
    local bar = nil
    for _, cr in ipairs(inner.crafts) do if cr.makes == BAR then bar = cr end end
    t.ok(bar ~= nil and bar.yieldUnknown == true and bar.extra == nil, "the inner craft marked")
end

tests["yield unread E-53 r3: the words leave the figure out"] = function(t)
    local P = ns.ItemPresent
    if type(P.YIELD_UNREAD) ~= "string" then return t.ok(false, "no ItemPresent.YIELD_UNREAD") end
    local p = plan({ nail = { makes = NAIL, yield = 1, mats = { [BAR] = 3 } }, bar = { makes = BAR, mats = { [ORE] = 1 } } },
        { recipe = "nail", count = 1 })
    local names = { [NAIL] = "Test Nail", [BAR] = "Test Bar", [ORE] = "Test Ore" }
    local view = P.View(p, { names = names })
    local barLine = nil
    for _, l in ipairs(view.crafts) do if l:find("Test Bar", 1, true) then barLine = l end end
    t.eq(barLine, "Make some Test Bar", "no number for crafts whose yield is not read")
    local said = false
    for _, l in ipairs(view.lines) do if l == P.YIELD_UNREAD then said = true end end
    t.ok(said, "the view says why")
    t.ok(not P.YIELD_UNREAD:find("Flow", 1, true), "our own words")
end

return tests
