-- FLOW-PARITY D-28: the fight type (Rotation/FightType.lua), as Flow
-- b657e6e5 Modules/Fight/FightTypes.lua :55-98 has it: boss, aoe, elite,
-- normal; first match wins. Pure Classify, then through the driver over
-- the fake client. Not tested in game.
local _, ns = ...

local D = ns.RotationDriver
local tests = {}

local WRATH, STORM, SMITE = 5176, 16914, 585

-- Everything read, nothing special: a normal fight.
local function info(over)
    local i = { target = true, bossUnit = false, rank = "normal", level = 20, inside = false, onYou = 1 }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

tests["fight type: a boss frame makes it boss"] = function(t)
    t.eq(ns.FightType.Classify(info({ bossUnit = true })), "boss")
end

tests["fight type: a world boss rank makes it boss"] = function(t)
    t.eq(ns.FightType.Classify(info({ rank = "worldboss" })), "boss")
end

tests["fight type: a skull-level elite in an instance is boss; out in the world it is elite"] = function(t)
    t.eq(ns.FightType.Classify(info({ level = -1, rank = "elite", inside = true })), "boss")
    t.eq(ns.FightType.Classify(info({ level = -1, rank = "rareelite", inside = true })), "boss")
    t.eq(ns.FightType.Classify(info({ level = -1, rank = "elite", inside = false })), "elite")
    t.eq(ns.FightType.Classify(info({ level = -1, rank = "normal", inside = true })), "normal")
end

tests["fight type: three or more on you is aoe, and a boss still wins"] = function(t)
    t.eq(ns.FightType.Classify(info({ onYou = 3 })), "aoe")
    t.eq(ns.FightType.Classify(info({ onYou = 2 })), "normal")
    t.eq(ns.FightType.Classify(info({ onYou = 5, rank = "elite" })), "aoe")
    t.eq(ns.FightType.Classify(info({ onYou = 5, bossUnit = true })), "boss")
end

tests["fight type: an elite or rare elite target is elite"] = function(t)
    t.eq(ns.FightType.Classify(info({ rank = "elite" })), "elite")
    t.eq(ns.FightType.Classify(info({ rank = "rareelite" })), "elite")
end

tests["fight type: an unread input that could change the answer gives nil"] = function(t)
    t.eq(ns.FightType.Classify(nil), nil)
    t.eq(ns.FightType.Classify({}), nil)
    t.eq(ns.FightType.Classify(info({ bossUnit = "unread" })), nil, "boss frame not read")
    t.eq(ns.FightType.Classify(info({ onYou = "unread" })), nil, "enemies on you not read")
    t.eq(ns.FightType.Classify(info({ target = "unread" })), nil, "target not read")
    t.eq(ns.FightType.Classify(info({ level = -1, rank = "elite", inside = "unread" })), nil, "skull elite, instance not read")
    t.eq(ns.FightType.Classify(info({ rank = "elite", level = "unread" })), nil, "elite, level not read")
end

tests["fight type: a sure answer stands though a later input is unread"] = function(t)
    t.eq(ns.FightType.Classify({ bossUnit = true }), "boss")
    t.eq(ns.FightType.Classify({ rank = "worldboss" }), "boss")
end

-- Driver: a pack with three lists, each suggesting its own spell.
local function pack()
    return {
        spells = { Wrath = { evidence = "test" }, Storm = { evidence = "test" }, Smite = { evidence = "test" } },
        lists = {
            default = { { spell = "Wrath", target = true, reason = "default" } },
            aoe = { { spell = "Storm", target = true, reason = "aoe" } },
            boss = { { spell = "Smite", target = true, reason = "boss" } },
        },
        keys = { none = { key = "Wrath" } },
    }
end

local function client()
    local c = ns.make.fakeClient()
    for name, id in pairs({ Wrath = WRATH, Storm = STORM, Smite = SMITE }) do
        c.setSpellId(name, id)
        c.setSpell(id, { known = true, usable = true, noPower = false })
        c.setSpellCooldown(id, false)
        c.setInRange(id, true)
    end
    c.setDead(false)
    c.setTarget({ exists = true, hostile = true, dead = false })
    return c
end

-- Everything read as an ordinary fight.
local function read(c)
    c.setBossUnit({ exists = false })
    c.setTargetRank("normal")
    c.setTargetLevel(20)
    c.setInstance({ inside = false, kind = "none" })
    c.setEnemiesNear(1, 1, 1)
    return c
end

local function spellOf(v)
    if type(v.suggestion) ~= "table" then return nil end
    return v.suggestion.spell
end

tests["fight type driver: a boss frame picks the boss list"] = function(t)
    local c = read(client())
    c.setBossUnit({ exists = true })
    local v = D.Step(c, pack())
    t.eq(v.snapshot.fightType, "boss")
    t.eq(spellOf(v), "Smite")
end

tests["fight type driver: a world boss target picks the boss list"] = function(t)
    local c = read(client())
    c.setTargetRank("worldboss")
    local v = D.Step(c, pack())
    t.eq(v.snapshot.fightType, "boss")
    t.eq(spellOf(v), "Smite")
end

tests["fight type driver: three on you picks the aoe list"] = function(t)
    local c = read(client())
    c.setEnemiesNear(3, 3, 3)
    local v = D.Step(c, pack())
    t.eq(v.snapshot.fightType, "aoe")
    t.eq(spellOf(v), "Storm")
end

tests["fight type driver: a skull-level elite in an instance is boss"] = function(t)
    local c = read(client())
    c.setTargetLevel(-1)
    c.setTargetRank("elite")
    c.setInstance({ inside = true, kind = "party" })
    local v = D.Step(c, pack())
    t.eq(v.snapshot.fightType, "boss")
    t.eq(spellOf(v), "Smite")
end

tests["fight type driver: an ordinary fight is normal and plays the default list"] = function(t)
    local v = D.Step(read(client()), pack())
    t.eq(v.snapshot.fightType, "normal")
    t.eq(spellOf(v), "Wrath")
end

tests["fight type driver: nothing read gives no fight type and the default list"] = function(t)
    local v = D.Step(client(), pack())
    t.eq(v.snapshot.fightType, nil)
    t.eq(spellOf(v), "Wrath")
end

return tests
