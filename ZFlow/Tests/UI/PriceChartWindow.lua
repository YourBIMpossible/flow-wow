local _, ns = ...

-- E-41, the window: Items/PriceChart.lua is the data half (the points,
-- the placing, the words) and Items/AuctionLog.lua keeps the history
-- itself, from the player's own searches. This file tests the chart
-- window on that data: the words over the chart, one bar a look with
-- its price to the axis' scale, the time labels, the thinning of a long
-- history said out loud, and the doors (the chart word, the module's
-- Show). Fake client. Look only: nothing here buys, bids or posts.
--
-- Fails before the change: ns.PriceChartWindow is nil.
-- The Alt + click test also fails before the r2 re-cut: the window's
-- handler read the modifiers from a table the client never sends, so
-- an Alt-only click never opened the chart.

local PW = ns.PriceChartWindow
local PC = ns.PriceChart
local AL = ns.AuctionLog
local tests = {}

local function byKey(kids, key)
    for _, p in ipairs(kids or {}) do
        if p.key == key then return p end
    end
    return nil
end

local function points(h)
    return PC.Points({ h = h })
end

tests["price chart window: the words over the chart are the data half's own"] = function(t)
    if type(PW) ~= "table" then return t.ok(false, "no UI/PriceChartWindow.lua") end
    local pts = points({ 1000, 100, 2000, 150, 3000, 120 })
    local kids = PW.Parts("Linen Cloth", pts, 3000)
    local head, line = PC.Words("Linen Cloth", pts, 3000)
    t.eq(byKey(kids, "title").text, head, "the title is PriceChart.Words' head")
    t.eq(byKey(kids, "line").text, line, "and its second line under it")
end

tests["price chart window: one bar a look, its height the price on the axis' scale"] = function(t)
    if type(PW) ~= "table" then return t.ok(false, "no UI/PriceChartWindow.lua") end
    local pts = points({ 1000, 100, 2000, 150, 3000, 120 })
    local kids = PW.Parts("Linen Cloth", pts, 3000)
    local _, top = PC.Axis(100, 150)
    t.eq(byKey(kids, "bar2").value, 150, "the second look's price")
    t.eq(byKey(kids, "bar2").max, top, "every bar tops out at the axis' top")
    t.eq(byKey(kids, "bar4"), nil, "three looks, three bars")
    t.ok(byKey(kids, "bar1").text:find(ns.Prices.Coin(100), 1, true) ~= nil, "a bar says its price")
    t.ok(ns.Kit.Window({ id = "priceChartWindow", title = "x", children = kids }) ~= nil, "the kit takes the parts")
end

tests["price chart window: no looks is the data half's no-looks words and no bars"] = function(t)
    if type(PW) ~= "table" then return t.ok(false, "no UI/PriceChartWindow.lua") end
    local kids = PW.Parts("Linen Cloth", {}, 3000)
    t.eq(byKey(kids, "line").text, PC.NO_LOOKS)
    t.eq(byKey(kids, "bar1"), nil, "nothing is drawn from no data")
end

