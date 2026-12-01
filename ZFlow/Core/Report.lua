-- Problems and timing: where the kernel records what went wrong and what
-- each owner cost, instead of raising an error that stops a file loading.
local _, ns = ...
ns.make = ns.make or {}

-- problems:add(kind, owner, text[, detail]); a repeat of the same problem
-- raises its count instead of growing the list.
function ns.make.problems()
    local list, index = {}, {}
    local P = {}

    function P:add(kind, owner, text, detail)
        kind, owner, text = tostring(kind), tostring(owner), tostring(text)
        local id = kind .. "\0" .. owner .. "\0" .. text .. "\0" .. tostring(detail)
        local entry = index[id]
        if entry then
            entry.count = entry.count + 1
            return entry
        end
        entry = { kind = kind, owner = owner, text = text, detail = detail, count = 1 }
        index[id] = entry
        list[#list + 1] = entry
        return entry
    end

    -- All problems, or only those of one kind, oldest first.
    function P:list(kind)
        local out = {}
        for i = 1, #list do
            if kind == nil or list[i].kind == kind then out[#out + 1] = list[i] end
        end
        return out
    end

    function P:count(kind)
        return #self:list(kind)
    end

    return P
end

-- meter:run(owner, kind, detail, fn, ...) calls fn under pcall, adds the
-- call and its time to the owner's row, and records an error as a problem
-- of `kind`. Returns ok, err.
-- FLOW-PARITY F-07 (lead section 1115; Flow Modules/Perf.lua b657e6e5:17-39):
-- each row also keeps max (its worst call, ms), kb (the memory count after
-- a call less before it, added up, never below 0: the garbage it made; nil
-- while the count was not read) and since (the clock of its first call).
-- count() -> the memory count in KB is handed in (Core/Kernel.lua hands in
-- Lua's own); with none, or one that raises, kb stays not known.
-- meter:reset() clears every row.
function ns.make.meter(k, count)
    local rows = {}
    local M = {}

    local function counted()
        if type(count) ~= "function" then return nil end
        local ok, n = pcall(count)
        if ok and type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge then return n end
        return nil
    end

    function M:run(owner, kind, detail, fn, ...)
        local clock = k.client.clockMs
        local t0 = clock()
        local row = rows[owner]
        if not row then
            row = { calls = 0, ms = 0, errors = 0, max = 0, since = t0 }
            rows[owner] = row
        end
        local before = counted()
        local ok, err = pcall(fn, ...)
        local took = clock() - t0
        local after = counted()
        row.calls = row.calls + 1
        row.ms = row.ms + took
        if took > row.max then row.max = took end
        if before ~= nil and after ~= nil then
            local made = after - before
            if made < 0 then made = 0 end
            if row.kb == nil then row.kb = 0 end
            row.kb = row.kb + made
        end
        if not ok then
            row.errors = row.errors + 1
            k.problems:add(kind, owner, err, detail)
        end
        return ok, err
    end

    -- A copy: { [owner] = { calls, ms, errors, max, kb, since } }.
    function M:report()
        local out = {}
        for owner, row in pairs(rows) do
            out[owner] = { calls = row.calls, ms = row.ms, errors = row.errors, max = row.max, kb = row.kb,
                since = row.since }
        end
        return out
    end

    function M:reset()
        rows = {}
    end

    return M
end
