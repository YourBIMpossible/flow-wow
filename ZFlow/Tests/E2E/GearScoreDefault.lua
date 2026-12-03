local _, ns = ...
-- The gear tooltip's one verdict out of the box (fix-gearverdict; the
-- C-26 per-role score and vs lines are retired), on the whole add-on
-- loaded on a fake client with the real class packs, through the real
-- tooltip entry point (c.showItemTooltip). A fresh account gets exactly
-- one verdict line, for the role gear is judged for; a gear.tooltipScore
-- value saved by an earlier build is never read again; a worn slot that
-- was not read is a no-verdict, never a number rescued by a score line.
-- Made-up items. Not tested in game.
--
-- Warrior weights (ZFlow/Classes/Warrior.lua, marked first guess): dps
-- Strength 1.0, Stamina 0.35; tank Stamina 1.0, Strength 0.6. The worn helm
-- (2 Stamina, 2 Strength) scores 2.7 for dps and 3.2 for a tank; the
-- strength helm (10 Strength) 10 and 6: +7.3 for the role judged for here.
local tests = {}

local STA, STR = "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_STRENGTH_SHORT"
local WORN, STRONG = "item:4201", "item:4202"
local GUESS = "Scores use first-guess stat weights."

local function helm(stats)
    return { kind = "INVTYPE_HEAD", stats = stats, classID = 4, subclassID = 3, minLevel = 1, unmet = {} }
end

-- opts: account (the saved account table), prepare(c) before the add-on is
-- built.
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {})
    c.setSaved(ns.id.charDB, { settings = { spec = { role = "dps" } } })
    c.setClass("WARRIOR")
    c.setLevel(10)
    c.setDualWield(false)
    c.setWeaponSkills({ "Swords", "Defense" })
    c.setItem(WORN, helm({ [STA] = 2, [STR] = 2 }))
    c.setItem(STRONG, helm({ [STR] = 10 }))
    c.setWorn(1, WORN)
    if opts.prepare then opts.prepare(c) end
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

tests["gear verdict default: a fresh account sees one verdict line, for the role judged for"] = function(t)
    local c = boot()
    t.eq(hover(c, STRONG), { "Upgrade for your head piece (+7.3, dps)" })
end

tests["gear verdict default: a loss is a minus, on the one line"] = function(t)
    local c = boot({ prepare = function(c) c.setWorn(1, STRONG) end })
    t.eq(hover(c, WORN), { "Not an upgrade for your head piece (-7.3, dps)" })
end

tests["gear verdict default: a gear.tooltipScore value saved off by an earlier build changes nothing"] = function(t)
    local c = boot({ account = { settings = { gear = { tooltipScore = false } } } })
    t.eq(hover(c, STRONG), { "Upgrade for your head piece (+7.3, dps)" },
        "the row is gone; the saved value is never read")
end

tests["gear verdict default: a gear.tooltipScore value saved on changes nothing either"] = function(t)
    local c = boot({ account = { settings = { gear = { tooltipScore = true } } } })
    t.eq(hover(c, STRONG), { "Upgrade for your head piece (+7.3, dps)" })
end

tests["gear verdict default: the worn slot not read is a no-verdict, never a number"] = function(t)
    local c = boot({ prepare = function(c) c.setWorn(1, nil) end })
    t.eq(hover(c, STRONG), { "No verdict: " .. ns.GearScore.REASON.worn .. ": head" },
        "no score line rescues what was not read")
end

tests["gear verdict default: the worn item's stats not read is a no-verdict too"] = function(t)
    local c = boot({ prepare = function(c) c.setItem(WORN, { kind = "INVTYPE_HEAD" }) end })
    t.eq(hover(c, STRONG), { "No verdict: " .. ns.GearScore.REASON.wornStat .. ": head" })
end

tests["gear verdict default: the worn item says you are wearing it, and that is all"] = function(t)
    local c = boot()
    local lines = hover(c, WORN)
    t.eq(lines, { "You're wearing this." })
    for i = 1, #lines do
        t.ok(lines[i] ~= GUESS, "no first-guess line")
    end
end

tests["gear verdict default: it only shows; nothing is equipped or sold"] = function(t)
    local c = boot()
    hover(c, STRONG)
    t.eq(c.equipCalls, 0, "nothing equipped")
    t.eq(#c.soldSlots, 0, "nothing sold")
end

return tests
