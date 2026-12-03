local _, ns = ...
-- Fault 10 restoration, slice 2: the Buffs button takes the original's
-- form. In upstream Flow the buff button is OFF by default
-- (Display.lua:54; SettingsDefaults.lua:40 buffButton = { enabled =
-- false }); while it is off, the one Flow button's pick includes the
-- buff button's pick as well — the buffs wait on the same button. And
-- dragging the buff button no longer undocks it: upstream's moved()
-- saved only the place (FlowButton.lua:1041-1048); the dock is the
-- player's own setting. On the whole add-on loaded on a fake client.
-- Not tested in game.
local tests = {}

local FB = ns.FlowButton
local D = ns.RotationDriver
local FLOW = ns.id.framePrefix .. "FlowButton"
local SELF = ns.id.framePrefix .. "SelfButton"
local PRIEST = {
    ["Flash Heal"] = 2061, ["Lesser Heal"] = 2050, ["Renew"] = 139, ["Dispel Magic"] = 527,
    ["Power Word: Fortitude"] = 1243, ["Inner Fire"] = 588, ["Smite"] = 585,
}
local SHAMAN = {
    ["Lightning Shield"] = 324, ["Lightning Bolt"] = 403, ["Flame Shock"] = 8050,
    ["Stormstrike"] = 17364, ["Attack"] = 6603,
}
local function boot(c)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    addon.settings:set(D.SETTING, true)
    c.advance(3, 5)
    return addon
end

local function spells(c, list)
    for name, id in pairs(list) do
        c.setSpellId(name, id)
        c.setSpell(id, { known = true, usable = true })
        c.setSpellCooldown(id, false)
        c.setSpellTexture(id, "tex:" .. name)
        if type(c.setInRange) == "function" then c.setInRange(id, true) end
    end
end

