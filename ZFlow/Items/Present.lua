local _, ns = ...

-- ItemPresent: an ItemPlan result as plain rows and texts for the player.
--
--   view = ItemPresent.View(plan, { names = table or function })
--
-- This is the presenter half of the old skill planner file: the planner
-- (ItemPlan) works things out, and this file only words them. It never
-- counts anything itself, never reads the game, draws no frame and prints
-- nothing. It does not change the plan it is given.
--
-- What it must never blur:
--   * a price nobody has seen reads "price unknown—check vendor" (a plan
--     buys items from a merchant; F-085), and no figure (not 0 either) is
--     shown in its place;
--   * an estimate is always labelled "(estimate)", is never added to an
--     observed figure, and never makes the money line say yes;
--   * a bank that was never seen is said on the row that might be helped by
--     it, and on the "ready" line;
--   * bags that were not read give no "in your bags" count at all: the
--     amounts are worded as "at most".
--
-- view = {
--   ok        as the plan's; false with one line saying why
--   rows      { { key, name, need, state, text, note, parts } } one per plan row
--             state  "have" (nothing more to get), "missing", or "unknown"
--                    (bags unread)
--             parts  one text per source, in the plan's order
--             note   "bank not seen yet: some may be there", a cycle, or nil
--   crafts    { "Make 2 x Bar", ... } in the order to do them; the figure is
--             how many times to craft, not how many come out
--   cost      one text
--   afford    one text, or nil when nothing is bought
--   ready     one text
--   problems  the plan's problems, copied
--   lines     everything above as a flat list of texts, top to bottom
-- }
--
-- names: { [itemKey] = "Name" } or function(itemKey) -> "Name". An item with
-- no name reads "item <key>": a name is never made up.

local Present = {}
ns.ItemPresent = Present

Present.BAGS_UNREAD = "the bags have not been read yet"
Present.BANK_UNSEEN = "the bank has not been seen yet"
Present.BANK_NOTE = "bank not seen yet: some may be there"
Present.CYCLE_NOTE = "can only be made from itself"

-- F-085: a merchant's price for an item that nobody has seen.
local UNKNOWN_PRICE = "price unknown—check vendor"

local function isCount(n)
    return type(n) == "number" and n == n and n >= 0 and n < math.huge
end

local function coin(copper)
    local Prices = ns.Prices
    return Prices and Prices.Coin(copper) or nil
end

local function estimateText(copper)
    local c = coin(copper)
    return c and ("about " .. c .. " (estimate)") or nil
end

-- An item's name in the colour of its quality, for a chat line or a line of
-- a window: the ONE place a name is coloured as text (an itemLine of the kit
-- colours its own name, from the same table: Kit.Quality). quality is the
-- game's 0 (poor) to 5 (legendary); anything else, or a name that already
-- carries a colour, comes back as it was: a colour is never guessed.
--   Present.Tint(name, quality) -> text
--   Present.Plain(text) -> the text with no colour codes (to sort or compare)
--   Present.Names(itemInfo) -> function(key) -> coloured name | nil, the
--     `names` every text builder here takes; itemInfo is client.itemInfo.
function Present.Tint(name, quality)
    if type(name) ~= "string" or name == "" then return name end
    if type(quality) ~= "number" or type(ns.Kit) ~= "table" or type(ns.Kit.Quality) ~= "function" then return name end
    if name:find("|c", 1, true) then return name end
    local c = ns.Kit.Quality(quality)
    if type(c) ~= "table" or c.known ~= true or type(c.hex) ~= "string" then return name end
    return "|cff" .. c.hex .. name .. "|r"
end

function Present.Plain(text)
    if type(text) == "table" then
        local out = {}
        for k, v in pairs(text) do out[k] = Present.Plain(v) end
        return out
    end
    if type(text) ~= "string" then return text end
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

function Present.Names(itemInfo)
    if type(itemInfo) ~= "function" then return nil end
    return function(key)
        local ok, info = pcall(itemInfo, ns.Items.Id(key) or key)
        if not ok or type(info) ~= "table" then return nil end
        return Present.Tint(info.name, info.quality)
    end
end

-- A row's own name (coloured when the row carries its quality), else the
-- name read for its key.
local function shown(r, names)
    if type(r.name) == "string" and r.name ~= "" then return Present.Tint(r.name, r.quality) end
    return Present.Name(r.key, names)
