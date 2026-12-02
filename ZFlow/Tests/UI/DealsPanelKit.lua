local _, ns = ...

-- The Deals tab's panel (E-38): the session's deals from Items/Trader.lua
-- as kit parts — one row a deal with its cost and gain, the data's own
-- advice lines under it, and one empty line before any deal. The tab on
-- Blizzard's auction frame is the lead's CLIENT NEED; this file tests the
-- parts and the module surface the tab reads (Parts, On). Fake client.
-- Look only: clicking a row does nothing, and nothing here buys.
-- Not tested in game.
--
-- Fails before the change: ns.DealsPanel is nil.

local DP = ns.DealsPanel
local T = ns.Trader
local tests = {}

local VENDOR = { id = 2589, name = "Linen Cloth", kind = "vendor", qty = 3, cost = 30, gain = 90, limit = 40 }
local RESELL = { id = 858, name = "Lesser Healing Potion", kind = "resell", qty = 1, cost = 100, gain = 400, limit = 250, usual = 500 }

local function byKey(kids, key)
    for _, p in ipairs(kids or {}) do
        if p.key == key then return p end
    end
    return nil
end

tests["deals parts: a deal row carries its cost and gain, with the advice under it"] = function(t)
    local kids = DP.Parts({ VENDOR, RESELL }, ns.Prices.Coin)
    -- Larger gain first (Items/TraderRows, Flow Trader.lua :182-191).
    local first = byKey(kids, "deal2")
    t.eq(first and first.text, T.Plain(T.Line(VENDOR, ns.Prices.Coin)), "the trader's own sentence: how many, cost, vendor price, gain")
    t.eq(first and first.tone, "good", "a vendor deal's gain is certain")
    local tips = T.TipLines(VENDOR, ns.Prices.Coin)
    t.eq(byKey(kids, "deal2tip1").text, tips[1], "the data's own advice, in its words")
    local second = byKey(kids, "deal1")
    t.eq(second and second.text, T.Plain(T.Line(RESELL, ns.Prices.Coin)), "one of it: the count and the usual price too")
    t.eq(second and second.tone, "warn", "a resell gain is a guess (Flow's gold \"about +\")")
    local rtips = T.TipLines(RESELL, ns.Prices.Coin)
    t.eq(byKey(kids, "deal1tip1").text, rtips[1])
    t.eq(byKey(kids, "deal1tip2").text, rtips[2], "both of a resell deal's advice lines")
    t.ok(ns.Kit.Window({ id = "dealsPanel", title = "x", children = kids }) ~= nil, "the kit takes the parts")
end

tests["deals parts (E-38 fix): a note line heads the list"] = function(t)
    local kids = DP.Parts({ VENDOR, RESELL }, ns.Prices.Coin, { followed = true })
    t.eq(kids[1].key, "note")
    t.eq(kids[1].text, ns.TraderRows.SOME:format(2))
end

tests["deals parts (E-38 fix): at most ten rows, then how many more"] = function(t)
    local many = {}
    for i = 1, 12 do many[i] = { id = 100 + i, name = "Thing " .. i, kind = "vendor", qty = 1, cost = 1, gain = 100 - i, limit = 2 } end
    local kids = DP.Parts(many, ns.Prices.Coin, { followed = true })
    t.ok(byKey(kids, "deal10") ~= nil, "the tenth row")
    t.eq(byKey(kids, "deal11"), nil, "no eleventh")
    t.eq(byKey(kids, "more") and byKey(kids, "more").text, ns.TraderRows.Foot(2))
    t.eq(byKey(DP.Parts({ VENDOR }, ns.Prices.Coin, { followed = true }), "more"), nil, "all shown: no more line")
end

tests["deals parts (E-38 fix): the empty states say why and when"] = function(t)
    local kids = DP.Parts({}, ns.Prices.Coin, { followed = false })
    t.eq(#kids, 1)
    t.eq(kids[1].text, ns.TraderRows.NOT_FOLLOWED, "searches not followed on this client")
    t.eq(DP.Parts({}, ns.Prices.Coin, { followed = true })[1].text, DP.EmptyText(), "no search read yet")
    local ago = DP.Parts({}, ns.Prices.Coin, { followed = true, ago = "5 min" })[1].text
    t.ok(ago:find("5 min ago", 1, true) ~= nil, "when the last search was read: " .. ago)
    t.ok(ago:find("half its usual price", 1, true) ~= nil, "and the half, from the constant")
end

tests["deals parts: no deals is the one empty line, and the half follows the constant"] = function(t)
    local kids = DP.Parts({}, ns.Prices.Coin)
    t.eq(#kids, 1)
    t.eq(kids[1].text, DP.EmptyText())
    t.ok(kids[1].text:find("half its usual price", 1, true) ~= nil,
        "Trader.DEAL is " .. tostring(T.DEAL) .. ": the line says half")
    t.eq(DP.Parts(nil, ns.Prices.Coin)[1].text, DP.EmptyText(), "no list reads the same")
end

tests["deals module: Parts reads the trader's deals; On follows its switch"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setClock(5000)
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    T.Declare(k, ns.diag)
    local api = DP.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    t.eq(api.on(), true, "the trader runs unless its switch says nothing (trader.off, default false)")
    local kids = api.parts()
    t.eq(kids and kids[1] and kids[1].text, DP.EmptyText(), "no searches yet: the empty line")
    c.auctionRows(2589, { { unit = 100000, qty = 1 } })
    c.setClock(5300)
    kids = api.parts()
    t.ok(kids and kids[1] and kids[1].text:find("ago", 1, true) ~= nil,
        "after a search with no deal: when it was read: " .. tostring(kids and kids[1] and kids[1].text))
    k.settings:set(T.SETTING, true)
    t.eq(api.on(), false, "the switch on: no tab")
    t.eq(api.parts(), nil, "and no parts")
end

return tests
