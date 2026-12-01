local _, ns = ...
-- FLOW-PARITY C-46 (lead sections 1040, 1042; Flow Modules/Advisor/
-- Advisor.lua :83-112 hide, hidden, bring back; :436-446 a row's quest to
-- the custom route): the advice word's sub-words, on the whole add-on
-- loaded on a fake client. "advice list" numbers what is shown; "advice
-- hide <n>" hides that row; "advice hidden" lists what you hid; "advice
-- show <n or key>" brings one back; "advice route <n>" adds the quest a
-- row names to your custom route (Nav/Focus.lua). Our own words. No panel
-- buttons (a Muse need). Made-up prompts. Not tested in game. Fails
-- before: the word only opened the panel.
local tests = {}

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setLevel(10)
    c.setQuestLog({})
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(2, 10)
    return c, addon
end

local function said(c, rest)
    local from = #c.printed
    c.slashes[ns.id.slash](rest)
    local out = {}
    for i = from + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return out
end

local function has(lines, text)
    for _, l in ipairs(lines) do
        if l:find(text, 1, true) then return true end
    end
    return false
end

local function shownIds(addon)
    local out = {}
    for i, p in ipairs(addon.advisor.List()) do out[i] = p.id end
    return out
end

tests["advice words C-46: list numbers what is shown, and hide <n> hides that row"] = function(t)
    local A = ns.Advisor
    if type(A.LIST_HEAD) ~= "string" then return t.ok(false, "no Advisor.LIST_HEAD") end
    local c, addon = boot()
    addon.advisor.Add("test.first", "Repair your gear.", 5)
    addon.advisor.Add("test.second", "Train your new spells.", 3)
    local list = said(c, "advice list")
    t.ok(has(list, A.LIST_HEAD), "the head: " .. table.concat(list, " | "))
    t.ok(has(list, "1. Repair your gear."), "numbered: " .. table.concat(list, " | "))
    t.ok(has(list, "2. Train your new spells."), "numbered: " .. table.concat(list, " | "))
    local hid = said(c, "advice hide 2")
    t.ok(has(hid, A.HIDDEN_ONE:format("Train your new spells.")), "said: " .. table.concat(hid, " | "))
    t.eq(shownIds(addon), { "test.first" }, "that row is gone from the list")
    t.ok(not has(said(c, "advice list"), "Train your new spells."), "and from the word")
    t.ok(has(said(c, "advice hide 9"), A.NO_ROW:format("9")), "no row 9")
end

tests["advice words C-46: hidden lists what you hid; show by number or key brings it back"] = function(t)
    local A = ns.Advisor
    if type(A.HIDDEN_HEAD) ~= "string" then return t.ok(false, "no Advisor.HIDDEN_HEAD") end
    local c, addon = boot()
    t.ok(has(said(c, "advice hidden"), A.HIDDEN_NONE), "nothing hidden yet")
    addon.advisor.Add("test.first", "Repair your gear.", 5)
    addon.advisor.Add("test.second", "Train your new spells.", 3)
    said(c, "advice hide 1")
    said(c, "advice hide 1")
    local hidden = said(c, "advice hidden")
    local all = table.concat(hidden, " | ")
    t.ok(has(hidden, A.HIDDEN_HEAD), "the head: " .. all)
    t.ok(has(hidden, "1. Repair your gear. (test.first)"), "by key order, with the key: " .. all)
    t.ok(has(hidden, "2. Train your new spells. (test.second)"), all)
    local back = said(c, "advice show 2")
    t.ok(has(back, A.BACK:format("Train your new spells.")), "by number: " .. table.concat(back, " | "))
    t.eq(shownIds(addon), { "test.second" })
    said(c, "advice show test.first")
    t.eq(shownIds(addon), { "test.first", "test.second" }, "by key")
    t.ok(has(said(c, "advice show nothing.here"), A.NO_HIDDEN:format("nothing.here")), "not hidden")
end

