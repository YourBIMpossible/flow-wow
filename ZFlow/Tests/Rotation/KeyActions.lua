local _, ns = ...
-- N1, N2, N20 and N5 (P-KEYS slice D), pure: what the rotation key does
-- out of a fight on the player's own press (Rotation/KeyActions.lua):
-- fishing, a corpse, a crafting station, a better item from the bags.
-- Hand-made reads; made-up item ids, places and spells. Not tested in game.
local tests = {}

local function KA() return ns.KeyActions end

local POLE, MAIN, OFF, BETTER = 6256, 2488, 2129, 4321
local ALL = { fishing = true, corpse = true, station = true, upgrade = true }

local function ready(t)
    local ok = type(KA()) == "table" and type(KA().Pick) == "function"
    t.ok(ok, "Rotation/KeyActions.lua gives KA.Pick")
    return ok
end

-- Out of a fight, nothing targeted, every row on (fishing too), nothing to do.
local function base(over)
    local s = {
        inCombat = false, lockdown = false, on = {}, enemy = false, pole = false, poleBag = nil,
        channel = nil, known = {}, weapons = {}, worn = {}, bag = {}, corpse = nil,
        professions = {}, position = { map = 1411, x = 0.5, y = 0.5 }, stations = {},
        hasOre = false, window = nil, upgrade = nil,
    }
    for k, v in pairs(ALL) do s.on[k] = v end
    for k, v in pairs(over or {}) do s[k] = v end
    return s
end

local function fishing(over)
    local s = base({ poleBag = POLE, known = { Fishing = true }, weapons = { main = MAIN, off = OFF },
        worn = { main = MAIN, off = OFF }, bag = { [POLE] = true } })
    for k, v in pairs(over or {}) do s[k] = v end
    return s
end

local function stepOf(x)
    if type(x) ~= "table" then return nil end
    return x.step
end
local function field(x, name) if type(x) ~= "table" then return nil end return x[name] end

-- N1 ---------------------------------------------------------------------

tests["key actions: fishing on, no pole worn: the key equips the pole from the bags"] = function(t)
    if not ready(t) then return end
    local got = KA().Pick(fishing(), nil)
    t.eq(field(got, "itemId"), POLE)
    t.eq(stepOf(got), "fishing")
    t.eq(field(got, "look"), nil, "on the key")
end

tests["key actions: fishing on, the pole worn: the key casts Fishing on you"] = function(t)
    if not ready(t) then return end
    local got = KA().Pick(fishing({ pole = true, worn = { main = POLE, off = false } }), nil)
    t.eq(field(got, "spell"), "Fishing")
    t.eq(field(got, "unit"), "player")
end

tests["key actions: a fish on the line is shown, never put on the key (reeling in is the bobber click)"] = function(t)
    if not ready(t) then return end
    local got = KA().Pick(fishing({ pole = true, channel = "Fishing" }), nil)
    t.eq(field(got, "look"), true)
    t.eq(field(got, "spell"), nil)
end

-- Parity row D-19 (lead section 697), as Flow's Modules/Rotation/
-- Actions.lua (:4-5, :46-48): the pole, then a lure when the pole has none,
-- then Fishing. The lure is used on the main hand (slot 16). Lures from the
-- bags only. Fails before: the key goes from the pole straight to Fishing.
local LURE, LURE2 = 6533, 6529
local function lured(over)
    local s = fishing({ pole = true, worn = { main = POLE, off = false },
        lure = { id = LURE, name = "Aquadynamic Fish Attractor" }, poleLured = false })
    for k, v in pairs(over or {}) do s[k] = v end
    return s
end

tests["key actions: the pole on with no lure: the key puts the lure from the bags on it"] = function(t)
    if not ready(t) then return end
    local got = KA().Pick(lured(), nil)
    t.eq(field(got, "itemId"), LURE)
    t.eq(field(got, "targetSlot"), 16, "on the main hand")
    t.eq(stepOf(got), "fishing")
    t.eq(field(got, "reason"), "Put Aquadynamic Fish Attractor on your fishing pole")
