local _, ns = ...

-- Tests for E-56 (lead section 1174 item 1; ZFlow/UI/ProfDock.lua): the
-- "Needs materials" rows of the profession window fold out to what to
-- buy for one craft, from Items/ProfPlan.lua's CheapestToBuy read.
-- The fold-out is closed until the row is clicked; its rows are the
-- missing materials, priced ones first by what they cost, the ones
-- with no price seen last and saying so; the total is the read's own
-- total, and only when the read has one. Look only: nothing here
-- buys or bids.
--
-- The read counts what is missing against the bags, and against the
-- bank too once a bank has been seen (its own words,
-- Items/ProfPlan.lua). Batch 17 closed the bank-counting follow-up
-- the first cut of these tests named as open: a recipe the seen bank
-- covers in full stands in "After one bank trip" and has no buy
-- fold-out at all, and a partly covered recipe's fold-out lists only
-- what is still missing after bags and bank. Two tests below pin
-- both halves.
-- Every recipe, item and price here is made up.

local tests = {}

local function D() return ns.ProfDock end

-- Items: 1 Test Bar (100), 2 Test Cloth (10), 3 Test Thread (5),
-- 4 Test Gem (no price seen).
local NAMES = { [1] = "Test Bar", [2] = "Test Cloth", [3] = "Test Thread", [4] = "Test Gem" }
local PRICES = { [1] = 100, [2] = 10, [3] = 5 }
local BOOK = {
    ["Test Buckle"] = { profession = "Blacksmithing", makes = 50, mats = { [1] = 2 } },
    ["Test Charm"] = { profession = "Blacksmithing", makes = 51, mats = { [1] = 1, [2] = 3, [4] = 2 } },
    ["Test Multi"] = { profession = "Blacksmithing", makes = 52, mats = { [1] = 2, [2] = 1, [3] = 4 } },
    ["Test Ready"] = { profession = "Blacksmithing", makes = 53, mats = { [3] = 1 } },
    ["Test Banked"] = { profession = "Blacksmithing", makes = 54, mats = { [1] = 2 } },
}
local COLOURS = {}
for name in pairs(BOOK) do COLOURS[name] = { optimal = { lo = 40, hi = 60 } } end

local function input(over)
    local i = {
        prof = "Blacksmithing", skill = 50, max = 75,
        book = BOOK, colours = COLOURS, bags = { [1] = 1, [3] = 1 }, bank = {},
        price = function(item) return PRICES[item] end,
        name = function(item) return NAMES[item] end,
    }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

local function only(name)
    return { [name] = BOOK[name] }
end

local function keyed(view, key)
    for _, part in ipairs(view.children) do if part.key == key then return part end end
    return nil
end

local function anyBuy(view)
    for _, part in ipairs(view.children) do
        if tostring(part.key):find("buy", 1, true) then return part.key end
    end
    return nil
end

