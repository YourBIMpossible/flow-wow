local _, ns = ...

-- Tests for C-48 (ZFlow/Rotation/BarAdvice.lua, lead section 1038): a
-- rotation spell you know that is not on your bars gets one advisor line;
-- placing it takes the line away. Bars not known say nothing. Nothing is
-- placed for the player.

local tests = {}

local PACK = { lists = {
    default = { { spell = "Frostbolt" }, { spell = "Fire Blast" }, { spell = "Unlearned" } },
    aoe = { { spell = "Arcane Explosion" }, { spell = "Frostbolt" } },
} }

local function known(c)
    c.setSpellId("Frostbolt", 1); c.setSpell(1, { known = true })
    c.setSpellId("Fire Blast", 2); c.setSpell(2, { known = true })
    c.setSpellId("Arcane Explosion", 3); c.setSpell(3, { known = true })
    c.setSpellId("Unlearned", 4); c.setSpell(4, { known = false })
end

local function start(bars)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setKitFails(math.huge)
    c.setClass("MAGE")
    known(c)
    c.setActionSpells(bars)
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local advisor = ns.Advisor.Declare(k)
    ns.BarAdvice.Declare(k, { MAGE = PACK })
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    local function texts()
        local out = {}
        for _, p in ipairs(advisor.List()) do
            if p.id:sub(1, #ns.BarAdvice.PREFIX) == ns.BarAdvice.PREFIX then out[p.id] = p.text end
        end
        return out
    end
    return c, texts
end

tests["bar advice: known rotation spells not on the bars, once each"] = function(t)
    local c = ns.make.fakeClient()
    known(c)
    c.setActionSpells({ ["Fire Blast"] = 3 })
    t.eq(ns.BarAdvice.Missing(c, PACK), { "Arcane Explosion", "Frostbolt" })
    c.setActionSpells(nil)
    t.eq(ns.BarAdvice.Missing(c, PACK), nil, "bars not known: nil")
    c.setActionSpells({})
    t.eq(ns.BarAdvice.Missing(c, nil), {}, "no pack: none")
end

tests["bar advice: the words are ours"] = function(t)
    t.eq(ns.BarAdvice.Text({ "Frostbolt" }), "Frostbolt is not on your bars yet; place it to have it suggested.")
    t.eq(ns.BarAdvice.Text({ "Arcane Explosion", "Frostbolt" }),
        "Not on your bars yet: Arcane Explosion, Frostbolt. Place them to have them suggested.")
end

-- F5 (lead section 1163): one card that lists every missing spell, not
-- one card each.
tests["bar advice: one card lists the missing spells, shrinks once placed"] = function(t)
    local c, texts = start({ ["Fire Blast"] = 3 })
    local BA = ns.BarAdvice
    t.eq(texts(), { [BA.ID] = BA.Text({ "Arcane Explosion", "Frostbolt" }) })
    c.setActionSpells({ ["Fire Blast"] = 3, Frostbolt = 1 })
    c.fire("ACTIONBAR_SLOT_CHANGED", 1)
    t.eq(texts(), { [BA.ID] = BA.Text({ "Arcane Explosion" }) })
end

tests["bar advice: bars not known say nothing"] = function(t)
    local c, texts = start(nil)
    t.eq(texts(), {})
    c.fire("SPELLS_CHANGED")
    t.eq(texts(), {})
end

-- Twin's nits on b7ea59fd.
tests["bar advice: unknown spell, or no spell id, gives no line"] = function(t)
    local c = ns.make.fakeClient()
    known(c)
    c.setActionSpells({ Frostbolt = 1, ["Arcane Explosion"] = 2 })
    t.eq(ns.BarAdvice.Missing(c, { lists = { default = { { spell = "Unlearned" }, { spell = "No Id" } } } }), {})
end

tests["bar advice: the line comes back once the spell leaves the bars"] = function(t)
    local c, texts = start({ ["Fire Blast"] = 3, Frostbolt = 1, ["Arcane Explosion"] = 2 })
    local BA = ns.BarAdvice
    t.eq(texts(), {})
    c.setActionSpells({ ["Fire Blast"] = 3, ["Arcane Explosion"] = 2 })
    c.fire("ACTIONBAR_SLOT_CHANGED", 1)
    t.eq(texts(), { [BA.ID] = BA.Text({ "Frostbolt" }) })
end

tests["bar advice: a spell learned shows on SPELLS_CHANGED"] = function(t)
    local c, texts = start({ ["Fire Blast"] = 3, Frostbolt = 1, ["Arcane Explosion"] = 2 })
    local BA = ns.BarAdvice
    c.setSpell(4, { known = true })
    c.fire("SPELLS_CHANGED")
    t.eq(texts(), { [BA.ID] = BA.Text({ "Unlearned" }) })
end

tests["bar advice: no class says nothing"] = function(t)
    local c, texts = start({})
    c.setClass(nil)
    c.fire("SPELLS_CHANGED")
    t.eq(texts(), {}, "the old lines go when no pack is found")
end

tests["bar advice: repeated events add no second line"] = function(t)
    local c, texts = start({ ["Fire Blast"] = 3, ["Arcane Explosion"] = 2 })
    local BA = ns.BarAdvice
    for _ = 1, 3 do c.fire("ACTIONBAR_SLOT_CHANGED", 1); c.fire("SPELLS_CHANGED") end
    local n = 0
    for _ in pairs(texts()) do n = n + 1 end
    t.eq(n, 1)
    t.eq(texts(), { [BA.ID] = BA.Text({ "Frostbolt" }) })
end

return tests
