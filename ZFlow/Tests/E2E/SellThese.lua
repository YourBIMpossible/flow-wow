local _, ns = ...
-- The sell runner (Items/SellThese.lua), end to end on a fake client,
-- as auto-sell drives it since fault 23 (owner, 2026-12-01): the
-- merchant opens and the listed stacks sell by themselves, one stack
-- per frame, each slot read again just before its sale. Combat stops a
-- run, a merchant closing stops it, a slot that changed is skipped, and
-- the run's end is said in chat with the buyback sentence. Before fault
-- 23 this file pinned the "Sell these" button on the sell list window
-- (a click sold, opening a merchant sold nothing); the window and the
-- button are retired, and these are the same runner guarantees under
-- the automatic driver. Made-up items and slots. Not tested in game.

local tests = {}

local FANG, SCRAP, STONE, CLOTH = 97, 2934, 6948, 2589
local INFO = {
    [FANG] = { name = "Broken Fang", quality = 0, sellPrice = 4 },
    [SCRAP] = { name = "Ruined Leather Scraps", quality = 0, sellPrice = 1 },
    [STONE] = { name = "Hearthstone", quality = 1, sellPrice = 0 },
    [CLOTH] = { name = "Linen Cloth", quality = 1, sellPrice = 13, classID = 7 },
}
-- Two stacks of fangs and one of scraps to sell; the rest is kept.
local BAG = {
    { bag = 0, slot = 1, item = FANG, count = 3 },
    { bag = 0, slot = 2, item = STONE, count = 1 },
    { bag = 0, slot = 3, item = CLOTH, count = 20 },
    { bag = 0, slot = 4, item = FANG, count = 2 },
    { bag = 1, slot = 1, item = SCRAP, count = 1 },
}

local atBoot = setmetatable({}, { __mode = "k" })
local function newProblems(addon) return addon.problems:count() - atBoot[addon] end

local function boot(bag)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setBagItems(bag or BAG)
    c.setItemInfo(INFO)
    c.setWindow("MerchantFrame", { shown = true })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    atBoot[addon] = addon.problems:count()
    return c, addon
end

local function sold(c)
    return type(c.soldSlots) == "table" and #c.soldSlots or -1
end

local function said(c, text)
    for _, line in ipairs(c.printed or {}) do
        if type(line) == "string" and line:find(text, 1, true) then return true end
    end
    return false
end

local function frame(c) c.advance(0.02, 1) end

tests["auto run: the listed stacks sell one per frame, then the buyback note"] = function(t)
    local c, addon = boot()
    c.setMerchantOpen(true)
    t.eq(sold(c), 1, "the first stack as the merchant opens")
    frame(c)
    t.eq(sold(c), 2, "the next one frame later")
    frame(c)
    t.eq(sold(c), 3, "the last one frame later")
    frame(c); frame(c)
    t.eq(sold(c), 3, "only the listed stacks")
    local where = {}
    for i, s in ipairs(c.soldSlots or {}) do where[i] = s.bag .. ":" .. s.slot end
    t.eq(where, { "0:1", "0:4", "1:1" }, "by bag and slot, the kept ones left alone")
    t.ok(said(c, "Sold 6 items for 21c. Changed your mind? Buy them back on the merchant's Buyback tab."),
        "the note in chat: what, how much, and the buyback sentence")
    t.eq(newProblems(addon), 0)
end

tests["auto run: nothing is sold in combat, and a run stops when combat starts"] = function(t)
    local c, addon = boot()
    c.setCombat(true)
    c.setMerchantOpen(true)
    c.advance(1, 10)
    t.eq(sold(c), 0, "combat at the open sells nothing")
    t.ok(said(c, "Nothing sold: you are in combat."), "and says why")
    c.setCombat(false)
    c.setMerchantOpen(false)
    c.setMerchantOpen(true)
    t.eq(sold(c), 1, "the first stack went")
    c.setCombat(true)
    c.advance(1, 10)
    t.eq(sold(c), 1, "combat stops the run")
    t.ok(said(c, "Sold 3 items for 12c, then stopped: you are in combat."),
        "what was sold, and why it stopped")
    c.setCombat(false)
    c.advance(1, 10)
    t.eq(sold(c), 1, "it does not start again by itself")
    t.eq(newProblems(addon), 0)
end

tests["auto run: a merchant closing stops the run; the next visit sells the rest"] = function(t)
    local c, addon = boot()
    c.setMerchantOpen(true)
    t.eq(sold(c), 1, "one stack before the close")
    c.setMerchantOpen(false)
    c.advance(1, 10)
    t.eq(sold(c), 1, "nothing after the close")
    c.setMerchantOpen(true)
    c.advance(2, 20)
    t.eq(sold(c), 3, "the rest went on the next visit")
    t.eq(newProblems(addon), 0)
end

tests["auto run: a slot that changed after the plan is skipped"] = function(t)
    local c, addon = boot({
        { bag = 0, slot = 1, item = FANG, count = 3 },
        { bag = 0, slot = 4, item = FANG, count = 2 },
    })
    c.setMerchantOpen(true)
    t.eq(sold(c), 1, "the first stack went")
    -- The player put cloth where the second stack of fangs was.
    c.setBagItems({ { bag = 0, slot = 4, item = CLOTH, count = 2 } })
    c.advance(1, 10)
    t.eq(sold(c), 1, "the changed slot is not sold")
    t.ok(said(c, "Sold 3 items for 12c; 1 stack skipped, as its bag slot changed."),
        "the skip is said")
    t.eq(newProblems(addon), 0)
end

tests["auto run: nothing to sell says nothing and sells nothing"] = function(t)
    local c, addon = boot({ { bag = 0, slot = 1, item = STONE, count = 1 } })
    c.setMerchantOpen(true)
    c.advance(2, 20)
    t.eq(sold(c), 0, "nothing sold")
    t.ok(not said(c, "Sold "), "no sale line")
    t.ok(not said(c, "Nothing sold"), "no nothing-sold line either: an ordinary visit is silent")
    t.eq(newProblems(addon), 0)
end

return tests
