-- Auction buy step (parity row C-11, lead section 966 item 2): a quest item
-- the advice already names to buy at the auction house (Items/QuestBags.lua
-- Q.AuctionBuys) gets a route step at the nearest auctioneer this player has
-- seen (Nav/ServiceSeen.lua, N.Nearest "auction"). As Flow's
-- Modules/Quests/QuestBuy.lua :25-31 (QB.Steps: a "buy" step at an
-- auctioneer, only with a price seen there). Made-up places, test only.
-- Nothing here buys, bids or clicks. Not seen in game.
local _, ns = ...

local T = {}

local BUYS = { { item = "Gnoll Paw", quest = "Gnoll Trouble", left = 5, price = 140 } }
local NEAR = { kind = "auction", key = "Creature-0-1-2-3-8719-0", name = "Test Auctioneer",
               map = 1411, x = 0.5, y = 0.3, cont = 1, yards = 100 }

local function coin(c) return tostring(c) .. "c" end

T["auction buy step: names and constants"] = function(t)
    local AB = ns.AuctionBuyStep
    t.ok(type(AB) == "table", "ns.AuctionBuyStep")
    if not AB then return end
    t.eq(AB.NAME, "auctionBuyStep")
    t.eq(AB.SETTING, "nav.auctionBuyStep")
    t.eq(AB.KIND, "auctionBuy")
end

T["auction buy step: a buy and an auctioneer seen give a step there"] = function(t)
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    local s = AB.Of(BUYS, NEAR, coin)
    t.ok(type(s) == "table", "a step")
    if not s then return end
    t.eq(s.kind, AB.KIND)
    t.eq(s.label, AB.LABEL .. ": Test Auctioneer")
    t.eq(s.place.map, 1411); t.eq(s.place.x, 0.5); t.eq(s.place.y, 0.3); t.eq(s.place.cont, 1)
    t.eq(s.yards, 100)
    t.eq(s.detail, ns.QuestBags.AuctionText(BUYS, coin), "the advice's own line")
end

T["auction buy step: no buy, no auctioneer, or a bad place: no step"] = function(t)
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    t.eq(AB.Of({}, NEAR, coin), nil, "nothing to buy")
    t.eq(AB.Of(nil, NEAR, coin), nil, "no list")
    t.eq(AB.Of(BUYS, nil, coin), nil, "no auctioneer")
    t.eq(AB.Of(BUYS, { kind = "repair", map = 1411, x = 0.5, y = 0.3 }, coin), nil, "another kind")
    t.eq(AB.Of(BUYS, { kind = "auction", map = 1411, x = 2, y = 0.3 }, coin), nil, "off the map")
end

T["auction buy step: one from Questie says so"] = function(t)
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    local q = { kind = "auction", name = "Listed One", map = 1411, x = 0.4, y = 0.4, unvisited = true }
    local s = AB.Of(BUYS, q, coin)
    t.ok(s and s.unvisited == true, "unvisited")
    t.ok(s and s.label:find("(Questie)", 1, true) ~= nil, "marked in the label")
end

T["auction buy step: C-11 delta, a buy you cannot pay for even once gives no step"] = function(t)
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    t.eq(AB.Of(BUYS, NEAR, coin, 139), nil, "139 copper, one costs 140")
    t.ok(AB.Of(BUYS, NEAR, coin, 140) ~= nil, "enough for one")
    t.ok(AB.Of(BUYS, NEAR, coin, nil) ~= nil, "money not known: the step stands")
    local two = { { item = "A", quest = "Q", left = 1, price = 500 }, BUYS[1] }
    local s = AB.Of(two, NEAR, coin, 200)
    t.ok(s ~= nil, "one of two affordable")
end

T["auction buy step: C-11 delta, the help text says when the step appears"] = function(t)
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    local h = tostring(AB.HELP)
    t.ok(h:find("auction house", 1, true) ~= nil, "seen at the auction house")
    t.ok(h:find("vendor", 1, true) ~= nil, "no vendor sells it")
    t.ok(h:find("this map", 1, true) ~= nil, "an auctioneer on this map")
    t.ok(h:find("Questie", 1, true) ~= nil, "yours or Questie's")
    t.ok(h:find("buys nothing", 1, true) ~= nil, "it buys nothing")
    t.ok(h:find("afford", 1, true) ~= nil, "the can-pay gate")
    t.ok(h:find("only when there is no trainer stop", 1, true) ~= nil, "only when there is no trainer stop")
end

return T
