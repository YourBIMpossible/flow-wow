local _, ns = ...
-- Fault 10 restoration, slice 7: out-of-fight work moves onto the
-- button. After a fight, hurt, the Flow button itself offers the
-- first recovery step you carry (bandage, food or healing item, in
-- the saved order) as a press — where D-14 used to only say it as an
-- Advisor line. The line retires as the carrier: no Advisor prompt
-- is posted for it any more. In combat, not hurt, or the setting
-- off: the button offers nothing for recovery. The harness is
-- Tests/E2E/RecoverAdvice.lua's warrior, with the rotation on.
-- Offline on the fake client; not tested in game.
local tests = {}

local D = ns.RotationDriver
local PROMPT = "aps.recover.step"
local FLOW = ns.id.framePrefix .. "FlowButton"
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
    addon.settings:set(D.SETTING, true)
    c.advance(3, 5)
    return c, addon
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

local function prompt(addon)
    for _, p in ipairs(addon.advisor.List()) do
        if p.id == PROMPT then return p.text end
    end
    return nil
end

local function leaveFight(c)
    c.setCombat(false); c.fire("PLAYER_REGEN_ENABLED"); c.advance(2, 5)
end

tests["recover on the button: hurt after the fight, the bandage is the press"] = function(t)
    local c, addon = start({ low = true, combat = true })
    t.eq(held(c), nil, "in combat the button holds nothing for recovery")
    leaveFight(c)
    t.eq(held(c), "item:" .. BANDAGE, "the bandage on the Flow button")
    t.eq(prompt(addon), nil, "and no Advisor line is posted for it any more")
end

tests["recover on the button: the saved order puts food first"] = function(t)
    local c = start({ low = true, char = { settings = { rotation = { recoverOrder = { "food", "bandage", "heal", "drink" } } } } })
    leaveFight(c)
    t.eq(held(c), "item:" .. BREAD, "the food, by the saved order")
end

tests["recover on the button: not hurt, nothing is offered"] = function(t)
    local c = start({ low = false })
    leaveFight(c)
    t.eq(held(c), "Battle Stance", "the pack's key spell stands: recovery offers nothing")
    c.setLowHealth(nil); leaveFight(c)
    t.eq(held(c), "Battle Stance", "the read not known: nothing either")
end

tests["recover on the button: healed, the offer is gone"] = function(t)
    local c = start({ low = true })
    leaveFight(c)
    t.eq(held(c), "item:" .. BANDAGE)
    c.setLowHealth(false); c.fire("UNIT_HEALTH", "player"); c.advance(2, 5)
    t.eq(held(c), "Battle Stance", "healed: the offer is gone, the key spell stands again")
end

tests["recover on the button: the setting off offers nothing"] = function(t)
    local c = start({ low = true, char = { settings = { rotation = { recoverAdvice = false } } } })
    leaveFight(c)
    t.eq(held(c), "Battle Stance", "the pack's key spell stands: no recovery offer")
end

return tests
