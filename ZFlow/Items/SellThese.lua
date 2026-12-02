-- Sell these (lead section 337 item 1): the runner that sells the sell
-- list's rows, by bag and slot, with the merchant open and out of combat.
-- One stack per frame; a merchant closing, combat or a refused sale stops
-- the run. Each slot is read again just before it is sold, and skipped
-- when it no longer holds the same item and count.
--
-- Fault 23 (owner, 2026-12-01) changed who starts it: upstream Flow
-- auto-sold at a merchant, and the owner ordered that restored. The
-- "Sell these" button and the sell list window are retired; now
-- UI/SellList.lua's driver starts the runner itself when a merchant
-- opens, on the plan SellThese.AutoPlan makes (junk, and the rest only
-- when the player turned "sell all" on, capped at the vendor's buyback
-- tab). SellThese.Plan remains the whole-list plan the button used.
--
-- A row is sold only when the list sells every one of that item in the
-- bags: a stack can't be split here, so a row the list sells only part of
-- (a goal holds the rest) is left alone, and the button says so when no
-- row is left.
--
--   SellThese.Plan(listing, slots) -> steps, or nil and why
--     listing: SellList.Listing's; slots: client.bagSlots()'s.
--     steps = { { bag, slot, key, count } ... } in bag then slot order.
--     why: SellThese.NOTHING, NOT_KNOWN, NOT_READ or NOT_WHOLE (the
--     button's words when it can't be pressed)
--   SellThese.Tip(why) -> the button's tooltip for that why
--   SellThese.AutoPlan(listing, slots, opts) -> steps, or nil and why
--     the automatic run's plan (fault 23): junk when opts.junk, the rest
--     when opts.all, capped at opts.cap non-junk stacks, opts.protect
--     never sold; junk first, as upstream's SellOrder.
--   SellThese.AutoNote(result, total) -> the chat line after an
--     automatic run, or nil when nothing happened.
--   SellThese.Note(result) -> the player's words after a run:
--     result = { sold = items, skipped = stacks, stopped = why or nil,
--       items = { { key, item, count } ... } each stack sold, in order }
--   SellThese.SoldLines(items, returnable) -> lines   (pure) E-12, Flow
--     Modules/Items/Vendor.lua b657e6e5:400-475 "Sold this visit": the
--     items a run sold at this merchant (result.items) that are still on
--     its Buyback tab (client.returnableItems()'s rows; nil, not read:
--     all of them), newest first, after SellThese.SOLD_HEADER; {} when
--     none. LOOK ONLY: no Buy back button (held, lead section 1148).
--   SellThese.Runner(client, sched, done) -> runner
--     runner.start(steps)  sells steps[1] now, then one each frame;
--                          done(result) once at the end
--     runner.stop(why)     ends the run now (why: "closed", ...)
--     runner.running()     true while a run is on
--
-- Reads and calls (through the injected client):
--   client.merchantOpen(), client.combatLockdown()   before each sale
--   client.bagSlot(bag, slot)                        the slot read again
--   client.sellBagItem(bag, slot) -> true, or nil and why   ACTING: the sale
-- Not tested in game.
local _, ns = ...

local SellThese = ns.SellThese or {}
ns.SellThese = SellThese

SellThese.OWNER = "sellThese"
SellThese.KEY = "sellThese"
SellThese.TEXT = "Sell these"
SellThese.SELLING = "Selling..."
-- The button's words when it can't be pressed: why, said on the button.
SellThese.NOTHING = "Nothing to sell"
SellThese.NOT_KNOWN = "Can't sell yet"
SellThese.NOT_READ = "Bags not read"
SellThese.NOT_WHOLE = "Can't sell whole"
SellThese.TIPS = {
    [SellThese.NOTHING] = "Nothing in your bags is on the sell list.",
    [SellThese.NOT_KNOWN] = "What your goals hold is not known yet, so nothing is offered for sale.",
    [SellThese.NOT_READ] = "Your bags or their items were not read yet. Reopen the merchant window.",
    [SellThese.NOT_WHOLE] = "A goal holds part of each item listed, and a stack can't be split here. Sell those by hand.",
    [SellThese.SELLING] = "Selling the listed items, one stack at a time.",
}
SellThese.TIP = "Sells the items listed above, one stack at a time. You can buy them back on the merchant's Buyback tab."
SellThese.BUYBACK = "Changed your mind? Buy them back on the merchant's Buyback tab."
-- E-12: what was sold at this merchant and can still be bought back.
SellThese.SOLD_HEADER = "Sold this visit (buy back on the merchant's Buyback tab):"
-- Why a run stopped, in the player's words.
SellThese.WHY = {
    combat = "you are in combat",
    closed = "the merchant window closed",
    noCall = "this game client can't sell items",
    raised = "the game refused the sale",
    bad = "a bag slot could not be read",
}

local function whole(n)
    return type(n) == "number" and n == n and n >= 0 and n < math.huge and n == math.floor(n)
end

local function bySlot(a, b)
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
end

