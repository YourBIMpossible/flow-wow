local _, ns = ...
-- D-14 end to end, as slice 7 of the fault 10 restoration left it:
-- after a fight, hurt (the low-health read), the RecoverAdvice module
-- publishes the first recovery step you carry, in the saved order
-- (bandage, food, heal, drink), for the driver to offer on the Flow
-- button (pinned in Tests/E2E/RecoverOnButton.lua). It used to post
-- the step as an Advisor line; the line retired as the carrier, and
-- these cases pin the published step instead. In combat, not hurt,
-- or nothing carried: no step. Offline on the fake client; not seen
-- in game. Mana is not read yet, so drink never shows.
local tests = {}

local BANDAGE, BREAD, WATER = 1251, 4540, 159

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, opts.char or {})
    c.setClass("WARRIOR"); c.setLevel(12)
    c.setItemInfo({
        [BANDAGE] = { name = "Linen Bandage", classID = 0, subclassID = 7, level = 1 },
        [BREAD] = { name = "Tough Hunk of Bread", classID = 0, subclassID = 5, level = 5 },
        [WATER] = { name = "Refreshing Spring Water", classID = 0, subclassID = 5, level = 5 },
    })
    c.setItemLines(BREAD, { "Tough Hunk of Bread", "Use: Restores 61 health over 18 sec." })
    c.setItemLines(WATER, { "Refreshing Spring Water", "Use: Restores 151 mana over 18 sec." })
    c.setBagItems(opts.bags or { { item = BANDAGE, count = 3 }, { item = BREAD, count = 5 } })
    c.setLowHealth(opts.low)
    c.setCombat(opts.combat == true)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

-- The published step's item id, or nil (the module's api, as the
-- driver reads it each tick).
local function offered(addon)
    local api = addon.recoverAdvice
    if type(api) ~= "table" or type(api.step) ~= "function" then return "no api" end
    local step = api.step()
    if type(step) ~= "table" then return nil end
    return step.item
end

local function prompt(addon)
    for _, p in ipairs(addon.advisor.List()) do
        if p.id == "aps.recover.step" then return p.text end
    end
    return nil
end

local function leaveFight(c)
    c.setCombat(false); c.fire("PLAYER_REGEN_ENABLED"); c.advance(1, 5)
end

tests["recover: hurt after the fight with a bandage offers the bandage"] = function(t)
    local c, addon = start({ low = true, combat = true })
    t.eq(offered(addon), nil, "in combat")
    leaveFight(c)
    t.eq(offered(addon), BANDAGE, "the bandage, by its id")
    t.eq(prompt(addon), nil, "and no Advisor line is posted for it")
end

tests["recover: no bandage, food that heals is offered next"] = function(t)
    local c, addon = start({ low = true, bags = { { item = BREAD, count = 2 }, { item = WATER, count = 2 } } })
    leaveFight(c)
    t.eq(offered(addon), BREAD, "the bread, by its id")
end

tests["recover: the saved order puts food first"] = function(t)
    local c, addon = start({ low = true, char = { settings = { rotation = { recoverOrder = { "food", "bandage", "heal", "drink" } } } } })
    leaveFight(c)
    t.eq(offered(addon), BREAD, "the bread, by its id")
end

tests["recover: not hurt, or the read not known, offers nothing"] = function(t)
    local c, addon = start({ low = false })
    leaveFight(c)
    t.eq(offered(addon), nil, "not hurt")
    c.setLowHealth(nil); leaveFight(c)
    t.eq(offered(addon), nil, "not known")
end

tests["recover: healed, or back in combat, the offer is gone"] = function(t)
    local c, addon = start({ low = true })
    leaveFight(c)
    t.eq(offered(addon), BANDAGE)
    c.setLowHealth(false); c.fire("UNIT_HEALTH", "player"); c.advance(1, 5)
    t.eq(offered(addon), nil, "healed")
    c.setLowHealth(true); leaveFight(c)
    c.setCombat(true); c.fire("PLAYER_REGEN_DISABLED"); c.advance(1, 5)
    t.eq(offered(addon), nil, "in combat")
end

tests["recover: only water carried offers nothing (mana is not read)"] = function(t)
    local c, addon = start({ low = true, bags = { { item = WATER, count = 4 } } })
    leaveFight(c)
    t.eq(offered(addon), nil)
end

tests["recover: the setting off offers nothing"] = function(t)
    local c, addon = start({ low = true, char = { settings = { rotation = { recoverAdvice = false } } } })
    leaveFight(c)
    t.eq(offered(addon), nil)
end

return tests
