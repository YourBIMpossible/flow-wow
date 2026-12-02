local _, ns = ...

-- Tests for E-56, the data half (ZFlow/Items/ProfPlan.lua, lead section
-- 1159): the "cheapest skill points" and "make now" rows of E-new-3 and
-- E-new-4 (P.SkillUps, P.MakeNow) shaped for a fold-out Muse draws. No
-- buy and no Make. Every recipe, item and price here is made up.

local tests = {}

local function P() return ns.ProfPlan end

local SEEN = { [2] = 100, [3] = 10 }

local BOOK = {
    ["Test Buckle"] = { profession = "Blacksmithing", mats = { [2] = 2 } },  -- 200
    ["Test Nail"] = { profession = "Blacksmithing", mats = { [3] = 3 } },    -- 30
    ["Test Rivet"] = { profession = "Blacksmithing", mats = { [3] = 1 } },   -- 10
    ["Test Ring"] = { profession = "Blacksmithing", mats = { [4] = 1 } },    -- unpriced
    ["Test Hook"] = { profession = "Blacksmithing", mats = { [2] = 1 } },    -- 100
}
local COLOURS = {
    ["Test Buckle"] = { optimal = { lo = 45, hi = 55 } },
    ["Test Nail"] = { medium = { lo = 48, hi = 60 } },
    ["Test Rivet"] = { easy = { lo = 50, hi = 70 } },
    ["Test Ring"] = { optimal = { lo = 50, hi = 52 } },
    ["Test Hook"] = { optimal = { lo = 50, hi = 55 } },
}

local function input(over)
    local i = {
        prof = "Blacksmithing", skill = 50, max = 75,
        book = BOOK, colours = COLOURS, bags = {}, bank = {},
        seenPrice = function(item) return SEEN[item] end,
        name = function() return nil end,
    }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

tests["prof fold rows: the titles and notes"] = function(t)
    local f = P().FoldRows(input())
    t.eq(f.prof, "Blacksmithing")
    t.eq(f.skill, 50)
    t.eq(f.cheapTitle, P().CHEAP_TITLE)
    t.eq(f.cheapNote, P().CHEAP_NOTE)
    t.eq(f.nowTitle, P().NOW_TITLE)
    t.eq(f.nowNote, P().NOW_NOTE)
end

tests["prof fold rows: cheapest three, in SkillUps' order, with their words"] = function(t)
    local f = P().FoldRows(input())
    t.eq(#f.cheap, 3, "three rows, as Flow's panel")
    t.eq(f.cheap[1], { recipe = "Test Rivet", colour = "easy", colourWord = "green", sure = false, cost = 10,
        costText = ns.Prices.Coin(10),
        text = "Test Rivet (green, maybe a point): " .. ns.Prices.Coin(10) .. " of materials a craft" })
    t.eq(f.cheap[2].recipe, "Test Nail")
    t.eq(f.cheap[3].recipe, "Test Hook")
    t.eq(f.cheap[3].sure, true)
end

tests["prof fold rows: an unpriced row has no cost and says so"] = function(t)
    local book = { ["Test Ring"] = BOOK["Test Ring"] }
    local f = P().FoldRows(input({ book = book }))
    t.eq(f.cheap[1].cost, nil)
    t.eq(f.cheap[1].costText, nil)
    t.eq(f.cheap[1].unpriced, true)
    t.eq(f.cheap[1].text, "Test Ring (orange, a sure point): " .. P().UNPRICED)
end

tests["prof fold rows: make now, sure and maybe points"] = function(t)
    local f = P().FoldRows(input({ bags = { [2] = 2, [3] = 3 } }))
    -- Hook 2 sure, Buckle 1 sure, Rivet 3 maybe (Nail 1 maybe is the fourth).
    t.eq(#f.now, 3)
    t.eq(f.now[1], { recipe = "Test Hook", colour = "optimal", colourWord = "orange", count = 2, sure = 2,
        maybe = 0, text = "Test Hook (orange): make 2, 2 sure points" })
    t.eq(f.now[2].text, "Test Buckle (orange): make 1, 1 sure point")
    t.eq(f.now[3].text, "Test Rivet (green): make 3, up to 3 points, maybe fewer")
end

tests["prof fold rows: nothing to show is empty lists, never a made-up row"] = function(t)
    local f = P().FoldRows(input({ colours = {} }))
    t.eq(f.cheap, {})
    t.eq(f.now, {})
    t.eq(P().FoldRows(nil), nil)
end

tests["prof fold rows: plain data, no buy and no make"] = function(t)
    local f = P().FoldRows(input({ bags = { [2] = 2 } }))
    local function plain(tbl, where)
        for k, v in pairs(tbl) do
            t.ok(type(v) ~= "function", "a function at " .. where .. "." .. tostring(k))
            if type(v) == "table" then plain(v, where .. "." .. tostring(k)) end
        end
    end
    plain(f, "fold")
end

tests["prof fold rows: the word's lines are the same rows"] = function(t)
    local i = input({ bags = { [2] = 2 } })
    local f = P().FoldRows(i)
    local lines = P().SkillUpLines(i)
    t.eq(lines[2], "  1. " .. f.cheap[1].text)
    t.eq(lines[#lines], "  " .. #f.now .. ". " .. f.now[#f.now].text)
end

tests["prof fold rows: the module reads them live, prices seen only"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { learned = { prices = {
        auction = { [3] = { value = 10, basis = "observed" } },
        vendor = { [2] = { value = 100, basis = "estimated" } },
    } } })
    c.setSaved(ns.id.charDB, { learned = {
        facts = { profSkill = { Blacksmithing = { skill = 50, max = 75 } }, recipeBook = BOOK },
        recipeColors = COLOURS,
    } })
    local k = ns.Kernel({}, c)
    local api = P().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    local f = api.foldRows("Blacksmithing")
    t.ok(type(f) == "table", "a fold")
    if type(f) ~= "table" then return end
    t.eq(f.cheap[1].recipe, "Test Rivet")
    t.eq(f.cheap[3].unpriced, true, "the bar's price is an estimate only")
    t.eq(api.foldRows(nil), nil)
end

return tests
