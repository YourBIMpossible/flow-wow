-- Perf (L6-L, G57): `<slash> perf` prints the timing rows the kernel's
-- meter keeps for each module (the rows a diag snapshot stores), slowest
-- first: how long its handlers, ticks and jobs have taken since the
-- interface loaded, in how many calls, and how many raised.
--
--   <slash> perf          the slowest Perf.DEFAULT_ROWS
--   <slash> perf <n>      the slowest n
--   <slash> perf all      every one
--
-- It only reads a copy of the rows (k.meter:report()) and prints. It
-- measures nothing itself, changes no row and no setting. Core/Diag.lua is
-- not changed: only its commands table is used.
--
--   rows  = Perf.Rows(report)          sorted; { owner, calls, ms, errors }
--   lines = Perf.Lines(report, limit)  what to say, without the title
--   lines = Perf.Run(k, rest)
--   Perf.Start(k, diag) -> { run = fn }
--
--   <slash> perf reset    clears the meter's rows (F-07); they count from now
--
-- FLOW-PARITY F-07 (lead section 1115; Flow Modules/Perf.lua b657e6e5:91-125):
-- a row from the meter also says its worst call (max), and, a second or
-- more after its first call (since, read against now), its ms a second and
-- the KB of garbage it made a second (kb; "KB not known" when not read).
-- A call over Perf.HITCH ms gets a Perf.HITCH_LINE. The add-on's own memory
-- is not read (a client read the lead adds); the total says so.
-- report: { [owner] = { calls, ms, errors[, max, kb, since] } }. A row that is no table is
-- left out; a time that is not a number is "not known", never 0. An empty
-- report is Perf.NONE; no report, or one with no row that can be read, is
-- Perf.UNREAD.
local _, ns = ...

local Perf = {}
ns.Perf = Perf

Perf.WORD = "perf"
Perf.DEFAULT_ROWS = 10
Perf.NONE = "No timing yet: nothing has run."
-- Lead section 403 (c): the meter gave no report, or none of its rows could
-- be read. That is not "nothing has run".
Perf.UNREAD = "Could not read the timings: nothing to show."
-- F-07, our own words.
Perf.HITCH = 16
Perf.HITCH_LINE = "! %s: its slowest call took %.1f ms, long enough to feel"
Perf.MEMORY = "the add-on's memory is not read yet"
-- F-07 r2 (lead section 1119): the add-on's own memory, read once per word
-- (client.addonMemory, Core/Client.lua).
Perf.MEMORY_KB = "the add-on holds %d KB of memory"
Perf.RESET = "Timings cleared; they count from now."

local function isCount(n)
    return type(n) == "number" and n == n and n >= 0 and n < math.huge
end

