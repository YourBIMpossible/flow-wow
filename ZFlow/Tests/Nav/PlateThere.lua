-- FLOW-PARITY A1-17 (lead sections 1050 to 1052; Flow Modules/Nav/Nav.lua
-- :4776-4808, N:VisibleTarget :4570-4593): while the quest arrow's step is
-- a quest objective, the name of one of its creatures whose nameplate is
-- on screen. Forever keeps plate positions from add-ons, so the arrow does
-- not turn; the lead's arrow line says the name (Arrow.THERE_TEXT). Here:
-- the pure pick (PlateQuests PQ.There), the module's read of the plates in
-- view (api.There) and the step it gives the arrow (Nav/PlateThere.lua).
-- The name and dead reads (client.plateName, client.plateDead) are the
-- lead's to add; these tests put them on their own fake. Every quest and
-- creature below is made up for the test.
-- Fails before: no PQ.There, no plateThere module.
local _, ns = ...

local tests = {}
local VERMIN, GNOLL, STRANGER = 2001, 2002, 2003
local PAW = 3001

local function PQ() return ns.PlateQuests end
local function PT() return ns.Nav and ns.Nav.PlateThere end

local function index()
    return {
        [VERMIN] = { { quest = 101, objective = 1, label = "3/8", kind = "kill", what = "kill" } },
        [GNOLL] = { { quest = 101, objective = 2, label = "0/5", kind = "drop", what = "loot" },
                    { quest = 102, objective = 1, label = "1/4", kind = "kill", what = "kill" } },
    }
end

local function plate(unit, id, name, extra)
    local p = { unit = unit, id = id, name = name, dead = false, target = false }
    if type(extra) == "table" then
        for key, v in pairs(extra) do p[key] = v end
    end
    return p
end

-- --------------------------------------------------------------- the pick
tests["plate there: a creature of the step's quest in view gives its name"] = function(t)
    if type(PQ().There) ~= "function" then return t.ok(false, "no PQ.There") end
    local plates = { plate("nameplate1", VERMIN, "Kobold Vermin") }
    t.eq(PQ().There(plates, index(), { quest = 101 }), "Kobold Vermin")
    t.eq(PQ().There(plates, index(), { quest = 101, objective = 1 }), "Kobold Vermin", "its objective")
    t.eq(PQ().There(plates, index(), { quest = 101, objective = 2 }), nil, "another objective's creature")
    t.eq(PQ().There(plates, index(), { quest = 102 }), nil, "another quest")
    t.eq(PQ().There({ plate("nameplate1", STRANGER, "Murloc") }, index(), { quest = 101 }), nil,
        "a creature of no objective")
end

tests["plate there: dead, not named, a turn-in or no quest gives nothing"] = function(t)
    if type(PQ().There) ~= "function" then return t.ok(false, "no PQ.There") end
    local idx = index()
    t.eq(PQ().There({ plate("nameplate1", VERMIN, "Kobold Vermin", { dead = true }) }, idx, { quest = 101 }), nil,
        "dead")
    t.eq(PQ().There({ plate("nameplate1", VERMIN, nil) }, idx, { quest = 101 }), nil, "name not read")
    t.eq(PQ().There({ plate("nameplate1", VERMIN, "") }, idx, { quest = 101 }), nil, "an empty name")
    local plates = { plate("nameplate1", VERMIN, "Kobold Vermin") }
    t.eq(PQ().There(plates, idx, { quest = 101, turnIn = true }), nil, "a turn-in")
    t.eq(PQ().There(plates, idx, { label = "words only" }), nil, "no quest")
    t.eq(PQ().There(plates, idx, nil), nil)
    t.eq(PQ().There(nil, idx, { quest = 101 }), nil)
    t.eq(PQ().There(plates, nil, { quest = 101 }), nil)
end

tests["plate there: your target first, else the lowest nameplate number"] = function(t)
    if type(PQ().There) ~= "function" then return t.ok(false, "no PQ.There") end
    local idx = index()
    local two = { plate("nameplate12", GNOLL, "Gnoll Brute"), plate("nameplate3", GNOLL, "Gnoll Runt") }
    t.eq(PQ().There(two, idx, { quest = 101 }), "Gnoll Runt", "no target: nameplate3 before nameplate12")
    two[1].target = true
    t.eq(PQ().There(two, idx, { quest = 101 }), "Gnoll Brute", "your target")
