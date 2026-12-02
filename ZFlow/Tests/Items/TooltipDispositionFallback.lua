local _, ns = ...

-- Fix tests (owner fault 6, 2026-12-01): when no keep/sell rule matched an
-- item, its tooltip must say nothing about keeping it. The fallback
-- decision ("Keep: no rule matched (not known)") is developer wording,
-- not advice. A decision a real rule made still gets its line.
-- Red before the fix: Items/TooltipDisposition.lua renders the fallback
-- decision verbatim, so the first two tests fail.

local T = ns.TooltipDisposition
local D = ns.Disposition
local tests = {}

local function leather(count)
    return { key = 2318, name = "Light Leather", count = count, quality = 1, sellPrice = 15, classID = 7 }
end

local function texts(lines)
    local out = {}
    for i = 1, #(lines or {}) do out[i] = lines[i].text end
    return out
end

tests["disposition line fix: the no-rule-matched fallback gets no tooltip line"] = function(t)
    local fallback = { action = "keep", rule = nil, reason = "no rule matched", basis = "unknown",
                       count = 5, reasons = { "no rule matched" } }
    local lines = T.Lines(fallback)
    t.eq(#(lines or {}), 0, "nothing is said when no rule matched")
end

tests["disposition line fix: an item no rule matches gets no tooltip line, end to end"] = function(t)
    local d = D.Decide(leather(5), {})
    t.eq(d.reason, "no rule matched", "the case really is the fallback")
    local lines = T.Lines(d)
    t.eq(#(lines or {}), 0, "no disposition line on the tooltip")
end

tests["disposition line fix: a real rule match still gets its line"] = function(t)
    t.eq(texts(T.Lines({ action = "keep", reason = "quest item", basis = "fact",
                         reasons = { "quest item" } })),
        { "Keep: quest item" }, "a keep a rule decided is still said")
    t.eq(texts(T.Lines({ action = "sell", reason = "junk", basis = "recommendation" })),
        { "Would sell: junk (suggested)" }, "a sell a rule decided is still said")
    t.eq(texts(T.Lines({ action = "keep", reason = "nothing is known about it", basis = "unknown" })),
        { "Keep: nothing is known about it (not known)" },
        "an unknown-basis line that is not the fallback is still said")
end

return tests
