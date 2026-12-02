local _, ns = ...

-- Bank (L6-D, S1 / A4): what to put in the bank, worked out from plain reads.
--
--   bag  = Bank.Entries(stacks, itemInfo)   bag entries, as SellView.Bag makes them
--   ok, why = Bank.Banks(row, needed, rules, waits)
--   pick = Bank.Pick(bag, context)
--
-- The pick half is LOOK ONLY: nothing in it deposits, withdraws, moves
-- or picks up anything, and nothing reads the game: the stacks, the item
-- read, the claims and the choices are passed in. Present.BankLines words
-- the result.
--
-- The deposit half (owner fault 19, 2026-12-01: the bank list window was
-- "a duplicate of my bank but with words and zero function") is the bank
-- list's Deposit button (UI/BankList.lua), shaped as the sell list's
-- button (Items/SellThese.lua, lead section 337 item 1): one click, one
-- stack per frame, each slot read again before it is banked; a bank
-- closing, combat or a refused deposit stops the run.
--
--   steps, why = Bank.Plan(pick, slots)   the button's steps, or why not
--   runner = Bank.Runner(client, sched, done)   runs the steps
--   text = Bank.Note(result)              what a run did, to say on the list
--
-- A row is banked only when the list banks every one of that item in the
-- bags: a stack can't be split here, so a row the list banks only part
-- of (a step or a goal holds the rest) is left alone, as with SellThese.
--
-- Reads and calls (through the injected client):
--   client.bankOpen(), client.combatLockdown()   before each deposit
--   client.bagSlot(bag, slot)                    the slot read again
--   client.bankBagItem(bag, slot) -> true, or nil and why   ACTING: the
--     deposit (CLIENT NEED: the mirror of client.sellBagItem with the
--     bank as its gate; until the client has it, a run ends "noCall"
--     and the list says so, and nothing pretends to move).
--
-- The rule is Flow's banker (Modules/Items/Banker.lua:42-93), ported to
-- Z-Flow's decisions: what Z-Flow keeps for you but nothing on your route
-- uses now goes in (trade goods, profession materials, your never-sell
-- list); what never goes: quest things, consumables, weapons, armor, bags,
-- keys and recipes, and anything a step holds.
--
-- row      { key, action, rule, reason, classID }: an item and its decision
-- needed   { [key] = true }: what a step holds (Resources grants:Held > 0)
-- rules    the player's own: { [key] = "bank" | "carry" } (Flow's
--          banker.rules, imported to account settings.banker.rules)
-- waits    { [key] = quest title }: quest items whose next step is on
--          another continent
--
-- context: what Disposition.Decide takes (grants, choices, ...), plus
--   bankRules = rules, questWaits = waits
--
-- pick = {
--   ok    false when the bags were not read (then both lists are empty)
--   rows  what to bank, biggest count first: { key, name, count, reason }
--   held  what stays with you because a step holds it: { key, name, count }
-- }
-- A hold keeps only what it holds: of 20 with 8 held, 8 stay and the other
-- 12 are decided as if nothing held them. The player's own "bank" or
-- "carry" rule for an item wins over a hold, as it always has.

local Bank = {}
ns.Bank = Bank

