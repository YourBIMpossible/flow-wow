local _, ns = ...

-- Fault 23 (owner, 2026-12-01): auto-sell's absolute protections, at the
-- unit level. SellList.ProtectedKeys(bag, context, grants) is the set of
-- item keys an automatic sale must never touch, whatever the sell rules
-- say: the player's never-sell and keep choices, what a goal or a step
-- holds (the reservations grants), quest items, and gear the keep ticks
-- hold for a role (or an upgrade for your own role, or one waiting on
-- training) — the keep rules for gear sit after the junk rule in
-- Disposition, so a grey piece of kept gear needs this guard of its own.
--
-- Fails before: SellList.ProtectedKeys is nil.

local L = ns.SellList
local tests = {}

local FANG, QUEST, GEAR, TRAIN = 97, 1234, 2001, 2002

local function bag()
    return {
        { key = FANG, count = 5, quality = 0 },
        { key = QUEST, count = 1, quality = 0, classID = 12 },
        { key = GEAR, count = 1, quality = 0 },
        { key = TRAIN, count = 1, quality = 0 },
    }
end

local function grants(held)
    return { Held = function(_, key) return held[key] or 0 end }
end

tests["protected: choices, quest items and held items are protected"] = function(t)
    t.eq(type(L.ProtectedKeys), "function", "the guard is there")
    if type(L.ProtectedKeys) ~= "function" then return end
    local c = { choices = { never = { [FANG] = true } } }
    local p = L.ProtectedKeys(bag(), c, grants({}))
    t.eq(p[FANG], true, "on the never-sell list: protected")
    t.eq(p[QUEST], true, "a quest item by its class: protected")
    t.eq(p[GEAR], nil, "plain gear with no facts: not protected")
    local held = L.ProtectedKeys(bag(), {}, grants({ [FANG] = 2 }))
    t.eq(held[FANG], true, "a goal holds 2 of them: protected")
    local kept = L.ProtectedKeys(bag(), { choices = { keep = { [FANG] = true } } }, grants({}))
    t.eq(kept[FANG], true, "on the player's keep list: protected")
    local none = L.ProtectedKeys(bag(), {}, nil)
    t.eq(none[FANG], nil, "no choices, no grants: the fang is not protected")
    t.eq(none[QUEST], true, "the quest item still is")
end

tests["protected: gear the keep ticks hold is protected at any quality"] = function(t)
    if type(L.ProtectedKeys) ~= "function" then t.ok(false, "the guard is there") return end
    -- Kept for the feral role (a tick), you level as balance: better for
    -- feral by 3 — laterOrOtherRole would keep it, but it decides after
    -- junk, and this piece is grey.
    local c = {
        role = "balance", keptRoles = { feral = true },
        gear = { [GEAR] = { canUse = true, diffs = { feral = 3 } },
                 [TRAIN] = { needsTraining = true, skill = "Swords", diffs = { balance = 3 } } },
    }
    local p = L.ProtectedKeys(bag(), c, grants({}))
    t.eq(p[GEAR], true, "better for a kept role: protected")
    t.eq(p[TRAIN], true, "an upgrade waiting on training: protected")
    local own = { role = "balance", gear = { [GEAR] = { canUse = true, diffs = { balance = 2 } } } }
    t.eq(L.ProtectedKeys(bag(), own, grants({}))[GEAR], true, "an upgrade for your own role: protected")
    local weak = { role = "balance", keptRoles = { feral = true },
        gear = { [GEAR] = { canUse = true, diffs = { feral = 0.2 } } } }
    t.eq(L.ProtectedKeys(bag(), weak, grants({}))[GEAR], nil, "barely better for a kept role: not protected")
    local unticked = { role = "balance", gear = { [GEAR] = { canUse = true, diffs = { feral = 3 } } } }
    t.eq(L.ProtectedKeys(bag(), unticked, grants({}))[GEAR], nil, "no role kept: not protected by the ticks")
end

tests["protected: no bag or no facts protects nothing but quest items"] = function(t)
    if type(L.ProtectedKeys) ~= "function" then t.ok(false, "the guard is there") return end
    t.eq(next(L.ProtectedKeys(nil, nil, nil)), nil, "no bag: empty")
    local p = L.ProtectedKeys({ { key = FANG, count = 1 } }, nil, nil)
    t.eq(next(p), nil, "a lone grey with no facts: empty")
end

return tests
