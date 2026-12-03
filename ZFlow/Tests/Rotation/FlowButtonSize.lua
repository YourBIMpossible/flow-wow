local _, ns = ...
-- F-34 (lead sections 792, 794), re-pinned by fix-button-tooltips
-- (owner 2026-12-02 ~20:08 PST). What F-34 wanted stands: the size is
-- said where the player can act on it. Where that is changed with the
-- one-line tooltip's retirement: the Flow button's size is a Settings
-- row ("Flow button size"), so its hover lines carry no number; the
-- self button's size has no Settings row — it is saved at the D-11
-- paths by the Ctrl + wheel gesture alone (fault 22, owner
-- 2026-12-01) — so its hover keeps one short "Size: N%" line
-- (FB.SizeShare), at its own scale. The paragraph form this file used
-- to pin (FB.SizeLine, the tip ending with it) is gone with FB.Tip.
local tests = {}

local function FB() return ns.FlowButton end

local function hasSizeLine(lines)
    if type(lines) ~= "table" then return false end
    for _, line in ipairs(lines) do
        if type(line) == "string" and line:find("^Size: ") ~= nil then return true end
    end
    return false
end

tests["flow button size: said in Settings, not on the Flow hover; the self hover keeps its share"] = function(t)
    t.eq(type(FB().SizeShare), "function", "FB.SizeShare")
    t.eq(type(FB().TipLines), "function", "FB.TipLines")
    if type(FB().SizeShare) ~= "function" or type(FB().TipLines) ~= "function" then return end
    t.eq(FB().SizeShare(1), "Size: 100%")
    t.eq(FB().SizeShare(0.55), "Size: 55%")
    t.eq(FB().SizeShare(2), "Size: 200%")
    t.eq(FB().SizeShare(nil), "Size: 100%", "not known: full size, the default")
    t.eq(FB().SizeShare(0 / 0), "Size: 100%")
    t.ok(not hasSizeLine(FB().TipLines("flow", "Nothing to cast now.", nil, nil, 1.5)),
        "the Flow button's tip lines carry no size at any scale")
    t.ok(not hasSizeLine(FB().TipLines("flow", nil, { spell = "Test Spell" }, nil, 1.5)),
        "nor while it holds a spell")
    -- Fault 22 (owner 2026-12-01 19:43 PST): the Buffs button takes the
    -- same Ctrl + wheel as the Flow button, so its tip says its size
    -- too, at its own size — now as the one short line.
    local selfIdle = FB().TipLines("self", "Nothing to cast now.", nil, nil, 1.5)
    t.eq(selfIdle[3], "Size: 150%", "the self button's tip carries its share")
    local selfHold = FB().TipLines("self", nil, { spell = "Test Buff" }, nil, 1)
    t.eq(selfHold[3], "Size: 100%", "holding a buff: the share is still there")
end

return tests