-- Item classes that stay with you whatever the rule says (Flow's `stays`,
-- Banker.lua:44-52, by the game's class number instead of its name).
Bank.STAYS = { [12] = "quest", [0] = "consumable", [2] = "weapon", [4] = "armor", [1] = "bag",
               [13] = "key", [9] = "recipe" }
Bank.TRADE_GOODS = 7
-- The rules that mark something kept for later (Flow's B.LATER_RULES).
Bank.LATER_RULES = { professionMaterial = true, neverSell = true }

local function isCount(n)
    return type(n) == "number" and n == n and n >= 0 and n < math.huge
end

local function isWhole(n)
    return isCount(n) and n == math.floor(n)
end

function Bank.Entries(stacks, itemInfo)
    if type(stacks) ~= "table" then return nil end
    local out = {}
    for i = 1, #stacks do
        local s = stacks[i]
        local key = type(s) == "table" and ns.Items.Key(s.item) or nil
        local entry = {}
        if key ~= nil then
            entry.key = key
            if isCount(s.count) then entry.count = s.count end
            if type(itemInfo) == "function" then
                local ok, f = pcall(itemInfo, s.item)
                if ok and type(f) == "table" then
                    if type(f.name) == "string" and f.name ~= "" then entry.name = f.name end
                    if isWhole(f.quality) then entry.quality = f.quality end
                    if isCount(f.sellPrice) then entry.sellPrice = f.sellPrice end
                    if isWhole(f.classID) then entry.classID = f.classID end
                end
            end
        end
        out[i] = entry
    end
    return out
end

function Bank.Banks(row, needed, rules, waits)
    if type(row) ~= "table" or row.action ~= "keep" then return false, "not something kept for you" end
    local key = row.key
    local mine = type(rules) == "table" and key ~= nil and rules[key] or nil
    if mine == "carry" then return false, "you chose to carry it" end
    if mine == "bank" then return true, "you chose to bank it" end
    if type(needed) == "table" and key ~= nil and needed[key] then return false, "a step on your route uses it" end
    local wait = type(waits) == "table" and key ~= nil and waits[key] or nil
    if wait then return true, "its quest (" .. tostring(wait) .. ") continues on another continent" end
    if row.rule == "leftover" then return true, "it waits for a quest you don't have yet" end
    if type(row.reason) == "string" and row.reason:find("for your quest", 1, true) then
        return false, "your quest needs it"
    end
    if row.classID ~= nil and Bank.STAYS[row.classID] then return false, "you carry it" end
    if Bank.LATER_RULES[row.rule or ""] then return true, "kept for later" end
    if row.classID == Bank.TRADE_GOODS then return true, "kept for later" end
    -- Its kind was not read: that is not an answer. The third value says so,
    -- and Pick counts it instead of passing over it (F-086).
    if row.classID == nil then return false, "its kind was not read", true end
    return false, "you carry it"
end

-- The bag as one item per key, in the order first met; counts summed, nil
-- when one stack had none. Entries with no key are left out.
local function gather(bag)
    local items, byKey = {}, {}
    for idx = 1, #bag do
        local e = bag[idx]
        if type(e) == "table" and e.key ~= nil then
            local held = byKey[e.key]
            if not held then
                local item = {}
                for k, v in pairs(e) do item[k] = v end
                if not isCount(item.count) then item.count = nil end
                held = { item = item, counted = item.count ~= nil }
                byKey[e.key] = held
                items[#items + 1] = item
            else
                local item = held.item
                if held.counted and isCount(e.count) then
                    item.count = item.count + e.count
                else
                    held.counted, item.count = false, nil
                end
                for k, v in pairs(e) do
                    if k ~= "count" and item[k] == nil then item[k] = v end
                end
            end
        end
    end
    return items
end

local function heldOf(grants, key)
    if type(grants) ~= "table" or type(grants.Held) ~= "function" then return nil end
    local ok, n = pcall(grants.Held, grants, key)
    if not ok or not isCount(n) or n <= 0 then return nil end
    return n
end

function Bank.Pick(bag, context)
    if type(bag) ~= "table" then return { ok = false, rows = {}, held = {}, unread = nil } end
    context = type(context) == "table" and context or {}
    local D = ns.Disposition
    local rows, held, needed = {}, {}, {}
    local unread = 0
    local items = gather(bag)
    for idx = 1, #items do
        local item = items[idx]
        local n = heldOf(context.grants, item.key)
        if n then
            needed[item.key] = true
            -- Holds come off the bags first (Resources.Resolve): what the
            -- bags have of it is all that can stay with you.
            local inBags = isCount(item.count) and math.min(n, item.count) or n
            held[#held + 1] = { key = item.key, name = item.name, count = inBags, quality = item.quality }
        end
    end
    local rules = type(context.bankRules) == "table" and context.bankRules or nil
    for idx = 1, #items do
        local item = items[idx]
        local d = D.Decide(item, context)
        local count = item.count
        local n = needed[item.key] and heldOf(context.grants, item.key) or nil
        local yes, why, notRead
        if n and not (rules and rules[item.key]) then
            -- A step holds n of them: those stay. Only the rest is decided,
            -- by what the rules after the hold say of it. A count not read
            -- can't be split, so then all of it stays.
            local rest = d.rule == "held" and d.rest or d
            if isCount(count) and count > n and type(rest) == "table" then
                local row = { key = item.key, action = rest.action, rule = rest.rule, reason = rest.reason,
                              classID = item.classID }
                yes, why, notRead = Bank.Banks(row, nil, rules, context.questWaits)
                count = count - n
            end
        else
            -- No hold, or the player's own bank / carry choice, which wins.
            local row = { key = item.key, action = d.action, rule = d.rule, reason = d.reason, classID = item.classID }
            yes, why, notRead = Bank.Banks(row, needed, rules, context.questWaits)
        end
        if yes then
            rows[#rows + 1] = { key = item.key, name = item.name, count = count, reason = why, quality = item.quality }
        elseif notRead then
            unread = unread + 1
        end
    end
    table.sort(rows, function(a, b)
        local ca, cb = isCount(a.count) and a.count or -1, isCount(b.count) and b.count or -1
        if ca ~= cb then return ca > cb end
        return tostring(a.name or a.key) < tostring(b.name or b.key)
    end)
    return { ok = true, rows = rows, held = held, unread = unread }
end

-- The deposit half: the button's words, its plan and its runner. The
-- words are the player's, as SellThese' are: why the button can't be
-- pressed stands on the button, and what a run did stands on the list.
Bank.DEPOSIT_KEY = "bankDeposit"
Bank.DEPOSIT_TEXT = "Deposit"
Bank.DEPOSITING = "Depositing..."
-- The button's words when it can't be pressed: why, said on the button.
Bank.DEPOSIT_NOTHING = "Nothing to bank"
Bank.DEPOSIT_NOT_READ = "Bags not read"
Bank.DEPOSIT_NOT_WHOLE = "Can't bank part"
Bank.DEPOSIT_TIPS = {
    [Bank.DEPOSIT_NOTHING] = "Nothing in your bags is on the bank list.",
    [Bank.DEPOSIT_NOT_READ] = "Your bags or their items were not read yet. Reopen the bank window.",
    [Bank.DEPOSIT_NOT_WHOLE] = "Part of each item listed is held for a step or a goal, and a stack can't be split here. Bank those by hand.",
    [Bank.DEPOSITING] = "Putting the listed items in your bank, one stack at a time.",
}
Bank.DEPOSIT_TIP = "Puts the items listed above into your bank, one stack at a time."
-- Why a run stopped, in the player's words.
Bank.DEPOSIT_WHY = {
    combat = "you are in combat",
    closed = "the bank window closed",
    noCall = "this game client can't put items in the bank",
    raised = "the game refused the deposit",
    bad = "a bag slot could not be read",
}

function Bank.DepositTip(why)
    return Bank.DEPOSIT_TIPS[why] or Bank.DEPOSIT_TIP
end

local function plural(n, one, many)
    if n == 1 then return one end
    return many
end

local function bySlot(a, b)
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
end

-- The steps a click would bank: every stack of every row the pick lists,
-- in bag then slot order. A row whose count is not all the bags have of
-- it (a step or a goal holds the rest) can't be split, so it is left
-- out; when no row is left whole, that is the why.
function Bank.Plan(pick, slots)
    if type(pick) ~= "table" or not pick.ok or type(pick.rows) ~= "table" then
        return nil, Bank.DEPOSIT_NOT_READ
    end
    if #pick.rows == 0 then
        if (tonumber(pick.unread) or 0) > 0 then return nil, Bank.DEPOSIT_NOT_READ end
        return nil, Bank.DEPOSIT_NOTHING
    end
    if type(slots) ~= "table" then return nil, Bank.DEPOSIT_NOT_READ end
    local byKey, total = {}, {}
    for _, s in ipairs(slots) do
        local key
        if type(s) == "table" then key = ns.Items.Key(s.item) end
        if key ~= nil and isWhole(s.count) and isWhole(s.bag) and isWhole(s.slot) then
            local held = byKey[key] or {}
            byKey[key] = held
            held[#held + 1] = { bag = s.bag, slot = s.slot, key = key, count = s.count }
            total[key] = (total[key] or 0) + s.count
        end
    end
    local steps = {}
    for _, row in ipairs(pick.rows) do
        if isWhole(row.count) and row.count > 0 and total[row.key] == row.count then
            for _, step in ipairs(byKey[row.key]) do steps[#steps + 1] = step end
        end
    end
    if #steps == 0 then return nil, Bank.DEPOSIT_NOT_WHOLE end
    table.sort(steps, bySlot)
    return steps
end

function Bank.Note(result)
    if type(result) ~= "table" then result = {} end
    local banked = tonumber(result.banked) or 0
    local skipped = tonumber(result.skipped) or 0
    local text = "Nothing deposited"
    if banked > 0 then text = "Deposited " .. banked .. " " .. plural(banked, "item", "items") end
    if result.stopped ~= nil then
        local why = Bank.DEPOSIT_WHY[result.stopped] or tostring(result.stopped)
        if banked > 0 then text = text .. ", then stopped: " .. why else text = text .. ": " .. why end
    end
    if skipped > 0 then
        local its = "their bag slots"
        if skipped == 1 then its = "its bag slot" end
        text = text .. "; " .. skipped .. " " .. plural(skipped, "stack", "stacks")
            .. " skipped, as " .. its .. " changed"
    end
    text = text .. "."
    return text
end

-- The run a click starts: one deposit now, then one each frame. The
-- bank and the combat lock are read before each, and each slot is read
-- again just before it is banked and skipped when it no longer holds
-- the same item and count. Never automatic: only runner.start deposits,
-- and only the button's click calls it.
function Bank.Runner(client, sched, done)
    local runner = {}
    local run = nil     -- { steps, at, banked, skipped, items }

    local function finish(stopped)
        if run == nil then return end
        local result = { banked = run.banked, skipped = run.skipped, stopped = stopped, items = run.items }
        run = nil
        sched:off(Bank.DEPOSIT_KEY)
        if type(done) == "function" then done(result) end
    end

    local function step()
        if run == nil then return end
        if client.bankOpen() ~= true then return finish("closed") end
        if client.combatLockdown() ~= false then return finish("combat") end
        if type(client.bankBagItem) ~= "function" then return finish("noCall") end
        while run.at <= #run.steps do
            local s = run.steps[run.at]
            run.at = run.at + 1
            local item, count = client.bagSlot(s.bag, s.slot)
            local same = false
            if item then same = ns.Items.Key(item) == s.key and count == s.count end
            if same then
                local ok, why = client.bankBagItem(s.bag, s.slot)
                if not ok then return finish(why or "raised") end
                run.banked = run.banked + s.count
                run.items[#run.items + 1] = { key = s.key, item = item, count = s.count }
                if run.at > #run.steps then return finish(nil) end
                sched:nextFrame(Bank.DEPOSIT_KEY, step)
                return
            end
            run.skipped = run.skipped + 1
        end
        finish(nil)
    end

    function runner.running() return run ~= nil end
    function runner.start(steps)
        if run ~= nil or type(steps) ~= "table" or #steps == 0 then return false end
        run = { steps = steps, at = 1, banked = 0, skipped = 0, items = {} }
        step()
        return true
    end
    function runner.stop(why) finish(why) end
    return runner
end
