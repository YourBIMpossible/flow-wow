local _, ns = ...

-- Tests for E-new-5, the data half (ZFlow/Items/ProfPlan.lua, lead section
-- 1159): one plain row per profession for the skill goal, with what the
-- player has, what is needed and the next step, for Muse to draw. Every
-- recipe, item and price here is made up.

local tests = {}

local function P() return ns.ProfPlan end

local NAMES = { [2] = "Test Bar", [3] = "Test Cloth" }

local BOOK = {
    ["Test Buckle"] = { profession = "Blacksmithing", makes = 50, mats = { [2] = 2 } },
    ["Test Nail"] = { profession = "Tailoring", makes = 51, mats = { [3] = 1 } },
}
local COLOURS = {
    ["Test Buckle"] = { optimal = { lo = 45, hi = 55 } },
    ["Test Nail"] = { medium = { lo = 48, hi = 60 } },
}

local function input(over)
    local i = {
        prof = "Blacksmithing", skill = 50, max = 75,
        book = BOOK, colours = COLOURS, bags = {}, bank = {},
        price = function() return nil end,
        name = function(item) return NAMES[item] end,
    }
    for k, v in pairs(over or {}) do i[k] = v end
    if i.noSkill then i.skill, i.noSkill = nil, nil end
    return i
end

local function row(over)
    local i = input(over)
    return P().GoalRow(i, P().Plan(i))
end

tests["prof goal rows: a sure craft sets the goal at the skill it reaches"] = function(t)
    local r = row({ bags = { [2] = 4 } })
    t.eq(r.prof, "Blacksmithing")
    t.eq(r.have, 50)
    t.eq(r.max, 75)
    t.eq(r.goal, 52, "two sure crafts: 52")
    t.eq(r.need, 2)
    t.eq(r.sure, true)
    t.eq(r.recipe, "Test Buckle")
    t.eq(r.count, 2)
    t.eq(r.nextKind, "craft")
    t.eq(r.next, "Make 2 Test Buckle (Blacksmithing 50 of 75)")
    t.eq(r.mats, { { item = 2, name = "Test Bar", need = 4, bags = 4, bank = 0, smelt = 0, enough = true } })
end

tests["prof goal rows: the next step is the plan's first, the bank before the craft"] = function(t)
    local r = row({ bags = { [2] = 1 }, bank = { [2] = 3 } })
    t.eq(r.nextKind, "take_bank")
    t.eq(r.next, "Take 3 Test Bar from your bank, for Test Buckle")
    t.eq(r.mats[1].bags, 1)
    t.eq(r.mats[1].bank, 3)
    t.eq(r.mats[1].enough, true, "bags and bank cover it")
    t.eq(r.goal, 52)
end

tests["prof goal rows: a maybe craft aims at the next point only"] = function(t)
    local r = row({ prof = "Tailoring", bags = { [3] = 2 } })
    t.eq(r.sure, false)
    t.eq(r.goal, 51)
    t.eq(r.need, 1)
    t.eq(r.count, 2)
end

tests["prof goal rows: no craft to make, the goal is the next point and the step says what"] = function(t)
    local r = row({ bags = {} })
    t.eq(r.have, 50)
    t.eq(r.goal, 51)
    t.eq(r.need, 1)
    t.eq(r.recipe, nil)
    t.eq(r.mats, {})
    t.ok(type(r.next) == "string" and r.next ~= "", "a next line")
end

tests["prof goal rows: at the rank's cap the next is the trainer, with no skill goal"] = function(t)
    local r = row({ skill = 75, max = 75 })
    t.eq(r.goal, nil)
    t.eq(r.need, nil)
    t.eq(r.nextKind, "train_tier")
end

tests["prof goal rows: at the top and with no reading, only the say line"] = function(t)
    local top = row({ skill = 300, max = 300 })
    t.eq(top.goal, nil)
    t.eq(top.nextKind, nil)
    t.eq(top.next, string.format(P().SAY["at the top"], "Blacksmithing"))
    local none = row({ noSkill = true })
    t.eq(none.have, nil)
    t.eq(none.goal, nil)
    t.eq(none.next, string.format(P().SAY["no reading"], "Blacksmithing"))
end

tests["prof goal rows: plain data only, nothing to call"] = function(t)
    local r = row({ bags = { [2] = 4 } })
    for k, v in pairs(r) do t.ok(type(v) ~= "function", "a function in " .. tostring(k)) end
    t.eq(P().GoalRow(nil), nil)
end

-- ------------------------------------------------------------ live
tests["prof goal rows: the module gives one row per profession held"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, { learned = {
        facts = { profSkill = { Blacksmithing = { skill = 50, max = 75 }, Tailoring = { skill = 50, max = 75 } },
                  recipeBook = BOOK },
        recipeColors = COLOURS,
    } })
    local k = ns.Kernel({}, c)
    local api = P().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    local rows = api.goalRows()
    t.eq(#rows, 2)
    t.eq(rows[1].prof, "Blacksmithing")
    t.eq(rows[2].prof, "Tailoring")
    t.eq(rows[1].have, 50)
end

return tests
