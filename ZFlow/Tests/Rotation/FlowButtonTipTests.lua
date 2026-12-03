local _, ns = ...

-- fix-button-tooltips (owner 2026-12-02 ~20:08 PST, screenshot): hovering
-- the Buffs button showed ONE unwrapped line across the whole screen:
-- "Buff button, for your self buffs. Casts Swiftness Potion on you when
-- you click it. To move it, hold Ctrl and drag it. Size 80%: hold Ctrl
-- and turn the mouse wheel over it to resize. Both outside fights."
-- His words: "Why is this tooltip so long? Why do we have to have it
-- like this? This has to be fixable."
--
-- The fix pinned here: FB.TipLines composes an ARRAY of short lines,
-- never one concatenated string. Line 1 names the button, line 2 says
-- what a click does now, the nothing-held why arrives as lines, and the
-- move/resize help is two short lines at the end. The size percentage
-- stays only where it lives nowhere else: the Flow button's size is a
-- Settings row ("Flow button size"), so its hover drops the number;
-- the self button's size has no Settings row (it is saved at the D-11
-- store paths by the Ctrl + wheel gesture alone), so its hover keeps
-- one short "Size: N%" line. Pure composition only: the draw side is
-- the client's (the lines form of client.hoverTip is the CLIENT NEED
-- in this slice's READY). Fails before: no FB.TipLines, no FB.SizeShare.

local tests = {}
local function FB() return ns.FlowButton end

local CAP = 42

