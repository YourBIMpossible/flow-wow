local _, ns = ...

-- fix-button-tooltips (owner 2026-12-02 ~20:08 PST): the rotation icon
-- is built the same way as the Flow and Buffs buttons — one composed
-- string handed to client.hoverTip — so its hover gets the same shape:
-- I.TipLines composes an ARRAY of short lines, never one string. The
-- icon carries no move or size help (it never did), and none is added.
-- Pure composition only. Fails before: no I.TipLines.

local tests = {}
local function I() return ns.RotationIcon end

local CAP = 42

local function eqLines(t, got, want, label)
    t.eq(type(got), "table", label .. ": an array of lines")
    if type(got) ~= "table" then return end
    t.eq(#got, #want, label .. ": the line count")
    for i = 1, math.max(#got, #want) do
        t.eq(got[i], want[i], label .. ": line " .. i)
    end
    for i, line in ipairs(got) do
        if type(line) == "string" then
            t.ok(#line <= CAP, label .. ": line " .. i .. " is within the cap (" .. #line .. "): " .. line)
            t.ok(line:find("when you click", 1, true) == nil, label .. ": line " .. i .. " is no sentence tail")
            t.ok(line:find("; it casts", 1, true) == nil, label .. ": line " .. i .. " carries no old-paragraph bit")
        end
    end
end

tests["rotation icon tip lines: a spell is showing"] = function(t)
    t.eq(type(I().TipLines), "function", "I.TipLines exists")
    if type(I().TipLines) ~= "function" then return end
    eqLines(t, I().TipLines("Frostbolt"), {
        "Rotation icon — the next spell",
        "Next: Frostbolt",
        "It casts nothing; click Flow to cast.",
    }, "icon with a spell")
end

tests["rotation icon tip lines: nothing suggested"] = function(t)
    if type(I().TipLines) ~= "function" then return t.ok(false, "I.TipLines exists") end
    eqLines(t, I().TipLines(nil), {
        "Rotation icon — the next spell",
        "It casts nothing; click Flow to cast.",
    }, "icon with no spell")
    eqLines(t, I().TipLines(""), {
        "Rotation icon — the next spell",
        "It casts nothing; click Flow to cast.",
    }, "an empty name reads as no spell")
end

tests["rotation icon tip lines: the one-string composer is retired"] = function(t)
    t.eq(I().Tip, nil, "I.Tip (one string out) is gone")
end

return tests