end

-- ----------------------------------------------------- the module's read
local function questie()
    local quests = {
        [101] = { ObjectiveData = { { Type = "monster", Id = VERMIN }, { Type = "item", Id = PAW } } },
    }
    local items = { [PAW] = { npcDrops = { GNOLL } } }
    return {
        GetQuest = function(id) return quests[id] end,
        GetItem = function(id) return items[id] end,
    }
end

local function questLog()
    return {
        { id = 101, title = "Camp", complete = false, failed = false, objectives = {
            { text = "Kobold Vermin slain: 3/8", done = false },
            { text = "Gnoll Paw: 0/5", done = false } } },
    }
end

-- The lead's reads, stood in for on this test's own fake.
local function start()
    local c = ns.make.fakeClient()
    local names, dead = {}, {}
    function c.plateName(unit) return names[unit] end
    function c.plateDead(unit) return dead[unit] end
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    local api = PQ().Declare(k, d)
    local there = nil
    if PT() then there = PT().Declare(k, d) end
    c.setQuestLog(questLog())
    c.setQuestieModule("QuestieDB", questie())
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1, 2)
    return k, c, api, there, names, dead
end

local function mob(c, names, unit, id, name)
    names[unit] = name
    c.setCanAttack(unit, true)
    c.setPlateCreature(unit, id)
    c.addPlate(unit)
end

tests["plate there module: reads the plates in view; a plate gone, a death or the marks off say nothing"] = function(t)
    if type(PQ().There) ~= "function" then return t.ok(false, "no PQ.There") end
    local k, c, api, _, names, dead = start()
    t.eq(type(api.There), "function", "the module says it")
    if type(api.There) ~= "function" then return end
    t.eq(api.There({ quest = 101, objective = 1 }), nil, "no plate yet")
    mob(c, names, "nameplate1", VERMIN, "Kobold Vermin")
    t.eq(api.There({ quest = 101, objective = 1 }), "Kobold Vermin")
    dead.nameplate1 = true
    t.eq(api.There({ quest = 101, objective = 1 }), nil, "dead")
    dead.nameplate1 = false
    c.removePlate("nameplate1")
    t.eq(api.There({ quest = 101, objective = 1 }), nil, "the plate went")
    mob(c, names, "nameplate2", GNOLL, "Gnoll Runt")
    t.eq(api.There({ quest = 101, objective = 2 }), "Gnoll Runt", "the loot objective's creature")
    k.settings:set(PQ().OFF, true)
    t.eq(api.There({ quest = 101, objective = 2 }), nil, "quest marks off: nothing")
end

-- ----------------------------------------------------------- the step
tests["plate there step: With gives a copy that names the creature; else the step as handed in"] = function(t)
    if type(PT()) ~= "table" then return t.ok(false, "no Nav/PlateThere.lua") end
    local _, c, _, there, names = start()
    local step = { quest = 101, objective = 1, label = "Camp", detail = "Kobold Vermin slain: 3/8" }
    t.eq(there.With(step), step, "nothing in view: the same step")
    mob(c, names, "nameplate1", VERMIN, "Kobold Vermin")
    local got = there.With(step)
    t.ok(got ~= step, "a copy")
    t.eq(got.there, "Kobold Vermin")
    t.eq(got.label, "Camp", "the rest kept")
    t.eq(step.there, nil, "the step handed in is unchanged")
    local turnIn = { quest = 101, turnIn = true, label = "Camp" }
    t.eq(there.With(turnIn), turnIn, "a turn-in")
    t.eq(there.With(nil), nil)
end

tests["plate there step: a module of its own, needing nothing it cannot do without"] = function(t)
    if type(PT()) ~= "table" then return t.ok(false, "no Nav/PlateThere.lua") end
    local k = start()
    t.eq((k:ModuleState(PT().NAME)), "started")
    t.eq(PT().NAME, "plateThere")
    t.eq(k.problems:count(), 0)
    t.eq(type(ns.plateThere), "table", "the add-on's own is declared")
end

return tests