end

-- The name of an item for the player.
function Present.Name(key, names)
    local name
    if type(names) == "table" then
        name = names[key]
    elseif type(names) == "function" then
        local ok, got = pcall(names, key)
        if ok then name = got end
    end
    if type(name) == "string" and name ~= "" then return name end
    return "item " .. tostring(key)
end

-- The loot note (L6-E): one looted item the sell rules would sell, as a
-- text. "Junk" only when that is the rule's own reason; a price nobody saw
-- is said, with no figure.
-- F-085's words, with its em dash.
Present.VENDOR_PRICE_UNKNOWN = "price unknown—check vendor"

function Present.LootNoteText(entry, part)
    local name = shown(entry)
    local head = (type(part) == "table" and part.reason == "junk") and "Junk: " or "To sell: "
    if isCount(entry.count) and entry.count > 0 then name = entry.count .. " x " .. name end
    local price = Present.VENDOR_PRICE_UNKNOWN
    if isCount(entry.sellPrice) and entry.sellPrice > 0 then
        price = tostring(coin(entry.sellPrice)) .. " each at a vendor"
    end
    return head .. name .. " (" .. price .. ")"
end

-- One source of a plan row, as a text.
function Present.SourceText(s)
    if type(s) ~= "table" or not isCount(s.count) then return "source unknown" end
    local n = s.count
    if s.from == "bags" then return n .. " in your bags" end
    if s.from == "bank" then return n .. " from your bank" end
    if s.from == "vendor" then
        local buy = "buy " .. n .. " from a merchant"
        if s.basis == "observed" and isCount(s.cost) and type(s.text) == "string" then
            return buy .. " at " .. s.text .. " each (" .. tostring(coin(s.cost)) .. ")"
        end
        if s.basis == "estimated" and isCount(s.estimate) and type(s.text) == "string" then
            return buy .. " at " .. s.text .. " each (" .. tostring(estimateText(s.estimate)) .. ")"
        end
        return buy .. ", " .. UNKNOWN_PRICE
    end
    if s.from == "gather" then
        if type(s.what) == "string" and s.what ~= "" then return "gather " .. n .. " (" .. s.what .. ")" end
        return "gather " .. n
    end
    if s.from == "craft" then return "make " .. n end
    return n .. " still to get, source unknown"
end

