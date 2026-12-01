local _, ns = ...

-- Auction posting advice (S3, Items/Posting.lua), end to end, on the whole
-- add-on loaded on a fake client. The real entries: the auctions word
-- (<slash> auctions) lists what in the bags is worth the auction house,
-- from prices in the player's own searches (c.auctionResult, kept by
-- Items/AuctionLog.lua); the item tooltip gets the price to ask; the
-- game's own expired and sold lines (CHAT_MSG_SYSTEM) count unsold
-- auctions. Advice only: nothing posts, sells or equips. Made-up realm
-- and items. Not tested in game.
--
-- The numbers: one look at 50s for a grey fang the vendor pays 4c for.
-- Ask = 50s less one silver = 49s; gain for 2 = (4900 * 0.95 - 4) * 2 =
-- 9302c = 93s.

local tests = {}

local FANG, SCRAP, LINEN = 97, 2934, 2589
local INFO = {
    [FANG] = { name = "Broken Fang", quality = 0, sellPrice = 4 },
    [SCRAP] = { name = "Ruined Leather Scraps", quality = 0, sellPrice = 1 },
    [LINEN] = { name = "Linen Cloth", quality = 1, sellPrice = 13, classID = 7, subclassID = 5 },
}
local NOW = 1700000000

-- opts.realm: false for no realm read; opts.account: the account's saved table.
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {})
    c.setSaved(ns.id.charDB, {})
    c.setScreen(1024, 768)
    c.setClock(NOW)
    if opts.realm ~= false then c.setRealm("Realm1") end
    c.setFaction("Horde")
    c.setItemInfo(INFO)
    c.setBagItems({ { item = FANG, count = 2 }, { item = SCRAP, count = 1 }, { item = LINEN, count = 1 } })
    c.setGlobalText("ERR_AUCTION_EXPIRED_S", "Your auction of %s has expired.")
    c.setGlobalText("ERR_AUCTION_SOLD_S", "A buyer has been found for your auction of %s.")
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

-- The words the auctions word prints, as typed (names in their quality
-- colour, Items/Present.lua Tint).
local function rawWord(c)
    for i = #c.printed, 1, -1 do c.printed[i] = nil end
    c.slashes[ns.id.slash]("auctions")
    local out = {}
    for i, l in ipairs(c.printed) do out[i] = l end
    return out
end

-- The same with the colour codes taken off, to compare the words.
local function word(c)
    local out = rawWord(c)
    for i, l in ipairs(out) do out[i] = ns.ItemPresent.Plain(l) end
    return out
end

local function tip(c, link)
    for _, l in ipairs(c.showItemTooltip(link)) do
        if type(l.text) == "string" and l.text:sub(1, 13) == "Auction: ask " then return l.text end
    end
    return nil
end

local FOOT = "Posting is yours, in the auction window: " .. ns.id.title .. " posts nothing."
local FANG_ROW = "2 x Broken Fang: ask 49s each (seen 50s, 0 min ago; a vendor pays 4c;"
    .. " about +93s over vendoring, the deposit not counted)"