function SellThese.Plan(listing, slots)
    if type(listing) ~= "table" then return nil, SellThese.NOT_READ end
    if listing.unavailable then return nil, SellThese.NOT_KNOWN end
    local list = listing.list
    if type(list) ~= "table" or not list.ok or type(list.rows) ~= "table" then return nil, SellThese.NOT_READ end
    if #list.rows == 0 then
        if (tonumber(listing.notRead) or 0) + (tonumber(list.unread) or 0) > 0 then
            return nil, SellThese.NOT_READ
        end
        return nil, SellThese.NOTHING
    end
    if type(slots) ~= "table" then return nil, SellThese.NOT_READ end
    local byKey, total = {}, {}
    for _, s in ipairs(slots) do
        local key
        if type(s) == "table" then key = ns.Items.Key(s.item) end
        if key ~= nil and whole(s.count) and whole(s.bag) and whole(s.slot) then
            local held = byKey[key] or {}
            byKey[key] = held
            held[#held + 1] = { bag = s.bag, slot = s.slot, key = key, count = s.count }
            total[key] = (total[key] or 0) + s.count
        end
    end
    local steps = {}
    for _, row in ipairs(list.rows) do
        if whole(row.count) and row.count > 0 and total[row.key] == row.count then
            for _, step in ipairs(byKey[row.key]) do steps[#steps + 1] = step end
        end
    end
    if #steps == 0 then return nil, SellThese.NOT_WHOLE end
    table.sort(steps, bySlot)
    return steps
end

function SellThese.Tip(why)
    return SellThese.TIPS[why] or SellThese.TIP
end

-- The automatic run's plan (fault 23): the stacks sold when a merchant
-- opens, from the same listing the window used to show — so there is one
-- sell rule, not two. opts:
--   junk     sell the rows the junk rule decided (rule == "junk")
--   all      also sell the other rows the rules decided to sell
--   cap      at most this many of the non-junk stacks (upstream's 12:
--            the vendor's buyback tab; junk is not capped)
--   protect  { [key] = true }: never in the plan, whatever the rows say
--            (UI/SellList.lua's SellList.ProtectedKeys)
-- -> steps as Plan's, or nil and a why in Plan's words. A row a goal
-- holds part of keeps Plan's whole-stack answer: the stack stays whole.
function SellThese.AutoPlan(listing, slots, opts)
    if type(opts) ~= "table" then opts = {} end
    if type(listing) ~= "table" then return nil, SellThese.NOT_READ end
    if listing.unavailable then return nil, SellThese.NOT_KNOWN end
    local list = listing.list
    if type(list) ~= "table" or not list.ok or type(list.rows) ~= "table" then
        return nil, SellThese.NOT_READ
    end
    local protect = {}
    if type(opts.protect) == "table" then protect = opts.protect end
    local rows, junkKeys = {}, {}
    for _, row in ipairs(list.rows) do
        if type(row) == "table" and row.key ~= nil and not protect[row.key] then
            if row.rule == "yourChoice" then
                -- The player's own per-item tick (owner, 2026-12-01
                -- 21:24 PST): in whenever the automatic pass runs at
                -- all (either switch on — autoJunk off is the player
                -- turning automatic selling off), and in the first
                -- group, so the cap never cuts it and autoAll is not
                -- needed for it.
                if opts.junk or opts.all then
                    rows[#rows + 1] = row
                    junkKeys[row.key] = true
                end
            elseif row.rule == "junk" then
                if opts.junk then
                    rows[#rows + 1] = row
                    junkKeys[row.key] = true
                end
            elseif opts.all then
                rows[#rows + 1] = row
            end
        end
    end
    if #rows == 0 then
        if (tonumber(listing.notRead) or 0) + (tonumber(list.unread) or 0) > 0 then
            return nil, SellThese.NOT_READ
        end
        return nil, SellThese.NOTHING
    end
    local steps, why = SellThese.Plan(
        { list = { ok = true, rows = rows }, notRead = listing.notRead }, slots)
    if not steps then return nil, why end
    -- Junk first, then the rest (upstream's SellOrder): the capped rest
    -- is sold last, so it is what stays in the vendor's buyback tab.
    local junkSteps, restSteps = {}, {}
    for _, s in ipairs(steps) do
        if junkKeys[s.key] then junkSteps[#junkSteps + 1] = s else restSteps[#restSteps + 1] = s end
    end
    local cap = tonumber(opts.cap) or 0
    if cap > 0 and #restSteps > cap then
        local cut = {}
        for i = 1, cap do cut[i] = restSteps[i] end
        restSteps = cut
    end
    local out = {}
    for _, s in ipairs(junkSteps) do out[#out + 1] = s end
    for _, s in ipairs(restSteps) do out[#out + 1] = s end
    if #out == 0 then return nil, SellThese.NOTHING end
    return out
end

local function plural(n, one, many)
    if n == 1 then return n .. " " .. one end
    return n .. " " .. many
end

function SellThese.Note(result)
    if type(result) ~= "table" then result = {} end
    local sold = tonumber(result.sold) or 0
    local skipped = tonumber(result.skipped) or 0
    local text = "Nothing sold"
    if sold > 0 then text = "Sold " .. plural(sold, "item", "items") end
    if result.stopped ~= nil then
        local why = SellThese.WHY[result.stopped] or tostring(result.stopped)
        if sold > 0 then text = text .. ", then stopped: " .. why else text = text .. ": " .. why end
    end
    if skipped > 0 then
        local its = "their bag slots"
        if skipped == 1 then its = "its bag slot" end
        text = text .. "; " .. plural(skipped, "stack", "stacks") .. " skipped, as " .. its .. " changed"
    end
    text = text .. "."
    if sold > 0 then text = text .. " " .. SellThese.BUYBACK end
    return text
end

local function itemName(item)
    if type(item) == "string" then
        local name = item:match("%[(.-)%]")
        if name ~= nil and name ~= "" then return name end
    end
    return "An item"
end

function SellThese.SoldLines(items, returnable)
    if type(items) ~= "table" then return {} end
    local onTab = nil
    if type(returnable) == "table" then
        onTab = {}
        for _, row in ipairs(returnable) do
            local key
            if type(row) == "table" then key = ns.Items.Key(row.item) end
            if key ~= nil then onTab[key] = true end
        end
    end
    local lines = {}
    for i = #items, 1, -1 do
        local e = items[i]
        if type(e) == "table" and e.key ~= nil and (onTab == nil or onTab[e.key]) then
            local text = itemName(e.item)
            if whole(e.count) and e.count > 1 then text = text .. " x" .. e.count end
            lines[#lines + 1] = text
        end
    end
    if #lines == 0 then return {} end
    table.insert(lines, 1, SellThese.SOLD_HEADER)
    return lines
end

-- The automatic run's words after it ends (fault 23), in upstream Flow's
-- shape (Modules/Items/Vendor.lua's finish): what was sold, and for how
-- much when the prices were known, then the buyback sentence. total is
-- the copper the run's sold items were known to be worth, or nil when
-- none of their prices was known. nil when nothing happened at all:
-- an ordinary visit with nothing to sell is silent.
function SellThese.AutoNote(result, total)
    if type(result) ~= "table" then result = {} end
    local sold = tonumber(result.sold) or 0
    local skipped = tonumber(result.skipped) or 0
    if sold == 0 and result.stopped == nil and skipped == 0 then return nil end
    local text = "Nothing sold"
    if sold > 0 then
        text = "Sold " .. plural(sold, "item", "items")
        local coin = nil
        if type(total) == "number" and total > 0 then coin = ns.Prices.Coin(total) end
        if coin ~= nil then text = text .. " for " .. coin end
    end
    if result.stopped ~= nil then
        local why = SellThese.WHY[result.stopped] or tostring(result.stopped)
        if sold > 0 then text = text .. ", then stopped: " .. why else text = text .. ": " .. why end
    end
    if skipped > 0 then
        local its = "their bag slots"
        if skipped == 1 then its = "its bag slot" end
        text = text .. "; " .. plural(skipped, "stack", "stacks") .. " skipped, as " .. its .. " changed"
    end
    text = text .. "."
    if sold > 0 then text = text .. " " .. SellThese.BUYBACK end
    return text
end

function SellThese.Runner(client, sched, done)
    local runner = {}
    local run = nil     -- { steps, at, sold, skipped }

    local function finish(stopped)
        if run == nil then return end
        local result = { sold = run.sold, skipped = run.skipped, stopped = stopped, items = run.items }
        run = nil
        sched:off(SellThese.OWNER)
        if type(done) == "function" then done(result) end
    end

    -- One sale, after passing over the slots that changed; the next one a
    -- frame later. The merchant and the combat lock are read before each.
    local function step()
        if run == nil then return end
        if client.merchantOpen() ~= true then return finish("closed") end
        if client.combatLockdown() ~= false then return finish("combat") end
        if type(client.sellBagItem) ~= "function" then return finish("noCall") end
        while run.at <= #run.steps do
            local s = run.steps[run.at]
            run.at = run.at + 1
            local item, count = client.bagSlot(s.bag, s.slot)
            local same = false
            if item then same = ns.Items.Key(item) == s.key and count == s.count end
            if same then
                local ok, why = client.sellBagItem(s.bag, s.slot)
                if not ok then return finish(why or "raised") end
                run.sold = run.sold + s.count
                run.items[#run.items + 1] = { key = s.key, item = item, count = s.count }
                if run.at > #run.steps then return finish(nil) end
                sched:nextFrame(SellThese.OWNER, step)
                return
            end
            run.skipped = run.skipped + 1
        end
        finish(nil)
    end

    function runner.running() return run ~= nil end
    function runner.start(steps)
        if run ~= nil or type(steps) ~= "table" or #steps == 0 then return false end
        run = { steps = steps, at = 1, sold = 0, skipped = 0, items = {} }
        step()
        return true
    end
    function runner.stop(why) finish(why) end
    return runner
end
