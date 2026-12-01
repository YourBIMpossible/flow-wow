local _, ns = ...

-- FLOW-PARITY E-36 (b)(c)(d) (lead sections 1117 and 1119; Zen-3's PLAN 2,
-- from-zen RESULTS ~:13475-13494; Flow Modules/Items/Posting.lua b657e6e5
-- :16-21, :360-375): the deposit of each of the player's own posts is read
-- from the game (client.watchAuctionPosts) and kept as the item's last
-- deposit; an expired auction adds that deposit to what was lost, only when
-- it is known (never estimated, section 611). The verdict gets what was
-- lost: an item whose deposits now cost more than the auction would gain
-- leaves the auction list, and the Disposition rule auctionGaveUp sells it,
-- in our own words. A sale clears it; `auctions forget` empties the record.
-- Made-up items and prices.
-- Fails before: lost was always 0 and nothing read the deposit.
local tests = {}
local Po = ns.Posting

tests["posting E-36: a deposit kept; an expired post adds it to lost only when known"] = function(t)
    if type(Po.Deposit) ~= "function" then return t.ok(false, "no Posting.Deposit") end
    t.eq(Po.Deposit(nil, 300), { expired = 0, sold = 0, deposit = 300 })
    t.eq(Po.Deposit({ expired = 2, sold = 1 }, 300), { expired = 2, sold = 1, deposit = 300 })
    t.eq(Po.Deposit({ expired = 2, sold = 1, deposit = 300 }, nil), nil, "a deposit not said: nothing to save")
    t.eq(Po.Deposit(nil, -5), nil)
    local known = Po.Note({ expired = 0, sold = 0, deposit = 300 }, "expired")
    t.eq(known, { expired = 1, sold = 0, deposit = 300, lost = 300, paid = 1 })
    t.eq(Po.Note(known, "expired"), { expired = 2, sold = 0, deposit = 300, lost = 600, paid = 2 })
    t.eq(Po.Note(nil, "expired"), { expired = 1, sold = 0 }, "no deposit known: lost does not grow")
    t.eq(Po.Note({ expired = 2, sold = 0, deposit = 300, lost = 600, paid = 2 }, "sold"),
        { expired = 0, sold = 1, deposit = 300 }, "a sale clears what was lost")
end

-- Linen: seen 5s, asks 4s; a vendor pays 13c. Gain for one = 400*0.95-13 = 367.
local BAG = { { key = 2589, name = "Linen Cloth", quality = 1, count = 1, sellPrice = 13, classID = 7 } }
local function decide() return { action = "keep", rule = "notGear", generic = true } end
local function seen(key) if key == 2589 then return { price = 500, at = 1000 } end return nil end

tests["posting E-36: the verdict gets what was lost; past the gain the row leaves the list"] = function(t)
    if type(Po.GaveUp) ~= "function" then return t.ok(false, "no Posting.GaveUp") end
    t.eq(#Po.List(BAG, decide, seen), 1, "nothing lost: listed")
    local small = { [2589] = { expired = 1, sold = 0, deposit = 30, lost = 30, paid = 1 } }
    local rows = Po.List(BAG, decide, seen, small)
    t.eq(#rows, 1, "a little lost: still listed")
    if rows[1] then t.eq(rows[1].gain, 367 - 30 - 30, "the gain less what was lost and the next deposit") end
    local big = { [2589] = { expired = 2, sold = 0, deposit = 200, lost = 400, paid = 2 } }
    t.eq(#Po.List(BAG, decide, seen, big), 0, "lost past the gain: off the list")
    t.eq(Po.GaveUp(BAG, seen, big), { [2589] = { expired = 2 } })
    t.eq(Po.GaveUp(BAG, seen, small), {}, "not yet")
    t.eq(Po.GaveUp(BAG, function() return nil end, big), {}, "no price seen: not judged")
    t.eq(Po.GaveUp(BAG, seen, { [2589] = { expired = 3, sold = 0 } }), {}, "deposits not known: never judged")
end

tests["posting E-36: the rule sells an item that gave up, with the reason"] = function(t)
    local D = ns.Disposition
    local item = { key = 2589, name = "Linen Cloth", quality = 1, count = 1, sellPrice = 13, classID = 7 }
    local d = D.Decide(item, { auctionGaveUp = { [2589] = { expired = 2 } } })
    t.eq(d.action, "sell")
    t.eq(d.rule, "auctionGaveUp")
    t.eq(d.reason, Po.GAVE_UP:format(2))
    t.ok(not Po.GAVE_UP:find("Flow", 1, true), "our own words")
    local other = D.Decide(item, {})
    t.ok(other.rule ~= "auctionGaveUp", "nothing given up: not this rule")
end

tests["posting E-36: the tooltip says what was lost, or that the deposits are not known"] = function(t)
    if type(Po.Deposit) ~= "function" then return t.ok(false, "no Posting.Deposit") end
    local row = { id = 2589, each = 400, seen = 500, seenAt = 1000 }
    local base = Po.TipLine(row, 1000, 2)
    t.eq(Po.TipLine(row, 1000, 2, { expired = 2, sold = 0 }), base .. Po.DEPOSITS_UNKNOWN)
    t.eq(Po.TipLine(row, 1000, 2, { expired = 2, sold = 0, lost = 600, paid = 2, deposit = 300 }),
        base .. Po.DEPOSITS_LOST:format(ns.Prices.Coin(600)))
    t.eq(Po.TipLine(row, 1000, 0, nil), Po.TipLine(row, 1000, 0), "nothing unsold: as before")
end

return tests