-- opts: account (the saved account table), buffs (the player's buffs).
local function priest(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {}); c.setSaved(ns.id.charDB, {})
    c.setClass("PRIEST"); c.setFaction("Alliance"); c.setLevel(20)
    c.setDead(false); c.setCombat(false); c.setScreen(1000, 768)
    c.setPlayerBuffs(opts.buffs or {})
    spells(c, PRIEST)
    return c, boot(c)
end

local function rowOf(c, name)
    for _, h in ipairs(c.clickRows or {}) do
        if h.spec and h.spec.name == name then return h end
    end
    return nil
end

local function held(c, name)
    local h = rowOf(c, name)
    if not h then return nil end
    return h.slots[1].attrs.spell or h.slots[1].attrs.item
end

local function face(c, name)
    return (c.buttonFaces or {})[name .. "1"] or {}
end

tests["self off: the buff button is off by default and is not made"] = function(t)
    local c, addon = priest()
    t.eq(addon.settings:get(FB.SELF_SETTING), false, "off by default, as the original")
    t.eq(rowOf(c, SELF), nil, "no buff button is made")
    t.ok(rowOf(c, FLOW) ~= nil, "the Flow button is made")
end

tests["self off: the suggested buff stands on the Flow button"] = function(t)
    local c = priest()
    t.eq(held(c, FLOW), "Power Word: Fortitude", "the missing buff, on the one button")
    t.eq(face(c, FLOW).word, "Power Word: Fortitude", "and the word under the button names it")
    t.eq(rowOf(c, SELF), nil, "still no buff button")
end

tests["self off: the Well Fed food stands on the Flow button"] = function(t)
    -- The food is a routed pick (kind food): with the buff button off it
    -- must land on the one button, not vanish with the button it routed
    -- to. (The buff button's own pick — a buff item from the bags —
    -- fills the Flow button the same way when its own pick is empty;
    -- in these harnesses every pack's key chain fills that pick at
    -- idle, so that case is not separately pinned here.) A paladin:
    -- the priest pack has no food step. Setup as Tests/E2E/
    -- BuffFoodPaladin.lua: buffs up, no target, food in the bags.
    local STEW = 9005
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("PALADIN"); c.setFaction("Alliance"); c.setLevel(10)
    c.setDead(false); c.setMounted(false); c.setOnTaxi(false); c.setFishingPole(false)
    c.setCombat(false); c.setScreen(1000, 768)
    local IDS = {
        ["Devotion Aura"] = 465, ["Seal of Righteousness"] = 21084, ["Blessing of Might"] = 19740,
        ["Attack"] = 6603, ["Judgement"] = 20271,
    }
    for name, id in pairs(IDS) do
        c.setSpellId(name, id)
        c.setSpell(id, { known = true, usable = true })
        c.setSpellCooldown(id, false)
        c.setSpellTexture(id, "tex:" .. name)
    end
    c.setPlayerBuffs({ ["Devotion Aura"] = true, ["Blessing of Might"] = 200, ["Seal of Righteousness"] = 25 })
    c.setBagItems({ { item = STEW, count = 2 } })
    c.setItemInfo({ [STEW] = { name = "Strength Stew", classID = 0, subclassID = 5 } })
    c.setItemLines(STEW, { "Strength Stew", "Use: If you spend at least 10 seconds eating you will become well fed and gain 10 Strength for 15 min." })
    c.setItemTexture(STEW, "tex:Strength Stew")
    boot(c)
    t.eq(held(c, FLOW), "item:" .. STEW, "the food the buff button would have held")
    t.eq(rowOf(c, SELF), nil, "and no buff button was made for it")
end

tests["self off: a fight spell still comes before a buff"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("SHAMAN"); c.setFaction("Alliance"); c.setLevel(40)
    c.setDead(false); c.setMounted(false); c.setOnTaxi(false); c.setFishingPole(false)
    c.setCombat(false); c.setLowHealth(false); c.setStealthed(false)
    c.setScreen(1000, 768)
    c.setPlayerBuffs({ ["Lightning Shield"] = 600 })
    spells(c, SHAMAN)
    c.setCurrentSpell(6603, false)
    c.setTarget({ exists = true, hostile = true, dead = false }); c.setTargetName("Training Dummy")
    local addon = boot(c)
    -- In the fight the shield drops: a buff is due, and the fight spell
    -- the rotation suggests still holds the button.
    c.setPlayerBuffs({})
    c.setCombat(true); c.advance(3, 5)
    local h = held(c, FLOW)
    t.ok(h ~= nil, "the button holds the fight spell: " .. tostring(h))
    t.ok(h ~= "Lightning Shield", "not the buff: the spell the rotation suggests comes first")
    t.eq(addon.settings:get(FB.SELF_SETTING), false, "the buff button is off here too")
end

tests["self on: the buff stands on the Buffs button, as before"] = function(t)
    local c, addon = priest({ account = { settings = { buffButton = { enabled = true } } } })
    t.eq(addon.settings:get(FB.SELF_SETTING), true, "switched on in the saved settings")
    t.eq(held(c, SELF), "Power Word: Fortitude", "the buff on its own button")
    t.eq(held(c, FLOW), nil, "and not on the Flow button")
end

tests["self on: dragging the buff button moves nothing (slice 6)"] = function(t)
    -- Slice 2 stopped the drag undocking the button; slice 6 retired
    -- its place altogether: it has no grip save, a drag is inert, and
    -- there is no dock setting left to read.
    local c, addon = priest({ account = { settings = { buffButton = { enabled = true, dock = true } } } })
    c.dragHandle(SELF, { "CENTER", "CENTER", 300, 200 })
    local self = rowOf(c, SELF)
    t.ok(self ~= nil, "the Buffs button was made")
    if not self then return end
    local p = FB.DEFAULT_POINT
    t.eq(self.point, { p[1], p[2], p[3], p[4] - 26 - FB.DOCK_GAP - 26 }, "still at the dock under the Flow button")
    t.eq(addon.settings:row("buffButton.dock"), nil, "the dock choice retired with the place")
end

return tests
