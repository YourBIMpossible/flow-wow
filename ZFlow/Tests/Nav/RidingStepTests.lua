-- Riding step (G45): the pure decision. A player at the level for riding
-- (or for the next riding tier) who does not have it is told so, with the
-- cost and the trainer only when the game showed them. Made-up names,
-- places and prices, test only. Nothing here trains, buys or mounts.
-- Not seen in game.
local _, ns = ...

local T = {}

local function R() return ns.RidingStep end

local HERE = { map = 1453, x = 0.5, y = 0.5 }

T["riding step: the names agreed"] = function(t)
    local S = R()
    t.ok(type(S) == "table", "the module is there")
    if type(S) ~= "table" then return end
    t.eq(S.NAME, "ridingStep")
    t.eq(S.SETTING, "nav.ridingStep")
    t.eq(S.KIND, "riding")
end

T["riding step: below the level, nothing is due"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    t.eq(S.Due(39, {}), nil, "level 39, no riding")
    t.eq(S.Due(nil, {}), nil, "level not known")
    t.eq(S.Due(40, nil), nil, "skills not read: not known, nothing said")
end

T["riding step: at the level and not learned, the first tier is due"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    local due = S.Due(40, { Defense = { rank = 200, max = 200 } })
    t.eq(due and due.tier, 1)
    t.eq(due and due.level, 40)
    t.eq(due and due.words, "riding")
end

T["riding step: learned, nothing is due until the next tier's level"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    t.eq(S.Due(45, { ["Horse Riding"] = { rank = 75, max = 75 } }), nil, "level 45, riding known")
    t.eq(S.Due(60, { ["Horse Riding"] = { rank = 150, max = 150 } }), nil, "level 60, both tiers known")
    t.eq(S.Due(40, { ["Horse Riding"] = { max = 75 } }), nil, "a riding line with no rank read: not known")
end

T["riding step: tier 2 at level 60 with the first tier only"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    local due = S.Due(60, { ["Wolf Riding"] = { rank = 75, max = 75 } })
    t.eq(due and due.tier, 2)
    t.eq(due and due.level, 60)
    t.eq(due and due.words, "faster riding")
end

T["riding step: no trainer seen, the one thing to do and no needle"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    local step = S.Of(S.Due(40, {}), HERE, nil, 100)
    t.eq(step.kind, "riding")
    t.eq(step.place, nil)
    t.eq(S.Lines(step), {
        "You can learn riding now. Ask a city guard for the riding trainer. The price is not known yet.",
        "Then buy a mount from a mount vendor (a city guard knows where).",
    })
    t.eq(S.Of(nil, HERE, nil, 100), nil, "nothing due, no step")
end

T["riding step: a trainer seen with its price, short of money"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    local npcs = {
        ["Test Rider"] = { map = 1453, x = 0.3, y = 0.6, roles = { ridingTrainer = true },
                           ridingCosts = { [40] = 200000 } },
        ["Test Smith"] = { map = 1453, x = 0.5, y = 0.5, roles = { trainer = true } },
    }
    local step = S.Of(S.Due(40, {}), HERE, npcs, 150000)
    t.eq(step.place, { map = 1453, x = 0.3, y = 0.6 })
    t.eq(step.label, "Riding trainer: Test Rider")
    t.eq(S.Lines(step), {
        "You can learn riding now. It costs about 20g. Go to Test Rider, the riding trainer.",
        "You need 5g more.",
        "Then buy a mount from a mount vendor (a city guard knows where).",
    })
    local rich = S.Of(S.Due(40, {}), HERE, npcs, 900000)
    t.eq(#S.Lines(rich), 2, "enough money: no line for it")
end

T["riding step: a trainer seen on another map is named, with no needle; price not seen"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    local npcs = { ["Test Rider"] = { map = 1411, x = 0.3, y = 0.6, roles = { ridingTrainer = true } } }
    local step = S.Of(S.Due(60, { ["Horse Riding"] = { rank = 75 } }), HERE, npcs, nil)
    t.eq(step.place, nil)
    t.eq(S.Lines(step), {
        "You can learn faster riding now. Go to Test Rider, the riding trainer. The price is not known yet.",
        "Then buy a fast mount from a mount vendor.",
    })
end

T["riding step: a riding service is known by its name"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    t.eq(S.IsRiding("Horse Riding"), true)
    t.eq(S.IsRiding("Riding"), true)
    t.eq(S.IsRiding("Undead Horsemanship"), true)
    t.eq(S.IsRiding("Mechanostrider Piloting"), true)
    t.eq(S.IsRiding("Swords"), false)
    t.eq(S.IsRiding(nil), false)
end

-- FLOW-PARITY A2-08 (lead sections 1000-1001): the riding trainer named is
-- one this character may use. A saved trainer whose factions list does not
-- have the player's faction is never picked (one with no factions saved, or
-- a faction not known, filters nothing, as before). A trainer saved for the
-- player's race comes first; one saved only for other races comes after one
-- with no race saved, and after the trainer named for the race (R.Named,
-- found in Questie): only preferred, never forbidden, as no rule about
-- other races' trainers is read from the game. Fails before: no faction or
-- race was looked at. Made-up names.
local ME = { faction = "Horde", raceId = 2 }

T["riding step A2-08: a trainer of the other faction is never picked"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    local npcs = {
        Aaron = { roles = { ridingTrainer = true }, map = 1453, x = 0.5, y = 0.51, factions = { Alliance = true } },
        Zug = { roles = { ridingTrainer = true }, map = 1453, x = 0.9, y = 0.9, factions = { Horde = true } },
    }
    local step = S.Of(S.Due(40, {}), HERE, npcs, nil, ME)
    t.eq(step.name, "Zug", "the nearer Alliance trainer is passed over")
    local only = S.Of(S.Due(40, {}), HERE, { Aaron = npcs.Aaron }, nil, ME)
    t.eq(only.name, nil, "only the other faction's: none named")
    t.eq(only.place, nil)
    local unknown = S.Of(S.Due(40, {}), HERE, { Aaron = npcs.Aaron }, nil, { raceId = 2 })
    t.eq(unknown.name, "Aaron", "faction not known: nothing filtered")
    local bare = { Old = { roles = { ridingTrainer = true }, map = 1453, x = 0.5, y = 0.51 } }
    t.eq(S.Of(S.Due(40, {}), HERE, bare, nil, ME).name, "Old", "no factions saved: usable, as before")
end

T["riding step A2-08: a trainer saved for your race comes before a nearer one of another race"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    local npcs = {
        Near = { roles = { ridingTrainer = true }, map = 1453, x = 0.5, y = 0.51, races = { [8] = true } },
        Mine = { roles = { ridingTrainer = true }, map = 1453, x = 0.9, y = 0.9, races = { [2] = true } },
        Plain = { roles = { ridingTrainer = true }, map = 1453, x = 0.6, y = 0.6 },
    }
    t.eq(S.Of(S.Due(40, {}), HERE, npcs, nil, ME).name, "Mine", "your race first")
    npcs.Mine = nil
    t.eq(S.Of(S.Due(40, {}), HERE, npcs, nil, ME).name, "Plain", "then one with no race saved")
    t.eq(S.Of(S.Due(40, {}), HERE, npcs, nil, nil).name, "Near", "race not known: by distance, as before")
end

T["riding step A2-08: another race's trainer only after the one named for your race"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    if type(S.OtherLast) ~= "function" then return t.ok(false, "no R.OtherLast") end
    local npcs = { Near = { roles = { ridingTrainer = true }, map = 1453, x = 0.5, y = 0.51, races = { [8] = true } } }
    local step = S.Of(S.Due(40, {}), HERE, npcs, nil, ME)
    t.eq(step.place, nil, "not pointed at yet")
    local place = function(ask)
        if ask.name == "Named Rider" then return { map = 1454, x = 0.3, y = 0.3 } end
        return nil
    end
    S.Elsewhere(step, "Named Rider", place)
    S.OtherLast(step)
    t.eq(step.name, "Named Rider", "the trainer named for your race")
    t.eq(step.place, { map = 1454, x = 0.3, y = 0.3 })
    local none = S.Of(S.Due(40, {}), HERE, npcs, nil, ME)
    S.Elsewhere(none, "Named Rider", function() return nil end)
    S.OtherLast(none)
    t.eq(none.name, "Near", "nothing else: the other race's trainer, never forbidden")
    t.eq(none.place, { map = 1453, x = 0.5, y = 0.51 })
end

T["riding step A2-08: the trainer window saves the race of who opened it"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    local saved = {}
    local store = {}
    function store:get(_, path) return saved[path] end
    function store:set(_, path, v)
        saved[path] = v
        return true
    end
    local client = {
        trainer = function() return { npc = "Zug", services = { { name = "Wolf Riding", level = 40, cost = 900 } } } end,
        position = function() return { map = 1453, x = 0.5, y = 0.5 } end,
        faction = function() return "Horde" end,
        raceId = function() return 2 end,
    }
    t.eq(S.Seen(client, store), true)
    local e = nil
    if type(saved[S.NPCS]) == "table" then e = saved[S.NPCS].Zug end
    t.ok(type(e) == "table", "saved")
    if type(e) ~= "table" then return end
    t.eq(e.races, { [2] = true })
    client.raceId = function() return 8 end
    S.Seen(client, store)
    t.eq(saved[S.NPCS].Zug.races, { [2] = true, [8] = true }, "kept, and added to")
end

-- Lazy's CHANGES (lead section 1004): another race's trainer on this map
-- does not hide your own race's trainer on another map: yours is named
-- (no needle: not on this map), the other is not pointed at. And the price
-- said is the named trainer's own, never another trainer's. Fails before:
-- the other race's trainer here won, and a price seen at any trainer was
-- said with the name of another.
T["riding step A2-08: your race's trainer elsewhere is named before another race's here"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    local npcs = {
        Near = { roles = { ridingTrainer = true }, map = 1453, x = 0.5, y = 0.51, races = { [8] = true } },
        Mine = { roles = { ridingTrainer = true }, map = 1411, x = 0.3, y = 0.3, races = { [2] = true } },
    }
    local step = S.Of(S.Due(40, {}), HERE, npcs, nil, ME)
    t.eq(step.name, "Mine", "your race's trainer is named")
    t.eq(step.place, nil, "on another map: no needle")
    t.eq(step.otherPlace, nil, "the other race's is not kept to point at")
    S.OtherLast(step)
    t.eq(step.place, nil, "and OtherLast does not point at it")
    npcs.Plain = { roles = { ridingTrainer = true }, map = 1453, x = 0.6, y = 0.6 }
    t.eq(S.Of(S.Due(40, {}), HERE, npcs, nil, ME).name, "Plain", "one with no race saved here still comes first")
end

T["riding step A2-08: the price said is the named trainer's own"] = function(t)
    local S = R()
    if type(S) ~= "table" then return t.ok(false, "no module") end
    local npcs = {
        Aaa = { roles = { ridingTrainer = true }, map = 1453, x = 0.5, y = 0.51 },
        Bbb = { roles = { ridingTrainer = true }, map = 1411, x = 0.3, y = 0.3, ridingCosts = { [40] = 200000 } },
    }
    local step = S.Of(S.Due(40, {}), HERE, npcs, nil, ME)
    t.eq(step.name, "Aaa")
    t.eq(step.cost, nil, "Aaa's price was not seen: none said")
    local priced = S.Of(S.Due(40, {}), HERE, { Bbb = npcs.Bbb }, nil, ME)
    t.eq(priced.cost, 200000, "Bbb's own")
    S.Elsewhere(priced, "Named Rider", function() return { map = 1454, x = 0.4, y = 0.4 } end)
    t.eq(priced.name, "Named Rider")
    t.eq(priced.cost, nil, "another trainer named: Bbb's price is not said for it")
end

return T
