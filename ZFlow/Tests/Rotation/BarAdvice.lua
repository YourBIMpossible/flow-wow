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
    t.eq(ns.BarAdvice.Text("Frostbolt"), "Frostbolt is not on your bars yet; place it to have it suggested.")
end

tests["bar advice: one line per missing spell, gone once placed"] = function(t)
    local c, texts = start({ ["Fire Blast"] = 3 })
    local BA = ns.BarAdvice
    t.eq(texts(), {
        [BA.PREFIX .. "Frostbolt"] = BA.Text("Frostbolt"),
        [BA.PREFIX .. "Arcane Explosion"] = BA.Text("Arcane Explosion"),
    })
    c.setActionSpells({ ["Fire Blast"] = 3, Frostbolt = 1 })
    c.fire("ACTIONBAR_SLOT_CHANGED", 1)
    t.eq(texts(), { [BA.PREFIX .. "Arcane Explosion"] = BA.Text("Arcane Explosion") })
end

tests["bar advice: bars not known say nothing"] = function(t)
    local c, texts = start(nil)
    t.eq(texts(), {})
    c.fire("SPELLS_CHANGED")
    t.eq(texts(), {})
end

return tests
