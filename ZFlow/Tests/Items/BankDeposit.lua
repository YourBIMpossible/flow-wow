local _, ns = ...
-- The bank list's Deposit button (owner fault 19, 2026-12-01: the bank
-- list "does nothing"): Items/Bank.lua's deposit half, the plan and the
-- runner behind the button, on stub reads. The shape is the sell list's
-- (Items/SellThese.lua, lead section 337 item 1): one click, one stack
-- per frame, each slot read again before it is banked, a bank closing,
-- combat or a refused deposit stops the run. The acting call is the
-- client's c.bankBagItem(bag, slot) (CLIENT NEED: the mirror of
-- c.sellBagItem with the bank as its gate); the stub here models that
-- contract. Not tested in game.
--
-- Fails before the change: Bank.Plan, Bank.Runner and Bank.Note are nil.
local tests = {}

local Bank = ns.Bank
local CLOTH, LEATHER, POTION = 2589, 2318, 858

local function key(item) return ns.Items.Key(item) end

local function pick(rows, unread)
    return { ok = true, rows = rows, held = {}, unread = unread or 0 }
end

-- A scheduler that runs one queued frame at a time, when pumped.
local function fakeSched()
    local queue = {}
    local s = {}
    function s.nextFrame(self, owner, fn) queue[#queue + 1] = fn end
    function s.off(self, owner) end
    function s.pump()
        local fn = table.remove(queue, 1)
        if fn then fn() end
    end
    return s
end

-- A stub client holding bag slots; bankBagItem moves a slot to `banked`,
-- as the named client contract will. open/combat are settable.
local function fakeClient(slots, noCall)
    local c = { banked = {}, open = true, combat = false }
    c.slots = {}
    for i, s in ipairs(slots or {}) do
        c.slots[i] = { bag = s.bag, slot = s.slot, item = s.item, count = s.count }
    end
    function c.bankOpen() return c.open end
    function c.combatLockdown() return c.combat end
    function c.bagSlot(bag, slot)
        for _, s in ipairs(c.slots) do
            if s.bag == bag and s.slot == slot then return s.item, s.count end
        end
        return false
    end
    if not noCall then
        function c.bankBagItem(bag, slot)
            for i, s in ipairs(c.slots) do
                if s.bag == bag and s.slot == slot then
                    table.remove(c.slots, i)
                    c.banked[#c.banked + 1] = { bag = bag, slot = slot, item = s.item, count = s.count }
                    return true
                end
            end
            return nil, "bad"
        end
    end
    return c
end

local SLOTS = {
    { bag = 0, slot = 1, item = CLOTH, count = 20 },
    { bag = 0, slot = 2, item = POTION, count = 5 },
    { bag = 0, slot = 3, item = CLOTH, count = 5 },
    { bag = 1, slot = 1, item = LEATHER, count = 4 },
}

tests["bank deposit plan: whole rows become steps in bag and slot order"] = function(t)
    t.eq(type(Bank.Plan), "function", "the plan exists")
    if type(Bank.Plan) ~= "function" then return end
    local steps, why = Bank.Plan(pick({
        { key = key(CLOTH), name = "Linen Cloth", count = 25 },
        { key = key(LEATHER), name = "Light Leather", count = 4 },
    }), SLOTS)
    t.eq(why, nil)
    t.eq(steps, {
        { bag = 0, slot = 1, key = key(CLOTH), count = 20 },
        { bag = 0, slot = 3, key = key(CLOTH), count = 5 },
        { bag = 1, slot = 1, key = key(LEATHER), count = 4 },
    }, "every stack of a listed item, by bag then slot; the potion is left")
end

tests["bank deposit plan: a row the bags hold more of is not whole, and says why"] = function(t)
    if type(Bank.Plan) ~= "function" then t.ok(false, "the plan exists") return end
    -- The row banks 12 of the 25 cloth (a step or a goal holds the rest):
    -- a stack can't be split here, so nothing is planned.
    local steps, why = Bank.Plan(pick({ { key = key(CLOTH), name = "Linen Cloth", count = 12 } }), SLOTS)
    t.eq(steps, nil)
    t.eq(why, Bank.DEPOSIT_NOT_WHOLE)
end

tests["bank deposit plan: nothing, unread and unreadable each say why"] = function(t)
    if type(Bank.Plan) ~= "function" then t.ok(false, "the plan exists") return end
    local steps, why = Bank.Plan(pick({}), SLOTS)
    t.eq(steps, nil)
    t.eq(why, Bank.DEPOSIT_NOTHING)
    steps, why = Bank.Plan(pick({}, 2), SLOTS)
    t.eq(steps, nil)
    t.eq(why, Bank.DEPOSIT_NOT_READ, "items not read are not 'nothing to bank'")
    steps, why = Bank.Plan({ ok = false, rows = {}, held = {} }, SLOTS)
    t.eq(steps, nil)
    t.eq(why, Bank.DEPOSIT_NOT_READ)
    steps, why = Bank.Plan(pick({ { key = key(CLOTH), count = 25 } }), nil)
    t.eq(steps, nil)
    t.eq(why, Bank.DEPOSIT_NOT_READ, "no slot read, no plan")
end

tests["bank deposit runner: one stack per frame, then the result"] = function(t)
    t.eq(type(Bank.Runner), "function", "the runner exists")
    if type(Bank.Runner) ~= "function" then return end
    local sched = fakeSched()
    local c = fakeClient(SLOTS)
    local result
    local runner = Bank.Runner(c, sched, function(r) result = r end)
    local steps = Bank.Plan(pick({
        { key = key(CLOTH), count = 25 }, { key = key(LEATHER), count = 4 },
    }), SLOTS)
    t.eq(runner.start(steps), true)
    t.eq(#c.banked, 1, "one stack at the click")
    sched.pump()
    t.eq(#c.banked, 2, "the next one frame later")
    sched.pump()
    t.eq(#c.banked, 3, "the last one frame later")
    t.eq(result, { banked = 29, skipped = 0, items = {
        { key = key(CLOTH), item = CLOTH, count = 20 },
        { key = key(CLOTH), item = CLOTH, count = 5 },
        { key = key(LEATHER), item = LEATHER, count = 4 },
    } }, "the result: what was banked, in order")
    t.eq(runner.running(), false)
end

tests["bank deposit runner: a bank closing and combat each stop the run"] = function(t)
    if type(Bank.Runner) ~= "function" then t.ok(false, "the runner exists") return end
    local steps = Bank.Plan(pick({ { key = key(CLOTH), count = 25 }, { key = key(LEATHER), count = 4 } }), SLOTS)
    local sched, c, result = fakeSched(), fakeClient(SLOTS)
    local runner = Bank.Runner(c, sched, function(r) result = r end)
    runner.start(steps)
    c.open = false
    sched.pump(); sched.pump()
    t.eq(#c.banked, 1, "nothing after the bank closes")
    t.eq(result.stopped, "closed")
    local sched2, c2, result2 = fakeSched(), fakeClient(SLOTS)
    local runner2 = Bank.Runner(c2, sched2, function(r) result2 = r end)
    runner2.start(steps)
    c2.combat = true
    sched2.pump(); sched2.pump()
    t.eq(#c2.banked, 1, "combat stops the run")
    t.eq(result2.stopped, "combat")
    t.eq(result2.banked, 20)
end

tests["bank deposit runner: a slot that changed after the click is skipped"] = function(t)
    if type(Bank.Runner) ~= "function" then t.ok(false, "the runner exists") return end
    local sched, c, result = fakeSched(), fakeClient(SLOTS)
    local runner = Bank.Runner(c, sched, function(r) result = r end)
    runner.start(Bank.Plan(pick({ { key = key(CLOTH), count = 25 } }), SLOTS))
    t.eq(#c.banked, 1)
    c.slots[2].item, c.slots[2].count = POTION, 5     -- the second cloth stack's slot, changed
    -- slots table order: start removed slot 1's row; the cloth stack at 0:3 is now first.
    sched.pump(); sched.pump()
    t.eq(result.skipped, 1, "the changed slot is skipped, not banked")
    t.eq(result.banked, 20)
end

tests["bank deposit runner: without the bank call it ends, saying so"] = function(t)
    if type(Bank.Runner) ~= "function" then t.ok(false, "the runner exists") return end
    local sched, c, result = fakeSched(), fakeClient(SLOTS, true)
    local runner = Bank.Runner(c, sched, function(r) result = r end)
    runner.start(Bank.Plan(pick({ { key = key(CLOTH), count = 25 } }), SLOTS))
    t.eq(#c.banked, 0)
    t.eq(result.stopped, "noCall")
end

tests["bank deposit note: what a run did, in the player's words"] = function(t)
    t.eq(type(Bank.Note), "function", "the note exists")
    if type(Bank.Note) ~= "function" then return end
    t.eq(Bank.Note({ banked = 29, skipped = 0 }), "Deposited 29 items.")
    t.eq(Bank.Note({ banked = 1, skipped = 0 }), "Deposited 1 item.")
    t.eq(Bank.Note({ banked = 0, skipped = 0, stopped = "combat" }), "Nothing deposited: you are in combat.")
    t.eq(Bank.Note({ banked = 20, skipped = 0, stopped = "closed" }),
        "Deposited 20 items, then stopped: the bank window closed.")
    t.eq(Bank.Note({ banked = 20, skipped = 1 }),
        "Deposited 20 items; 1 stack skipped, as its bag slot changed.")
    t.eq(Bank.Note({ banked = 0, skipped = 0, stopped = "noCall" }),
        "Nothing deposited: this game client can't put items in the bank.")
end

return tests
