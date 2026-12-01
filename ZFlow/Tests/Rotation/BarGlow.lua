local _, ns = ...

-- Tests for D-06 (ZFlow/Rotation/BarGlow.lua, lead section 1156): the
-- suggested spell glows on the bar button that holds it (the client's
-- c.glowSpellButton, faked by c.glowedSpell). The glow is cleared when the
-- suggestion goes or the icon is off. Nothing is pressed or bound.
-- Not tested in game.

local D = ns.RotationDriver
local tests = {}

local function view(spell)
    return { pack = true, suggestion = { spell = spell } }
end

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setKitFails(math.huge)
    c.setSpellId("Test Strike", 11)
    c.setSpellId("Test Shout", 12)
    c.setActionSpells(opts.bars or { ["Test Strike"] = 1, ["Test Shout"] = 2 })
    local calls = 0
    local glow = c.glowSpellButton
    c.glowSpellButton = function(...)
        calls = calls + 1
        return glow(...)
    end
    local k = ns.Kernel({}, c)
    D.Declare(k, {})
    local bg = ns.BarGlow.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    k.settings:set(D.SETTING, opts.rotation ~= false)
    local w = { k = k, c = c, bg = bg }
    function w.calls() return calls end
    function w.show(spell) k.bus:emit(D.EVENT, view(spell)) end
    return w
end

tests["bar glow: the name, the colour (Flow's pulse orange), no setting row"] = function(t)
    t.eq(ns.BarGlow.NAME, "barGlow")
    t.eq(ns.BarGlow.COLOR, ns.Pulse.COLOR)
    t.eq(ns.BarGlow.SETTING, nil, "Flow has no setting of its own for the glow")
end

tests["bar glow: Spell, the spell of a view only while the icon is on"] = function(t)
    local B = ns.BarGlow
    t.eq(B.Spell(view("Test Strike"), true, false), "Test Strike")
    t.eq(B.Spell(view("Test Strike"), false, false), nil, "suggestions off")
    t.eq(B.Spell(view("Test Strike"), true, true), nil, "the icon is hidden")
    t.eq(B.Spell(nil, true, false), nil, "no view")
    t.eq(B.Spell({ pack = true }, true, false), nil, "no suggestion")
    t.eq(B.Spell(view(""), true, false), nil, "an empty name")
end

tests["bar glow: the suggested spell glows, in Flow's colour"] = function(t)
    local w = start()
    w.show("Test Strike")
    t.eq(w.c.glowedSpell(), { spell = "Test Strike", colour = ns.BarGlow.COLOR })
    t.eq(w.bg.glowing(), "Test Strike")
end

tests["bar glow: a new suggestion moves the glow; the same one asks nothing again"] = function(t)
    local w = start()
    w.show("Test Strike")
    w.show("Test Strike")
    t.eq(w.calls(), 1, "the same spell: no second call")
    w.show("Test Shout")
    t.eq(w.c.glowedSpell().spell, "Test Shout")
    t.eq(w.calls(), 2)
end

tests["bar glow: no suggestion clears the glow, once"] = function(t)
    local w = start()
    w.show("Test Strike")
    w.k.bus:emit(D.EVENT, { pack = true })
    t.eq(w.c.glowedSpell(), nil)
    t.eq(w.bg.glowing(), nil)
    local n = w.calls()
    w.k.bus:emit(D.EVENT, nil)
    t.eq(w.calls(), n, "nothing glows: nothing to clear")
end

tests["bar glow: suggestions switched off clear the glow"] = function(t)
    local w = start()
    w.show("Test Strike")
    w.k.settings:set(D.SETTING, false)
    w.show("Test Strike")
    t.eq(w.c.glowedSpell(), nil)
    t.eq(w.bg.glowing(), nil)
end

tests["bar glow: the icon hidden in a vehicle clears the glow"] = function(t)
    local w = start()
    w.show("Test Strike")
    w.c.vehicle = function() return true end
    w.show("Test Strike")
    t.eq(w.c.glowedSpell(), nil)
    w.c.vehicle = function() return false end
    w.show("Test Strike")
    t.eq(w.c.glowedSpell().spell, "Test Strike", "out of it: back")
end

tests["bar glow: the icon held for a new player's stage clears the glow"] = function(t)
    local w = start()
    w.show("Test Strike")
    w.k.revealed = function(stage) return stage ~= "icon" end
    w.show("Test Strike")
    t.eq(w.c.glowedSpell(), nil)
end

tests["bar glow: a spell on no bar is asked once, again after the bars change"] = function(t)
    local w = start({ bars = { ["Test Shout"] = 2 } })
    w.show("Test Strike")
    w.show("Test Strike")
    t.eq(w.calls(), 1, "not on a bar: not asked every tick")
    t.eq(w.bg.glowing(), nil)
    w.c.setActionSpells({ ["Test Strike"] = 1 })
    w.c.fire("ACTIONBAR_SLOT_CHANGED", 1)
    w.show("Test Strike")
    t.eq(w.calls(), 2)
    t.eq(w.c.glowedSpell().spell, "Test Strike", "placed: it glows")
end

tests["bar glow: a missed spell is asked again when the fight ends"] = function(t)
    local w = start({ bars = { ["Test Shout"] = 2 } })
    w.show("Test Strike")
    w.c.setActionSpells({ ["Test Strike"] = 1 })
    w.c.fire("PLAYER_REGEN_ENABLED")
    w.show("Test Strike")
    t.eq(w.c.glowedSpell().spell, "Test Strike")
end

tests["bar glow: a client with no glow call says one problem and runs on"] = function(t)
    local w = start()
    w.c.glowSpellButton = nil
    w.show("Test Strike")
    w.show("Test Shout")
    t.eq(w.k.problems:count(ns.BarGlow.NAME), 1)
    t.eq(w.bg.glowing(), nil)
end

tests["bar glow: a glow call that raises is caught"] = function(t)
    local w = start()
    w.c.glowSpellButton = function() error("boom") end
    w.show("Test Strike")
    t.eq(w.bg.glowing(), nil)
end

return tests