-- One plan row, as a display row.
function Present.Row(r, names)
    local out = { key = r.key, name = Present.Name(r.key, names), need = r.need, parts = {} }
    for _, s in ipairs(type(r.sources) == "table" and r.sources or {}) do
        out.parts[#out.parts + 1] = Present.SourceText(s)
    end
    local head = tostring(r.need) .. " x " .. out.name .. ": "
    if r.unknown == "bags" then
        out.state = "unknown"
        out.text = head .. "bags not read yet"
        if #out.parts > 0 then out.text = out.text .. "; at most " .. table.concat(out.parts, ", ") end
    else
        local missing = isCount(r.missing) and r.missing or 0
        out.state = missing > 0 and "missing" or "have"
        out.text = head .. (#out.parts > 0 and table.concat(out.parts, ", ") or "nothing needed")
        if r.bankUnseen and missing > 0 then out.note = Present.BANK_NOTE end
    end
    if r.cycle then
        out.note = out.note and (out.note .. "; " .. Present.CYCLE_NOTE) or Present.CYCLE_NOTE
    end
    return out
end

-- The loot record (L6-J): one creature's entry of Drops' book as lines.
-- Counts are what this character saw. A share is shown only from
-- `minSamples` loots on, and then as a share "of yours": it is an observed
-- count, never a drop rate claimed for the game.
function Present.DropLines(entry, names, minSamples)
    local who = type(entry.name) == "string" and entry.name ~= "" and entry.name or "creature"
    local looted = isCount(entry.looted) and entry.looted or 0
    local lines = { who .. ": looted " .. looted .. (looted == 1 and " time" or " times") }
    local rows = {}
    for key, e in pairs(type(entry.items) == "table" and entry.items or {}) do
        if type(e) == "table" and isCount(e.count) and isCount(e.times) then
            rows[#rows + 1] = { name = Present.Name(key, names), count = e.count, times = e.times }
        end
    end
    if #rows == 0 then
        lines[#lines + 1] = "Nothing dropped yet."
        return lines
    end
    table.sort(rows, function(a, b)
        if a.times ~= b.times then return a.times > b.times end
        return Present.Plain(a.name) < Present.Plain(b.name)
    end)
    local enough = isCount(minSamples) and looted >= minSamples
    for _, r in ipairs(rows) do
        local text = r.name .. ": " .. r.count .. " seen, in " .. r.times .. " of " .. looted .. " loots"
        if enough and looted > 0 then
            text = text .. " (" .. math.floor(r.times / looted * 100 + 0.5) .. "% of yours)"
        end
        lines[#lines + 1] = text
    end
    if not enough and isCount(minSamples) then
        lines[#lines + 1] = "Too few loots to call these rates (" .. minSamples .. " needed)."
    end
    return lines
end

local function costOf(plan)
    local c = type(plan.cost) == "table" and plan.cost or {}
    return isCount(c.known) and c.known or 0, isCount(c.estimated) and c.estimated or 0,
        isCount(c.unknown) and c.unknown or 0
end

-- What the merchant part comes to. An observed figure and an estimate are
-- two figures, never one sum; an unknown price is counted, not priced.
function Present.Cost(plan)
    local known, estimated, unknown = costOf(plan)
    local parts = {}
    if known > 0 then parts[#parts + 1] = tostring(coin(known)) end
    if estimated > 0 then parts[#parts + 1] = tostring(estimateText(estimated)) end
    if unknown > 0 then
        -- The count line ends in the same phrase (F-085).
        parts[#parts + 1] = unknown .. (unknown == 1 and " price " or " prices ") .. "unknown—check vendor"
    end
    if #parts == 0 then return "Nothing to buy" end
    return "To buy: " .. (plan.unknown == "bags" and "at most " or "") .. table.concat(parts, ", plus ")
end

-- Whether the player can pay. nil when nothing is bought.
function Present.Afford(plan)
    local known, estimated, unknown = costOf(plan)
    if known == 0 and estimated == 0 and unknown == 0 then return nil end
    if plan.afford == true then return "You have the money for it" end
    if plan.afford == false then return "Not enough money for it" end
    local why = "your money has not been read"
    if plan.unknown == "bags" then
        why = Present.BAGS_UNREAD
    elseif estimated > 0 or unknown > 0 then
        why = "a price is an estimate or unknown"
    end
    return "Can't tell if you have the money: " .. why
end

-- Whether it can be made from what the player has now.
function Present.Ready(plan)
    if plan.ready == true then return "Ready to make" end
    if plan.ready == false then return "Not ready: something is still to get" end
    return "Can't tell if it is ready: " .. (plan.unknown == "bags" and Present.BAGS_UNREAD or Present.BANK_UNSEEN)
end

-- ---------------------------------------------------------------- sell list
-- The vendor sell list (L6-A): ItemSell.List and SellView.Kept as lines.
-- The same rules as above: a price nobody has seen is "price unknown—check
-- vendor" (F-085's words, with its em dash) and no figure; an estimate is
-- labelled and never added to an observed figure; a count that is not known
-- is said, not guessed.

Present.VENDOR_PRICE_UNKNOWN = "price unknown—check vendor"
-- Fault 23 (owner, 2026-12-01): the header no longer says "would sell
-- (nothing is sold for you)" — that was G2's say-only wording, and the
-- sale is automatic now. These are the items to sell at this merchant.
Present.SELL_HEADER = "To sell:"
Present.KEPT_HEADER = "Kept, never sold:"
Present.NOTHING_TO_SELL = "Nothing to sell"

local function plural(n, one, many)
    return n .. " " .. (n == 1 and one or many)
end

-- The price half of one row of ItemSell.List: what a row says after its
-- name. The kit sell list (UI/SellList.lua) shows it as the note of a row
-- whose price is not an observed total.
function Present.SellPriceText(r)
    local Prices = ns.Prices
    local price
    if r.basis == Prices.OBSERVED and isCount(r.unit) then
        price = coin(r.unit) .. " each"
        if isCount(r.total) then price = price .. ", " .. coin(r.total) end
        if type(r.source) == "string" and r.source ~= "" then price = price .. " (" .. r.source .. ")" end
    elseif r.basis == Prices.ESTIMATED and isCount(r.unit) and type(r.source) == "string" and r.source ~= "" then
        price = "about " .. coin(r.unit) .. " each (estimate, " .. r.source .. ")"
        if isCount(r.total) then price = price .. ", about " .. coin(r.total) end
    else
        price = Present.VENDOR_PRICE_UNKNOWN
    end
    return price
end

-- One row of ItemSell.List, as a text.
function Present.SellRowText(r, names)
    local name = shown(r, names)
    local head = isCount(r.count) and (r.count .. " x " .. name) or (name .. " (how many not known)")
    local text = head .. ": " .. Present.SellPriceText(r)
    -- A row the player's own tick put here says so (owner, 2026-12-01
    -- 21:24 PST): without the reason, a green in this list reads as the
    -- add-on's idea. Other rules' rows keep the plain form — the
    -- section they stand in is their reason.
    if r.rule == "yourChoice" then text = text .. " (you chose to sell it)" end
    return text
end

-- The price lookup (L6-H): PriceLookup.Find's result as lines. One line for
-- what a vendor pays; a second only when a merchant was seen selling it.
function Present.PriceLines(result, names)
    local Prices = ns.Prices
    local name = shown(result, names)
    local sell = type(result.sell) == "table" and result.sell or {}
    local first
    if sell.unsellable then
        first = "can't be sold to a merchant"
    elseif sell.basis == Prices.OBSERVED and isCount(sell.unit) then
        first = "a vendor pays " .. coin(sell.unit) .. " each"
        if type(sell.source) == "string" and sell.source ~= "" then first = first .. " (" .. sell.source .. ")" end
    elseif sell.basis == Prices.ESTIMATED and isCount(sell.unit) and type(sell.source) == "string" and sell.source ~= "" then
        first = "a vendor pays about " .. coin(sell.unit) .. " each (estimate, " .. sell.source .. ")"
    else
        first = Present.VENDOR_PRICE_UNKNOWN
    end
    local lines = { name .. ": " .. first }
    local buy = type(result.buy) == "table" and result.buy or {}
    if isCount(buy.unit) and (buy.basis == Prices.OBSERVED or buy.basis == Prices.ESTIMATED) then
        local text = "A merchant sells it for " .. (buy.basis == Prices.ESTIMATED and "about " or "") .. coin(buy.unit) .. " each"
        if isCount(buy.per) and buy.per > 1 then text = text .. ", " .. buy.per .. " at a time" end
        local source = type(buy.source) == "string" and buy.source ~= "" and buy.source or nil
        if buy.basis == Prices.ESTIMATED then
            text = text .. " (estimate" .. (source and (", " .. source) or "") .. ")"
        elseif source then
            text = text .. " (" .. source .. ")"
        end
        lines[#lines + 1] = text
    end
    return lines
end

-- What the list comes to: the observed figure and the estimate apart, and
-- the rows with no price counted, not priced.
function Present.SellTotal(list)
    local t = type(list.total) == "table" and list.total or {}
    local known = isCount(t.known) and t.known or 0
    local estimated = isCount(t.estimated) and t.estimated or 0
    local unknown = isCount(t.unknown) and t.unknown or 0
    local parts = {}
    if known > 0 then parts[#parts + 1] = coin(known) end
    if estimated > 0 then parts[#parts + 1] = "about " .. coin(estimated) .. " (estimate)" end
    if unknown > 0 then
        parts[#parts + 1] = plural(unknown, "price", "prices") .. " unknown—check vendor"
    end
    if #parts == 0 then return nil end
    return "To sell for: " .. table.concat(parts, ", plus ")
end

-- One row of SellView.Kept, as a text.
function Present.KeptText(k, names)
    return shown(k, names) .. ": " .. tostring(k.reason or "kept")
end

-- The never-sell command's words (L6-G, Items/Keep.lua).
Present.KEEP_NOT_LOADED = "Your saved data is not loaded yet; try again after login."
Present.KEEP_EMPTY = "Your never-sell list is empty."
Present.KEEP_ONE_AT_A_TIME = "One item at a time, please: nothing was changed."

-- How to use it, with the whole command as it is typed.
function Present.KeepUsage(slash)
    local cmd = tostring(slash or "") .. " keep"
    return "Say " .. cmd .. " <item link>, " .. cmd .. " remove <item link>, or " .. cmd .. " for the list."
end

-- One answer of the command. what: "added", "removed", "already", "absent"
-- (each with the item's name), "boughtBack" (E-13: added on a buy-back), "failed" (the write was refused; no internal
-- reason is shown), or "header" (with how many are on the list).
function Present.KeepText(what, value)
    if what == "added" then return tostring(value) .. " is now on your never-sell list." end
    if what == "removed" then return tostring(value) .. " is off your never-sell list." end
    if what == "already" then return tostring(value) .. " is already on your never-sell list." end
    if what == "boughtBack" then return tostring(value) .. " bought back, so it is now on your never-sell list." end
    if what == "absent" then return tostring(value) .. " is not on your never-sell list." end
    if what == "header" then return "Never sold (" .. tostring(value) .. "):" end
    return "That could not be saved, so nothing was changed."
end

-- What could not be listed, one text each: bag slots that were not read,
-- and items a rule would sell that no merchant takes.
function Present.SellNotes(list)
    local notes = {}
    if type(list) ~= "table" then return notes end
    if isCount(list.unread) and list.unread > 0 then
        notes[#notes + 1] = plural(list.unread, "bag slot", "bag slots") .. " could not be read"
    end
    if isCount(list.unsellable) and list.unsellable > 0 then
        notes[#notes + 1] = plural(list.unsellable, "item", "items") .. " to sell can't be sold to a merchant"
    end
    return notes
end

-- The whole list, top to bottom: what would be sold, its total, notes on
-- what could not be listed, then what is kept and why.
function Present.SellLines(list, kept, names)
    if type(list) ~= "table" or not list.ok then
        local why = type(list) == "table" and type(list.problem) == "string" and list.problem
            or ns.ItemSell.BAGS_UNREAD
        return { "Can't list what to sell: " .. why }
    end
    local lines = {}
    local rows = type(list.rows) == "table" and list.rows or {}
    if #rows == 0 then
        lines[#lines + 1] = Present.NOTHING_TO_SELL
    else
        lines[#lines + 1] = Present.SELL_HEADER
        for _, r in ipairs(rows) do lines[#lines + 1] = Present.SellRowText(r, names) end
        local total = Present.SellTotal(list)
        if total then lines[#lines + 1] = total end
    end
    for _, note in ipairs(Present.SellNotes(list)) do lines[#lines + 1] = note end
    local keptRows = type(kept) == "table" and type(kept.rows) == "table" and kept.rows or {}
    if #keptRows > 0 then
        lines[#lines + 1] = Present.KEPT_HEADER
        for _, k in ipairs(keptRows) do lines[#lines + 1] = Present.KeptText(k, names) end
    end
    return lines
end

-- E-53 r3 (lead section 1124): said once in a view whose plan has a recipe
-- whose yield was not read.
Present.YIELD_UNREAD = "Some counts are the most it could take: a recipe's yield is not read yet."

function Present.View(plan, opts)
    opts = type(opts) == "table" and opts or {}
    local view = { ok = false, rows = {}, crafts = {}, problems = {}, lines = {} }
    if type(plan) ~= "table" or not plan.ok or type(plan.rows) ~= "table" then
        local why = type(plan) == "table" and type(plan.problem) == "string" and plan.problem or "no plan was given"
        view.lines[1] = "Can't plan this: " .. why
        return view
    end
    view.ok = true
    for _, r in ipairs(plan.rows) do
        local row = Present.Row(r, opts.names)
        view.rows[#view.rows + 1] = row
        view.lines[#view.lines + 1] = row.note and (row.text .. "; " .. row.note) or row.text
    end
    for _, c in ipairs(type(plan.crafts) == "table" and plan.crafts or {}) do
        -- E-53 r3: a yield not read gives no figure.
        if c.yieldUnknown then
            view.crafts[#view.crafts + 1] = "Make some " .. Present.Name(c.makes, opts.names)
        else
            view.crafts[#view.crafts + 1] = "Make " .. tostring(c.times) .. " x " .. Present.Name(c.makes, opts.names)
        end
    end
    -- One craft is the goal itself: the list is worth showing from two up.
    if #view.crafts > 1 then
        for _, text in ipairs(view.crafts) do view.lines[#view.lines + 1] = text end
    end
    if plan.yieldUnknown then view.lines[#view.lines + 1] = Present.YIELD_UNREAD end
    view.cost = Present.Cost(plan)
    view.afford = Present.Afford(plan)
    view.ready = Present.Ready(plan)
    view.lines[#view.lines + 1] = view.cost
    if view.afford then view.lines[#view.lines + 1] = view.afford end
    view.lines[#view.lines + 1] = view.ready
    for _, p in ipairs(type(plan.problems) == "table" and plan.problems or {}) do
        view.problems[#view.problems + 1] = p
        view.lines[#view.lines + 1] = "Problem: " .. tostring(p)
    end
    return view
end

-- ---------------------------------------------------------------- bank list
-- The banker list (L6-D): Bank.Pick as lines. A count that is not known is
-- left out, not guessed; a name that was not read is "item <key>".

Present.BANK_HEADER = "To bank (nothing is moved for you):"
Present.HELD_HEADER = "Staying with you, held for your steps:"
Present.NOTHING_TO_BANK = "Nothing to bank"

-- Items whose kind was not read. alone: nothing else is listed, so it is
-- the whole answer; else it follows the rows that were.
Present.BANK_UNREAD_HEAD = "Can't tell what to bank"
function Present.BankUnreadText(unread, alone)
    if alone then
        return unread .. (unread == 1 and " item was" or " items were") .. " not read yet."
    end
    return unread .. (unread == 1 and " more item was not read yet, so it is not listed."
        or " more items were not read yet, so they are not listed.")
end

local function bankHead(r, names)
    local name = shown(r, names)
    return isCount(r.count) and (r.count .. " x " .. name) or name
end

function Present.BankLines(pick, names)
    if type(pick) ~= "table" or not pick.ok then
        return { "Can't list what to bank: " .. Present.BAGS_UNREAD }
    end
    local lines = {}
    local rows = type(pick.rows) == "table" and pick.rows or {}
    -- Items whose kind was not read are not "nothing to bank": they are said.
    local unread = isCount(pick.unread) and pick.unread or 0
    if #rows == 0 and unread > 0 then
        lines[#lines + 1] = Present.BANK_UNREAD_HEAD .. ": " .. Present.BankUnreadText(unread, true)
    elseif #rows == 0 then
        lines[#lines + 1] = Present.NOTHING_TO_BANK
    else
        lines[#lines + 1] = Present.BANK_HEADER
        for _, r in ipairs(rows) do
            lines[#lines + 1] = bankHead(r, names) .. ": " .. tostring(r.reason or "kept for later")
        end
        if unread > 0 then
            lines[#lines + 1] = Present.BankUnreadText(unread, false)
        end
    end
    local held = type(pick.held) == "table" and pick.held or {}
    if #held > 0 then
        lines[#lines + 1] = Present.HELD_HEADER
        for _, h in ipairs(held) do lines[#lines + 1] = bankHead(h, names) end
    end
    return lines
end

-- The advisor's one-line prompt for the same pick, or nil when there is
-- nothing to say: nothing to bank, or it can't be told (bags or item facts
-- not read). It names the items (lead sections 340/341): "Put these in your
-- bank. You need them later: Linen Cloth x12, Copper Ore x5", the first BANK_PROMPT_NAMED then "and N more".
-- A name not read is said so, never an item number; a count only when read.
-- Owner, 2026-11-23 ("this one kind of item to put in the bank... I don't
-- know what it is"): the line says what to do with them and why, not the
-- one word "Bank".
Present.BANK_PROMPT_HEAD = "Put these in your bank. You need them later: "
Present.BANK_PROMPT_NAMED = 3
Present.BANK_PROMPT_UNNAMED = "item not read yet"
function Present.BankPrompt(pick)
    if type(pick) ~= "table" or not pick.ok or type(pick.rows) ~= "table" then return nil end
    local n = #pick.rows
    if n == 0 then return nil end
    local parts = {}
    for i = 1, math.min(n, Present.BANK_PROMPT_NAMED) do
        local r = pick.rows[i]
        local name = Present.BANK_PROMPT_UNNAMED
        if type(r) == "table" and type(r.name) == "string" and r.name ~= "" then name = Present.Tint(r.name, r.quality) end
        if type(r) == "table" and isCount(r.count) then name = name .. " x" .. r.count end
        parts[#parts + 1] = name
    end
    if n > Present.BANK_PROMPT_NAMED then
        parts[#parts + 1] = "and " .. (n - Present.BANK_PROMPT_NAMED) .. " more"
    end
    return Present.BANK_PROMPT_HEAD .. table.concat(parts, ", ")
end
