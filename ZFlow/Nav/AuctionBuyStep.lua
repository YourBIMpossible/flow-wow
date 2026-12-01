local _, ns = ...

-- AuctionBuyStep (parity row C-11, lead section 966 item 2): a quest item
-- the advice already names to buy at the auction house (Items/QuestBags.lua
-- Q.AuctionBuys: an open objective's item with an auction price this player
-- saw and no vendor price) gets a route step at the nearest auctioneer:
-- one this character has seen (Nav/ServiceSeen.lua, kind "auction"), or one
-- the player's own Questie lists, through N.Nearest as Nav/RepairStep.lua.
-- With no auctioneer known on this map, no step: the advice line stays.
--
-- Flow: Modules/Quests/QuestBuy.lua :25-31 (QB.Steps): a "buy" step at an
-- auctioneer, made only with a price seen there. Flow's step is optional
-- (kept by its planner only near your way, and once you can pay); Z-Flow has
-- no such planner, so here it stands only while an auctioneer is on the map
-- you are on. Its can-pay gate is kept (section 993): with your money known
-- (c.money), a buy you cannot pay for even once at the seen price is dropped.
-- The arrow's call (after the trainer stops, before a flight path to learn)
-- is a LEAD NEED: UI/Arrow.lua is lead-held.
--
-- LOOK ONLY. Nothing here buys, bids, clicks or opens anything.
--
-- Pure parts:
--   step = AuctionBuyStep.Of(buys, near, coin, money)   nil with nothing to buy or no place
--     money your copper, or nil when not known (then no gate)
--     buys  Q.AuctionBuys' list { { item, quest, left, price } }
--     near  N.Nearest("auction", ...) { kind, name, map, x, y, cont, yards, unvisited }
--     step  { kind, label, name, place = { cont, map, x, y }, radius, yards,
--             detail (the advice's own line), unvisited }
-- Module: ns.use("auctionBuyStep") -> { Step }. Setting "nav.auctionBuyStep"
-- (bool, account, default true). Not seen in game.

local AB = {}
ns.AuctionBuyStep = AB

AB.NAME = "auctionBuyStep"
AB.SETTING = "nav.auctionBuyStep"
AB.KIND = "auctionBuy"
AB.NEAR_KIND = "auction"
AB.LABEL = "Auction house"
AB.MARK = " (Questie)"
AB.RADIUS = 10
AB.HELP = "Adds a step to an auctioneer when a quest needs an item you have seen at the auction house, "
    .. "no vendor sells it, you can afford at least one, and an auctioneer you have met (or one Questie "
    .. "lists) is on this map, and only when there is no trainer stop. It buys nothing."

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function share(v)
    return finite(v) and v >= 0 and v <= 1
end

local function labelMax()
    local N = ns.Nav
    if N and N.Waypoint and N.Waypoint.LABEL_MAX then return N.Waypoint.LABEL_MAX end
    return 40
end

-- The buys you can pay for at least once; all of them when money is not known.
function AB.Affordable(buys, money)
    if not finite(money) then return buys end
    local out = {}
    for _, b in ipairs(buys) do
        if type(b) == "table" and finite(b.price) and b.price <= money then out[#out + 1] = b end
    end
    return out
end

function AB.Of(buys, near, coin, money)
    if type(buys) ~= "table" then return nil end
    buys = AB.Affordable(buys, money)
    if #buys == 0 then return nil end
    if type(near) ~= "table" or near.kind ~= AB.NEAR_KIND or near.map == nil then return nil end
    if not (share(near.x) and share(near.y)) then return nil end
    local mark = ""
    if near.unvisited == true then mark = AB.MARK end
    local label = AB.LABEL .. mark
    local name
    if type(near.name) == "string" and near.name ~= "" then name = near.name end
    if name then
        local long = AB.LABEL .. ": " .. name .. mark
        if #long <= labelMax() then label = long end
    end
    local step = {
        kind = AB.KIND, label = label, name = name,
        place = { cont = near.cont, map = near.map, x = near.x, y = near.y },
        radius = AB.RADIUS,
    }
    if finite(near.yards) and near.yards >= 0 then step.yards = near.yards end
    if near.unvisited == true then step.unvisited = true end
    local Q = ns.QuestBags
    if type(Q) == "table" and type(Q.AuctionText) == "function" and type(coin) == "function" then
        step.detail = Q.AuctionText(buys, coin)
    end
    return step
end

function AB.Declare(k)
    local api = {}
    local ctx

    function api.step()
        if not ctx then return nil end
        if ctx.settings and ctx.settings:get(AB.SETTING) == false then return nil end
        local okU, bags = pcall(ctx.use, "questBags")
        if not okU or type(bags) ~= "table" or type(bags.AuctionBuys) ~= "function" then return nil end
        local okB, buys = pcall(bags.AuctionBuys)
        if not okB or type(buys) ~= "table" or #buys == 0 then return nil end
        local N = ns.Nav
        if not (N and type(N.Nearest) == "function") then return nil end
        local okN, near = pcall(N.Nearest, AB.NEAR_KIND, ctx.client, ctx.store, ctx.use)
        if not okN then return nil end
        local coin
        if ns.Prices then coin = ns.Prices.Coin end
        local money
        if ctx.client and type(ctx.client.money) == "function" then
            local okM, m = pcall(ctx.client.money)
            if okM then money = m end
        end
        return AB.Of(buys, near, coin, money)
    end

    k:Setting({ key = AB.SETTING, scope = "account", type = "bool", default = true,
        label = "Auction house step for quest items", group = "travel.route",
        help = AB.HELP,
        synonyms = { "auction", "auctioneer", "buy", "quest item", "route", "step" } })

    k:Module({
        name = AB.NAME,
        needs = { "client", "store", "settings" },
        provides = { Step = api.step },
        start = function(c) ctx = c end,
        stop = function() ctx = nil end,
    })
    return api
end

ns.auctionBuyStep = AB.Declare(ns)
