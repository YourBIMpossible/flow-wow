local _, ns = ...

-- S3 slices 1-3: what in your bags is worth the auction house, the price to
-- ask and the gain over a vendor; slice 2 puts that advice on the item
-- tooltip (setting auction.postAdvice); slice 3 counts the auctions that
-- came back unsold, from the game's own lines (CHAT_MSG_SYSTEM), and a sale
-- clears the count, as legacy did. A count is a floor ("at least"): a line
-- missed (another addon, a reload, a fight) is not counted. Legacy Flow's Modules/Items/Posting.lua
-- (0.35.214) and Disposition's WorthAuction, its pure rules ported
-- verbatim. Research: WoW/from-plexy/RESEARCH-posting.md.
--
-- ADVICE ONLY (§156 §8). Nothing here posts, confirms, cancels, picks a
-- duration or moves items: the player posts, if at all, in the game's own
-- auction window. Prices come only from the player's own searches
-- (Items/AuctionLog.lua); an item with no seen price is not listed.
--
--   Posting.Price(seen, undercut, min) -> copper each to ask, or nil
--   Posting.Verdict(each, vendor, count, lost, deposit, cut) -> "post"|"vendor", left
--   Posting.WorthAuction(ahPrice, vendorPrice) -> bool
--   Posting.Candidate(decision, item) -> bool   (also the trader's, S2)
--   Posting.List(bag, decide, seen) -> rows
--   Posting.Lines(rows, now, title, max, unsold) -> lines
--                    unsold: itemID -> how many came back unsold, or nil
--   Posting.TipLine(row, now, unsold) -> text, r, g, b; or nil
--   Posting.Note(record, outcome) -> the new { expired, sold }, or nil
--   Posting.Declare(k, diag) -> api   (api.runs(), api.tipBuilds())
--
-- FLOW-PARITY E-36 (b)(c)(d) (lead sections 1117 and 1119; Flow
-- Modules/Items/Posting.lua b657e6e5:16-21, :360-375). The deposit of each
-- of the player's own posts is the game's own figure (client.watchAuctionPosts,
-- Core/Client.lua); it is kept as the item's last deposit. An expired auction
-- adds that deposit to lost, only when it is known: no deposit is ever
-- estimated (owner section 611), and an expired one whose deposit is not
-- known leaves lost as it was (the tooltip says the deposits are not known).
-- The record (char Po.UNSOLD, by item ID) is { expired, sold[, deposit,
-- lost, paid, posts] }; paid counts the expired ones whose deposit was
-- known; posts holds one deposit per post still out (false: not known),
-- oldest first (Lazy's N1, lead section 1123); deposit is the last one said.
-- The game's lines name the item, not the post: oldest first is the match (the
-- lead's ruling, section 1125); the total lost is still a sum of the game's own deposits.
--   Posting.Deposit(record, deposit) -> the new record, a post added
--   Posting.List(bag, decide, seen, unsold) hands lost (and the next deposit,
--     once something was lost) to Verdict: a "vendor" verdict leaves the list
--   Posting.GaveUp(bag, seen, unsold) -> { [key] = { expired } } the items
--     whose deposits now cost more than the auction would gain; Disposition's
--     auctionGaveUp rule sells them (context.auctionGaveUp, Posting.Apply)
--   Posting.Apply(context, client, store) sets context.auctionGaveUp
--   A sale clears what was lost (Note). `auctions forget` empties the record.
--
--   <slash> auctions          the list
--   <slash> auctions forget   forgets every unsold count and lost deposit
local Po = {}
ns.Posting = Po

Po.NAME = "posting"
Po.WORD = "auctions"
Po.HELP = "what in your bags is worth the auction house, from prices in your own searches; it posts nothing"
Po.UNDERCUT = 100   -- one silver under the cheapest seen
Po.MIN = 100        -- the game takes whole silver: nothing under one
Po.CUT = 0.05       -- the house's cut of a sale
Po.FEE = 0.30       -- legacy's listing fee, of the vendor price ("not checked on WoW: Forever")
Po.MAX = 10         -- rows shown (legacy P.ROWS)
Po.TRADE_GOODS = 7  -- unused trade goods go to the auction house (legacy 0.35.362)
Po.SETTING = "auction.postAdvice"
-- Said by the auctions word when the reservations can't be worked out
-- (lead section 220, SR-2): nothing is offered then.
Po.RESERVATIONS_UNKNOWN = "Reservations not known: nothing is offered for the auction house, as what your goals hold is not known."
Po.UNSOLD = "learned.auction.unsold"   -- char: itemID -> { expired, sold }
Po.TIP_CACHE = 5    -- seconds one bag read serves a run of tooltips
Po.COLOUR = { 1, 0.82, 0 }
-- E-36, our own words.
Po.GAVE_UP = "came back unsold %d time(s); the deposits now cost more than the auction would gain"
Po.DEPOSITS_UNKNOWN = " (deposits not known)"
Po.DEPOSITS_LOST = " (%s in deposits lost)"
Po.FORGOT = "forgot the auction record of %d item(s)."
Po.MAX_POSTS = 20   -- posts kept per item (Lazy N1): the oldest dropped first

-- Keep rules that are only a fallback: what they keep may still be offered.
local GENERIC = { notGear = true }

local function isCount(n)
    return type(n) == "number" and n == n and n >= 0 and n < math.huge
end

-- Legacy P.Price, verbatim: the price each to ask, in whole silver,
-- `undercut` under what was seen, never under one silver. nil: no price
-- seen, or under a silver each (the game takes no copper prices).
function Po.Price(seen, undercut, min)
    seen = tonumber(seen)
    min = min or Po.MIN
    if not seen or seen < min then return nil end
    local ask = math.floor((seen - (undercut or Po.UNDERCUT)) / 100) * 100
    if ask < min then ask = math.floor(seen / 100) * 100 end
    return math.max(min, ask)
end

-- Legacy P.Verdict, verbatim: keep posting, or give up? each: the price
-- asked; vendor: the vendor's price each; count: how many; lost: deposits
-- lost on unsold auctions of it so far; deposit: the next one.
function Po.Verdict(each, vendor, count, lost, deposit, cut)
    local gain = ((each or 0) * (1 - (cut or Po.CUT)) - (vendor or 0)) * (count or 1)
    local left = gain - (lost or 0) - (deposit or 0)
    if left <= 0 then return "vendor", left end
    return "post", left
end

-- Legacy D.WorthAuction, verbatim: after the cut and the listing fee, at
-- least twice the vendor's price and a silver more than it.
function Po.WorthAuction(ahPrice, vendorPrice)
    if type(ahPrice) ~= "number" or ahPrice <= 0 then return false end
    vendorPrice = vendorPrice or 0
    local net = ahPrice * (1 - Po.CUT) - vendorPrice * Po.FEE
    return net >= vendorPrice * 2 and net - vendorPrice >= 100
end

-- May the item be offered at all? A sell decision, or a keep from the
-- generic fallback (nothing matched, or "not gear"); never a keep from a
-- choice, a fact, a quest, a set, a tool or a held count, never a failed
-- check, never equip, never a bound item.
function Po.Candidate(decision, item)
    if type(decision) ~= "table" then return false end
    if type(item) == "table" and item.bound == true then return false end
    if decision.action == "sell" then return true end
    if decision.action ~= "keep" or decision.failed then return false end
    return decision.rule == nil or GENERIC[decision.rule] == true
end

-- E-36: what was lost and the next deposit for the verdict, from an item's
-- record; 0 and 0 while nothing whose deposit was known has expired.
local function lostOf(rec)
    if type(rec) ~= "table" or not isCount(rec.lost) or rec.lost <= 0 then return 0, 0 end
    local deposit = 0
    if isCount(rec.deposit) then deposit = rec.deposit end
    return rec.lost, deposit
end

local function recordOf(unsold, key)
    if type(unsold) ~= "table" then return nil end
    local id = ns.Items.Id(key)
    if id == nil then return nil end
    return unsold[id]
end

-- bag: entries as Bank.Entries makes them; decide(item) -> a decision;
-- seen(key) -> { price =, at = } (the latest look), or nil; unsold: the
-- records by item ID (E-36), or nil.
function Po.List(bag, decide, seen, unsold)
    local out = {}
    if type(bag) ~= "table" or type(decide) ~= "function" or type(seen) ~= "function" then return out end
    for _, item in ipairs(bag) do
        if type(item) == "table" and item.key ~= nil then
            local okD, d = pcall(decide, item)
            local okS, s = false, nil
            if okD and Po.Candidate(d, item) then okS, s = pcall(seen, item.key) end
            local price = okS and type(s) == "table" and s.price or nil
            local each = isCount(price) and Po.Price(price) or nil
            if each and (Po.WorthAuction(price, item.sellPrice) or item.classID == Po.TRADE_GOODS) then
                local count = isCount(item.count) and item.count or 1
                local vendor = isCount(item.sellPrice) and item.sellPrice or 0
                local lost, deposit = lostOf(recordOf(unsold, item.key))
                local verdict, left = Po.Verdict(each, vendor, count, lost, deposit)
                if verdict == "post" or lost == 0 then
                    local seenAt = nil
                    if isCount(s.at) then seenAt = s.at end
                    out[#out + 1] = { id = item.key, name = item.name, quality = item.quality, count = count, each = each, seen = price,
                                      seenAt = seenAt, vendor = vendor, gain = math.floor(left + 0.5) }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.each * a.count ~= b.each * b.count then return a.each * a.count > b.each * b.count end
        return tostring(a.id) < tostring(b.id)
    end)
    return out
end

function Po.GaveUp(bag, seen, unsold)
    local out = {}
    if type(bag) ~= "table" or type(seen) ~= "function" or type(unsold) ~= "table" then return out end
    for _, item in ipairs(bag) do
        if type(item) == "table" and item.key ~= nil then
            local rec = recordOf(unsold, item.key)
            local lost, deposit = lostOf(rec)
            if lost > 0 then
                local okS, s = pcall(seen, item.key)
                local price = nil
                if okS and type(s) == "table" then price = s.price end
                local each = nil
                if isCount(price) then each = Po.Price(price) end
                if each then
                    local count = 1
                    if isCount(item.count) and item.count > 0 then count = item.count end
                    local vendor = 0
                    if isCount(item.sellPrice) then vendor = item.sellPrice end
                    if Po.Verdict(each, vendor, count, lost, deposit) == "vendor" then
                        out[item.key] = { expired = rec.expired }
                    end
                end
            end
        end
    end
    return out
end

-- The latest look at an item in the player's own searches on this realm.
function Po.SeenOn(store, client)
    local rk = ns.AuctionLog.RealmKey(client.realm(), client.faction())
    local saved = rk and store:get("account", ns.AuctionLog.PATH .. "." .. rk)
    return function(key)
        local id = ns.Items.Id(key)
        if type(saved) ~= "table" or id == nil then return nil end
        local e = saved[id]
        if not e then return nil end
        local points = ns.PriceChart.Points(e)
        return points[#points]
    end
end

-- E-36: context.auctionGaveUp for Disposition, from the bags now; anything
-- that raises leaves the context as it was.
function Po.Apply(context, client, store)
    if type(context) ~= "table" or type(client) ~= "table" or type(store) ~= "table" then return end
    local ok, gave = pcall(function()
        local unsold = store:get("char", Po.UNSOLD)
        if type(unsold) ~= "table" then return nil end
        local bag = ns.Bank.Entries(client.bagItems(), client.itemInfo)
        return Po.GaveUp(bag, Po.SeenOn(store, client), unsold)
    end)
    if ok and type(gave) == "table" and next(gave) ~= nil then context.auctionGaveUp = gave end
end

local function coin(n) return ns.Prices.Coin(n) or "?" end

local function unsoldText(n)
    if isCount(n) and n > 0 then return " (unsold at least " .. n .. "x)" end
    return ""
end

-- One expired or sold line for an item: a sale clears the unsold count
-- (legacy P.Note). nil when the outcome is neither.
-- E-36: one deposit per post (Lazy's N1, lead section 1123), oldest first:
-- an expired or sold line takes the oldest post still out. An expired post
-- whose deposit is known adds it to lost; one not known, or a line with no
-- post kept to match, adds nothing. A sale clears what was lost.
local function copyPosts(rec)
    local out = {}
    if type(rec) == "table" and type(rec.posts) == "table" then
        for i, d in ipairs(rec.posts) do out[i] = d end
    end
    return out
end

function Po.Note(rec, outcome)
    if outcome ~= "sold" and outcome ~= "expired" then return nil end
    local expired = type(rec) == "table" and isCount(rec.expired) and rec.expired or 0
    local sold = type(rec) == "table" and isCount(rec.sold) and rec.sold or 0
    local deposit = nil
    if type(rec) == "table" and isCount(rec.deposit) then deposit = rec.deposit end
    local posts = copyPosts(rec)
    local this = nil
    if #posts > 0 then this = table.remove(posts, 1) end
    if #posts == 0 then posts = nil end
    if outcome == "sold" then return { expired = 0, sold = sold + 1, deposit = deposit, posts = posts } end
    local out = { expired = expired + 1, sold = sold, deposit = deposit, posts = posts }
    local lost, paid = nil, nil
    if type(rec) == "table" and isCount(rec.lost) then lost = rec.lost end
    if type(rec) == "table" and isCount(rec.paid) then paid = rec.paid end
    if isCount(this) then
        if lost == nil then lost = 0 end
        if paid == nil then paid = 0 end
        lost, paid = lost + this, paid + 1
    end
    out.lost, out.paid = lost, paid
    return out
end

-- E-36: the player's own post said this deposit (copper), or none (nil, or
-- a read that is no amount): a post of unknown deposit. At most
-- Po.MAX_POSTS posts are kept, the oldest dropped first.
function Po.Deposit(rec, deposit)
    local out = { expired = 0, sold = 0 }
    if type(rec) == "table" then
        for key, v in pairs(rec) do out[key] = v end
    end
    local posts = copyPosts(rec)
    if isCount(deposit) then
        out.deposit = deposit
        posts[#posts + 1] = deposit
    else
        posts[#posts + 1] = false
    end
    while #posts > Po.MAX_POSTS do table.remove(posts, 1) end
    out.posts = posts
    return out
end

-- The tooltip line for a listed row; nil without a price. rec (E-36): the
-- item's record: what was lost, or that the deposits are not known.
function Po.TipLine(row, now, unsold, rec)
    if type(row) ~= "table" or not isCount(row.each) or not isCount(row.seen) then return nil end
    local text = "Auction: ask " .. coin(row.each) .. " each (" .. coin(row.seen - row.each) .. " under "
        .. coin(row.seen)
    if isCount(now) and isCount(row.seenAt) and now >= row.seenAt then
        text = text .. ", seen " .. ns.PriceChart.Span(now - row.seenAt) .. " ago"
    end
    text = text .. ")" .. unsoldText(unsold)
    if type(rec) == "table" then
        local paid = 0
        if isCount(rec.paid) then paid = rec.paid end
        if isCount(rec.lost) and rec.lost > 0 then
            text = text .. Po.DEPOSITS_LOST:format(coin(rec.lost))
        elseif isCount(rec.expired) and rec.expired > paid then
            text = text .. Po.DEPOSITS_UNKNOWN
        end
    end
    return text, Po.COLOUR[1], Po.COLOUR[2], Po.COLOUR[3]
end

function Po.Lines(rows, now, title, max, unsold)
    title = tostring(title)
    local foot = "Posting is yours, in the auction window: " .. title .. " posts nothing."
    if type(rows) ~= "table" or #rows == 0 then return { title .. " Auctions: 0 thing(s) to post", foot } end
    max = isCount(max) and max or Po.MAX
    local lines = { title .. " Auctions: " .. #rows .. " thing(s) worth the auction house (from prices in your own searches)" }
    for i = 1, math.min(#rows, max) do
        local r = rows[i]
        local name = ns.ItemPresent.Name(r.id, type(r.name) == "string" and { [r.id] = ns.ItemPresent.Tint(r.name, r.quality) } or nil)
        local seenText = coin(r.seen)
        if isCount(r.seenAt) and isCount(now) and now >= r.seenAt then
            seenText = seenText .. ", " .. ns.PriceChart.Span(now - r.seenAt) .. " ago"
        end
        local gain = (r.gain or 0) >= 0 and ("+" .. coin(r.gain or 0)) or ("-" .. coin(-r.gain))
        local id = ns.Items.Id(r.id) or r.id
        lines[#lines + 1] = string.format("%s x %s: ask %s each (seen %s; a vendor pays %s; about %s over vendoring, the deposit not counted)%s",
            tostring(r.count), name, coin(r.each), seenText, coin(r.vendor), gain,
            unsoldText(type(unsold) == "table" and unsold[id] or nil))
    end
    if #rows > max then lines[#lines + 1] = "and " .. (#rows - max) .. " more." end
    lines[#lines + 1] = foot
    return lines
end

function Po.Declare(k, diag)
    local api = {}
    local ctx, runs = nil, 0
    local tipRows, tipAt, builds = nil, nil, 0
    local cancelTip, cancelSystem
    function api.runs() return runs end
    function api.tipBuilds() return builds end

    local seenOn = Po.SeenOn

    -- The rows now, and whether the reservations were known. What a goal
    -- holds is kept (Disposition's held count), so it is never a candidate;
    -- reservations unavailable: no rows at all (SR-2).
    local function rowsNow(c, store)
        local r = ns.SellList.Current(ctx.use)
        if type(r) ~= "table" or r.status == ns.Reservations.UNAVAILABLE then return {}, false end
        local bag = ns.Bank.Entries(c.bagItems(), c.itemInfo)
        local context = ns.BankList.Context(store, ns.SellList.Held(r))
        -- E-46 (lead section 1106): profession reagents are kept off the list.
        if type(ns.Materials) == "table" then ns.Materials.Apply(context, c, store, nil) end
        local unsold = store:get("char", Po.UNSOLD)
        if type(unsold) ~= "table" then unsold = nil end
        return Po.List(bag, function(item) return ns.Disposition.Decide(item, context) end, seenOn(store, c), unsold), true
    end

    -- itemID -> how many came back unsold since the last sale.
    local function unsoldCounts(store)
        local out = {}
        local saved = store:get("char", Po.UNSOLD)
        if type(saved) ~= "table" then return out end
        for id, rec in pairs(saved) do
            if type(rec) == "table" and isCount(rec.expired) and rec.expired > 0 then out[id] = rec.expired end
        end
        return out
    end

    -- A run of tooltips shares one bag read for TIP_CACHE seconds.
    local function tipList(c, store)
        local now = c.clock()
        if tipRows and isCount(now) and isCount(tipAt) and now >= tipAt and now - tipAt <= Po.TIP_CACHE then
            return tipRows
        end
        tipRows, tipAt = (rowsNow(c, store)), now
        builds = builds + 1
        return tipRows
    end

    -- A sold or expired line: the item is found by its name among the bags
    -- and the items with a seen price on this realm. Saved only when the
    -- name is one item; a name that matches none, or two, is passed over.
    local function outcome(c, store, line)
        local kind, name = c.auctionOutcome(line)
        if (kind ~= "sold" and kind ~= "expired") or type(name) ~= "string" or name == "" then return end
        local found = {}
        local function consider(id, itemName)
            if id ~= nil and itemName == name then found[id] = true end
        end
        for _, item in ipairs(ns.Bank.Entries(c.bagItems(), c.itemInfo) or {}) do
            if type(item) == "table" then consider(ns.Items.Id(item.key), item.name) end
        end
        local rk = ns.AuctionLog.RealmKey(c.realm(), c.faction())
        local priced = rk and store:get("account", ns.AuctionLog.PATH .. "." .. rk)
        if type(priced) == "table" then
            for id in pairs(priced) do
                local info = c.itemInfo(id)
                consider(id, type(info) == "table" and info.name or nil)
            end
        end
        local only, n = nil, 0
        for id in pairs(found) do only, n = id, n + 1 end
        if n ~= 1 then return end
        local saved = store:get("char", Po.UNSOLD)
        local t = {}
        if type(saved) == "table" then for key, v in pairs(saved) do t[key] = v end end
        local rec = Po.Note(t[only], kind)
        if not rec then return end
        t[only] = rec
        store:set("char", Po.UNSOLD, t)
    end

    -- E-36: the player's own post said its deposit.
    local function posted(store, id, deposit)
        local key = ns.Items.Id(id)
        if key == nil then return end
        local saved = store:get("char", Po.UNSOLD)
        local t = {}
        if type(saved) == "table" then for k2, v in pairs(saved) do t[k2] = v end end
        local rec = Po.Deposit(t[key], deposit)
        if not rec then return end
        t[key] = rec
        store:set("char", Po.UNSOLD, t)
    end

    local function run(rest)
        local client = k.client
        if not ctx then client.print(k.id.title .. ": " .. Po.WORD .. ": not started yet") return end
        -- E-36: `auctions forget` empties the record.
        local word = ""
        if type(rest) == "string" then word = rest:lower():match("^%s*(.-)%s*$") end
        if word == "forget" then
            local saved = ctx.store:get("char", Po.UNSOLD)
            local n = 0
            if type(saved) == "table" then for _ in pairs(saved) do n = n + 1 end end
            ctx.store:set("char", Po.UNSOLD, nil)
            tipRows = nil
            client.print(k.id.title .. ": " .. Po.FORGOT:format(n))
            return
        end
        runs = runs + 1
        local store = ctx.store
        local ok, lines = pcall(function()
            local c = ctx.client
            local rows, known = rowsNow(c, store)
            if not known then return { k.id.title .. ": " .. Po.RESERVATIONS_UNKNOWN } end
            return Po.Lines(rows, c.clock(), k.id.title, nil, unsoldCounts(store))
        end)
        if not ok or type(lines) ~= "table" then
            client.print(k.id.title .. ": " .. Po.WORD .. ": could not be listed this time.")
            return
        end
        for _, line in ipairs(lines) do client.print(line) end
    end

    if diag and type(diag.commands) == "table" then
        diag.commands[Po.WORD] = run
        if type(diag.help) == "table" then diag.help[Po.WORD] = Po.HELP end
    end

    k:Module({
        name = Po.NAME,
        needs = { "client", "store", "settings" },
        settings = { {
            key = Po.SETTING, scope = "account", type = "bool", default = true,
            label = "Auction advice on item tooltips",
            help = "For a thing in your bags worth the auction house: the price to ask, from your own searches, "
                .. "and how often it came back unsold (at least). It posts nothing.",
            group = "auctions", synonyms = { "auction", "post", "listing", "price", "ah" },
        } },
        start = function(c)
            ctx = c
            local client = c.client
            if type(client.onItemTooltip) == "function" then
                cancelTip = client.onItemTooltip(function(link, add)
                    if type(add) ~= "function" or c.settings:get(Po.SETTING) ~= true then return end
                    local ok, text, r, g, b = pcall(function()
                        local id = ns.Items.Id(link)
                        if id == nil then return nil end
                        for _, row in ipairs(tipList(client, c.store)) do
                            if ns.Items.Id(row.id) == id then
                                local saved = c.store:get("char", Po.UNSOLD)
                                local rec = nil
                                if type(saved) == "table" then rec = saved[id] end
                                return Po.TipLine(row, client.clock(), unsoldCounts(c.store)[id], rec)
                            end
                        end
                        return nil
                    end)
                    if ok and type(text) == "string" then add(text, r, g, b) end
                end)
            end
            if type(client.onSystemMessage) == "function" and type(client.auctionOutcome) == "function" then
                cancelSystem = client.onSystemMessage(function(line)
                    pcall(outcome, client, c.store, line)
                    tipRows = nil
                end)
            end
            -- E-36: the deposit of each of the player's own posts.
            if type(client.watchAuctionPosts) == "function" then
                pcall(client.watchAuctionPosts, function(id, deposit)
                    if ctx then pcall(posted, ctx.store, id, deposit) end
                end)
            end
        end,
        stop = function()
            if type(cancelTip) == "function" then cancelTip() end
            if type(cancelSystem) == "function" then cancelSystem() end
            cancelTip, cancelSystem, tipRows, tipAt, ctx = nil, nil, nil, nil, nil
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.posting = Po.Declare(ns, ns.diag)