function Perf.Rows(report)
    local rows = {}
    if type(report) ~= "table" then return rows end
    for owner, r in pairs(report) do
        if type(r) == "table" then
            rows[#rows + 1] = {
                owner = tostring(owner),
                -- A figure that was not read stays nil: "not known", never 0.
                calls = isCount(r.calls) and r.calls or nil,
                ms = isCount(r.ms) and r.ms or nil,
                errors = isCount(r.errors) and r.errors or nil,
            }
            local row = rows[#rows]
            if isCount(r.max) then row.max = r.max end
            if isCount(r.kb) then row.kb = r.kb end
            if isCount(r.since) then row.since = r.since end
        end
    end
    table.sort(rows, function(a, b)
        if (a.ms ~= nil) ~= (b.ms ~= nil) then return a.ms ~= nil end      -- a known time first
        if a.ms ~= b.ms then return a.ms > b.ms end
        local ca, cb = a.calls or -1, b.calls or -1                       -- then the most calls
        if ca ~= cb then return ca > cb end
        return a.owner < b.owner
    end)
    return rows
end

-- How to use the word, with the whole command as it is typed.
function Perf.Usage(slash)
    local cmd = tostring(slash or ns.id.slash) .. " " .. Perf.WORD
    return "Type " .. cmd .. ", " .. cmd .. " <number>, or " .. cmd .. " all."
end

local function count(n, one, many)
    return string.format("%.0f", n) .. " " .. (n == 1 and one or many)
end

-- F-07: the worst call, then the rates once a second has gone by.
local function extra(r, now)
    local out = ""
    if r.max ~= nil then out = out .. ", worst " .. string.format("%.1f", r.max) .. " ms" end
    if r.since == nil or not isCount(now) or now - r.since < 1000 then return out end
    local secs = (now - r.since) / 1000
    if r.ms ~= nil then out = out .. ", " .. string.format("%.1f", r.ms / secs) .. " ms/s" end
    if r.kb ~= nil then
        -- Lazy's N1 (lead section 1118): garbage collected inside a call is
        -- not seen, so the figure is a floor.
        out = out .. ", at least " .. string.format("%.1f", r.kb / secs) .. " KB/s"
    else
        out = out .. ", KB not known"
    end
    return out
end

local function rowText(r, now)
    local text
    local calls = r.calls ~= nil and count(r.calls, "call", "calls") or "calls not known"
    if r.ms == nil then
        text = r.owner .. ": time not known, " .. calls
    elseif r.calls == nil then
        text = r.owner .. ": " .. string.format("%.1f", r.ms) .. " ms, " .. calls
    else
        text = r.owner .. ": " .. string.format("%.1f", r.ms) .. " ms in " .. calls
        if r.calls > 0 then text = text .. " (" .. string.format("%.3f", r.ms / r.calls) .. " ms each)" end
    end
    text = text .. extra(r, now)
    if r.errors == nil then
        text = text .. ", errors not known"
    elseif r.errors > 0 then
        text = text .. ", " .. count(r.errors, "error", "errors")
    end
    return text
end

local function modules(n, what)
    return n .. (n == 1 and " module's " or " modules' ") .. what .. " not known"
end

-- slash: the command as it is typed (for the hint); the addon's own when
-- not given.
-- now: the clock (client.clockMs) for the rates; nil: no rate is said.
-- memory: the add-on's own memory in KB (F-07 r2), or nil: not read.
function Perf.Lines(report, limit, slash, now, memory)
    if type(report) ~= "table" then return { Perf.UNREAD } end
    local rows = Perf.Rows(report)
    if #rows == 0 then
        if next(report) ~= nil then return { Perf.UNREAD } end
        return { Perf.NONE }
    end
    local shown = #rows
    if isCount(limit) and limit >= 1 and limit < #rows then shown = math.floor(limit) end
    local lines = { "Time by module since load, slowest first:" }
    local ms, calls, noTime, noCalls = 0, 0, 0, 0
    for i = 1, #rows do
        local r = rows[i]
        if i <= shown then lines[#lines + 1] = rowText(r, now) end
        if r.calls == nil then noCalls = noCalls + 1 else calls = calls + r.calls end
        if r.ms == nil then noTime = noTime + 1 else ms = ms + r.ms end
    end
    if shown < #rows then
        lines[#lines + 1] = "and " .. (#rows - shown) .. " more; type " .. tostring(slash or ns.id.slash)
            .. " " .. Perf.WORD .. " all to see every one."
    end
    for _, r in ipairs(rows) do
        if r.max ~= nil and r.max > Perf.HITCH then lines[#lines + 1] = Perf.HITCH_LINE:format(r.owner, r.max) end
    end
    local total = "In all: " .. string.format("%.1f", ms) .. " ms in " .. count(calls, "call", "calls")
    local notes = {}
    if noTime > 0 then notes[#notes + 1] = modules(noTime, "time") end
    if noCalls > 0 then notes[#notes + 1] = modules(noCalls, "calls") end
    if #notes > 0 then total = total .. " (" .. table.concat(notes, "; ") .. ")" end
    local said = Perf.MEMORY
    if isCount(memory) then said = Perf.MEMORY_KB:format(math.floor(memory + 0.5)) end
    lines[#lines + 1] = total .. "; " .. said .. "."
    return lines
end

-- rest: nothing (the slowest DEFAULT_ROWS), a whole number of 1 or more, or
-- the word "all". Anything else gets the usage line: "small" is not "all",
-- and 0 or -3 is not guessed at.
function Perf.Run(k, rest)
    rest = (tostring(rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
    local slash = type(k.id) == "table" and k.id.slash or ns.id.slash
    local meter = k.meter
    if rest == "reset" then
        if type(meter) == "table" and type(meter.reset) == "function" then pcall(meter.reset, meter) end
        return { Perf.RESET }
    end
    local limit
    if rest == "" then
        limit = Perf.DEFAULT_ROWS
    elseif rest == "all" then
        limit = nil
    elseif rest:match("^%d+$") and tonumber(rest) >= 1 then
        limit = tonumber(rest)
    else
        return { Perf.Usage(slash) }
    end
    local ok, report = false, nil
    if type(meter) == "table" and type(meter.report) == "function" then
        ok, report = pcall(meter.report, meter)
    end
    local now = nil
    if type(k.client) == "table" and type(k.client.clockMs) == "function" then
        local okT, t = pcall(k.client.clockMs)
        if okT then now = t end
    end
    if not ok then report = nil end
    -- F-07 r2: the add-on's memory, read once for this word.
    local memory = nil
    if type(k.client) == "table" and type(k.client.addonMemory) == "function" then
        local okM, kb = pcall(k.client.addonMemory)
        if okM then memory = kb end
    end
    return Perf.Lines(report, limit, slash, now, memory)
end

function Perf.Start(k, diag)
    local function run(rest)
        local lines = Perf.Run(k, rest)
        for i = 1, #lines do k.client.print(k.id.title .. ": " .. lines[i]) end
    end
    if diag and type(diag.commands) == "table" then
        diag.commands[Perf.WORD] = run
        if type(diag.help) == "table" then
            diag.help[Perf.WORD] = "the slowest modules' timings; perf <n> for n rows, perf all for every one,"
                .. " perf reset to count from now"
        end
    end
    return { run = run }
end

-- The addon's own: the word is added when this file loads.
ns.perf = Perf.Start(ns, ns.diag)
