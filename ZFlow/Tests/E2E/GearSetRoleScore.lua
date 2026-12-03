local _, ns = ...
-- FLOW-PARITY C-42 (lead sections 1034, 1037; Flow Sets.lua S:Link :84 and
-- Score.lua:276): "set for tank <your set>" ties the tank role to one of
-- your own saved sets, and the tank verdict on an item's tooltip
-- is then held up to that set's piece (here a helm in your bags), not
-- what you wear. A piece not found falls back to what you wear and the
-- line says so. Roles with no set: as before. On the whole add-on loaded
-- on a fake client with the real Warrior pack (tank: Stamina 1.0,
-- Strength 0.6; dps: Strength 1.0, Stamina 0.35). Made-up items. Not
-- tested in game. Fails before: no "set for" word, every role held up to
-- what you wear.
local tests = {}

local STA, STR = "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_STRENGTH_SHORT"
local WORN, STRONG, TANKHELM = "item:4101", "item:4102", "item:4141"

local function helm(stats)
    return { kind = "INVTYPE_HEAD", stats = stats, classID = 4, subclassID = 3, minLevel = 1, unmet = {} }
end

-- opts.bags: the tank helm in the bags (true) or not.
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, { settings = { spec = { role = "tank" } }, state = { gearSets = {
        { name = "Tank Gear", items = { ns.Items.Key(TANKHELM) }, slots = { 1 } } } } })
    c.setClass("WARRIOR"); c.setLevel(10); c.setDualWield(false)
    c.setWeaponSkills({ "Swords", "Defense" })
    c.setItem(WORN, helm({ [STA] = 2, [STR] = 2 }))
    c.setItem(STRONG, helm({ [STR] = 10 }))
    c.setItem(TANKHELM, helm({ [STA] = 10 }))
    c.setWorn(1, WORN)
    c.setWorn(16, false); c.setWorn(17, false)
    if opts.bags ~= false then c.setBagItems({ { item = TANKHELM, count = 1 } }) else c.setBagItems({}) end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function hover(c, link)
    local out = {}
    for _, a in ipairs(c.showItemTooltip(link)) do out[#out + 1] = a.text end
    return out
end

local function said(c, rest)
    local before = #c.printed
    c.slashes[ns.id.slash](rest)
    local out = {}
    for i = before + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return out
end

local function has(list, text)
    for _, l in ipairs(list) do
        if l:find(text, 1, true) then return true end
    end
    return false
end

tests["gear set role: tank tied to your set holds the tank verdict up to its helm"] = function(t)
    local Sets = ns.GearSets
    if type(Sets.ROLE_SET) ~= "string" then return t.ok(false, "no Sets.ROLE_SET") end
    local c, addon = boot()
    -- Before: the tank verdict is held up to the worn helm (6 against 3.2).
    t.eq(hover(c, STRONG)[1], "Upgrade for your head piece (+2.8, tank)", "before: against what you wear")
    local words = said(c, "set for tank Tank Gear")
    t.ok(has(words, Sets.ROLE_SET:format("tank", "Tank Gear")), "said: " .. table.concat(words, " | "))
    local lines = hover(c, STRONG)
    local all = table.concat(lines, " | ")
    t.ok(not has(lines, "Upgrade for your head piece (+2.8, tank)"), "no longer an upgrade for tank: " .. all)
    -- fix-gearverdict: the one verdict folds to the kept role the item IS
    -- better for (dps, against what you wear: it has no set).
    t.eq(lines[1], "Keep: better for dps (+7.3)", "the fold: " .. all)
    t.ok(has(lines, ns.GearTooltipModule.AGAINST_SET:format("tank", "Tank Gear")), "the line says the set: " .. all)
    -- With off-spec keeping off, no fold: the tank verdict itself shows,
    -- held up to the set's helm (6 against 10).
    t.eq(addon.settings:set("gear.keepOffspec", false), true)
    lines = hover(c, STRONG)
    all = table.concat(lines, " | ")
    t.eq(lines[1], "Not an upgrade for your head piece (-4, tank)", "held up to the set's helm: " .. all)
    t.ok(has(lines, ns.GearTooltipModule.AGAINST_SET:format("tank", "Tank Gear")), "the line says the set: " .. all)
end

tests["gear set role: a set piece not with you falls back to what you wear, and says so"] = function(t)
    local c = boot({ bags = false })
    said(c, "set for tank Tank Gear")
    local lines = hover(c, STRONG)
    local all = table.concat(lines, " | ")
    t.eq(lines[1], "Upgrade for your head piece (+2.8, tank)", "held up to the worn helm: " .. all)
    t.ok(has(lines, ns.GearTooltipModule.SET_MISSING_ONE:format("tank", "Tank Gear")), "says so: " .. all)
end

tests["gear set role: none clears it; a set you don't have is refused"] = function(t)
    local Sets = ns.GearSets
    if type(Sets.ROLE_SET) ~= "string" then return t.ok(false, "no Sets.ROLE_SET") end
    local c = boot()
    said(c, "set for tank Tank Gear")
    t.ok(has(said(c, "set for tank none"), Sets.ROLE_NONE:format("tank")), "cleared")
    t.eq(hover(c, STRONG)[1], "Upgrade for your head piece (+2.8, tank)", "as before")
    t.ok(has(said(c, "set for tank Nope"), Sets.NO_OWN:format("Nope")), "no such set of yours")
    t.ok(has(said(c, "set for wizard Tank Gear"), Sets.FOR_USAGE:format(ns.id.slash)), "not a role: how to use it")
end

-- Plexy's nits (lead section 1047): "is" for one piece, "are" for more;
-- "set for" is in the word's help and in what a wrong word is told.
-- Fails before: "2 of its pieces is"; neither said "set for".
tests["gear set role: one piece is, two pieces are; set for in the help and the usage"] = function(t)
    local M = ns.GearTooltipModule
    if type(M.SET_MISSING_ONE) ~= "string" then return t.ok(false, "no SET_MISSING_ONE") end
    t.eq(M.SET_MISSING_ONE:format("tank", "Tank Gear"),
        "tank is held up to your Tank Gear set; one of its pieces is not with you or not read,"
        .. " so what you wear is used there.")
    t.eq(M.SET_MISSING:format("tank", "Tank Gear", 2),
        "tank is held up to your Tank Gear set; 2 of its pieces are not with you or not read,"
        .. " so what you wear is used in their slots.")
    t.ok(ns.GearSets.HELP:find("set for <role> <set>", 1, true) ~= nil, "help: " .. ns.GearSets.HELP)
    local c = boot()
    local words = said(c, "set bogus")
    t.ok(has(words, "set for <dps, heal or tank> <set>"), "usage: " .. table.concat(words, " | "))
end

return tests
