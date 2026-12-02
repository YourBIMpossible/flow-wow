local _, ns = ...
-- Fault 23 (owner, 2026-12-01) supersedes G2 in this file too. G2's
-- pins were about SellList.AutoLines: the sell list read the vendor
-- automations the import carries (settings.sell.autoJunk, autoAll,
-- autoRepair, autoCleanup in the account data) and only SAID what they
-- would do — "sells nothing by itself". AutoLines is removed; the two
-- switches that now act are read by SellList.Switches, pinned here:
-- junk sells unless the player turned it off (a missing row is on, as
-- upstream's auto-sell is on by default), the rest sells only when the
-- player turned it on. Made-up values.
--
-- Fails before: SellList.Switches is nil (and AutoLines still exists).

local tests = {}
local L = ns.SellList

local function get(values)
    return function(key) return values[key] end
end

tests["sell switches: junk on unless turned off, the rest only when turned on"] = function(t)
    t.eq(type(L.Switches), "function", "the switch read is there")
    if type(L.Switches) ~= "function" then return end
    local junk, all = L.Switches(get({}))
    t.eq(junk, true, "nothing chosen: junk sells (on by default)")
    t.eq(all, false, "nothing chosen: the rest does not")
    junk, all = L.Switches(get({ ["sell.autoJunk"] = false }))
    t.eq(junk, false, "turned off: junk stays")
    t.eq(all, false, "and the rest still does not")
    junk, all = L.Switches(get({ ["sell.autoJunk"] = true, ["sell.autoAll"] = true }))
    t.eq(junk, true, "both on: junk sells")
    t.eq(all, true, "both on: the rest sells too")
    junk, all = L.Switches(get({ ["sell.autoAll"] = true }))
    t.eq(junk, true, "sell-all on alone: junk still sells (its own switch is untouched)")
    t.eq(all, true, "and the rest sells")
    junk, all = L.Switches(nil)
    t.eq(junk, true, "no settings read at all: junk on, as the default")
    t.eq(all, false, "no settings read at all: the rest off")
end

tests["sell switches: the G2 say-only lines are gone"] = function(t)
    t.eq(L.AutoLines, nil, "AutoLines is removed: nothing only says any more")
    t.eq(L.AUTO, nil, "and its table with it")
end

return tests
