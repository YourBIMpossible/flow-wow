local _, ns = ...

-- Fault 23 (owner, 2026-12-01): restore upstream Flow's auto-sell. The
-- plan half: SellThese.AutoPlan takes the sell list's rows and works out
-- the stacks an automatic run sells when a merchant opens — junk when
-- junk is on, the rest only when "sell all" is on and capped (upstream's
-- 12, the vendor's buyback tab), never a protected item, never part of a
-- stack (a goal holding the rest keeps the whole stack in the bags).
-- SellThese.AutoNote is the chat line after a run, in upstream's shape:
-- what was sold and for how much, then the buyback sentence.
--
-- Fails before: SellThese.AutoPlan and SellThese.AutoNote are nil.

local S = ns.SellThese
local tests = {}

local FANG, SCRAP, FOOD = 97, 2934, 6889

-- A listing by hand, as ItemSell.List makes it: rows carry key, count and
-- the rule that sells them.
local function listing(rows)
    return { list = { ok = true, rows = rows }, notRead = 0 }
end

local SLOTS = {
    { bag = 0, slot = 1, item = FANG, count = 3 },
    { bag = 0, slot = 2, item = FANG, count = 2 },
    { bag = 0, slot = 3, item = SCRAP, count = 1 },
    { bag = 1, slot = 1, item = FOOD, count = 4 },
}

local ROWS = {
    { key = FANG, count = 5, rule = "junk", unit = 4 },
    { key = SCRAP, count = 1, rule = "junk", unit = 1 },
    { key = FOOD, count = 4, rule = "outgrownConsumable", unit = 9 },
}

local function keysOf(steps)
    local out = {}
    for _, s in ipairs(steps or {}) do out[#out + 1] = s.key end
    return table.concat(out, ",")
end

tests["auto plan: junk only sells the junk rows' stacks"] = function(t)
    t.eq(type(S.AutoPlan), "function", "the auto plan is there")
    if type(S.AutoPlan) ~= "function" then return end
    local steps, why = S.AutoPlan(listing(ROWS), SLOTS, { junk = true })
    t.ok(steps ~= nil, "a plan: " .. tostring(why))
    t.eq(keysOf(steps), "97,97,2934", "both fang stacks and the scrap; the food stays")
end

tests["auto plan: sell all adds the rest; both off sells nothing"] = function(t)
    if type(S.AutoPlan) ~= "function" then t.ok(false, "the auto plan is there") return end
    local steps = S.AutoPlan(listing(ROWS), SLOTS, { junk = true, all = true })
    t.eq(keysOf(steps), "97,97,2934,6889", "junk first, then the rest")
    local none, why = S.AutoPlan(listing(ROWS), SLOTS, {})
    t.eq(none, nil, "both switches off: no plan")
    t.eq(why, S.NOTHING, "said as nothing to sell")
    local restOnly = S.AutoPlan(listing(ROWS), SLOTS, { all = true })
    t.eq(keysOf(restOnly), "6889", "sell all without junk: only the rest")
end

tests["auto plan: a protected item is never in the plan"] = function(t)
    if type(S.AutoPlan) ~= "function" then t.ok(false, "the auto plan is there") return end
    local steps = S.AutoPlan(listing(ROWS), SLOTS, { junk = true, all = true, protect = { [FANG] = true } })
    t.eq(keysOf(steps), "2934,6889", "the protected fangs stay; the rest still sells")
    local none, why = S.AutoPlan(listing({ ROWS[1] }), SLOTS, { junk = true, protect = { [FANG] = true } })
    t.eq(none, nil, "only a protected row: no plan")
    t.eq(why, S.NOTHING, "said as nothing to sell")
end

tests["auto plan: the rest is capped at the buyback cap, junk is not"] = function(t)
    if type(S.AutoPlan) ~= "function" then t.ok(false, "the auto plan is there") return end
    local rows, slots = {}, {}
    for i = 1, 15 do
        rows[i] = { key = 1000 + i, count = 1, rule = "outgrownConsumable", unit = 1 }
        slots[i] = { bag = 0, slot = i, item = 1000 + i, count = 1 }
    end
    rows[16] = { key = FANG, count = 3, rule = "junk", unit = 4 }
    slots[16] = { bag = 1, slot = 1, item = FANG, count = 3 }
    local steps = S.AutoPlan(listing(rows), slots, { junk = true, all = true, cap = 12 })
    t.eq(#steps, 13, "12 of the rest plus the one junk stack")
    t.eq(steps[1].key, FANG, "junk first")
end

tests["auto plan: a stack a goal holds part of is left whole"] = function(t)
    if type(S.AutoPlan) ~= "function" then t.ok(false, "the auto plan is there") return end
    -- The row sells 3 of the fangs; the bags hold 5 (a goal holds 2).
    local rows = { { key = FANG, count = 3, rule = "junk", unit = 4 } }
    local steps, why = S.AutoPlan(listing(rows), SLOTS, { junk = true })
    t.eq(steps, nil, "part-held: no plan for that item")
    t.eq(why, S.NOT_WHOLE, "said as can't sell whole")
end

tests["auto plan: reservations not known sells nothing"] = function(t)
    if type(S.AutoPlan) ~= "function" then t.ok(false, "the auto plan is there") return end
    local steps, why = S.AutoPlan({ unavailable = true }, SLOTS, { junk = true })
    t.eq(steps, nil, "unavailable: no plan")
    t.eq(why, S.NOT_KNOWN, "said as can't sell yet")
end

tests["auto note: what was sold, for how much, and the buyback line"] = function(t)
    t.eq(type(S.AutoNote), "function", "the auto note is there")
    if type(S.AutoNote) ~= "function" then return end
    t.eq(S.AutoNote({ sold = 0, skipped = 0, items = {} }, 0), nil, "nothing sold: no line")
    t.eq(S.AutoNote({ sold = 6, skipped = 0, items = {} }, 21),
        "Sold 6 items for 21c. Changed your mind? Buy them back on the merchant's Buyback tab.",
        "the count, the total, the buyback sentence")
    t.eq(S.AutoNote({ sold = 1, skipped = 0, items = {} }, nil),
        "Sold 1 item. Changed your mind? Buy them back on the merchant's Buyback tab.",
        "one item, no total when no price was known")
    local stopped = S.AutoNote({ sold = 2, skipped = 1, stopped = "closed", items = {} }, 8)
    t.ok(stopped ~= nil and stopped:find("then stopped: the merchant window closed", 1, true) ~= nil,
        "a stopped run says why: " .. tostring(stopped))
    t.ok(stopped ~= nil and stopped:find("1 stack skipped", 1, true) ~= nil,
        "and what was skipped: " .. tostring(stopped))
end

return tests
