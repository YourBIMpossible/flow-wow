local _, ns = ...
-- Fault 10 restoration, slice 1 (the face goes on the button), over the
-- whole add-on on the fake client:
--   * The Flow button's face carries the suggestion: the word under the
--     button is the held spell's name (the original writes the spell's
--     name under the face), and back to "Flow" when it holds nothing.
--     The edge, sweep and seconds are a client surface the fake does not
--     have yet (named in the slice's READY); the module asks for them
--     only through guarded calls, so nothing here errors without them —
--     pinned by this file running green on the plain fake.
--   * The rotation icon is retired as a placed window: no icon frame is
--     made for it, and its handle answers nil. Its pure readings stay
--     (the queue and others use them).
-- The Shaman boot is Tests/E2E/FlowButtonFight.lua's, where the button
-- is known to hold the fight spell once an enemy is targeted; the
-- Priest boot is Tests/E2E/FlowButton.lua's shape without its
-- self-button opt-in, so at defaults the missing buff stands on the
-- Flow button (slice 2). Offline only: not tested in game.
local tests = {}

local D = ns.RotationDriver
local FLOW = ns.id.framePrefix .. "FlowButton"
local ICON = ns.id.framePrefix .. "RotationIcon"
local ENEMY = { exists = true, hostile = true, dead = false }

local SHAMAN = {
    ["Lightning Shield"] = 324, ["Lightning Bolt"] = 403, ["Flame Shock"] = 8050,
    ["Stormstrike"] = 17364, ["Attack"] = 6603,
}
local PRIEST = {
    ["Flash Heal"] = 2061, ["Lesser Heal"] = 2050, ["Renew"] = 139, ["Dispel Magic"] = 527,
    ["Power Word: Fortitude"] = 1243, ["Inner Fire"] = 588, ["Smite"] = 585,
}

local function boot(c)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    addon.settings:set(D.SETTING, true)
    c.advance(3, 5)
    return addon
end

local function startShaman()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setClass("SHAMAN"); c.setFaction("Alliance"); c.setLevel(40)
    c.setDead(false); c.setMounted(false); c.setOnTaxi(false); c.setFishingPole(false)
    c.setCombat(false); c.setLowHealth(false); c.setStealthed(false)
    c.setScreen(1000, 768)
    c.setPlayerBuffs({ ["Lightning Shield"] = 600 })
    for name, id in pairs(SHAMAN) do
        c.setSpellId(name, id)
        c.setSpell(id, { known = true, usable = true })
        c.setSpellCooldown(id, false)
        c.setSpellTexture(id, "tex:" .. name)
        c.setInRange(id, true)
    end
    c.setCurrentSpell(SHAMAN["Attack"], false)
    c.setTarget({ exists = false })
    local addon = boot(c)
    return c, addon
end

local function startPriest()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setClass("PRIEST"); c.setFaction("Alliance"); c.setLevel(20)
    c.setDead(false); c.setCombat(false)
    c.setScreen(1000, 768)
    c.setPlayerBuffs({})
    c.setTarget({ exists = false })
    for name, id in pairs(PRIEST) do
        c.setSpellId(name, id)
        c.setSpell(id, { known = true, usable = true })
        c.setSpellCooldown(id, false)
        c.setSpellTexture(id, "tex:" .. name)
        c.setInRange(id, true)
    end
    boot(c)
    return c
end

local function held(c)
    for _, h in ipairs(c.clickRows or {}) do
        if h.spec and h.spec.name == FLOW then
            local a = h.slots[1].attrs
            return a.spell or a.item
        end
    end
    return nil
end

local function word(c)
    if type(c.buttonFaces) ~= "table" or type(c.buttonFaces[FLOW .. "1"]) ~= "table" then return nil end
    return c.buttonFaces[FLOW .. "1"].word
end

local function iconMade(c)
    for _, h in ipairs(c.icons or {}) do
        if h.spec and h.spec.name == ICON then return true end
    end
    return false
end

tests["face on the button: the word under the Flow button is the held spell's name"] = function(t)
    local c, addon = startShaman()
    c.setTarget(ENEMY)
    c.setTargetName("Training Dummy")
    c.advance(3, 5)
    local spell = held(c)
    t.eq(spell, "Stormstrike", "the button holds the fight spell for the enemy (FlowButtonFight's known ground)")
    if type(spell) ~= "string" then return end
    t.eq(word(c), spell, "the name under the face is the spell it holds, as the original writes it")
    addon.settings:set(D.SETTING, false)
    c.advance(3, 5)
    t.eq(held(c), nil, "the rotation off: the button holds nothing")
    t.eq(word(c), "Flow", "and the word under it is the button's own again")
end

tests["face on the button: at a plain boot the missing buff stands on the Flow button"] = function(t)
    -- Slice 1 wrote this boot as holding nothing, when the Buffs
    -- button still defaulted on and took the buff. Since slice 2 the
    -- Buffs button is off by default, so the priest's missing buff
    -- stands on the Flow button itself, and the word under the face
    -- is the buff's name.
    local c = startPriest()
    t.eq(held(c), "Power Word: Fortitude", "the missing buff on the Flow button (the Buffs button is off by default)")
    t.eq(word(c), "Power Word: Fortitude", "the word under the face is the held buff's name")
end

tests["the rotation icon is retired: no window is made and its handle is nil"] = function(t)
    local c = startPriest()
    t.eq(iconMade(c), false, "no rotation icon frame is made at boot")
    local icon = ns.rotationIcon
    t.ok(type(icon) == "table" and type(icon.handle) == "function", "the module is still there for its readings")
    if type(icon) == "table" and type(icon.handle) == "function" then
        t.eq(icon.handle(), nil, "and it has no window to hand out")
    end
    c.setTarget(ENEMY)
    c.advance(3, 5)
    t.eq(iconMade(c), false, "nor is one made when a suggestion stands")
end

return tests
