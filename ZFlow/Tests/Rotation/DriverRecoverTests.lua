-- Fault 10 restoration, slice 7: the recovery step is offered as
-- the driver's out-of-fight pick. D.Step takes the step the
-- RecoverAdvice module offers (extra.recover: { step, item, reason })
-- as the suggestion when nothing stronger stands — an empty pick or
-- a look-only one — and never over a suggestion the key would cast.
-- The harness is Tests/Rotation/Driver.lua's stub and pack. Not
-- tested in game.
local _, ns = ...

local tests = {}
local D = ns.RotationDriver
local FB = ns.FlowButton

local WRATH, MOONFIRE = 5176, 8921

local function pack()
    return {
        spells = { Wrath = { evidence = "test" }, Moonfire = { evidence = "test" } },
        lists = { default = {
            { spell = "Moonfire", target = true, reason = "Moonfire" },
            { spell = "Wrath", target = true, reason = "Wrath" },
        } },
        keys = { none = { key = "Wrath" } },
    }
end

local function spellsOn(c, known)
    c.setSpellId("Wrath", WRATH)
    c.setSpellId("Moonfire", MOONFIRE)
    c.setSpell(WRATH, { known = known ~= false, usable = true, noPower = false })
    c.setSpell(MOONFIRE, { known = known ~= false, usable = true, noPower = false })
    c.setSpellCooldown(WRATH, false)
    c.setSpellCooldown(MOONFIRE, false)
    c.setInRange(WRATH, true)
    c.setInRange(MOONFIRE, true)
    return c
end

local function stub(target, known)
    local c = spellsOn(ns.make.fakeClient(), known)
    return {
        dead = function() return false end,
        inCombat = function() return false end,
        combatLockdown = function() return false end,
        spell = c.spell, spellId = c.spellId, spellCooldown = c.spellCooldown,
        target = function() return target end,
        stealthed = function() return nil end,
        inRange = function() return true end,
        playerBuffs = function() return nil end,
        targetDebuffs = function() return nil end,
        formName = function() return nil, false end,
        currentSpell = function() return nil end,
        pet = function() return nil end,
    }
end

local RECOVER = { step = "bandage", item = 1251, reason = "Use Linen Bandage to recover before the next fight." }
local NO_TARGET = { exists = false }
local ENEMY = { exists = true, hostile = true, dead = false }

tests["driver recover: with nothing stronger, the recovery step is the pick"] = function(t)
    -- Nothing known: the chooser has no pick of its own.
    local v = D.Step(stub(NO_TARGET, false), pack(), nil, nil, nil, nil, { recover = RECOVER })
    t.ok(type(v.suggestion) == "table", "a suggestion stands")
    if type(v.suggestion) ~= "table" then return end
    t.eq(v.suggestion.itemId, 1251, "the bandage, by its id")
    t.eq(v.suggestion.kind, "recover", "of the recovery kind")
    t.eq(FB.FlowPick(v), { item = "item:1251" }, "and the Flow button's pick holds it")
end

tests["driver recover: a standing suggestion is never replaced"] = function(t)
    local v = D.Step(stub(ENEMY), pack(), nil, nil, nil, nil, { recover = RECOVER })
    t.eq(v.suggestion and v.suggestion.spell, "Moonfire", "the rotation's spell stands")
    t.eq(v.suggestion and v.suggestion.itemId, nil, "no recovery item on it")
end

tests["driver recover: no step offered, no pick (guard)"] = function(t)
    local v = D.Step(stub(NO_TARGET, false), pack())
    t.eq(v.suggestion, nil, "nothing suggested, nothing recovered")
end

return tests