end

tests["key actions: a lure on the pole, no lure in the bags, or not known: the key casts Fishing"] = function(t)
    if not ready(t) then return end
    t.eq(field(KA().Pick(lured({ poleLured = true }), nil), "spell"), "Fishing", "a lure on it")
    -- A nil in the overlay table is no key at all, so these two clear the
    -- field on the made state itself.
    local noLure = lured()
    noLure.lure = nil
    t.eq(field(KA().Pick(noLure, nil), "spell"), "Fishing", "no lure in the bags")
    local unknown = lured()
    unknown.poleLured = nil
    t.eq(field(KA().Pick(unknown, nil), "spell"), "Fishing", "not known: never a guess")
end

tests["key actions: a lure is told by its own tooltip, the bigger Fishing bonus first"] = function(t)
    if not ready(t) then return end
    local L = KA().LureOf
    t.eq(L({ "Shiny Bauble", "Use: When applied to your fishing pole, increases Fishing by 25 for 10 min." }), 25)
    t.eq(L({ "Bright Baubles", "Use: When applied to your fishing pole, increases Fishing by 75 for 10 min." }), 75)
    t.eq(L({ "Linen Bandage", "Use: Heals 66 damage over 6 sec." }), nil, "not a lure")
    t.eq(L(nil), nil)
    local client = {
        inCombat = function() return false end,
        fishingPole = function() return true end,
        bagItems = function() return { { item = LURE2, count = 2 }, { item = LURE, count = 1 } } end,
        itemInfo = function(id)
            if id == LURE then return { name = "Bright Baubles" } end
            if id == LURE2 then return { name = "Shiny Bauble" } end
        end,
        itemLines = function(id)
            if id == LURE then return { "Bright Baubles", "Use: When applied to your fishing pole, increases Fishing by 75 for 10 min." } end
            if id == LURE2 then return { "Shiny Bauble", "Use: When applied to your fishing pole, increases Fishing by 25 for 10 min." } end
        end,
        weaponEnchant = function() return { main = { has = false } } end,
    }
    local s = KA().Read(client, { on = { fishing = true } }, nil, nil, false)
    t.eq(s.lure, { id = LURE, name = "Bright Baubles" }, "the bigger bonus")
    t.eq(s.poleLured, false)
    client.weaponEnchant = function() return { main = { has = true, left = 300 } } end
    t.eq(KA().Read(client, { on = { fishing = true } }, nil, nil, false).poleLured, true)
    client.weaponEnchant = function() return nil end
    t.eq(KA().Read(client, { on = { fishing = true } }, nil, nil, false).poleLured, nil, "not read")
end

tests["key actions: Fishing not known: no cast is offered"] = function(t)
    if not ready(t) then return end
    t.eq(KA().Pick(fishing({ pole = true, known = {} }), nil), nil)
end

tests["key actions: no pole in the bags and none worn: nothing"] = function(t)
    if not ready(t) then return end
    t.eq(KA().Pick(fishing({ poleBag = nil, bag = {} }), nil), nil)
end

tests["key actions: fishing row off: no pole, no cast"] = function(t)
    if not ready(t) then return end
    local s = fishing()
    s.on.fishing = false
    t.eq(KA().Pick(s, nil), nil)
end

tests["key actions: the pole worn and an enemy targeted: weapons back first, over any suggestion"] = function(t)
    if not ready(t) then return end
    local s = fishing({ pole = true, enemy = true, bag = { [MAIN] = true, [OFF] = true },
        worn = { main = POLE, off = false } })
    local got = KA().Pick(s, { spell = "Judgement", step = "engage" })
    t.eq(field(got, "itemId"), MAIN, "the main hand weapon")
    t.eq(stepOf(got), "weaponsBack")
end

