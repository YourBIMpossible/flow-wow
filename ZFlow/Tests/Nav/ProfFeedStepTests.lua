local _, ns = ...

-- Owner fault 2 (2026-12-01): the profession arrow carried one errand
-- line for EVERY profession the character has, stacked as text under the
-- chevrons — a wall of text, not the settled design. The arrow carries
-- ONE profession step: the pick. Other professions' steps belong in the
-- Professions window, so F.Step must not attach F.Also's lines any more
-- (F.Also itself stays; other callers are a separate question).
-- Red before the fix: F.Step's text step carries the other professions'
-- lines, and its placed step carries them in step.also. (Second
-- reopening, 2026-12-01: the placed step's own look line now rides as
-- step.look and no step carries an also list at all.)
-- Made-up names and places only. Not tested in game.

local N = ns.Nav
local T = {}

local function F() return N.ProfFeed end

local function has(t)
    local ok = type(F()) == "table" and type(F().Pick) == "function" and type(F().Step) == "function"
    t.ok(ok, "Nav/ProfFeed.lua gives Pick and Step")
    return ok
end

-- Map 1411 is on continent 1, map 1412 on continent 1, map 1453 on 2.
local CONT = { [1411] = 1, [1412] = 1, [1453] = 2 }
local NAMES = { [1453] = "Eastern Kingdoms" }

local function cost(target)
    if target.map == 1411 then return math.floor(target.x * 100) end
    if target.map == 1412 then return 500 end
    return nil
end

local function input(steps, readings, names)
    return {
        names = names or { "Cooking", "Mining", "Tailoring" },
        readings = readings or {
            Cooking = { skill = 40, max = 75 },
            Mining = { skill = 60, max = 75 },
            Tailoring = { skill = 75, max = 75 },
        },
        plan = function(prof) return steps[prof] end,
        cont = 1,
        cost = cost,
        contOf = function(map) return CONT[map] end,
        contName = function(map) return NAMES[map] end,
    }
end

local MINE = { kind = "gather", text = "Mine 5 Copper Ore", item = 2770, count = 5,
               target = { map = 1411, x = 0.6, y = 0.5 } }
local FISH = { kind = "go_station", text = "Cook 4 Brilliant Smallfish at a fire", count = 4,
               target = { map = 1411, x = 0.2, y = 0.5 } }
local FAR = { kind = "learn_recipe", text = "Learn Spiced Wolf Meat at the cooking trainer",
              target = { map = 1453, x = 0.4, y = 0.4 } }
local SEW = { kind = "craft", text = "Make 3 Linen Bandage", count = 3 }

T["prof feed fix: a text step carries the pick's own line and no other profession's"] = function(t)
    if not has(t) then return end
    local r = F().Pick(input({ Tailoring = { SEW }, Mining = { MINE } },
        { Tailoring = { skill = 50, max = 75 }, Mining = { skill = 60, max = 75 } }))
    t.eq(r.pick and r.pick.prof, "Tailoring", "the pick is unchanged")
    local step = F().Step(r)
    t.eq(step.lines, { SEW.text }, "only the pick's own line: no Cooking line, no Mining line")
end

T["prof feed fix: a placed step carries no also lines under the needle"] = function(t)
    if not has(t) then return end
    local r = F().Pick(input({ Cooking = { FISH }, Mining = { MINE } }))
    t.eq(r.pick and r.pick.prof, "Cooking", "the pick is unchanged")
    local step = F().Step(r)
    t.ok(type(step.place) == "table", "still a step with a place")
    t.eq(step.label, FISH.text, "the pick's own words still label it")
    t.eq(step.also, nil, "no other professions' lines ride under the needle")
end

T["prof feed fix: a held step says its own line and nothing else"] = function(t)
    if not has(t) then return end
    local held = F().Pick(input({ Cooking = { FAR } }))
    t.eq(held.pick and held.pick.held, true)
    local step = F().Step(held)
    t.eq(step.lines, { F().HELD:format("Eastern Kingdoms", FAR.text) },
        "the held line only: no other profession's line after it")
end

return T
