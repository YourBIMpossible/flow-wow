local _, ns = ...

-- E-12 (lead section 1148; Flow Modules/Items/Vendor.lua b657e6e5:400-475,
-- "Sold this visit"): what "Sell these" sold at this merchant, while it is
-- still on the merchant's Buyback tab, as lines in the sell list window.
-- LOOK ONLY: no Buy back button (held); the player clicks the game's own
-- Buyback tab. Fake client and a fake scheduler. Not tested in game.
--
-- Red before the code: SellThese.SoldLines does not exist, the runner's
-- result has no items and the window draws no sold lines.

local S = ns.SellThese
local L = ns.SellList
local K = ns.Kit
local tests = {}

local CLOTH = "|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r"
local FANG = "|cff9d9d9d|Hitem:97::::::::|h[Broken Fang]|h|r"
local HIDE = "|cffffffff|Hitem:783::::::::|h[Light Hide]|h|r"

local function sold(item, count) return { key = ns.Items.Key(item), item = item, count = count } end
local function onTab(index, item) return { index = index, item = item } end

tests["sell these sold: nothing sold says nothing"] = function(t)
    t.eq(type(S.SoldLines), "function", "SellThese.SoldLines exists")
    if type(S.SoldLines) ~= "function" then return end
    t.eq(S.SoldLines({}, {}), {}, "none sold")
    t.eq(S.SoldLines(nil, { onTab(1, CLOTH) }), {}, "no list")
end

tests["sell these sold: what is still on the Buyback tab, newest first"] = function(t)
    if type(S.SoldLines) ~= "function" then return t.ok(false, "SoldLines missing") end
    local lines = S.SoldLines({ sold(CLOTH, 5), sold(FANG, 1) }, { onTab(1, CLOTH), onTab(2, FANG) })
    t.eq(lines, { S.SOLD_HEADER, "Broken Fang", "Linen Cloth x5" }, "header, then newest first")
end

tests["sell these sold: an item pushed off the tab is left out"] = function(t)
    if type(S.SoldLines) ~= "function" then return t.ok(false, "SoldLines missing") end
    local lines = S.SoldLines({ sold(CLOTH, 5), sold(FANG, 1) }, { onTab(1, FANG), onTab(2, HIDE) })
    t.eq(lines, { S.SOLD_HEADER, "Broken Fang" }, "only what can still be bought back")
    t.eq(S.SoldLines({ sold(CLOTH, 5) }, { onTab(1, HIDE) }), {}, "none left: nothing said")
end

tests["sell these sold: a tab not read shows all sold, as Flow does"] = function(t)
    if type(S.SoldLines) ~= "function" then return t.ok(false, "SoldLines missing") end
    t.eq(S.SoldLines({ sold(CLOTH, 2) }, nil), { S.SOLD_HEADER, "Linen Cloth x2" }, "all of them")
end

tests["sell these sold: the run's result names what it sold"] = function(t)
    local slots = { ["0:1"] = { CLOTH, 5 }, ["0:2"] = { FANG, 1 } }
    local client = {
        merchantOpen = function() return true end,
        combatLockdown = function() return false end,
        bagSlot = function(bag, slot)
            local s = slots[bag .. ":" .. slot]
            if s then return s[1], s[2] end
            return nil
        end,
        sellBagItem = function() return true end,
    }
    local queue = {}
    local sched = { nextFrame = function(_, _, fn) queue[#queue + 1] = fn end, off = function() end }
    local result
    local runner = S.Runner(client, sched, function(r) result = r end)
    runner.start({
        { bag = 0, slot = 1, key = ns.Items.Key(CLOTH), count = 5 },
        { bag = 0, slot = 2, key = ns.Items.Key(FANG), count = 1 },
    })
    while #queue > 0 do table.remove(queue, 1)() end
    t.ok(result ~= nil, "the run ended")
    if result == nil then return end
    t.eq(result.sold, 6, "six items")
    t.eq(result.items, { sold(CLOTH, 5), sold(FANG, 1) }, "each stack sold, in order")
end

tests["sell these sold: the window draws the sold lines under the note"] = function(t)
    local c = ns.make.fakeClient()
    local listing = {
        stacks = {},
        list = { ok = true, rows = {}, total = {} },
        kept = { rows = {} }, others = {},
    }
    local tree = L.TreeOf(listing, c, ns.id, {
        note = { text = "Sold 6 items.", tone = "good" },
        sold = { S.SOLD_HEADER or "Sold this visit", "Broken Fang" },
    })
    local texts = {}
    K.Each(tree, function(p) if type(p.text) == "string" then texts[#texts + 1] = p.text end end)
    local at = {}
    for i, text in ipairs(texts) do at[text] = at[text] or i end
    t.ok(at["Broken Fang"] ~= nil, "the sold item is drawn")
    t.ok(at["Sold 6 items."] ~= nil and at["Broken Fang"] ~= nil and at["Sold 6 items."] < at["Broken Fang"],
        "under the note")
end

return tests
