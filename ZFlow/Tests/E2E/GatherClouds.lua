local _, ns = ...

-- FLOW-PARITY E-63 (lead section 1091; Zen-3's PLAN E-63; Flow
-- Modules/Crafting/Nearby.lua b657e6e5:1-10, the clouds, and :72, its
-- setting): the minimap clouds of gather spots near you now take the
-- player's own gathered spots too (Nav/Nodes.lua), so they show without
-- GatherMate2; a spot GatherMate2 already has is not doubled (NN.Merge,
-- within NN.CLOUD yards); a resting spot (Nav/NodeRest.lua, A1-21) is left
-- out; a new row "Gathering spots on the minimap" (Finding your way), on
-- by default as Flow's, turns them off. Made-up map and spots.
-- Fails before: the clouds came from GatherMate2 only, with no setting.

local tests = {}
local function NN() return ns.Nav.NearbyNodes end
local NC = ns.NearbyClouds
local MAP = 1501

-- ------------------------------------------------------------------ pure
tests["gather clouds E-63: Merge adds your own spots, not doubling GatherMate2's"] = function(t)
    if type(NN().Merge) ~= "function" then return t.ok(false, "no NearbyNodes.Merge") end
    local size = { w = 1000, h = 1000 }
    local gm = { { kind = "Mining", x = 0.5, y = 0.5, node = "Copper Vein" } }
    local kept = {
        { x = 0.505, y = 0.5, name = "Copper Vein", prof = "Mining" },   -- 5 yd from GatherMate2's: the same
        { x = 0.6, y = 0.5, name = "Copper Vein", prof = "Mining" },     -- 100 yd off: a spot of its own
        { x = 0.7, y = 0.5, name = "Peacebloom", prof = "Herbalism" },
        { x = 0.8, y = 0.5, name = "Old Spot" },                         -- no profession kept: left out
    }
    local all = NN().Merge(gm, kept, size)
    t.eq(#all, 3, "GatherMate2's, one new Mining spot and the herb")
    t.eq(all[1], gm[1], "GatherMate2's first, as it was")
    t.eq({ all[2].kind, all[2].x, all[2].node }, { "Mining", 0.6, "Copper Vein" })
    t.eq({ all[3].kind, all[3].node }, { "Herbalism", "Peacebloom" })
    t.eq(NN().PROF.Herbalism, "Herbalism", "a kept spot's profession is its kind")
    t.eq(#NN().Merge(nil, kept, size), 3, "no GatherMate2: your own spots alone")
    t.eq(#NN().Merge(gm, nil, size), 1)
end

tests["gather clouds E-63: groups from your own spots only"] = function(t)
    if type(NN().Merge) ~= "function" then return t.ok(false, "no NearbyNodes.Merge") end
    local size = { w = 1000, h = 1000 }
    local kept = { { x = 0.51, y = 0.5, name = "Copper Vein", prof = "Mining" },
                   { x = 0.515, y = 0.5, name = "Copper Vein", prof = "Mining" } }
    local groups = NN().Groups(NN().Merge(nil, kept, size), { x = 0.5, y = 0.5 }, NN().CLOUD, NN().RADIUS, size,
        { Mining = true })
    t.eq(#groups, 1, "two spots 5 yards apart: one cloud")
    t.eq({ groups[1].prof, groups[1].count }, { "Mining", 2 })
end

-- ------------------------------------------------------------------- e2e
local KEPT = {
    { x = 0.52, y = 0.5, id = 1731, name = "Copper Vein", prof = "Mining", n = 1, at = 1 },
}

local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    local account = { learned = { nodes = { [MAP] = KEPT } } }
    if opts.off then account.settings = { nav = { gatherClouds = false } } end
    c.setSaved(ns.id.accountDB, account)
    c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setLevel(20)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000)
    c.setMinimap({ size = 140, radius = 70, rotates = false, square = false })
    c.setProfessions(opts.profs or { "Mining" })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(NC.EVERY + 1, 4)
    return c, addon
end

-- The clouds standing now: soft pins shown.
local function clouds(c)
    local out = {}
    for _, h in ipairs(c.minimapPins or {}) do
        if type(h.spec) == "table" and h.spec.soft == true and h.shown then out[#out + 1] = h end
    end
    return out
end

tests["gather clouds E-63 e2e: one tan cloud from your own spot, with no GatherMate2"] = function(t)
    if type(NN().Merge) ~= "function" then return t.ok(false, "no NearbyNodes.Merge") end
    local c = boot()
    local shown = clouds(c)
    t.eq(#shown, 1, "one cloud")
    if shown[1] then
        t.eq({ shown[1].spec.r, shown[1].spec.g, shown[1].spec.b }, NC.TAN, "Mining's tan")
    end
end

tests["gather clouds E-63 e2e: a spot resting after you looted it is not drawn"] = function(t)
    if type(NN().Merge) ~= "function" then return t.ok(false, "no NearbyNodes.Merge") end
    local c = boot()
    t.eq(#clouds(c), 1, "drawn first")
    c.setPosition(MAP, 0.52, 0.5)
    c.fire("LOOT_OPENED")
    c.setPosition(MAP, 0.5, 0.5)
    c.advance(NC.EVERY + 1, 4)
    t.eq(#clouds(c), 0, "the looted spot rests: no cloud")
end

tests["gather clouds E-63 e2e: the row, on as made; off draws nothing; a profession you lost draws nothing"] = function(t)
    if type(NN().Merge) ~= "function" then return t.ok(false, "no NearbyNodes.Merge") end
    local _, addon = boot()
    t.eq(addon.settings:get(NC.SETTING), true, "on by default, as Flow's")
    local row = addon.settings:row(NC.SETTING)
    t.ok(type(row) == "table", "the row " .. tostring(NC.SETTING))
    if type(row) == "table" then
        t.eq({ row.label, row.group, row.scope, row.default }, { "Gathering spots on the minimap", "travel.route", "account", true })
    end
    local model = ns.Settings.Model.Default():row(NC.SETTING)
    t.ok(type(model) == "table", "a row of the settings model")
    if type(model) == "table" then t.eq({ model.type, model.default }, { "bool", true }) end
    local c2 = boot({ off = true })
    t.eq(#clouds(c2), 0, "off: none")
    local c3 = boot({ profs = { "Herbalism" } })
    t.eq(#clouds(c3), 0, "Mining no longer yours: none")
end

return tests