tests["key actions: the main hand back, the off hand next"] = function(t)
    if not ready(t) then return end
    local s = fishing({ pole = false, bag = { [OFF] = true }, worn = { main = MAIN, off = false },
        weapons = { main = MAIN, off = OFF, pending = true } })
    s.on.fishing = false
    t.eq(field(KA().Pick(s, nil), "itemId"), OFF)
end

tests["key actions: fishing switched off with the pole on: weapons back only after the key put the pole on"] = function(t)
    if not ready(t) then return end
    local s = fishing({ pole = true, bag = { [MAIN] = true }, worn = { main = POLE, off = false },
        weapons = { main = MAIN, pending = true } })
    s.on.fishing = false
    t.eq(field(KA().Pick(s, nil), "itemId"), MAIN, "the key's own swap")
    s.weapons = { main = MAIN }
    t.eq(KA().Pick(s, nil), nil, "a pole you put on yourself is left alone")
end

tests["key actions: a weapon not in the bags is not offered"] = function(t)
    if not ready(t) then return end
    local s = fishing({ pole = true, enemy = true, bag = {}, worn = { main = POLE, off = false } })
    t.eq(KA().Pick(s, nil), nil)
end

-- N2 ---------------------------------------------------------------------

local function corpse(row, over)
    local s = base({ corpse = row, professions = { Skinning = true, Herbalism = true },
        known = { Skinning = true, ["Herb Gathering"] = true } })
    for k, v in pairs(over or {}) do s[k] = v end
    return s
end

tests["key actions: a corpse with loot on it is shown (looting is the corpse click), not put on the key"] = function(t)
    if not ready(t) then return end
    local got = KA().Pick(corpse({ exists = true, dead = true, player = false, lootable = true, needs = "Skinning" }), nil)
    t.eq(field(got, "look"), true)
    t.eq(stepOf(got), "loot")
end

tests["key actions: a looted skinnable corpse: the key skins it, on the target"] = function(t)
    if not ready(t) then return end
    local got = KA().Pick(corpse({ exists = true, dead = true, player = false, lootable = false, needs = "Skinning" }), nil)
    t.eq(field(got, "spell"), "Skinning")
    t.eq(field(got, "unit"), "target")
    t.eq(stepOf(got), "corpse")
end

tests["key actions: a corpse that needs Herbalism: Herb Gathering"] = function(t)
    if not ready(t) then return end
    local got = KA().Pick(corpse({ exists = true, dead = true, player = false, lootable = false, needs = "Herbalism" }), nil)
    t.eq(field(got, "spell"), "Herb Gathering")
end

tests["key actions: a profession you lack, a player's corpse, or a live target: nothing"] = function(t)
    if not ready(t) then return end
    t.eq(KA().Pick(corpse({ exists = true, dead = true, player = false, lootable = false, needs = "Mining" }), nil), nil)
    t.eq(KA().Pick(corpse({ exists = true, dead = true, player = true, lootable = false, needs = "Skinning" }), nil), nil)
    t.eq(KA().Pick(corpse({ exists = true, dead = false, player = false, lootable = false, needs = "Skinning" }), nil), nil)
end

-- N20 --------------------------------------------------------------------

local function near(kind)
    return { { map = 1411, x = 0.501, y = 0.5, kind = kind } }
end

local function station(over)
    local s = base({ known = { Smelting = true, Blacksmithing = true, Cooking = true },
        professions = { Mining = true, Blacksmithing = true, Cooking = true } })
    for k, v in pairs(over or {}) do s[k] = v end
    return s
end

tests["key actions: by a forge with ore, one press opens Smelting"] = function(t)
    if not ready(t) then return end
    local got = KA().Pick(station({ stations = near("forge"), hasOre = true }), nil)
    t.eq(field(got, "spell"), "Smelting")
    t.eq(stepOf(got), "station")
end

