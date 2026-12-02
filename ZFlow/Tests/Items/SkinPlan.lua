local _, ns = ...
-- E-new-7: the pure parts of Items/SkinPlan.lua. Made-up creatures.
local tests = {}

tests["skin plan: the level guess, by band"] = function(t)
    local SP = ns.SkinPlan
    t.eq(SP.NeedFromLevel(5), 1)
    t.eq(SP.NeedFromLevel(15), 50)
    t.eq(SP.NeedFromLevel(30), 150)
    t.eq(SP.NeedFromLevel(nil), nil)
    t.eq(SP.LEVEL_RULE.firstGuess, true, "the rule is marked a first guess")
    t.eq(type(SP.LEVEL_RULE.source), "string")
    t.eq(type(SP.LEVEL_RULE.read), "string")
end

tests["skin plan: a corpse read is recorded only with a creature id"] = function(t)
    local SP = ns.SkinPlan
    local book = {}
    t.eq(SP.Record(book, { name = "X", needs = 20 }, 5), false, "no id, nothing kept")
    t.eq(SP.Record(book, { npc = 1, name = "X", level = 12, needs = 20 }, 5), true)
    t.eq(book[1].needs, 20)
    t.eq(SP.Record(book, { npc = 2, name = "Y" }, 5), false, "neither a need nor skinnable: nothing kept")
end

tests["skin plan: red is left out, sure before guesses, nearest the edge first"] = function(t)
    local SP = ns.SkinPlan
    local steps, why = SP.Plan({ skill = 60, max = 75, mobs = {
        { npc = 1, name = "A", needs = 70, sure = true },
        { npc = 2, name = "B", needs = 55, sure = true },
        { npc = 3, name = "C", level = 20, needs = 100 },
        { npc = 4, name = "D", needs = 40, sure = true },
        { npc = 5, name = "E", needs = 5, sure = true },
    } })
    t.eq(why, nil)
    t.eq(#steps, 2, "red (A, C) and grey-ish (E, 55 above) left out")
    t.eq(steps[1].npc, 2)
    t.eq(steps[2].npc, 4)
end

tests["skin plan: at the cap, the tier is the step"] = function(t)
    local steps = ns.SkinPlan.Plan({ skill = 75, max = 75, mobs = {} })
    t.eq(steps[1].kind, "train_tier")
end

tests["skin plan: no reading"] = function(t)
    local steps, why = ns.SkinPlan.Plan({})
    t.eq(#steps, 0)
    t.eq(why, "no reading")
end

return tests
