local _, ns = ...

-- Section 757 sweep (lead section 1130): a player line never names the add-on
-- it replaces. Each literal that named it and reaches a player line, in our
-- own words. The Flow Seller, Flow Banker, Flow button and the other "Flow
-- <Name>" views are Z-Flow's own names and stay; Core/Diag.lua is the lead's;
-- the class packs' author and provenance strings are checked by the pack
-- loader only and never shown. Red before: each of these named it.
local tests = {}

local function free(text)
    return type(text) == "string" and not text:find("Flow", 1, true)
end

tests["757 sweep: the weapon master, bank step and profiler lines name no add-on"] = function(t)
    local WM, P, PR = ns.WeaponMasterStep or {}, ns.BankPutAway or {}, ns.Profiler or {}
    t.eq(WM.LISTED, "That name is from a list of weapon masters, which is approximate and may be out of date.")
    t.eq(P.OFF, "The bank step is off in your settings.")
    t.eq(PR.HELP, "what was learned from your best fights; profiler reset clears it")
    for _, line in ipairs({ WM.LISTED, P.OFF, PR.HELP }) do t.ok(free(line), tostring(line)) end
end

tests["757 sweep: the imported sets, places and hurt estimate words name no add-on"] = function(t)
    local Sets, LF, R = ns.GearSets or {}, (ns.Nav or {}).LearnedForget or {}, ns.Rotation or {}
    t.eq(Sets.IMPORTED_HEAD, "Imported sets (not used to keep items): ")
    t.eq(LF.PLACES_COUNT, "%d place(s) learned by this character, %d imported.")
    t.eq(R.HURT_REASON, "%s (an estimate: about %d s of hits since you last healed)")
    for _, line in ipairs({ Sets.IMPORTED_HEAD, LF.PLACES_COUNT, R.HURT_REASON }) do
        t.ok(free(line), tostring(line))
    end
end

return tests
