local _, ns = ...

-- Tests for goal SETTING from the Professions window (lead section 1172:
-- Items/Goals.lua's Set and Remove, merged in batch 16, are the saves
-- behind the goal word, "for a picker"). The F7 goal view showed a saved
-- goal and planned a stepper count locally, writing nothing back. Now:
-- the stepper's count change saves through ItemGoals.Set (the same store
-- the goal word uses, the recipe kept), the goal block carries a remove
-- button that calls ItemGoals.Remove, and the window only ever shows
-- what the store holds: a count the store refused is never shown as the
-- goal. Every recipe, item and price here is made up.

local tests = {}
local function D() return ns.ProfDock end

local NAMES = { [1] = "Test Ore", [2] = "Test Bar", [3] = "Test Cloth", [4] = "Test Thread",
    [5] = "Test Flux", [60] = "Test Belt" }
local GOAL_BOOK = {
    ["Test Belt"] = { profession = "Blacksmithing", makes = 60, mats = { [2] = 2, [5] = 1 } },
    ["Smelt Test Bar"] = { profession = "Mining", makes = 2, mats = { [1] = 2 } },
}
local GOALS = { { item = 60, count = 3, recipe = "Test Belt" } }

local function goalInput(over)
    local i = { prof = "Blacksmithing", skill = 50, max = 75, book = GOAL_BOOK, colours = {},
        bags = { [2] = 1, [1] = 5 }, bank = {}, bankAt = 100,
        price = function() return nil end,
        name = function(item) return NAMES[item] end }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

local function keyed(view, key)
    for _, part in ipairs(view.children) do if part.key == key then return part end end
    return nil
end

tests["prof dock goal set view: the goal block carries a keyed stepper and a remove button"] = function(t)
    local i = goalInput()
    local goal = D().Goal(i, GOALS)
    goal.onChange = function() end
    goal.onRemove = function() end
    local v = D().View({ prof = "Blacksmithing", rows = {}, goal = goal,
        next = D().Next({}, "no recipe", nil, i) })
    local stepper = keyed(v, "goalCount")
    t.eq(stepper.control.kind, "number")
    t.eq(stepper.control.key, "goalStep", "the stepper's control is named, so it can be played")
    local remove = keyed(v, "goalRemove")
    t.ok(remove ~= nil, "a remove part on the goal block")
    if remove then
        t.eq(remove.kind, "button")
        t.eq(remove.text, D().GOAL_REMOVE)
        t.eq(type(remove.onClick), "function")
    end
    t.ok(ns.Kit.Window(v) ~= nil, "the kit takes the view with a remove button")
    local bare = D().Goal(i, GOALS)
    bare.onChange = function() end
    local v2 = D().View({ prof = "Blacksmithing", rows = {}, goal = bare,
        next = D().Next({}, "no recipe", nil, i) })
    t.eq(keyed(v2, "goalRemove"), nil, "no remove offered when the goal cannot be removed")
    t.eq(v.height - v2.height, D().LINE_HEIGHT, "the remove button stands one line tall")
end

-- ------------------------------------------------- the whole add-on, faked

