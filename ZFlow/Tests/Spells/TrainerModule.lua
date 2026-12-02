local _, ns = ...

-- Tests for ZFlow/Spells/TrainerModule.lua (F8): the trainer prompt, the
-- kept lists, the rank-up reminders and the new-spell line, through the
-- fake client and a real kernel with the advisor.

local M = ns.TrainerModule
local A = ns.Advisor
local tests = {}

local function rows()
    return {
        { name = "Moonfire", rank = "Rank 2", state = "available", cost = 150, level = 10 },
        { name = "Wrath", rank = "Rank 3", state = "available", level = 10 },
        { name = "Thorns", rank = "Rank 1", state = "known", cost = 100, level = 6 },
        { name = "Thorns", rank = "Rank 2", state = "unavailable", cost = 900, level = 14 },
    }
end
local ALL = { available = true, unavailable = true, known = true }

local function start(level)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setLevel(level or 10)
    c.setClock(1000)
    c.setTrainer({ npc = "Bena Winterhoof", services = rows(), filter = ALL })
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local advisor = A.Declare(k)
    local api = M.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, advisor, api
end

local function prompt(advisor, id)
    for _, p in ipairs(advisor.List()) do
        if p.id == id then return p.text end
    end
    return nil
end

tests["trainer module: an open trainer says what can be learned, with cost"] = function(t)
    local k, c, advisor = start()
    t.eq(k:ModuleState(M.NAME), "started")
    c.fire("TRAINER_SHOW")
    t.eq(prompt(advisor, M.PROMPT),
        "You can learn 2 spells here: Moonfire (Rank 2), " .. ns.Prices.Coin(150) .. "; Wrath (Rank 3), "
        .. ns.TrainerList.PRICE_UNKNOWN)
    c.fire("TRAINER_CLOSED")
    t.eq(prompt(advisor, M.PROMPT), nil, "gone when the window closes")
end

