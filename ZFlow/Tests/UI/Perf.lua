local _, ns = ...

-- Tests for ZFlow/UI/Perf.lua (L6-L, G57): `<slash> perf` prints the timing
-- rows the kernel's meter keeps (the ones a diag snapshot stores), slowest
-- first. It only reads and prints.

local P = ns.Perf
local tests = {}

local REPORT = {
    sellList = { calls = 40, ms = 12, errors = 0 },
    rotation = { calls = 1000, ms = 250, errors = 2 },
    priceWatch = { calls = 3, ms = 12, errors = 0 },
    idle = { calls = 0, ms = 0, errors = 0 },
}

tests["perf rows: slowest first, then the most calls, then the name"] = function(t)
    local rows = P.Rows(REPORT)
    local order = {}
    for i, r in ipairs(rows) do order[i] = r.owner end
    t.eq(order, { "rotation", "sellList", "priceWatch", "idle" })
    t.eq(rows[1], { owner = "rotation", calls = 1000, ms = 250, errors = 2 })
end

tests["perf rows: rows in the wrong shape are left out, never guessed"] = function(t)
    local rows = P.Rows({ good = { calls = 1, ms = 2, errors = 0 }, bad = "x", noMs = { calls = 4 },
                          nan = { calls = 1, ms = 0 / 0, errors = 0 } })
    t.eq(#rows, 3, "the text row is dropped")
    t.eq(rows[1].owner, "good")
    t.eq(rows[2].ms, nil, "a time that is not known stays unknown")
    t.eq(P.Rows(nil), {}, "no report: no rows")
end

tests["perf lines: each module with its time, calls and time per call"] = function(t)
    local lines = P.Lines(REPORT)
    t.eq(lines[1], "Time by module since load, slowest first:")
    t.eq(lines[2], "rotation: 250.0 ms in 1000 calls (0.250 ms each), 2 errors")
    t.eq(lines[3], "sellList: 12.0 ms in 40 calls (0.300 ms each)")
    t.eq(lines[4], "priceWatch: 12.0 ms in 3 calls (4.000 ms each)")
    t.eq(lines[5], "idle: 0.0 ms in 0 calls")
    t.eq(lines[6], "In all: 274.0 ms in 1043 calls; " .. P.MEMORY .. ".")
end

tests["perf lines: one call, one error, and a time that is not known"] = function(t)
    local lines = P.Lines({ a = { calls = 1, ms = 3, errors = 1 }, b = { calls = 2, errors = 0 } })
    t.eq(lines[2], "a: 3.0 ms in 1 call (3.000 ms each), 1 error")
    t.eq(lines[3], "b: time not known, 2 calls")
    t.eq(lines[4], "In all: 3.0 ms in 3 calls (1 module's time not known); " .. P.MEMORY .. ".")
end

-- L6-P (review of e1351c9, low 1; F-086): a call or error count that was not
-- read is "not known", never 0.
tests["perf lines: unknown call and error counts are said, never shown as 0"] = function(t)
    local rows = P.Rows({ a = { ms = 5 }, b = { calls = 2 }, c = { ms = 1, calls = "x", errors = -1 } })
    t.eq(rows[1], { owner = "a", ms = 5 }, "no calls and no errors made up")
    local lines = P.Lines({ a = { ms = 5 }, b = { calls = 2 }, c = {} })
    t.eq(lines[2], "a: 5.0 ms, calls not known, errors not known")
    t.eq(lines[3], "b: time not known, 2 calls, errors not known")
    t.eq(lines[4], "c: time not known, calls not known, errors not known")
    t.eq(lines[5], "In all: 5.0 ms in 2 calls (2 modules' time not known; 2 modules' calls not known); " .. P.MEMORY .. ".")
    for _, l in ipairs(lines) do
        t.ok(not l:find(" 0 calls", 1, true), "no '0 calls' for a count nobody read: " .. l)
    end
    t.eq(P.Lines({ idle = { calls = 0, ms = 0, errors = 0 } })[2], "idle: 0.0 ms in 0 calls", "a read 0 is still 0")
end

tests["perf lines: a limit shows the slowest and says how many are left out"] = function(t)
    local lines = P.Lines(REPORT, 2)
    t.eq(#lines, 5)
    t.eq(lines[4], "and 2 more; type " .. ns.id.slash .. " perf all to see every one.", "the hint names the whole command")
    t.eq(lines[5], "In all: 274.0 ms in 1043 calls; " .. P.MEMORY .. ".", "the total is still of all of them")
    t.eq(P.Lines(REPORT, 2, "/other")[4], "and 2 more; type /other perf all to see every one.", "the slash is the one given")
end

-- L6-P (lows 2 and 6): the words after perf are read whole, through the
-- real slash command.
local function router()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    P.Start(k, diag)
    for i = 1, 14 do k.meter:run("m" .. i, "handler", nil, function() end) end
    local function count(typed)
        local before = #c.printed
        c.slashes[ns.id.slash](typed)
        return #c.printed - before, c.printed[#c.printed]
    end
    return count, k
end

tests["perf command: 'all' is the whole word, in any capitals, through the slash command"] = function(t)
    local count = router()
    t.eq((count("perf")), 1 + P.DEFAULT_ROWS + 2, "the default")
    t.eq((count("PERF ALL")), 1 + 14 + 1, "all, however it is typed")
    t.eq((count("perf 3")), 1 + 3 + 2)
    local n, last = count("perf small")
    t.eq(n, 1, "a word that only contains 'all' is not 'all'")
    t.eq(last, ns.id.title .. ": " .. P.Usage(ns.id.slash))
    t.eq(P.Usage("/zflow"), "Type /zflow perf, /zflow perf <number>, or /zflow perf all.")
end

tests["perf command: 0, a negative number and other words are refused, not guessed"] = function(t)
    local _, k = router()
    for _, typed in ipairs({ "0", "-3", "3 4", "ten", "all of them", "1.5" }) do
        t.eq(P.Run(k, typed), { P.Usage(ns.id.slash) }, "'" .. typed .. "' gets the usage line")
    end
    t.eq(#P.Run(k, "  2  "), 1 + 2 + 2, "spaces around a number are fine")
end

tests["perf lines: nothing measured yet"] = function(t)
    t.eq(P.Lines({}), { P.NONE })
end

-- Lead section 403 (c): timings that could not be read are not "nothing has
-- run". No report, or one whose every row is in the wrong shape, says so.
tests["perf lines: timings that could not be read say so, not 'nothing has run'"] = function(t)
    t.eq(P.UNREAD, "Could not read the timings: nothing to show.")
    t.ok(P.UNREAD ~= P.NONE)
    t.eq(P.Lines(nil), { P.UNREAD })
    t.eq(P.Lines("x"), { P.UNREAD })
    t.eq(P.Lines({ a = "x", b = 3 }), { P.UNREAD }, "every row in the wrong shape")
end

-- ------------------------------------------------------------------ command

local function start()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    P.Start(k, diag)
    return k, c, diag
end

tests["perf command: the word is added and prints the meter's rows"] = function(t)
    local k, c, diag = start()
    t.eq(P.WORD, "perf")
    k.meter:run("slow", "handler", nil, function() c.burn(8) end)
    k.meter:run("fast", "handler", nil, function() c.burn(2) end)
    diag.commands[P.WORD]("")
    local said = {}
    for _, p in ipairs(c.printed) do said[#said + 1] = p end
    t.eq(said[#said - 3], ns.id.title .. ": Time by module since load, slowest first:")
    -- F-07: the worst call; no rates within the first second.
    t.eq(said[#said - 2], ns.id.title .. ": slow: 8.0 ms in 1 call (8.000 ms each), worst 8.0 ms")
    t.eq(said[#said - 1], ns.id.title .. ": fast: 2.0 ms in 1 call (2.000 ms each), worst 2.0 ms")
    t.eq(said[#said], ns.id.title .. ": In all: 10.0 ms in 2 calls; " .. P.MEMORY .. ".")
end

tests["perf command: a number limits the rows, all shows every one"] = function(t)
    local k = start()
    for i = 1, 14 do k.meter:run("m" .. i, "handler", nil, function() end) end
    t.eq(#P.Run(k, ""), 1 + P.DEFAULT_ROWS + 2, "the default limit, the 'more' line and the total")
    t.eq(#P.Run(k, "3"), 1 + 3 + 2)
    t.eq(#P.Run(k, "all"), 1 + 14 + 1)
    t.eq(P.DEFAULT_ROWS, 10)
end

tests["perf command: a meter whose report fails or is missing says the timings could not be read"] = function(t)
    local k = start()
    k.meter = { report = function() error("broken", 0) end }
    t.eq(P.Run(k, ""), { P.UNREAD }, "a report that raises")
    k.meter = { report = function() return nil end }
    t.eq(P.Run(k, ""), { P.UNREAD }, "a report that answers nothing")
    k.meter = nil
    t.eq(P.Run(k, ""), { P.UNREAD }, "no meter at all")
    k.meter = {}
    t.eq(P.Run(k, "all"), { P.UNREAD }, "a meter with no report")
end

tests["perf command: running it changes no timing row"] = function(t)
    local k = start()
    k.meter:run("m", "handler", nil, function() end)
    local before = k.meter:report()
    P.Run(k, "")
    t.eq(k.meter:report(), before, "it reads a copy and measures nothing itself")
end

-- FLOW-PARITY F-07 (lead section 1115; Zen-3's PLAN 3, from-zen RESULTS
-- ~:13495-13520; Flow Modules/Perf.lua b657e6e5:17-39, :91-125): each row
-- also says its worst call, its ms a second and the KB of garbage it made a
-- second (from the meter's max, kb and since, read against now), a "!"
-- line for a call over Perf.HITCH ms, and `perf reset`. The add-on's
-- memory is not read (a client read the lead adds), and the total says so.
-- Fails before: the meter kept calls, ms and errors only; no reset.
tests["perf F-07: worst, ms a second, KB a second, and a hitch line"] = function(t)
    if type(P.HITCH) ~= "number" then return t.ok(false, "no Perf.HITCH") end
    local report = {
        busy = { calls = 100, ms = 400, errors = 0, max = 30, kb = 50, since = 0 },
        calm = { calls = 10, ms = 20, errors = 0, max = 4, since = 0 },
    }
    local lines = P.Lines(report, nil, "/x", 10000)
    -- Lazy's N1 (lead section 1118): the garbage counted is a floor.
    t.eq(lines[2], "busy: 400.0 ms in 100 calls (4.000 ms each), worst 30.0 ms, 40.0 ms/s, at least 5.0 KB/s")
    t.eq(lines[3], "calm: 20.0 ms in 10 calls (2.000 ms each), worst 4.0 ms, 2.0 ms/s, KB not known")
    t.eq(lines[4], P.HITCH_LINE:format("busy", 30))
    t.eq(lines[5], "In all: 420.0 ms in 110 calls; " .. P.MEMORY .. ".")
    t.eq(P.HITCH, 16)
    t.ok(not P.HITCH_LINE:find("Flow", 1, true) and not P.MEMORY:find("Flow", 1, true), "our own words")
    -- Within the first second no rate is said.
    t.eq(P.Lines(report, nil, "/x", 500)[2], "busy: 400.0 ms in 100 calls (4.000 ms each), worst 30.0 ms")
end

tests["perf F-07: perf reset clears the meter, in any case"] = function(t)
    if type(P.RESET) ~= "string" then return t.ok(false, "no Perf.RESET") end
    local k, c = start()
    k.meter:run("slow", "handler", nil, function() c.burn(8) end)
    t.eq(P.Run(k, "  RESET "), { P.RESET })
    t.eq(k.meter:report(), {}, "nothing kept")
    t.eq(P.Run(k, ""), { P.NONE })
end

-- F-07 r2 (lead sections 1117 and 1119): the total says the add-on's own
-- memory, read once per perf word (client.addonMemory); not read: as before.
-- Fails before: the total always said the memory is not read.
tests["perf F-07 r2: the total says the add-on's memory when the client reads it"] = function(t)
    if type(P.MEMORY_KB) ~= "string" then return t.ok(false, "no Perf.MEMORY_KB") end
    local report = { a = { calls = 1, ms = 2, errors = 0 } }
    local lines = P.Lines(report, nil, "/x", nil, 2047.6)
    t.eq(lines[#lines], "In all: 2.0 ms in 1 call; " .. P.MEMORY_KB:format(2048) .. ".")
    local unread = P.Lines(report, nil, "/x", nil, nil)
    t.eq(unread[#unread], "In all: 2.0 ms in 1 call; " .. P.MEMORY .. ".", "not read: as before")
    local k, c = start()
    local asked = 0
    local real = c.addonMemory
    c.addonMemory = function() asked = asked + 1; return real() end
    c.setAddonMemory(512)
    k.meter:run("a", "handler", nil, function() end)
    local out = P.Run(k, "")
    t.eq(out[#out]:sub(-#(P.MEMORY_KB:format(512) .. ".")), P.MEMORY_KB:format(512) .. ".")
    t.eq(asked, 1, "read once per word")
    t.ok(not P.MEMORY_KB:find("Flow", 1, true), "our own words")
end

return tests