tests["advice words C-46: route <n> adds the quest a row names to your custom route"] = function(t)
    local A = ns.Advisor
    if type(A.NO_QUEST) ~= "string" then return t.ok(false, "no Advisor.NO_QUEST") end
    local c, addon = boot()
    t.eq(addon.advisor.Add("test.quest", "Hand in Test Wolves.", 5, nil, 501), true, "a row with its quest")
    addon.advisor.Add("test.plain", "Repair your gear.", 3)
    t.eq(addon.advisor.List()[1].quest, 501, "the row keeps its quest")
    local routed = said(c, "advice route 1")
    t.ok(has(routed, "Custom route:"), "the custom route's own line: " .. table.concat(routed, " | "))
    t.ok(has(said(c, "advice route 2"), A.NO_QUEST), "a row with no quest has no route step")
    t.eq(addon.advisor.Add("test.bad", "Words.", 1, nil, "not a quest"), true, "a quest that is no number is left off")
    local bad = nil
    for _, p in ipairs(addon.advisor.List()) do
        if p.id == "test.bad" then bad = p end
    end
    t.eq(bad and bad.quest, nil)
end

tests["advice words C-46: the bare word still opens the panel"] = function(t)
    local c, addon = boot()
    addon.advisor.Add("test.first", "Repair your gear.", 5)
    local lines = said(c, "advice")
    t.ok(not has(lines, ns.Advisor.LIST_HEAD or "no head"), "no list: as before")
end

-- Lead section 1046: the slash path lowercases the word's rest (Diag.Split)
-- and hands the rest as typed beside it. "advice show <key>" matches the
-- key case-blind, through the real slash path, so a key with capitals is
-- found however it is typed. Fails before: only the exact key matched.
tests["advice words C-46: show <key> finds a key with capitals, typed in any case"] = function(t)
    local A = ns.Advisor
    if type(A.BACK) ~= "string" then return t.ok(false, "no Advisor.BACK") end
    local c, addon = boot()
    addon.advisor.Add("test.Mixed", "Learn Cooking.", 5)
    addon.advisor.Add("test.Other", "Repair your gear.", 3)
    said(c, "advice hide 1")
    said(c, "advice hide 1")
    t.eq(shownIds(addon), {}, "both hidden")
    local back = said(c, "advice show test.mixed")
    t.ok(has(back, A.BACK:format("Learn Cooking.")), "lower case: " .. table.concat(back, " | "))
    t.eq(shownIds(addon), { "test.Mixed" })
    back = said(c, "Advice SHOW TEST.OTHER")
    t.ok(has(back, A.BACK:format("Repair your gear.")), "upper case: " .. table.concat(back, " | "))
    t.eq(shownIds(addon), { "test.Mixed", "test.Other" })
    local none = said(c, "advice show Test.Gone")
    t.ok(has(none, A.NO_HIDDEN:format("Test.Gone")), "not hidden, said as typed: " .. table.concat(none, " | "))
end

-- Plexy's CHANGES-1 (lead section 1048): a quest already on your custom
-- route is said to be there, with the route line's title; NO_ROUTE is only
-- for a real failure. Fails before: the second route said NO_ROUTE.
tests["advice words C-46: route on a quest already on your custom route says so, with its title"] = function(t)
    local A = ns.Advisor
    if type(A.ON_ROUTE) ~= "string" then return t.ok(false, "no Advisor.ON_ROUTE") end
    local c, addon = boot()
    addon.advisor.Add("test.quest", "Hand in Test Wolves.", 5, nil, 501)
    local first = said(c, "advice route 1")
    local title = nil
    for _, l in ipairs(first) do
        local got = l:match("Custom route: (.-) added%.")
        if got then title = got end
    end
    t.ok(title ~= nil, "added first: " .. table.concat(first, " | "))
    local again = said(c, "advice route 1")
    local all = table.concat(again, " | ")
    t.ok(has(again, A.ON_ROUTE:format(tostring(title))), "said with its title: " .. all)
    t.ok(not has(again, A.NO_ROUTE), "not a failure: " .. all)
    t.ok(not has(again, "Custom route:"), "not added twice: " .. all)
end

return tests