tests["trainer module: the list is kept per trainer, for later"] = function(t)
    local _, c, _, api = start()
    t.eq(api.lists(), {})
    c.fire("TRAINER_SHOW")
    local lists = api.lists()
    local entry = lists[ns.TrainerList.Key("Bena Winterhoof", nil)]
    t.eq(type(entry), "table")
    t.eq(entry.npc, "Bena Winterhoof")
    t.eq(#entry.rows, 4)
    t.eq(entry.complete, true)
    t.eq(entry.seen, 1000)
end

tests["trainer module: a rank-up seen at a trainer, at your level, is a reminder"] = function(t)
    local _, c, advisor = start(14)
    c.fire("TRAINER_SHOW")
    t.eq(prompt(advisor, ns.TrainerListRankUp.PREFIX .. "Thorns"), "You can train Thorns rank 2. Go to Bena Winterhoof.")
end

tests["trainer module: below the level it needs, no reminder until you level up"] = function(t)
    local _, c, advisor = start(10)
    c.fire("TRAINER_SHOW")
    t.eq(prompt(advisor, ns.TrainerListRankUp.PREFIX .. "Thorns"), nil)
    c.setLevel(14)
    c.fire("PLAYER_LEVEL_UP", 14)
    t.ok(prompt(advisor, ns.TrainerListRankUp.PREFIX .. "Thorns") ~= nil)
end

tests["trainer module: your level not known claims no reminder"] = function(t)
    local _, c, advisor = start(14)
    c.setLevel(nil)
    c.fire("TRAINER_SHOW")
    t.eq(prompt(advisor, ns.TrainerListRankUp.PREFIX .. "Thorns"), nil)
end

tests["trainer module: a list that cannot be read keeps nothing and says nothing"] = function(t)
    local _, c, advisor, api = start()
    c.setTrainer({ npc = "Bena Winterhoof" })
    c.fire("TRAINER_SHOW")
    t.eq(prompt(advisor, M.PROMPT), nil)
    t.eq(api.lists(), {})
    c.setTrainer(nil)
    c.fire("TRAINER_SHOW")
    t.eq(api.lists(), {})
end

tests["trainer module: learning a spell prints one line"] = function(t)
    local _, c = start()
    local before = #c.printed
    c.learnSpell({ id = 8921, name = "Moonfire", rank = "Rank 2" })
    t.eq(#c.printed, before + 1)
    t.ok(c.printed[#c.printed]:find("New spell: Moonfire (Rank 2)", 1, true), c.printed[#c.printed])
end

tests["trainer module: the three settings are on by default, and off works"] = function(t)
    local k, c, advisor, api = start(14)
    for _, key in ipairs({ M.SETTING_LIST, M.SETTING_RANKUP, M.SETTING_CARD }) do
        t.eq(k.settings:get(key), true, key)
        t.eq(k.settings:set(key, false), true, key)
    end
    c.fire("TRAINER_SHOW")
    t.eq(advisor.List(), {})
    t.eq(api.lists(), {})
    local before = #c.printed
    c.learnSpell({ name = "Moonfire" })
    t.eq(#c.printed, before)
end

tests["trainer module: an error is one problem and the module goes on"] = function(t)
    local k, c, _, api = start()
    c.trainer = function() error("the read broke") end
    c.fire("TRAINER_SHOW")
    c.fire("TRAINER_SHOW")
    t.eq(api.errors(), 2)
    t.eq(k.problems:count("spells"), 1)
    t.eq(k:ModuleState(M.NAME), "started")
end

-- The bar-writing call the rank swap asks for is a CLIENT NEED (see the
-- READY for fix-rankswap): until the lead wires it, the fake client has no
-- replaceBarSpell. This model is the shape the READY names: it stands over
-- a slot table ({ [slot] = { id =, name = } }), rewrites every slot holding
-- the spell's name with a different id, records each rewrite in order, and
-- answers how many slots it rewrote. The bars the module gates on are set
-- through the fake's own setActionSpells, first slot per name, as the real
-- client's actionSpells answers.
local function barModel(c, slots)
    local calls, rewrites = {}, {}
    local map = {}
    for slot = 1, 120 do
        local row = slots[slot]
        if row and map[row.name] == nil then map[row.name] = slot end
    end
    c.setActionSpells(map)
    c.replaceBarSpell = function(name, newId)
        calls[#calls + 1] = { name = name, id = newId }
        local n = 0
        for slot = 1, 120 do
            local row = slots[slot]
            if row and row.name == name and row.id ~= newId then
                row.id = newId
                rewrites[#rewrites + 1] = { slot = slot, id = newId }
                n = n + 1
            end
        end
        return n
    end
    return calls, rewrites
end

tests["trainer module: rank swap rewrites the bar slots holding the old rank"] = function(t)
    local _, c = start()
    local slots = {
        [5] = { id = 8921, name = "Moonfire" },
        [7] = { id = 8920, name = "Moonfire" },
        [9] = { id = 8921, name = "Moonfire" },
        [12] = { id = 5176, name = "Wrath" },
    }
    local calls, rewrites = barModel(c, slots)
    c.learnSpell({ id = 8924, name = "Moonfire", rank = "Rank 3" })
    t.eq(#calls, 1)
    t.eq(calls[1].name, "Moonfire")
    t.eq(calls[1].id, 8924)
    t.eq(#rewrites, 3)
    t.eq(rewrites[1].slot, 5)
    t.eq(rewrites[2].slot, 7)
    t.eq(rewrites[3].slot, 9)
    t.eq(slots[5].id, 8924)
    t.eq(slots[7].id, 8924)
    t.eq(slots[9].id, 8924)
    t.eq(slots[12].id, 5176, "another spell's slot is untouched")
    t.ok(c.printed[#c.printed]:find("Moonfire: the new rank is on your bars now (3 slot(s)).", 1, true),
        c.printed[#c.printed])
end

tests["trainer module: rank swap leaves a slot already holding the new rank, and says nothing"] = function(t)
    local _, c = start()
    local slots = { [5] = { id = 8924, name = "Moonfire" } }
    local calls, rewrites = barModel(c, slots)
    c.learnSpell({ id = 8924, name = "Moonfire", rank = "Rank 3" })
    t.eq(#calls, 1)
    t.eq(#rewrites, 0)
    for _, line in ipairs(c.printed) do
        t.ok(not line:find("the new rank is on your bars", 1, true), line)
    end
end

tests["trainer module: rank swap is off when its setting is off"] = function(t)
    local k, c = start()
    local slots = { [5] = { id = 8921, name = "Moonfire" } }
    local calls, rewrites = barModel(c, slots)
    t.eq(k.settings:set(M.SETTING_SWAP, false), true)
    c.learnSpell({ id = 8924, name = "Moonfire", rank = "Rank 3" })
    t.eq(#calls, 0)
    t.eq(#rewrites, 0)
    t.eq(slots[5].id, 8921)
end

tests["trainer module: rank swap learned in a fight waits for the fight to end"] = function(t)
    local _, c = start()
    local slots = { [5] = { id = 8921, name = "Moonfire" }, [9] = { id = 8921, name = "Moonfire" } }
    local calls, rewrites = barModel(c, slots)
    c.setCombat(true)
    c.learnSpell({ id = 8924, name = "Moonfire", rank = "Rank 3" })
    c.learnSpell({ id = 8925, name = "Moonfire", rank = "Rank 4" })
    t.eq(#calls, 0, "nothing is asked during the fight")
    t.eq(slots[5].id, 8921)
    c.setCombat(false)
    t.eq(#calls, 1, "one ask when the fight ends, for the newest rank")
    t.eq(calls[1].id, 8925)
    t.eq(#rewrites, 2)
    t.eq(slots[5].id, 8925)
    t.eq(slots[9].id, 8925)
end

tests["trainer module: rank swap asks nothing for a spell that is not on the bars"] = function(t)
    local _, c = start()
    local slots = { [5] = { id = 5176, name = "Wrath" } }
    local calls = barModel(c, slots)
    c.learnSpell({ id = 8924, name = "Moonfire", rank = "Rank 3" })
    t.eq(#calls, 0)
end

tests["trainer module: rank swap without the bar-writing call is quiet"] = function(t)
    local _, c, _, api = start()
    c.setActionSpells({ Moonfire = 5 })
    c.learnSpell({ id = 8924, name = "Moonfire", rank = "Rank 3" })
    t.eq(api.errors(), 0)
    for _, line in ipairs(c.printed) do
        t.ok(not line:find("the new rank is on your bars", 1, true), line)
    end
    c.setCombat(true)
    c.learnSpell({ id = 8925, name = "Moonfire", rank = "Rank 4" })
    c.setCombat(false)
    t.eq(api.errors(), 0)
end

tests["trainer module: the rank swap setting is declared, on by default"] = function(t)
    local k = start()
    t.eq(M.SETTING_SWAP, "spellbar.upgradeRanks")
    t.eq(k.settings:get(M.SETTING_SWAP), true)
    local row = k.settings:row(M.SETTING_SWAP)
    t.eq(row.label, "Replace bar spells with new ranks when you train them")
    t.eq(row.scope, "account")
end

tests["trainer module: rank swap asks only for a named, numbered spell on the bars"] = function(t)
    local bars = { Moonfire = 5 }
    t.eq(M.SwapAsk({ name = "Moonfire", id = 8924 }, bars), { name = "Moonfire", id = 8924 })
    t.eq(M.SwapAsk({ name = "Wrath", id = 8924 }, bars), nil)
    t.eq(M.SwapAsk({ name = "Moonfire" }, bars), nil)
    t.eq(M.SwapAsk({ id = 8924 }, bars), nil)
    t.eq(M.SwapAsk({ name = "Moonfire", id = 8924 }, nil), nil)
    t.eq(M.SwapAsk(nil, bars), nil)
    t.eq(M.SwapLine("Moonfire", 2), "Moonfire: the new rank is on your bars now (2 slot(s)).")
    t.eq(M.SwapLine("Moonfire", 1), "Moonfire: the new rank is on your bars now (1 slot(s)).")
    t.eq(M.SwapLine("Moonfire", 0), nil)
    t.eq(M.SwapLine("Moonfire", nil), nil)
end

tests["trainer module: it trains nothing"] = function(t)
    local _, c = start(14)
    local calls = 0
    for _, name in ipairs({ "BuyTrainerService", "CastSpellByName", "CastSpell" }) do
        c[name] = function() calls = calls + 1 end
    end
    c.fire("TRAINER_SHOW")
    c.learnSpell({ name = "Moonfire" })
    t.eq(calls, 0)
end

return tests
