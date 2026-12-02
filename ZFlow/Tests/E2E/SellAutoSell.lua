local _, ns = ...
-- Fault 23 (owner, 2026-12-01, at Innkeeper Gryshka): the "Z-Flow: Sell
-- list" window said "Nothing to sell. Bags hold nothing Z-Flow would
-- sell." while his bags held vendor junk, and he had to sell by hand.
-- Upstream Flow auto-sold: when a merchant opens, the junk goes by
-- itself. This is that, end to end on a fake client: the merchant opens
-- and the greys are sold with no click — including a grey whose price
-- the game has not read yet (the old junk rule required a known price
-- before it would decide, which is one way the list came up empty).
-- What must never be sold stays: the never-sell list, a quest item.
-- And the player hears what happened, once, in chat. The window stays
-- (owner's revision, 2026-12-01 21:12 PST): it is the explanation of
-- what sold and what was kept — never a gate on the sale, which runs
-- the same with the list turned off.
--
-- Fails before: opening the merchant sells nothing by itself.

local tests = {}

local FANG, SCRAP, STONE, QUEST, NEVER = 97, 2934, 6948, 1234, 555
local INFO = {
    [FANG] = { name = "Broken Fang", quality = 0, sellPrice = 4 },
    -- No sellPrice: the game has not read this one's price yet.
    [SCRAP] = { name = "Ruined Leather Scraps", quality = 0 },
    [STONE] = { name = "Hearthstone", quality = 1, sellPrice = 0 },
    [QUEST] = { name = "Sealed Orders", quality = 0, sellPrice = 9, classID = 12 },
    [NEVER] = { name = "Chipped Boar Tusk", quality = 0, sellPrice = 7 },
}
local BAG = {
    { bag = 0, slot = 1, item = FANG, count = 3 },
    { bag = 0, slot = 2, item = STONE, count = 1 },
    { bag = 0, slot = 3, item = QUEST, count = 1 },
    { bag = 0, slot = 4, item = FANG, count = 2 },
    { bag = 0, slot = 5, item = NEVER, count = 1 },
    { bag = 1, slot = 1, item = SCRAP, count = 1 },
}

local atBoot = setmetatable({}, { __mode = "k" })
local function newProblems(addon) return addon.problems:count() - atBoot[addon] end

local function boot(account, char)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, account or {})
    c.setSaved(ns.id.charDB, char or {})
    c.setBagItems(BAG)
    c.setItemInfo(INFO)
    c.setWindow("MerchantFrame", { shown = true })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    atBoot[addon] = addon.problems:count()
    return c, addon
end

local function soldItems(c)
    local n, byItem = 0, {}
    for _, s in ipairs(c.soldSlots or {}) do
        n = n + (s.count or 0)
        byItem[s.item] = (byItem[s.item] or 0) + (s.count or 0)
    end
    return n, byItem
end

local function said(c, text)
    for _, line in ipairs(c.printed or {}) do
        if type(line) == "string" and line:find(text, 1, true) then return true end
    end
    return false
end

local function frames(c, n) for _ = 1, n do c.advance(0.02, 1) end end

tests["auto sell: the merchant opens and the junk sells itself"] = function(t)
    local c, addon = boot(nil, { settings = { sell = { never = { [NEVER] = true } } } })
    t.eq(newProblems(addon), 0, "no new problems at boot")
    c.setMerchantOpen(true)
    frames(c, 6)
    local n, byItem = soldItems(c)
    t.eq(byItem[FANG], 5, "both fang stacks sold (5 fangs)")
    t.eq(byItem[SCRAP], 1, "the scrap sold too, though its price was never read")
    t.eq(n, 6, "six items sold in all")
    t.eq(byItem[STONE], nil, "the hearthstone stays (a merchant pays nothing for it)")
    t.eq(byItem[QUEST], nil, "the quest item stays")
    t.eq(byItem[NEVER], nil, "the never-sell tusk stays")
    t.ok(said(c, "Sold 6 items for 20c"), "chat says what was sold and the known total (the scrap's price was not known)")
    t.ok(said(c, "Buy them back"), "and where to undo it")
    t.eq(newProblems(addon), 0, "no new problems")
end

-- Revised contract (owner, 2026-12-01 21:12 PST): the window stays, as
-- the explanation. It is drawn at the merchant, it names what is kept
-- and why — and the sale never waited for it.
tests["auto sell: the sell list window is there as the explanation, and the sale did not wait for it"] = function(t)
    local c, addon = boot(nil, { settings = { sell = { never = { [NEVER] = true } } } })
    c.setMerchantOpen(true)
    frames(c, 3)
    t.ok(type(c.kitWindows().SellList) == "table", "the sell list window is drawn at the merchant")
    local ok = addon.use("sellList").Show()
    t.eq(ok, true, "Show() opens it, as before")
    local lines = addon.sellList.last() or {}
    local kept = false
    for _, l in ipairs(lines) do
        if tostring(l):find("never-sell", 1, true) then kept = true end
    end
    t.ok(kept, "the listing says what was kept, and why (the never-sell tusk)")
    local n = soldItems(c)
    t.eq(n, 6, "and the junk sold itself, window or no window")
end

tests["auto sell: with the list turned off, nothing is drawn and the junk still sells"] = function(t)
    local c, addon = boot({ settings = { vendor = { list = false } } },
        { settings = { sell = { never = { [NEVER] = true } } } })
    c.setMerchantOpen(true)
    frames(c, 6)
    t.eq(c.kitWindows().SellList.shown, false, "vendor.list off: the window stays hidden")
    local n, byItem = soldItems(c)
    t.eq(byItem[FANG], 5, "the fangs sold anyway: the sale is not gated by the list")
    t.eq(n, 6, "six items in all")
    t.ok(said(c, "Sold 6 items for 20c"), "chat still says what was sold")
    t.eq(newProblems(addon), 0, "no new problems")
end

tests["auto sell: turned off, the merchant opening sells nothing"] = function(t)
    local c, addon = boot({ settings = { sell = { autoJunk = false } } },
        { settings = { sell = { never = { [NEVER] = true } } } })
    c.setMerchantOpen(true)
    frames(c, 6)
    local n = soldItems(c)
    t.eq(n, 0, "auto-sell off: nothing sold")
    t.ok(not said(c, "Sold "), "and nothing said about selling")
    t.eq(newProblems(addon), 0, "no new problems")
end

tests["auto sell: a second visit sells what is left, a closed merchant stops a run"] = function(t)
    local c, addon = boot(nil, { settings = { sell = { never = { [NEVER] = true } } } })
    c.setMerchantOpen(true)
    c.setMerchantOpen(false)
    frames(c, 6)
    local n = soldItems(c)
    t.ok(n < 6, "closing the merchant stopped the run (" .. n .. " of 6 sold)")
    c.setMerchantOpen(true)
    frames(c, 8)
    local total = soldItems(c)
    t.eq(total, 6, "the rest went on the next visit")
    t.eq(newProblems(addon), 0, "no new problems")
end

return tests
