local _, ns = ...

-- FLOW-PARITY F-07 (lead section 1115): the kernel's meter (Core/Report.lua)
-- keeps, per owner, the worst call (max, ms), the garbage made (kb: the
-- memory count after a call less before it, never below 0), and since (the
-- clock of the first call), and can be reset. The counter is handed in
-- (ns.make.meter(k, count)); the kernel hands in Lua's own, here a fake.
-- Fails before: the meter took no counter and kept calls, ms and errors.
local tests = {}

local function meterWith()
    local clock, kb = 1000, 200
    local k = { client = { clockMs = function() return clock end }, problems = ns.make.problems() }
    local m = ns.make.meter(k, function() return kb end)
    local function step(ms, made)
        return function()
            clock = clock + ms
            kb = kb + made
        end
    end
    return m, step
end

tests["meter F-07: the worst call, the garbage made, and since"] = function(t)
    local m, step = meterWith()
    m:run("a", "handler", nil, step(20, 5))
    m:run("a", "handler", nil, step(10, -3))
    local r = m:report().a
    t.ok(type(r) == "table", "a row")
    if type(r) ~= "table" then return end
    t.eq({ r.calls, r.ms, r.max, r.kb, r.since }, { 2, 30, 20, 5, 1000 },
        "worst 20 ms; 5 KB made, the collection's -3 not taken off; since the first call")
end

tests["meter F-07: a counter that raises or gives no number costs nothing"] = function(t)
    local clock = 0
    local k = { client = { clockMs = function() return clock end }, problems = ns.make.problems() }
    local m = ns.make.meter(k, function() error("test: no count") end)
    local ok = m:run("a", "handler", nil, function() clock = clock + 3 end)
    t.eq(ok, true)
    t.eq(m:report().a.kb, nil, "not known, never 0")
    t.eq(m:report().a.max, 3)
    local m2 = ns.make.meter(k)
    m2:run("b", "handler", nil, function() end)
    t.eq(m2:report().b.kb, nil, "no counter handed in: not known")
end

tests["meter F-07: reset clears every row"] = function(t)
    local m, step = meterWith()
    m:run("a", "handler", nil, step(5, 1))
    t.eq(type(m.reset), "function")
    if type(m.reset) ~= "function" then return end
    m:reset()
    t.eq(m:report(), {})
    m:run("a", "handler", nil, step(7, 0))
    t.eq(m:report().a.calls, 1, "counts again from the reset")
end

return tests