local function noneActs(t, c)
    t.eq(#c.soldSlots, 0, "nothing sold")
    t.eq(c.equipCalls, 0, "nothing equipped")
end

tests["posting e2e: a searched price puts the item on the auctions word"] = function(t)
    local c = boot()
    c.auctionResult(FANG, { unitPrice = 5000, quantity = 3 })
    t.eq(word(c), {
        ns.id.title .. " Auctions: 1 thing(s) worth the auction house (from prices in your own searches)",
        FANG_ROW,
        FOOT,
    })
    -- The name is in the colour of its quality (poor: Kit.Quality(0)), one
    -- name, tinted once.
    local raw = rawWord(c)[2]
    t.ok(raw:find(ns.ItemPresent.Tint("Broken Fang", 0), 1, true) ~= nil, "the name carries its quality colour: " .. raw)
    noneActs(t, c)
end

tests["posting e2e: the tooltip gives the price to ask"] = function(t)
    local c = boot()
    c.auctionResult(FANG, { unitPrice = 5000 })
    t.eq(tip(c, FANG), "Auction: ask 49s each (1s under 50s, seen 0 min ago)")
    t.eq(tip(c, SCRAP), nil, "no price seen: no advice")
    noneActs(t, c)
end

tests["posting e2e: an expired line counts, a sale clears it"] = function(t)
    local c = boot()
    c.auctionResult(FANG, { unitPrice = 5000 })
    c.systemMessage("Your auction of Broken Fang has expired.")
    c.systemMessage("Your auction of Broken Fang has expired.")
    t.eq(word(c)[2], FANG_ROW .. " (unsold at least 2x)")
    -- E-36: no post seen, so the deposits are not known (never estimated).
    t.eq(tip(c, FANG), "Auction: ask 49s each (1s under 50s, seen 0 min ago) (unsold at least 2x)"
        .. ns.Posting.DEPOSITS_UNKNOWN)
    c.systemMessage("A buyer has been found for your auction of Broken Fang.")
    t.eq(word(c)[2], FANG_ROW)
    -- A name that is in neither the bags nor the priced items is passed over.
    c.systemMessage("Your auction of Nobody's Hat has expired.")
    t.eq(word(c)[2], FANG_ROW)
    noneActs(t, c)
end

tests["posting e2e: unknown prices are not guessed"] = function(t)
    -- No search seen: nothing to post, and the tooltip says nothing.
    local c = boot()
    t.eq(word(c), { ns.id.title .. " Auctions: 0 thing(s) to post", FOOT })
    t.eq(tip(c, FANG), nil)
    -- A price row that has no price records nothing.
    c.auctionResult(FANG, { unitPrice = "x" })
    t.eq(word(c), { ns.id.title .. " Auctions: 0 thing(s) to post", FOOT })
    -- The realm not read: a search is kept nowhere, so nothing is offered.
    local c2 = boot({ realm = false })
    c2.auctionResult(FANG, { unitPrice = 5000 })
    t.eq(word(c2), { ns.id.title .. " Auctions: 0 thing(s) to post", FOOT })
    noneActs(t, c2)
end

tests["posting e2e: the tooltip setting off takes the line away, the word stays"] = function(t)
    local c = boot({ account = { settings = { auction = { postAdvice = false } } } })
    c.auctionResult(FANG, { unitPrice = 5000 })
    t.eq(tip(c, FANG), nil)
    t.eq(word(c)[2], FANG_ROW)
end

-- FLOW-PARITY E-36 (lead sections 1117 and 1119): the deposit of the
-- player's own post (c.auctionPost, the game's own figure) is lost when the
-- auction expires; once what was lost and the next deposit pass what the
-- auction would gain, the item leaves the auctions word and the sell list
-- sells it, with the reason; a sale clears it; `auctions forget` empties the
-- record. Linen: seen 5s, asks 4s, gain 367c; a deposit of 3s.
-- Fails before: no deposit was read and lost was always 0.
local function linenRow(c)
    for _, l in ipairs(word(c)) do
        if l:find("Linen Cloth", 1, true) then return l end
    end
    return nil
end

local function sellRow(c, addon)
    local listing = ns.SellList.Listing(c, addon.store, nil, { status = ns.Reservations.NONE })
    for _, r in ipairs(listing.list.rows or {}) do
        if r.key == LINEN then return r end
    end
    return nil
end

tests["posting e2e E-36: lost deposits past the gain move the item from the auction list to the sell list"] = function(t)
    if type(ns.Posting.GaveUp) ~= "function" then return t.ok(false, "no Posting.GaveUp") end
    local c, addon = boot()
    c.auctionResult(LINEN, { unitPrice = 500 })
    t.ok(linenRow(c) ~= nil, "listed first")
    t.eq(sellRow(c, addon), nil, "not on the sell list")
    c.auctionPost(LINEN, 300, 1)
    c.systemMessage("Your auction of Linen Cloth has expired.")
    t.eq(linenRow(c), nil, "off the auctions word")
    local r = sellRow(c, addon)
    t.ok(r ~= nil, "on the sell list")
    if r then t.eq(r.reason, ns.Posting.GAVE_UP:format(1)) end
    c.systemMessage("A buyer has been found for your auction of Linen Cloth.")
    t.ok(linenRow(c) ~= nil, "a sale clears it: listed again")
    noneActs(t, c)
end

tests["posting e2e E-36: an expired auction whose deposit is not known moves nothing"] = function(t)
    if type(ns.Posting.GaveUp) ~= "function" then return t.ok(false, "no Posting.GaveUp") end
    local c, addon = boot()
    c.auctionResult(LINEN, { unitPrice = 500 })
    c.auctionPost(LINEN, nil, 1)
    c.systemMessage("Your auction of Linen Cloth has expired.")
    c.systemMessage("Your auction of Linen Cloth has expired.")
    t.ok(linenRow(c) ~= nil, "still listed")
    t.eq(sellRow(c, addon), nil, "not sold: no deposit guessed")
end

tests["posting e2e E-36: auctions forget empties the record, typed in any case"] = function(t)
    if type(ns.Posting.FORGOT) ~= "string" then return t.ok(false, "no Posting.FORGOT") end
    local c, addon = boot()
    c.auctionResult(LINEN, { unitPrice = 500 })
    c.auctionPost(LINEN, 300, 1)
    c.systemMessage("Your auction of Linen Cloth has expired.")
    for i = #c.printed, 1, -1 do c.printed[i] = nil end
    c.slashes[ns.id.slash]("auctions FORGET")
    t.eq(ns.ItemPresent.Plain(tostring(c.printed[1])), ns.id.title .. ": " .. ns.Posting.FORGOT:format(1))
    t.eq(addon.store:get("char", ns.Posting.UNSOLD), nil, "nothing kept")
    t.ok(linenRow(c) ~= nil, "listed again")
end

return tests
