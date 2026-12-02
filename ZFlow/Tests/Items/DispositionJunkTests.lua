local _, ns = ...

-- Fault 23 (owner, 2026-12-01): the sell list said "nothing to sell" over
-- bags holding vendor junk. One cause is here: Z-Flow's junk rule required
-- a sell price already read and above zero before it would decide a grey
-- item is junk. Upstream Flow decides on quality alone (Modules/Items/
-- Disposition.lua:633-636: quality == 0 -> sell "junk"); the price only
-- gates the sale itself, and a price of exactly 0 is the unsellable rule's
-- case (order 2, before junk). A price that has not been read yet must not
-- keep a grey item off the sell list.
--
-- Fails before: a grey item with no sellPrice read decides "keep"
-- (no rule matched).

local D = ns.Disposition
local tests = {}

tests["junk: a grey item is junk on its quality alone, price read or not"] = function(t)
    local noPrice = D.Decide({ key = 1, count = 2, quality = 0 }, {})
    t.eq(noPrice.action, "sell", "grey, price not read yet: sold")
    t.eq(noPrice.rule, "junk", "by the junk rule")
    local priced = D.Decide({ key = 1, count = 2, quality = 0, sellPrice = 4 }, {})
    t.eq(priced.action, "sell", "grey with a price: sold")
    t.eq(priced.rule, "junk", "by the junk rule")
    local white = D.Decide({ key = 1, count = 2, quality = 1 }, {})
    t.eq(white.action, "keep", "white with no price: not junk")
end

tests["junk: a grey the game says can't be sold stays kept"] = function(t)
    local d = D.Decide({ key = 1, count = 2, quality = 0, sellPrice = 0 }, {})
    t.eq(d.action, "keep", "price 0: kept")
    t.eq(d.rule, "unsellable", "by the unsellable rule, before junk")
end

tests["junk: a grey quest item is kept, not sold"] = function(t)
    local d = D.Decide({ key = 1, count = 1, quality = 0, sellPrice = 9, classID = 12 }, {})
    t.eq(d.action, "keep", "a quest item by its class: kept")
    t.eq(d.rule, "quest", "by the quest rule, before junk")
end

tests["junk: a grey profession material is kept, not sold"] = function(t)
    local c = { materials = { [2318] = { { prof = "Tailoring", what = "Linen Cloth" } } } }
    local d = D.Decide({ key = 2318, count = 3, quality = 0 }, c)
    t.eq(d.action, "keep", "a material of a profession you have: kept")
    t.eq(d.rule, "professionMaterial", "by the profession material rule")
    local ever = { everMaterials = { [2318] = "Tailoring" } }
    local d2 = D.Decide({ key = 2318, count = 3, quality = 0 }, ever)
    t.eq(d2.action, "keep", "a material of a profession you ever had: kept")
    t.ok(d2.rule ~= "junk", "not sold as junk")
end

tests["junk: a grey on the never-sell list is kept"] = function(t)
    local c = { choices = { never = { [1] = true } } }
    local d = D.Decide({ key = 1, count = 1, quality = 0 }, c)
    t.eq(d.action, "keep", "the player's own never-sell: kept")
    t.eq(d.rule, "neverSell", "by the never-sell rule, before junk")
end

return tests