tests["prof dock buy: what to buy for one craft, priced first, no price known said in words"] = function(t)
    if type(D().BuyList) ~= "function" then return t.ok(false, "ProfDock.BuyList") end
    local buy = D().BuyList(input(), "Test Charm")
    t.ok(buy ~= nil, "a short recipe folds out")
    if not buy then return end
    t.eq(buy.recipe, "Test Charm")
    t.eq(#buy.rows, 2, "the bar is held; the cloth and the gems are missing")
    t.eq(buy.rows[1].item, 2)
    t.eq(buy.rows[1].count, 3)
    t.eq(buy.rows[1].cost, 30, "three cloth at 10")
    t.eq(buy.rows[2].item, 4, "the unpriced material comes last")
    t.eq(buy.rows[2].count, 2)
    t.eq(buy.rows[2].cost, nil, "no price seen: never guessed")
    t.eq(buy.cost, nil, "one material unpriced: the read gives no total")
end

tests["prof dock buy: priced rows by what they cost, and the total is the read's"] = function(t)
    if type(D().BuyList) ~= "function" then return t.ok(false, "ProfDock.BuyList") end
    local buy = D().BuyList(input(), "Test Multi")
    t.ok(buy ~= nil)
    if not buy then return end
    t.eq(#buy.rows, 3)
    t.eq(buy.rows[1].item, 2, "one cloth at 10 first")
    t.eq(buy.rows[1].cost, 10)
    t.eq(buy.rows[2].item, 3, "three thread at 5")
    t.eq(buy.rows[2].cost, 15)
    t.eq(buy.rows[3].item, 1, "one bar at 100 last")
    t.eq(buy.rows[3].cost, 100)
    t.eq(buy.cost, 125, "the read's total for the missing materials")
end

tests["prof dock buy: nothing to buy when the bags make it, the recipe is unknown, or there is no read"] = function(t)
    if type(D().BuyList) ~= "function" then return t.ok(false, "ProfDock.BuyList") end
    t.eq(D().BuyList(input(), "Test Ready"), nil, "the bags make it: no fold-out")
    t.eq(D().BuyList(input(), "Test Unknown"), nil)
    t.eq(D().BuyList(nil, "Test Charm"), nil)
    t.eq(D().BuyList(input({ book = "x" }), "Test Charm"), nil)
end

tests["prof dock buy: a recipe the seen bank covers in full has no fold-out"] = function(t)
    if type(D().BuyList) ~= "function" then return t.ok(false, "ProfDock.BuyList") end
    -- Batch 17: the read counts the seen bank, so a recipe the bank
    -- covers in full drops off the buy list — nothing is left to buy
    -- for it, and the row stands in "After one bank trip".
    local i = input({ book = only("Test Banked"), bags = { [3] = 1 }, bank = { [1] = 5 }, bankAt = 100 })
    t.eq(D().Rows(i)[1].group, 2, "the group says the bank covers it")
    t.eq(D().BuyList(i, "Test Banked"), nil, "nothing to buy: no fold-out")
end

tests["prof dock buy: a partly covered recipe folds out only what is still missing"] = function(t)
    if type(D().BuyList) ~= "function" then return t.ok(false, "ProfDock.BuyList") end
    -- Test Banked needs two bars; the bags hold none and the seen
    -- bank holds one, so one bar is still to buy.
    local i = input({ book = only("Test Banked"), bags = { [3] = 1 }, bank = { [1] = 1 }, bankAt = 100 })
    t.eq(D().Rows(i)[1].group, 3, "bags plus bank fall short: needs materials")
    local buy = D().BuyList(i, "Test Banked")
    t.ok(buy ~= nil, "the fold-out opens for the rest")
    if not buy then return end
    t.eq(#buy.rows, 1)
    t.eq(buy.rows[1].item, 1)
    t.eq(buy.rows[1].count, 1, "one bar still missing after bags and bank")
    t.eq(buy.rows[1].cost, 100, "one bar at 100")
    t.eq(buy.cost, 100, "the total counts the one bar only")
end

tests["prof dock buy: the fold-out is closed until the row is opened"] = function(t)
    local i = input({ book = only("Test Buckle") })
    local rows = D().Rows(i)
    t.eq(rows[1].group, 3)
    local closed = D().View({ prof = "Blacksmithing", rows = rows,
        next = D().Next({}, "no materials", nil, i) })
    t.eq(anyBuy(closed), nil, "no buy lines stand in the closed window")
    local buy = D().BuyList(i, "Test Buckle")
    local open = D().View({ prof = "Blacksmithing", rows = rows, buy = buy,
        next = D().Next({}, "no materials", nil, i) })
    local line = keyed(open, "row1buy1")
    t.ok(line ~= nil, "the buy line stands under the row that was opened")
    if not line then return end
    t.eq(line.text, "1 Test Bar")
    t.ok(line.right ~= nil and line.right ~= "", "its cost in coins at the right")
    local total = keyed(open, "row1buyTotal")
    t.ok(total ~= nil and total.text:find("To buy all of it:", 1, true) ~= nil,
        "the total line: " .. tostring(total and total.text))
    t.ok(ns.Kit.Window(open) ~= nil, "the kit takes the view with the fold-out open")
end

tests["prof dock buy: an unpriced material says so, and there is no total to give"] = function(t)
    local i = input({ book = only("Test Charm") })
    local rows = D().Rows(i)
    local buy = D().BuyList(i, "Test Charm")
    local v = D().View({ prof = "Blacksmithing", rows = rows, buy = buy,
        next = D().Next({}, "no materials", nil, i) })
    t.eq(keyed(v, "row1buy2").sub, D().BUY_NO_PRICE, "the gem line says no price is known")
    t.eq(keyed(v, "row1buyTotal").text, D().BUY_TOTAL_UNKNOWN,
        "no total is claimed over an unpriced material")
end

tests["prof dock buy: the click stands on the needs line, and the height counts the fold-out"] = function(t)
    local i = input({ book = only("Test Buckle") })
    local rows = D().Rows(i)
    local click = function() end
    rows[1].onBuy = click
    local buy = D().BuyList(i, "Test Buckle")
    local v = D().View({ prof = "Blacksmithing", rows = rows, buy = buy,
        next = D().Next({}, "no materials", nil, i) })
    t.eq(keyed(v, "row1need").onClick, click, "the needs line carries the click that opens the fold-out")
    t.eq(keyed(v, "row1need").tooltip, D().BUY_HINT, "and says so on hover")
    t.eq(keyed(v, "row1").onClick, nil, "the recipe row itself stays a line of text, not a button")
    t.eq(v.height, D().Height(rows, {}, { buy = { rows = 1, lines = 1 } }),
        "the view stands as tall as the height with the fold-out says")
    local bare = D().View({ prof = "Blacksmithing", rows = D().Rows(i),
        next = D().Next({}, "no materials", nil, i) })
    t.eq(keyed(bare, "row1need").onClick, nil, "no click was attached: none is drawn")
end

tests["prof dock buy: the plain panel says what to buy for the open recipe"] = function(t)
    local i = input({ book = only("Test Buckle") })
    local rows = D().Rows(i)
    local buy = D().BuyList(i, "Test Buckle")
    local plain = D().Plain({ prof = "Blacksmithing", rows = rows, buy = buy,
        next = D().Next({}, "no materials", nil, i) })
    local itemLine, totalLine = nil, nil
    for _, p in ipairs(plain) do
        if p.text:find("1 Test Bar:", 1, true) then itemLine = p.text end
        if p.text:find("To buy all of it:", 1, true) then totalLine = p.text end
    end
    t.ok(itemLine ~= nil, "the material and its cost: " .. tostring(itemLine))
    t.ok(totalLine ~= nil, "the total line stands in the plain panel too")
end

return tests