tests["key actions: by a forge with no ore, or an anvil: Blacksmithing; by a fire: Cooking"] = function(t)
    if not ready(t) then return end
    t.eq(field(KA().Pick(station({ stations = near("forge"), hasOre = false }), nil), "spell"), "Blacksmithing")
    t.eq(field(KA().Pick(station({ stations = near("anvil") }), nil), "spell"), "Blacksmithing")
    t.eq(field(KA().Pick(station({ stations = near("fire") }), nil), "spell"), "Cooking")
end

tests["key actions: far from any station, on another map, or the window already open: nothing"] = function(t)
    if not ready(t) then return end
    t.eq(KA().Pick(station({ stations = { { map = 1411, x = 0.6, y = 0.5, kind = "forge" } }, hasOre = true }), nil), nil)
    t.eq(KA().Pick(station({ stations = { { map = 1412, x = 0.5, y = 0.5, kind = "forge" } }, hasOre = true }), nil), nil)
    t.eq(KA().Pick(station({ stations = near("forge"), hasOre = true, window = "Smelting" }), nil), nil,
        "open: making the count is the craft bar's click")
end

tests["key actions: a station is learned once, near ones are not added twice, and the list is capped"] = function(t)
    if not ready(t) then return end
    local list = {}
    t.eq(KA().Learn(list, { map = 1411, x = 0.5, y = 0.5 }, "forge"), true)
    t.eq(KA().Learn(list, { map = 1411, x = 0.5005, y = 0.5 }, "forge"), false, "the same forge")
    t.eq(KA().Learn(list, { map = 1411, x = 0.5005, y = 0.5 }, "anvil"), true, "an anvil beside it")
    t.eq(KA().Learn(list, nil, "forge"), false, "no position")
    t.eq(KA().Learn(list, { map = 1411, x = 0.2, y = 0.2 }, nil), false, "no kind")
    t.eq(#list, 2)
    for i = 1, KA().STATIONS_MAX + 5 do KA().Learn(list, { map = 2000 + i, x = 0.5, y = 0.5 }, "fire") end
    t.eq(#list, KA().STATIONS_MAX, "capped; the oldest go first")
    t.eq(list[#list].map, 2000 + KA().STATIONS_MAX + 5)
end

-- N20, the trainer guess: until a station is learned, a profession trainer
-- you have met stands for the station they work by (Flow's craft:station,
-- Modules/Rotation/Actions.lua :480-499).

local function smithNpc(x, over)
    local e = { map = 1411, x = x, y = 0.5, roles = { trainer = true }, trains = { Blacksmithing = true } }
    for k, v in pairs(over or {}) do e[k] = v end
    return e
end

tests["key actions: trainer spots: a blacksmith trainer stands for an anvil and a forge, a cooking trainer for a fire"] = function(t)
    if not ready(t) then return end
    local npcs = {
        Smith = smithNpc(0.5),
        Cook = { map = 1411, x = 0.6, y = 0.6, roles = { trainer = true }, trains = { Cooking = true } },
        Miner = { map = 1411, x = 0.7, y = 0.7, roles = { trainer = true }, trains = { Mining = true } },
        NotTrainer = { map = 1411, x = 0.8, y = 0.8, trains = { Blacksmithing = true } },
    }
    local spots = KA().TrainerSpots(npcs, "Alliance")
    local kinds = {}
    for _, s in ipairs(spots) do kinds[s.kind] = (kinds[s.kind] or 0) + 1 end
    t.eq(#spots, 3, "anvil, forge and fire; the mining trainer and the non-trainer give none")
    t.eq(kinds.anvil, 1)
    t.eq(kinds.forge, 1)
    t.eq(kinds.fire, 1)
    t.eq(spots[1].map, 1411)
    local horde = { Smith = smithNpc(0.5, { factions = { Horde = true } }) }
    t.eq(#KA().TrainerSpots(horde, "Alliance"), 0, "the other faction's trainer is not your guess")
    t.eq(#KA().TrainerSpots(horde, "Horde"), 2)
    t.eq(#KA().TrainerSpots(horde, nil), 2, "faction not known: the guess stands")
    t.eq(#KA().TrainerSpots(nil, "Alliance"), 0)
end

tests["key actions: by a blacksmith trainer, nothing learned yet: ore opens Smelting, no ore opens Blacksmithing; by a cooking trainer: Cooking"] = function(t)
    if not ready(t) then return end
    local smithSpots = KA().TrainerSpots({ Smith = smithNpc(0.506) }, "Alliance")
    local got = KA().Pick(station({ trainers = smithSpots, hasOre = true }), nil)
    t.eq(field(got, "spell"), "Smelting")
    t.eq(stepOf(got), "station")
    t.eq(field(KA().Pick(station({ trainers = smithSpots, hasOre = false }), nil), "spell"), "Blacksmithing")
    local cookSpots = KA().TrainerSpots({
        Cook = { map = 1411, x = 0.506, y = 0.5, roles = { trainer = true }, trains = { Cooking = true } },
    }, "Alliance")
    t.eq(field(KA().Pick(station({ trainers = cookSpots }), nil), "spell"), "Cooking")
end

tests["key actions: too far from a trainer for the guess: nothing"] = function(t)
    if not ready(t) then return end
    local spots = KA().TrainerSpots({ Smith = smithNpc(0.53) }, "Alliance")
    t.eq(KA().Pick(station({ trainers = spots, hasOre = true }), nil), nil)
end

tests["key actions: a learned station close enough to know the ground: the trainer guess for that kind stands down"] = function(t)
    if not ready(t) then return end
    local cookSpots = KA().TrainerSpots({
        Cook = { map = 1411, x = 0.506, y = 0.5, roles = { trainer = true }, trains = { Cooking = true } },
    }, "Alliance")
    local learnedFire = { { map = 1411, x = 0.515, y = 0.5, kind = "fire" } }
    t.eq(KA().Pick(station({ stations = learnedFire, trainers = cookSpots }), nil), nil,
        "a real fire is known near: the cooking trainer no longer stands for one")
    local smithSpots = KA().TrainerSpots({ Smith = smithNpc(0.506) }, "Alliance")
    local learnedForge = { { map = 1411, x = 0.515, y = 0.5, kind = "forge" } }
    local smeltOnly = station({ known = { Smelting = true }, stations = learnedForge, trainers = smithSpots, hasOre = true })
    t.eq(KA().Pick(smeltOnly, nil), nil, "a real forge is known near: no Smelting from the guess")
end

tests["key actions: the read turns met trainers into the guess: by one with ore, Smelting; far away, nothing"] = function(t)
    if not ready(t) then return end
    local pos = { map = 1411, x = 0.5, y = 0.5 }
    local client = {
        inCombat = function() return false end,
        position = function() return pos end,
        faction = function() return "Alliance" end,
        spellId = function(name)
            if name == "Smelting" or name == "Blacksmithing" or name == "Cooking" then return 1 end
            return nil
        end,
        spell = function() return { known = true } end,
        itemCount = function(id) if id == 2770 then return 3 end return 0 end,
        bagItems = function() return {} end,
        professions = function() return {} end,
    }
    local input = { on = { station = true }, stations = {}, npcs = { Smith = smithNpc(0.506) } }
    local got = KA().Pick(KA().Read(client, input, nil, nil, false), nil)
    t.eq(field(got, "spell"), "Smelting")
    pos = { map = 1411, x = 0.8, y = 0.8 }
    t.eq(KA().Pick(KA().Read(client, input, nil, nil, false), nil), nil, "far from the trainer")
end

tests["key actions: a station's kind from the tool's name"] = function(t)
    if not ready(t) then return end
    t.eq(KA().StationKind("Anvil"), "anvil")
    t.eq(KA().StationKind("Blacksmith Forge"), "forge")
    t.eq(KA().StationKind("Cooking Fire"), "fire")
    t.eq(KA().StationKind("Moonwell"), nil)
    t.eq(KA().StationKind(nil), nil)
end

-- N5 ---------------------------------------------------------------------

tests["key actions: a better item in the bags: the key equips it"] = function(t)
    if not ready(t) then return end
    local got = KA().Pick(base({ upgrade = { itemId = BETTER, text = "Upgrade for your head piece (+5, dps)", sure = true } }), nil)
    t.eq(field(got, "itemId"), BETTER)
    t.eq(stepOf(got), "upgrade")
end

-- §447 F1: buffs first; the key equips only a sure upgrade -----------------

tests["key actions F1: a class buff is never replaced by gear, even on a weak step"] = function(t)
    if not ready(t) then return end
    local s = base({ upgrade = { itemId = BETTER, text = "x", sure = true } })
    t.eq(KA().Pick(s, { spell = "Righteous Fury", kind = "buff", unit = "player" }), nil, "the buff stays")
    t.eq(KA().Pick(s, { spell = "Blessing of Might", kind = "buff", step = "group" }), nil, "a group buff stays")
end

tests["key actions F1: an upgrade that is not sure is advice only, never on the key"] = function(t)
    if not ready(t) then return end
    local got = KA().Pick(base({ upgrade = { itemId = BETTER, text = "Upgrade for your head piece (+1, dps)", sure = false } }), nil)
    t.eq(field(got, "look"), true, "look only")
    t.eq(field(got, "itemId"), nil, "nothing for the key to equip")
    t.eq(stepOf(got), "upgradeAdvice")
    t.ok(type(field(got, "reason")) == "string" and field(got, "reason"):find("Upgrade for your head piece", 1, true) ~= nil, "the verdict text is kept")
end

tests["key actions F1: advice does not replace a weak step"] = function(t)
    if not ready(t) then return end
    local s = base({ upgrade = { itemId = BETTER, text = "x", sure = false } })
    t.eq(KA().Pick(s, { spell = "Find Minerals", step = "track" }), nil)
end

tests["key actions F1: Sure needs a role, the game's yes, an upgrade and a clear gain"] = function(t)
    if not ready(t) then return end
    local function d(over)
        local x = { result = { verdict = "upgrade", delta = 5, against = 20 }, use = { can = true, source = "client" } }
        for k, v in pairs(over or {}) do x[k] = v end
        return x
    end
    t.eq(KA().Sure(d(), true), true, "25% better, usable, role set")
    t.eq(KA().Sure(d(), false), false, "no role chosen")
    t.eq(KA().Sure(d({ use = { can = true } }), true), false, "usable only by the pack's first guess")
    t.eq(KA().Sure(d({ use = { can = nil, source = "client" } }), true), false, "not read")
    t.eq(KA().Sure(d({ result = { verdict = "upgrade", delta = 1, against = 20 } }), true), false, "5%: not clear")
    t.eq(KA().Sure(d({ result = { verdict = "upgrade", delta = 3, against = 0 } }), true), true, "an empty slot")
    t.eq(KA().Sure(d({ result = { verdict = "same", delta = 0, against = 20 } }), true), false, "not an upgrade")
    t.eq(KA().Sure(nil, true), false)
end

-- The key's rules --------------------------------------------------------

tests["key actions: in a fight, in lockdown, or not known: nothing"] = function(t)
    if not ready(t) then return end
    local s = base({ upgrade = { itemId = BETTER, text = "x", sure = true } })
    s.inCombat = true
    t.eq(KA().Pick(s, nil), nil, "in a fight")
    s.inCombat, s.lockdown = false, true
    t.eq(KA().Pick(s, nil), nil, "lockdown")
    s.lockdown, s.inCombat = false, nil
    t.eq(KA().Pick(s, nil), nil, "not known")
end

tests["key actions: only a weak suggestion is replaced (food, tracking, group, or nothing)"] = function(t)
    if not ready(t) then return end
    local s = base({ upgrade = { itemId = BETTER, text = "x", sure = true } })
    t.eq(KA().Pick(s, { spell = "Blessing of Might", step = "list" }), nil, "the pack's own step stays")
    t.eq(field(KA().Pick(s, { spell = "Find Minerals", step = "track" }), "itemId"), BETTER, "tracking is replaced")
end

tests["key actions: each row off: that action is not offered"] = function(t)
    if not ready(t) then return end
    local s = base({ upgrade = { itemId = BETTER, text = "x", sure = true } })
    s.on.upgrade = false
    t.eq(KA().Pick(s, nil), nil)
    s = corpse({ exists = true, dead = true, player = false, lootable = false, needs = "Skinning" })
    s.on.corpse = false
    t.eq(KA().Pick(s, nil), nil)
    s = station({ stations = near("forge"), hasOre = true })
    s.on.station = false
    t.eq(KA().Pick(s, nil), nil)
end

tests["key actions: the key controls' fishing hook gives the fishing step"] = function(t)
    if not ready(t) then return end
    t.eq(field(ns.KeyControls.Fishing(fishing()), "itemId"), POLE)
end

-- The "Learn: <recipe>" key action (the original Flow's bag:learn,
-- Modules/Rotation/Actions.lua Learnables): a recipe in the bags you
-- have not learned goes on the key; with the bags nearly full it is
-- urgent. Detection is the ProfLearn one (UI/ProfLearn.lua): the name's
-- prefix and the recipe book.
local RECIPE, PATTERN, KNOWN_RECIPE = 7001, 7002, 7003
local NAMES = {
    [RECIPE] = "Recipe: Elixir of Minor Agility",
    [PATTERN] = "Pattern: Nightscape Tunic",
    [KNOWN_RECIPE] = "Recipe: Minor Healing Potion",
    [BETTER] = "Shiny Sword",
}
local function nameOf(id) return NAMES[id] end

tests["key actions: learnables are the unlearned recipes in the bags, first by id"] = function(t)
    if not ready(t) then return end
    local book = { ["Minor Healing Potion"] = true }
    local got = KA().Learnables({ PATTERN, KNOWN_RECIPE, BETTER, RECIPE }, nameOf, book)
    t.eq(#got, 2)
    t.eq(got[1], { id = RECIPE, name = "Recipe: Elixir of Minor Agility", recipe = "Elixir of Minor Agility" })
    t.eq(got[2].recipe, "Nightscape Tunic")
    t.eq(KA().Learnables({ KNOWN_RECIPE }, nameOf, book), {}, "already in the book: none")
    t.eq(KA().Learnables({ BETTER }, nameOf, nil), {}, "no recipe name: none")
    t.eq(KA().Learnables(nil, nameOf, nil), {})
end

tests["key actions: the learn step says Learn, and Bags full when the bags nearly are"] = function(t)
    if not ready(t) then return end
    local s = base({ learn = { id = RECIPE, name = NAMES[RECIPE], recipe = "Elixir of Minor Agility" } })
    local got = KA().Pick(s, nil)
    t.eq(field(got, "itemId"), RECIPE)
    t.eq(stepOf(got), "learn")
    t.eq(field(got, "reason"), "Learn: Elixir of Minor Agility")
    s.bagsFull = true
    t.eq(field(KA().Pick(s, nil), "reason"), "Bags full: learn Elixir of Minor Agility")
    t.eq(KA().Pick(base(), nil), nil, "nothing to learn: nothing")
end

tests["key actions: read finds the learnable and the bags' room"] = function(t)
    if not ready(t) then return end
    local client = {
        inCombat = function() return false end,
        bagItems = function() return { { item = PATTERN, count = 1 }, { item = RECIPE, count = 1 } } end,
        itemInfo = function(id) return { name = NAMES[id] } end,
        bags = function() return { { bag = 0, free = 0, total = 16 }, { bag = 1, free = 1, total = 16 } } end,
    }
    local s = KA().Read(client, { on = {}, book = {} }, nil, nil, false)
    t.eq(s.learn, { id = RECIPE, name = NAMES[RECIPE], recipe = "Elixir of Minor Agility" }, "the first by id")
    t.eq(s.bagsFull, true, "one free slot in all: full")
    client.bags = function() return { { bag = 0, free = 5, total = 16 } } end
    t.eq(KA().Read(client, { on = {}, book = {} }, nil, nil, false).bagsFull, false)
    local s2 = KA().Read(client, { on = {}, book = { ["Elixir of Minor Agility"] = true, ["Nightscape Tunic"] = true } }, nil, nil, false)
    t.eq(s2.learn, nil, "both in the book: nothing to learn")
end

-- The teleport / hearthstone key (the original Flow's travel:go,
-- Modules/Nav/TravelIcon.lua): the travel module's action for the
-- arrow's current step goes on the key under the actions.travel
-- setting, out of a fight with no enemy targeted.
tests["key actions: the travel step casts the teleport, or uses the stone"] = function(t)
    if not ready(t) then return end
    local spell = base({ travel = { kind = "spell", spell = "Teleport: Stormwind", text = "Teleport to Stormwind" }, travelOn = true })
    local got = KA().Pick(spell, nil)
    t.eq(field(got, "spell"), "Teleport: Stormwind")
    t.eq(field(got, "unit"), "player")
    t.eq(stepOf(got), "travel")
    t.eq(field(got, "reason"), "Teleport to Stormwind")
    local stone = base({ travel = { kind = "hearth", text = "Hearth to Crossroads" }, travelOn = true, stones = 1 })
    t.eq(field(KA().Pick(stone, nil), "itemId"), 6948, "the hearthstone")
    stone.stones = 0
    t.eq(KA().Pick(stone, nil), nil, "no stone in the bags: nothing")
    stone.stones = nil
    t.eq(KA().Pick(stone, nil), nil, "the stone's count not read: nothing")
end

tests["key actions: the travel step stands down when off, or an enemy is targeted"] = function(t)
    if not ready(t) then return end
    local act = { kind = "spell", spell = "Teleport: Stormwind", text = "Teleport to Stormwind" }
    t.eq(KA().Pick(base({ travel = act, travelOn = false }), nil), nil, "the setting off")
    t.eq(KA().Pick(base({ travel = act, travelOn = true, enemy = true }), nil), nil, "an enemy targeted")
    t.eq(KA().Pick(base({ travelOn = true }), nil), nil, "no travel action on this step")
    local got = KA().Pick(base({ travel = act }), nil)
    t.eq(field(got, "spell"), "Teleport: Stormwind", "the setting unread counts as on, as the original")
end

tests["key actions: read carries the travel action and counts the stones"] = function(t)
    if not ready(t) then return end
    local client = {
        inCombat = function() return false end,
        itemCount = function(id) if id == 6948 then return 2 end return 0 end,
    }
    local input = { on = {}, travel = { kind = "hearth", text = "Hearth to Crossroads" }, travelOn = true }
    local s = KA().Read(client, input, nil, nil, false)
    t.eq(s.travel, { kind = "hearth", text = "Hearth to Crossroads" })
    t.eq(s.stones, 2)
    t.eq(s.travelOn, true)
    local s2 = KA().Read(client, { on = {}, travelOn = false }, nil, nil, false)
    t.eq(s2.travelOn, false)
    t.eq(s2.stones, nil, "no hearth action: the stone is not counted")
end

tests["key actions: input reads the recipe book without writing one"] = function(t)
    if not ready(t) then return end
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local api = KA().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    local settings = { get = function() return nil end }
    local input = api.input(settings)
    t.ok(type(input) == "table", "input given")
    t.eq(input.book, nil, "no book read yet: nil")
    t.eq(k.store:get("char", "learned.facts.recipeBook"), nil,
        "and none was written by the asking (the book's nil means no window read yet)")
end

return tests
