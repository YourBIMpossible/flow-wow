local _, ns = ...
-- The click-slots row, retired (fault 10 restoration, slice 4,
-- 2026-12-02): the whole add-on on a fake client, a priest. The
-- separately placed row of secure buttons this file used to drive —
-- its setting, its grip, its roster and lockdown behaviour — is
-- gone: no row is made, its settings are not declared, the alignment
-- guides do not watch it. The plan it carried now reaches the Flow
-- button's own key frame (pinned by the Flow button's tests) and
-- the deck beside the button (UI/RotationQueue.lua's tests). What
-- stands here: the standing-down pins, and that the Flow button
-- still holds the suggestion the row used to hold. Not tested in
-- game.
local tests = {}

local D = ns.RotationDriver
local G = ns.MoveGuides
local IDS = {
    ["Flash Heal"] = 2061, ["Lesser Heal"] = 2050, ["Renew"] = 139, ["Dispel Magic"] = 527,
    ["Power Word: Fortitude"] = 1243, ["Inner Fire"] = 588, ["Smite"] = 585,
}
local NAME = ns.id.framePrefix .. "ClickSlots"
local FLOW = ns.id.framePrefix .. "FlowButton"

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {})
    if opts.char then c.setSaved(ns.id.charDB, opts.char) end
    c.setClass("PRIEST"); c.setFaction("Alliance"); c.setLevel(20)
    c.setDead(false); c.setCombat(false)
    c.setScreen(1000, 600)
    c.setPlayerBuffs({})
    for name, id in pairs(IDS) do
        c.setSpellId(name, id)
        c.setSpell(id, { known = true, usable = true })
        c.setSpellCooldown(id, false)
        c.setSpellTexture(id, "tex:" .. name)
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    addon.settings:set(D.SETTING, true)
    c.advance(3, 5)
    return c, addon
end

local function rowNamed(c, name)
    for _, h in ipairs(c.clickRows or {}) do
        if h.spec and h.spec.name == name then return h end
    end
    return nil
end

tests["click slots retired: no row is made and its settings are not declared"] = function(t)
    local c, addon = start()
    t.eq(rowNamed(c, NAME), nil, "no click-slots row in the whole add-on")
    t.eq(addon.settings:row("rotation.clickSlots"), nil, "the row's setting is gone")
    t.eq(addon.settings:row("clickSlots.layout"), nil, "and its place")
    t.eq(addon.problems:count("clickSlots"), 0, "no problem from the retired module")
end

tests["click slots retired: the alignment guides do not watch it"] = function(t)
    local c = start()
    c.setFrameRect(NAME, { l = 400, r = 612, b = 100, t = 132 })
    c.advance(3, 5)
    t.eq(c.watched(NAME), false, "the guides do not watch a frame that is never made")
    local found = false
    for _, fr in ipairs(G.FRAMES) do if fr.key == "ClickSlots" then found = true end end
    t.eq(found, false, "not listed with the frames the guides know")
end

tests["click slots retired: the Flow button still holds the suggestion"] = function(t)
    local c = start()
    local h = rowNamed(c, FLOW)
    t.ok(h ~= nil, "the Flow button's row was made")
    if not h then return end
    t.eq(h.slots[1].attrs.spell, "Power Word: Fortitude", "the suggestion the click slots used to hold")
    if type(c.bindingCalls) == "function" then t.eq(c.bindingCalls(), {}, "the add-on bound nothing") end
    t.eq(#c.secureMacros(), 0, "no macro type on any button")
end

return tests
