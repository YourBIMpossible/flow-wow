local _, ns = ...

-- Tests for the targetStep module (ZFlow/Nav/MobHopStep.lua, folded in
-- from its own file by build-targetbutton-r2): the target button's decision.
-- The button stands only while the current quest step is to slay ONE
-- named mob (the owner's words, 2026-12-01: "Only when it's a specific
-- add, like if I'm trying to kill Bloodfury Ripper"). Pure parts:
-- TS.Spec(step, quest, db) reads the step (Nav/QuestSource.lua's shape),
-- the quest's Questie ObjectiveData and the NPC's name. Made-up quests
-- and mobs. Not tested in game.

local tests = {}

local function TS() return ns.Nav.TargetStep end

local RIPPER, HARPY, WITCH = 4242, 4343, 4545
local NAMES = { [RIPPER] = "Bloodfury Ripper", [HARPY] = "Bloodfury Harpy", [WITCH] = "Bloodfury Witch" }

local function db()
    return {
        GetNPC = function(id)
            local name = NAMES[id]
            if name == nil then return nil end
            return { name = name }
        end,
    }
end

-- The owner's example: "Bloodfury Bloodline", slay Bloodfury Ripper.
local function ripperQuest()
    return { ObjectiveData = { { Type = "monster", Id = RIPPER } } }
end

local function ripperStep()
    return { quest = 7301, objective = 1, turnIn = false, label = "Bloodfury Bloodline",
             detail = "Bloodfury Ripper slain: 0/1" }
end

tests["target step: a single named kill yields the spec"] = function(t)
    local spec = TS().Spec(ripperStep(), ripperQuest(), db())
    t.eq(spec, { name = "Bloodfury Ripper", macro = "/targetexact Bloodfury Ripper" })
    t.eq(TS().Label(spec), "Target: Bloodfury Ripper", "the button's words name the mob")
end

tests["target step: a one-entry id list is still one mob"] = function(t)
    local quest = { ObjectiveData = { { Type = "monster", Id = { RIPPER } } } }
    local spec = TS().Spec(ripperStep(), quest, db())
    t.eq(spec, { name = "Bloodfury Ripper", macro = "/targetexact Bloodfury Ripper" })
end

tests["target step: a count objective yields nil"] = function(t)
    local quest = { ObjectiveData = { { Type = "monster", Id = HARPY } } }
    local step = { quest = 7302, objective = 1, turnIn = false, label = "Harpies",
                   detail = "Bloodfury Harpy slain: 0/10" }
    t.eq(TS().Spec(step, quest, db()), nil, "kill-so-many is not a specific add: no button")
end

tests["target step: a step naming several mobs yields nil"] = function(t)
    local quest = { ObjectiveData = { { Type = "monster", Id = { RIPPER, HARPY } } } }
    t.eq(TS().Spec(ripperStep(), quest, db()), nil, "two mobs on the objective: no button")
end

tests["target step: a kill already done yields nil"] = function(t)
    local step = ripperStep()
    step.detail = "Bloodfury Ripper slain: 1/1"
    t.eq(TS().Spec(step, ripperQuest(), db()), nil, "nothing left to find")
end

tests["target step: no count in the words yields nil"] = function(t)
    local step = ripperStep()
    step.detail = "Slay Bloodfury Ripper"
    t.eq(TS().Spec(step, ripperQuest(), db()), nil, "the count is not read: never guessed")
    step.detail = nil
    t.eq(TS().Spec(step, ripperQuest(), db()), nil, "no words at all: nil")
end

tests["target step: a place step yields nil"] = function(t)
    local quest = { ObjectiveData = { { Type = "event", Id = nil, Coordinates = { [12] = { { 50, 50 } } } } } }
    local step = { quest = 7303, objective = 1, turnIn = false, label = "Go There",
                   detail = "Scout the valley: 0/1", place = { map = 9001, x = 0.5, y = 0.5 } }
    t.eq(TS().Spec(step, quest, db()), nil, "an event objective is a place, not a mob")
end

tests["target step: an object or item step yields nil"] = function(t)
    local step = { quest = 7304, objective = 1, turnIn = false, label = "Things",
                   detail = "Remains: 0/1" }
    local objectQuest = { ObjectiveData = { { Type = "object", Id = 900 } } }
    t.eq(TS().Spec(step, objectQuest, db()), nil, "an object to use: no button")
    local itemQuest = { ObjectiveData = { { Type = "item", Id = 77 } } }
    t.eq(TS().Spec(step, itemQuest, db()), nil, "an item that drops: no button")
end

tests["target step: a turn-in step yields nil"] = function(t)
    local step = { quest = 7301, objective = nil, turnIn = true, label = "Bloodfury Bloodline",
                   detail = "Return to Maggran" }
    t.eq(TS().Spec(step, ripperQuest(), db()), nil, "handing in is not a kill")
end

tests["target step: no step yields nil"] = function(t)
    t.eq(TS().Spec(nil, ripperQuest(), db()), nil)
    t.eq(TS().Spec({}, ripperQuest(), db()), nil, "an empty step names nothing")
    t.eq(TS().Spec(ripperStep(), nil, db()), nil, "no quest data: nil")
    t.eq(TS().Spec(ripperStep(), ripperQuest(), nil), nil, "no Questie db: nil")
    t.eq(TS().Spec(ripperStep(), { ObjectiveData = {} }, db()), nil, "objective not in the data: nil")
end

tests["target step: an unnamed mob yields nil"] = function(t)
    local quest = { ObjectiveData = { { Type = "monster", Id = 9999 } } }
    t.eq(TS().Spec(ripperStep(), quest, db()), nil, "Questie has no name for it: no button, no guess")
end

tests["target step: the spec follows the step when the step changes"] = function(t)
    local quest = { ObjectiveData = {
        { Type = "monster", Id = RIPPER },
        { Type = "monster", Id = WITCH },
    } }
    local first = TS().Spec(ripperStep(), quest, db())
    local secondStep = { quest = 7301, objective = 2, turnIn = false, label = "Bloodfury Bloodline",
                         detail = "Bloodfury Witch slain: 0/1" }
    local second = TS().Spec(secondStep, quest, db())
    t.eq(first and first.name, "Bloodfury Ripper")
    t.eq(second, { name = "Bloodfury Witch", macro = "/targetexact Bloodfury Witch" },
        "the next step's mob, not the last one's")
end

return tests