local function eqLines(t, got, want, label)
    t.eq(type(got), "table", label .. ": an array of lines")
    if type(got) ~= "table" then return end
    t.eq(#got, #want, label .. ": the line count")
    for i = 1, math.max(#got, #want) do
        t.eq(got[i], want[i], label .. ": line " .. i)
    end
end

local OLD_BITS = { "when you click it", "on you when", "To move it",
    "mouse wheel over it", "Both outside fights", "Casts " }

local function checkShape(t, lines, label)
    t.eq(type(lines), "table", label .. ": an array of lines")
    if type(lines) ~= "table" then return end
    t.ok(#lines >= 2, label .. ": more than one line")
    for i, line in ipairs(lines) do
        t.eq(type(line), "string", label .. ": line " .. i .. " is text")
        if type(line) == "string" then
            t.ok(#line <= CAP, label .. ": line " .. i .. " is within the cap (" .. #line .. "): " .. line)
            for _, bit in ipairs(OLD_BITS) do
                t.ok(line:find(bit, 1, true) == nil,
                    label .. ": line " .. i .. " carries no old-paragraph bit (" .. bit .. ")")
            end
        end
    end
end

tests["button tip lines: the self button holding a buff (the owner's screenshot)"] = function(t)
    t.eq(type(FB().TipLines), "function", "FB.TipLines exists")
    if type(FB().TipLines) ~= "function" then return end
    local lines = FB().TipLines("self", nil, { spell = "Swiftness Potion" }, nil, 0.8)
    eqLines(t, lines, {
        "Buffs — your self buffs",
        "Click: Swiftness Potion",
        "Size: 80%",
        "Ctrl + drag to move",
        "Ctrl + mouse wheel to resize",
    }, "self holding a potion at 80%")
    checkShape(t, lines, "self holding a potion at 80%")
end

tests["button tip lines: the flow button holding a spell drops the size number"] = function(t)
    if type(FB().TipLines) ~= "function" then return t.ok(false, "FB.TipLines exists") end
    local lines = FB().TipLines("flow", nil, { spell = "Stormstrike" }, nil, 1.5)
    eqLines(t, lines, {
        "Flow — your next spell",
        "Click: Stormstrike",
        "Ctrl + drag to move",
        "Ctrl + mouse wheel to resize",
    }, "flow holding a spell at 150%")
    checkShape(t, lines, "flow holding a spell at 150%")
    for _, line in ipairs(lines) do
        t.ok(line:find("^Size:") == nil, "the Flow button's size lives in Settings, not on its hover: " .. line)
    end
end

tests["button tip lines: the flow button in a fight names the new suggestion"] = function(t)
    if type(FB().TipLines) ~= "function" then return t.ok(false, "FB.TipLines exists") end
    local lines = FB().TipLines("flow", nil, { spell = "Stormstrike" }, "Attack", 1)
    eqLines(t, lines, {
        "Flow — your next spell",
        "Click: Stormstrike",
        "Now suggested: Attack",
        "This button changes after the fight",
        "Ctrl + drag to move",
        "Ctrl + mouse wheel to resize",
    }, "flow in a fight")
    checkShape(t, lines, "flow in a fight")
    local same = FB().TipLines("flow", nil, { spell = "Stormstrike" }, "Stormstrike", 1)
    eqLines(t, same, {
        "Flow — your next spell",
        "Click: Stormstrike",
        "Ctrl + drag to move",
        "Ctrl + mouse wheel to resize",
    }, "the suggestion is what it holds: no extra lines")
    local selfLines = FB().TipLines("self", nil, { spell = "Inner Fire" }, "Attack", 1)
    eqLines(t, selfLines, {
        "Buffs — your self buffs",
        "Click: Inner Fire",
        "Size: 100%",
        "Ctrl + drag to move",
        "Ctrl + mouse wheel to resize",
    }, "the self button never gets the fight lines")
end

tests["button tip lines: an item hold names the item"] = function(t)
    if type(FB().TipLines) ~= "function" then return t.ok(false, "FB.TipLines exists") end
    local lines = FB().TipLines("flow", nil, { item = "Bristle Whisker Catfish" }, nil, 1)
    eqLines(t, lines, {
        "Flow — your next spell",
        "Click: Bristle Whisker Catfish",
        "Ctrl + drag to move",
        "Ctrl + mouse wheel to resize",
    }, "flow holding the fish")
    checkShape(t, lines, "flow holding the fish")
end

tests["button tip lines: nothing held shows the why as lines, then the help"] = function(t)
    if type(FB().TipLines) ~= "function" then return t.ok(false, "FB.TipLines exists") end
    local lines = FB().TipLines("self",
        { "Nothing to cast now.", "Every buff you know is up." }, nil, nil, 0.8)
    eqLines(t, lines, {
        "Buffs — your self buffs",
        "Nothing to cast now.",
        "Every buff you know is up.",
        "Size: 80%",
        "Ctrl + drag to move",
        "Ctrl + mouse wheel to resize",
    }, "self holding nothing")
    checkShape(t, lines, "self holding nothing")
    local bare = FB().TipLines("flow", { "Nothing to cast now." }, nil, nil, nil)
    eqLines(t, bare, {
        "Flow — your next spell",
        "Nothing to cast now.",
    }, "no scale read: no size line and no help lines, as before")
    local one = FB().TipLines("flow", "Nothing to cast now.", nil, nil, nil)
    eqLines(t, one, {
        "Flow — your next spell",
        "Nothing to cast now.",
    }, "a why given as one string still lands as one line")
end

tests["button tip lines: a pending item is two lines and no help"] = function(t)
    if type(FB().TipLines) ~= "function" then return t.ok(false, "FB.TipLines exists") end
    eqLines(t, FB().TipLines("self", nil, { item = "item:123", pending = true }, nil, 0.8), {
        "Buffs — your self buffs",
        "Item not loaded yet.",
    }, "self with a pending item")
    eqLines(t, FB().TipLines("flow", nil, { item = "item:123", pending = true }, nil, 1), {
        "Flow — your next spell",
        "Item not loaded yet.",
    }, "flow with a pending item")
end

tests["button tip lines: the size share"] = function(t)
    t.eq(type(FB().SizeShare), "function", "FB.SizeShare exists")
    if type(FB().SizeShare) ~= "function" then return end
    t.eq(FB().SizeShare(0.8), "Size: 80%")
    t.eq(FB().SizeShare(1), "Size: 100%")
    t.eq(FB().SizeShare(2), "Size: 200%")
    t.eq(FB().SizeShare(0.55), "Size: 55%")
    t.eq(FB().SizeShare(nil), "Size: 100%", "not known: full size, the default")
    t.eq(FB().SizeShare(0 / 0), "Size: 100%")
    t.eq(FB().SizeShare("big"), "Size: 100%")
end

tests["button tip lines: the one-string composers are retired"] = function(t)
    t.eq(FB().Tip, nil, "FB.Tip (one string out) is gone")
    t.eq(FB().SizeLine, nil, "FB.SizeLine (the paragraph's tail) is gone")
    t.eq(FB().SIZE_LINE, nil, "FB.SIZE_LINE is gone")
end

return tests