local function start(goals)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, { learned = {
        facts = { profSkill = { Blacksmithing = { skill = 50, max = 75 } }, recipeBook = GOAL_BOOK },
        recipeColors = {},
        bankCounts = { counts = {}, at = 100 },
    }, settings = { goals = goals } })
    c.setScreen(1024, 768)
    c.setFrameRect("TradeSkillFrame", { l = 20, r = 404, b = 400, t = 760 })
    c.setItemInfo({ [1] = { name = "Test Ore", quality = 1 }, [2] = { name = "Test Bar", quality = 1 },
        [5] = { name = "Test Flux", quality = 1 }, [60] = { name = "Test Belt", quality = 2 } })
    c.setBagItems({ { item = 2, count = 1 }, { item = 1, count = 5 } })
    c.setRecipes({ profession = 164, name = "Blacksmithing", skill = 50, max = 75, recipes = {
        { id = 11, name = "Test Belt", learned = true, difficulty = "optimal",
            icon = "Interface\\Icons\\TestBelt" },
    } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return c, addon
end

local function window(c) return c.kitWindows()[D().ID] end

local function part(w, key)
    if type(w) ~= "table" then return nil end
    for _, p in ipairs(w.parts) do if p.key == key then return p end end
    return nil
end

-- A goal material's line in the drawn window, by the material's name.
local function matLine(w, name)
    if type(w) ~= "table" then return nil end
    for _, p in ipairs(w.parts) do
        if type(p.key) == "string" and p.key:find("^goalMat") and p.text == name then return p end
    end
    return nil
end

local function savedGoals(c)
    local db = c.saved(ns.id.charDB)
    local s = nil
    if type(db) == "table" then s = db.settings end
    if type(s) == "table" then return s.goals end
    return nil
end

local function goalEntry(c)
    local list = savedGoals(c)
    if type(list) ~= "table" then return nil end
    for _, g in ipairs(list) do
        if type(g) == "table" and g.recipe == "Test Belt" then return g end
    end
    return nil
end

tests["prof dock goal set: the stepper saves the shown count through Goals.Set"] = function(t)
    local calls = {}
    local c, addon = start(GOALS)
    local realSet = addon.ItemGoals.Set
    addon.ItemGoals.Set = function(k, item, count, recipe)
        calls[#calls + 1] = { item = item, count = count, recipe = recipe }
        return realSet(k, item, count, recipe)
    end
    c.fire("TRADE_SKILL_SHOW")
    local w = window(c)
    t.ok(part(w, "goalHead") ~= nil, "the saved goal stands in the window")
    local bar = matLine(w, "Test Bar")
    t.ok(bar ~= nil, "the bar line stands")
    if bar then t.eq(bar.sub, "First: make 5 with Smelt Test Bar", "planned for the saved count, 3") end
    t.eq(c.kitChange(D().ID, "goalStep", 5), true, "the stepper takes the change")
    addon.ItemGoals.Set = realSet
    t.eq(#calls, 1, "one save for one change")
    if #calls == 1 then
        t.eq(calls[1].item, 60, "the goal's item")
        t.eq(calls[1].count, 5, "the shown count is the saved count")
        t.eq(calls[1].recipe, "Test Belt", "the recipe is kept, not dropped")
    end
    local entry = goalEntry(c)
    t.ok(entry ~= nil, "the goal is still saved")
    if entry then t.eq(entry.count, 5, "the store the goal word reads now holds 5") end
    local after = matLine(window(c), "Test Bar")
    t.ok(after ~= nil, "the bar line stands after the save")
    if after then
        t.eq(after.sub, "First: make 9 with Smelt Test Bar",
            "the window re-read the store: the materials are planned for 5")
    end
end

tests["prof dock goal set: a saved goal is what a fresh open shows"] = function(t)
    local c = start(GOALS)
    c.fire("TRADE_SKILL_SHOW")
    t.eq(c.kitChange(D().ID, "goalStep", 5), true)
    c.fire("TRADE_SKILL_CLOSE")
    t.eq(window(c).shown, false)
    c.fire("TRADE_SKILL_SHOW")
    local w = window(c)
    t.ok(part(w, "goalHead") ~= nil, "the goal stands on the fresh open")
    local bar = matLine(w, "Test Bar")
    t.ok(bar ~= nil, "the bar line stands")
    if bar then
        t.eq(bar.sub, "First: make 9 with Smelt Test Bar",
            "the fresh open shows the saved count's materials, not the old count's")
    end
end

tests["prof dock goal set: the remove button takes the goal off the store"] = function(t)
    local calls = {}
    local c, addon = start(GOALS)
    local realRemove = addon.ItemGoals.Remove
    addon.ItemGoals.Remove = function(k, item)
        calls[#calls + 1] = { item = item }
        return realRemove(k, item)
    end
    c.fire("TRADE_SKILL_SHOW")
    t.ok(part(window(c), "goalHead") ~= nil, "the goal stands before")
    t.eq(c.kitClick(D().ID, "goalRemove"), true, "the remove button takes a click")
    addon.ItemGoals.Remove = realRemove
    t.eq(#calls, 1, "one remove for one click")
    if #calls == 1 then t.eq(calls[1].item, 60, "the goal's item") end
    t.eq(goalEntry(c), nil, "the store no longer holds the goal")
    t.eq(part(window(c), "goalHead"), nil, "the window no longer shows a goal")
end

tests["prof dock goal set: a refused save is never shown as the goal"] = function(t)
    local c, addon = start(GOALS)
    local realSet = addon.ItemGoals.Set
    addon.ItemGoals.Set = function() return false, addon.ItemGoals.BAD end
    c.fire("TRADE_SKILL_SHOW")
    t.eq(c.kitChange(D().ID, "goalStep", 5), true, "the stepper takes the change")
    addon.ItemGoals.Set = realSet
    local entry = goalEntry(c)
    t.ok(entry ~= nil, "the goal is still saved")
    if entry then t.eq(entry.count, 3, "the store still holds the old count") end
    local bar = matLine(window(c), "Test Bar")
    t.ok(bar ~= nil, "the bar line still stands")
    if bar then
        t.eq(bar.sub, "First: make 5 with Smelt Test Bar",
            "the window shows the saved count's plan, not the refused count's")
    end
end

return tests