tests["price chart window: a long history is thinned to the bar cap, first and last kept, and said"] = function(t)
    if type(PW) ~= "table" then return t.ok(false, "no UI/PriceChartWindow.lua") end
    local h = {}
    for i = 1, 48 do h[#h + 1] = i * 1000; h[#h + 1] = 100 + i end
    local pts = points(h)
    local shown, thinned = PW.Thin(pts, PW.MAX_BARS)
    t.eq(#shown, PW.MAX_BARS, "at most the cap stands")
    t.eq(thinned, true)
    t.eq(shown[1].price, pts[1].price, "the first look stands")
    t.eq(shown[#shown].price, pts[#pts].price, "and the last")
    local kids = PW.Parts("Linen Cloth", pts, 48000)
    t.ok(byKey(kids, "thin") ~= nil, "the window says the history was thinned")
    t.ok(byKey(kids, "thin").text:find("48", 1, true) ~= nil, "with how many looks there are")
    local few, fewThinned = PW.Thin(pts, 100)
    t.eq(#few, 48)
    t.eq(fewThinned, false, "under the cap nothing is thinned")
end

tests["price chart window: the doors read an item from a link or a bare number"] = function(t)
    if type(PW) ~= "table" then return t.ok(false, "no UI/PriceChartWindow.lua") end
    t.eq(PW.ClickId("|Hitem:2589:0:0:0|h[Linen Cloth]|h"), 2589, "a shift-clicked link")
    t.eq(PW.ClickId("2589"), 2589, "a bare item number")
    t.eq(PW.ClickId("linen"), nil, "a name alone is not read as an item")
    t.eq(PW.LinkName("|Hitem:2589:0:0:0|h[Linen Cloth]|h"), "Linen Cloth", "the link's own name")
    t.eq(PW.LinkName("2589"), nil, "a bare number names nothing")
end

tests["price chart window module: Show draws the chart from the history the searches kept"] = function(t)
    if type(PW) ~= "table" then return t.ok(false, "no UI/PriceChartWindow.lua") end
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setRealm("Old Blanchy")
    c.setFaction("Horde")
    c.setClock(1000)
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    AL.Declare(k, d)
    local api = PW.Declare(k, d)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    c.auctionResult(2589, { unitPrice = 100 })
    c.setClock(1000 + 700)
    c.auctionResult(2589, { unitPrice = 150 })
    t.eq(api.Show(2589, "Linen Cloth"), true, "the window opens on a kept item")
    local win = c.kitWindows()[PW.ID]
    t.ok(win and win.shown == true, "the fake drew it, shown")
    t.eq(api.Open(), true, "the Flow windows door reopens the last item")
end

tests["price chart window module: the chart word opens what it is handed"] = function(t)
    if type(PW) ~= "table" then return t.ok(false, "no UI/PriceChartWindow.lua") end
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setRealm("Old Blanchy")
    c.setFaction("Horde")
    c.setClock(1000)
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    AL.Declare(k, d)
    PW.Declare(k, d)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    d.commands.chart("|Hitem:2589:0:0:0|h[Linen Cloth]|h")
    local win = c.kitWindows()[PW.ID]
    t.ok(win and win.shown == true, "the word opened the window (no history: the no-looks words)")
end

tests["price chart window module: Alt + click opens the chart, the other modified clicks do not"] = function(t)
    if type(PW) ~= "table" then return t.ok(false, "no UI/PriceChartWindow.lua") end
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setRealm("Old Blanchy")
    c.setFaction("Horde")
    c.setClock(1000)
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    AL.Declare(k, d)
    PW.Declare(k, d)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    c.auctionResult(2589, { unitPrice = 100 })
    local link = "|Hitem:2589:0:0:0|h[Linen Cloth]|h"
    local function chartShown()
        local win = c.kitWindows()[PW.ID]
        if win then return win.shown == true end
        return false
    end
    t.eq(chartShown(), false, "no click yet: the chart stands closed")
    t.eq(c.modifiedItemClick(link, false, false, true), 1, "the click reached the window's handler")
    t.eq(chartShown(), false, "Shift + click does not open the chart")
    c.modifiedItemClick(link, true, true, false)
    t.eq(chartShown(), false, "Alt + Ctrl + click does not open the chart")
    c.modifiedItemClick("|Hspell:1459:0|h[Arcane Intellect]|h", true, false, false)
    t.eq(chartShown(), false, "Alt + click on a link that is not an item does not open the chart")
    k.settings:set(PC.CLICK_SETTING, false)
    c.modifiedItemClick(link, true, false, false)
    t.eq(chartShown(), false, "with the chart click setting off, Alt + click does not open the chart")
    k.settings:set(PC.CLICK_SETTING, true)
    c.modifiedItemClick(link, true, false, false)
    t.eq(chartShown(), true, "Alt + click alone opens the chart")
end

return tests
