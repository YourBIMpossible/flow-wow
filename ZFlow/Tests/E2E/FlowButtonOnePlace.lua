local _, ns = ...
-- Fault 10 restoration, slice 6: one place, one move. The block —
-- the Flow button, its face, the deck and the docked Buffs button —
-- has one saved place: the Flow button's (flowButton.place). The
-- Buffs button's own place (selfButton.place) stops being read: it
-- stands where the dock puts it, under the Flow button, and follows
-- when the Flow button moves. It has no grip of its own; the dock
-- choice (buffButton.dock) retires with the place, since there is
-- nothing left for it to choose. On the whole add-on loaded on a
-- fake client, a priest with the Buffs button switched on. Not
-- tested in game.
local tests = {}

local FB = ns.FlowButton
local D = ns.RotationDriver
local FLOW = ns.id.framePrefix .. "FlowButton"
local SELF = ns.id.framePrefix .. "SelfButton"
local PRIEST = {
    ["Flash Heal"] = 2061, ["Lesser Heal"] = 2050, ["Renew"] = 139, ["Dispel Magic"] = 527,
    ["Power Word: Fortitude"] = 1243, ["Inner Fire"] = 588, ["Smite"] = 585,
}

local function priest(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {}); c.setSaved(ns.id.charDB, {})
    c.setClass("PRIEST"); c.setFaction("Alliance"); c.setLevel(20)
    c.setDead(false); c.setCombat(false); c.setScreen(1000, 768)
    c.setPlayerBuffs({})
    for name, id in pairs(PRIEST) do
        c.setSpellId(name, id)
        c.setSpell(id, { known = true, usable = true })
        c.setSpellCooldown(id, false)
        c.setSpellTexture(id, "tex:" .. name)
        if type(c.setInRange) == "function" then c.setInRange(id, true) end
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    addon.settings:set(D.SETTING, true)
    c.advance(3, 5)
    return c, addon
end

local function rowOf(c, name)
    for _, h in ipairs(c.clickRows or {}) do
        if h.spec and h.spec.name == name then return h end
    end
    return nil
end

-- Where the dock puts the Buffs button when the Flow button stands
-- at `point`: the module's own derivation.
local function dockedAt(point)
    local clamped = ns.Nav.ClampPoint(point, FB.SIZE, 1000, 768, FB.SIZE)
    return FB.DockPoint(clamped, FB.SIZE, FB.SIZE)
end

local ON = { settings = { buffButton = { enabled = true } } }

tests["one place: a saved place of the buff button's own is not read"] = function(t)
    local account = { settings = { buffButton = { enabled = true } },
        layout = { buffButton = { frame = { point = { "CENTER", "CENTER", 300, 200 } } } } }
    local c = priest({ account = account })
    local self = rowOf(c, SELF)
    t.ok(self ~= nil, "the Buffs button was made")
    if not self then return end
    t.eq(self.point, dockedAt(FB.DEFAULT_POINT), "it stands at the dock, not at its saved place")
end

tests["one place: the buff button follows the Flow button's drag"] = function(t)
    local c = priest({ account = ON })
    local to = { "CENTER", "CENTER", 200, 100 }
    t.eq(c.dragHandle(FLOW, to), true, "the Flow button's grip moved it")
    local flow = rowOf(c, FLOW)
    local self = rowOf(c, SELF)
    t.eq(flow.point, to, "the Flow button at the dragged place")
    t.eq(self.point, dockedAt(to), "the Buffs button followed, at the dock")
end

tests["one place: the buff button has no grip of its own"] = function(t)
    local c = priest({ account = { settings = { buffButton = { enabled = true } } } })
    -- The button keeps a move handle for the wheel (its size), but no
    -- save is attached to it since this slice: a drag on it is inert.
    c.dragHandle(SELF, { "CENTER", "CENTER", 300, 200 })
    local self = rowOf(c, SELF)
    t.eq(self.point, dockedAt(FB.DEFAULT_POINT), "a drag on the buff button moves nothing")
    local saved = c.saved(ns.id.accountDB)
    local layout = nil
    if type(saved) == "table" then layout = saved.layout end
    local buff = nil
    if type(layout) == "table" then buff = layout.buffButton end
    local frame = nil
    if type(buff) == "table" then frame = buff.frame end
    t.eq(frame, nil, "and no place of its own was saved")
end

tests["one place: the retired rows are not declared"] = function(t)
    local _, addon = priest({ account = ON })
    t.eq(addon.settings:row("selfButton.place"), nil, "selfButton.place is gone")
    t.eq(addon.settings:row("buffButton.dock"), nil, "buffButton.dock is gone: nothing left to choose")
    t.ok(addon.settings:row(FB.LAYOUT) ~= nil, "the one place remains: flowButton.place")
end

return tests
