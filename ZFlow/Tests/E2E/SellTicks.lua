local _, ns = ...
-- Owner addition (2026-12-01 21:24 PST): per-item ticks on the sell
-- list. End to end on a fake client, with the ticks already in the
-- saved data (settings.sell.mine, char — upstream Flow's own store,
-- which the import carries over):
--   - a green no rule covers, ticked "sell", sells itself at the
--     merchant opening (autoJunk alone would never touch a green);
--   - a grey ticked "keep" is NOT sold, and the list's line for it
--     says it was kept because he ticked it;
--   - a hearthstone ticked "sell" still cannot be sold, and its line
--     keeps the old reason: a merchant won't buy it.
--
-- Fails before: the saved mine map is read by nothing, so the green
-- stays, the grey sells, and no line names a tick.

local tests = {}

local GREEN, GREY, STONE = 4001, 4002, 4003
local INFO = {
    [GREEN] = { name = "Green Blade", quality = 2, sellPrice = 55 },
    [GREY] = { name = "Cracked Fang", quality = 0, sellPrice = 3 },
    [STONE] = { name = "Hearthstone", quality = 1, sellPrice = 0 },
}
local BAG = {
    { bag = 0, slot = 1, item = GREEN, count = 1 },
    { bag = 0, slot = 2, item = GREY, count = 4 },
    { bag = 0, slot = 3, item = STONE, count = 1 },
}

local atBoot = setmetatable({}, { __mode = "k" })
local function newProblems(addon) return addon.problems:count() - atBoot[addon] end

local function boot(mine)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, { settings = { sell = { mine = mine } } })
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
    local byItem = {}
    for _, s in ipairs(c.soldSlots or {}) do
        byItem[s.item] = (byItem[s.item] or 0) + (s.count or 0)
    end
    return byItem
end

local function linesText(c, addon)
    local api = addon.use("sellList")
    local out = {}
    if api and api.Last then
        for _, l in ipairs(api.Last()) do out[#out + 1] = tostring(l) end
    end
    return table.concat(out, "\n")
end

tests["sell ticks: the ticked green sells, the ticked grey stays, the ticked stone cannot sell"] = function(t)
    local c, addon = boot({ [GREEN] = "sell", [GREY] = "keep", [STONE] = "sell" })
    c.setMerchantOpen(true)
    c.advance(1, 12)
    local sold = soldItems(c)
    t.eq(sold[GREEN], 1, "the green, ticked sell: sold by itself though no rule covers it")
    t.eq(sold[GREY], nil, "the grey, ticked keep: not sold though it is junk")
    t.eq(sold[STONE], nil, "the hearthstone, ticked sell: a merchant won't buy it, so it stays")
    -- The list after the visit is the explanation of it: the green
    -- stands in the window's sold lines, the grey's line says it was
    -- kept because he ticked it, the stone's line keeps its old reason.
    local text = linesText(c, addon)
    local winText = {}
    local win = c.kitWindows().SellList
    local parts = {}
    if type(win) == "table" and type(win.parts) == "table" then parts = win.parts end
    for _, p in ipairs(parts) do winText[#winText + 1] = tostring(p.text) end
    local winAll = table.concat(winText, "\n")
    t.ok(winAll:find("Sold this visit", 1, true) ~= nil and winAll:find("Sold 1 item for 55c", 1, true) ~= nil,
        "the window's sold lines say what went: 1 item, for the green's 55c")
    t.ok(text:find("you chose to keep it", 1, true) ~= nil, "the grey's line says it was kept because he ticked it")
    t.ok(text:find("can't be sold to a merchant", 1, true) ~= nil, "the stone's line keeps its old reason")
    t.eq(newProblems(addon), 0)
end

tests["sell ticks: with auto-sell off, a sell tick still lists the item to sell"] = function(t)
    -- The tick is the player's word, not the auto switch's: with
    -- autoJunk off nothing sells itself, but the listing still offers
    -- the ticked green (the Sell these button would sell it).
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { settings = { sell = { autoJunk = false } } })
    c.setSaved(ns.id.charDB, { settings = { sell = { mine = { [GREEN] = "sell" } } } })
    c.setBagItems(BAG)
    c.setItemInfo(INFO)
    c.setWindow("MerchantFrame", { shown = true })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    atBoot[addon] = addon.problems:count()
    c.setMerchantOpen(true)
    c.advance(1, 6)
    t.eq(#c.soldSlots, 0, "auto-sell off: nothing sold itself")
    local text = linesText(c, addon)
    t.ok(text:find("you chose to sell it", 1, true) ~= nil, "the ticked green is listed to sell, with its reason")
    t.eq(newProblems(addon), 0)
end

return tests
