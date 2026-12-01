local _, ns = ...

-- End to end (DISPATCH 960; parity rows A1-44, A1-45, A1-47, A1-48): the
-- custom route's quest lines, rebuilt on zflow 3253b923. A picked quest's
-- line is the quests before it not done, the quest, and those Questie
-- chains after it. `<slash> focus` lists the lines, `focus clear` clears
-- them, and a line whose quests are all done leaves with a chat line. The
-- reads the A1-46 tracker bar needs (Active, Titles, Clear) are pinned
-- here too. Whole add-on on a fake client with a made-up Questie and
-- made-up quests. Not tested in game.
-- Red before the code: there is no focus module and no focus word.

local tests = {}

local MAP = 1411
local QUESTS = {
    [701] = { Id = 701, name = "First Steps", nextQuestInChain = 702 },
    [702] = { Id = 702, name = "Second Steps", preQuestSingle = { 701 }, nextQuestInChain = 703 },
    [703] = { Id = 703, name = "Last Steps", preQuestSingle = { 702 } },
    [801] = { Id = 801, name = "Lone Errand" },
    [901] = { Id = 901, name = "Gated Errand", preQuestSingle = { 999 } },
}

local function boot(lines, log)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    if lines then
        c.setSaved(ns.id.charDB, { state = { nav = { focus = lines } } })
    else
        c.setSaved(ns.id.charDB, {})
    end
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setMapSize(MAP, 1000, 500); c.setMapCont(MAP, 1)
    c.setClass("WARRIOR"); c.setFaction("Horde"); c.setLevel(20)
    c.setQuestLog(log or {})
    local db = { QuestPointers = {} }
    function db.GetQuest(id) return QUESTS[id] end
    c.setQuestieModule("QuestieDB", db)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function focusOf(t, addon)
    local f = addon.use(ns.Nav.Focus.NAME)
    t.ok(type(f) == "table", "the focus module is there")
    return f
end

-- rest: a word to say first, after forgetting what was printed before.
-- With no word, what was printed since the test last emptied c.printed.
local function said(c, rest)
    if rest then
        c.printed = {}
        c.slashes[ns.id.slash](rest)
    end
    local out, prefix = {}, ns.id.title .. ": "
    for _, line in ipairs(c.printed) do
        local s = tostring(line)
        if s:sub(1, #prefix) == prefix then s = s:sub(#prefix + 1) end
        out[#out + 1] = s
    end
    return out
end

tests["focus e2e: the focus word lists the picked quest's whole line"] = function(t)
    local c = boot({ { quest = 702 } })
    t.eq(said(c, "focus"), {
        "custom route lines: 1",
        "  1. Last Steps: quests 701, 702, 703",
        "  " .. ns.id.slash .. " focus clear",
    })
end

tests["focus e2e: focus clear empties the custom route"] = function(t)
    local c = boot({ { quest = 702 } })
    t.eq(said(c, "focus clear"), { "custom route cleared" })
    t.eq(said(c, "focus")[1], "custom route lines: 0")
end

tests["focus e2e: adding a quest says its line; a quest already in a line adds nothing"] = function(t)
    local c, addon = boot()
    local focus = focusOf(t, addon)
    if not focus then return end
    c.printed = {}
    t.eq(focus.Add(801), "Lone Errand")
    t.eq(said(c), { "Custom route: Lone Errand added. Your route now follows your custom lines only,"
        .. " and your usual route when none of them can be done here." })
    t.eq(focus.Add(801), nil)
    t.eq(focus.Add("not a quest"), nil, "no quest number adds nothing")
end

tests["focus e2e: remove this step and what follows; remove the whole line"] = function(t)
    local c, addon = boot({ { quest = 702 }, { quest = 801 } })
    local focus = focusOf(t, addon)
    if not focus then return end
    t.eq(focus.RemoveFrom(702), true)
    t.eq(said(c, "focus")[2], "  1. Last Steps: quests 701 (ends before 702)")
    t.eq(focus.RemoveLine(801), true)
    t.eq(said(c, "focus")[1], "custom route lines: 1")
    t.eq(focus.RemoveLine(555), false, "a quest on no line removes nothing")
    t.eq(focus.RemoveFrom(701), true, "removing from the line's first quest drops the line")
    t.eq(said(c, "focus")[1], "custom route lines: 0")
end

tests["focus e2e: a line whose quests are all done leaves with a chat line"] = function(t)
    local c = boot({ { quest = 801, title = "Lone Errand" } })
    c.printed = {}
    c.setQuestDone(801, true)
    c.advance(3, 6)
    t.eq(said(c), { "Custom route: every quest of Lone Errand is handed in, so it leaves your list.",
        "Your custom route list is empty; the route is your usual one again." })
end

tests["focus e2e: a line needing a quest the data lacks says it is blocked"] = function(t)
    local c = boot({ { quest = 901 } })
    local got = said(c, "focus")
    t.eq(got[2], "  1. Gated Errand: quests 901")
    t.eq(got[3], "     blocked: needs quest(s) 999 first, which the quest data doesn't have (not routed)")
end

tests["focus e2e: a quest still in the log keeps its line"] = function(t)
    local c = boot({ { quest = 801 } }, { { id = 801, title = "Lone Errand", objectives = {} } })
    c.setQuestDone(801, true)
    c.advance(3, 6)
    t.eq(said(c, "focus")[1], "custom route lines: 1")
end

tests["focus e2e: the title of the line that holds a quest, for the menu's Remove rows"] = function(t)
    local _, addon = boot({ { quest = 702 } })
    local focus = focusOf(t, addon)
    if not focus then return end
    t.eq(focus.TitleOf(701), "Last Steps")
    t.eq(focus.TitleOf(801), nil, "a quest on no line has no title")
end

tests["focus e2e: the tracker bar's reads: on, the titles in order, and one clear"] = function(t)
    local c, addon = boot()
    local focus = focusOf(t, addon)
    if not focus then return end
    t.eq(focus.Active(), false, "no custom route: off")
    t.eq(focus.Titles(), {})
    focus.Add(702); focus.Add(801)
    t.eq(focus.Active(), true)
    t.eq(focus.Titles(), { "Last Steps", "Lone Errand" }, "the picked lines' titles, in the order picked")
    c.printed = {}
    t.eq(focus.Clear(), true)
    t.eq(said(c), { "custom route cleared" }, "the bar's clear says the same as the word")
    t.eq(focus.Active(), false)
    t.eq(focus.Clear(), false, "nothing to clear")
end

tests["focus e2e: no Questie: a line is its one quest"] = function(t)
    local c, addon = boot()
    c.setQuestieModule("QuestieDB", nil)
    local focus = focusOf(t, addon)
    if not focus then return end
    t.eq(focus.Add(702), "quest 702")
    t.eq(said(c, "focus")[2], "  1. quest 702: quests 702")
end

-- DISPATCH 966 item 1: T.Plan now follows the custom route (Nav/TripRoute.lua
-- T.FocusLines), so the lines say so, and say what happens when none of
-- the lines can be done here (the opposite of Zen's CHANGES-1 test).
tests["focus e2e: with the route following the custom route, the lines say so"] = function(t)
    local c, addon = boot()
    local focus = focusOf(t, addon)
    if not focus then return end
    c.printed = {}
    focus.Add(801)
    c.setQuestDone(801, true)
    c.advance(3, 6)
    local got = said(c)
    t.eq(#got, 3, "added, done, and finished")
    t.ok(tostring(got[1]):find("Your route now follows your custom lines only", 1, true) ~= nil, "adding says the route follows")
    t.eq(got[3], "Your custom route list is empty; the route is your usual one again.")
    t.ok(ns.Nav.Focus.HELP:find("routes take only these quest lines", 1, true) ~= nil, "the help says the route follows")
    t.eq(ns.Nav.Focus.HELP:find("does not follow", 1, true), nil, "no line says it does not")
    t.eq(tostring(got[1]):find("does not follow", 1, true), nil)
end

-- DISPATCH 982 (§757): the done and finished lines are our own words, not
-- Flow's sentences.
tests["focus e2e: the done and finished lines are our own words"] = function(t)
    local F = ns.Nav.Focus
    t.eq(F.DONE, "Custom route: every quest of %s is handed in, so it leaves your list.")
    t.eq(F.FINISHED, "Your custom route list is empty; the route is your usual one again.")
    t.eq(F.DONE:find("is done.", 1, true), nil, "not Flow's \"... is done.\"")
    t.eq(F.FINISHED:find("Custom route finished", 1, true), nil, "not Flow's \"Custom route finished: back to ...\"")
end

-- A1-45 (lead sections 1058, 1059; Flow Modules/Nav/Focus.lua b657e6e5:345-350
-- F.RemoveLine, offered from its menus at b657e6e5:360-370): the no-window
-- way to take a line off, "focus remove <n>", n as the focus word numbers
-- the lines. It says what went, and that the list is empty when it was the
-- last. Typed in any case. Fails before: the word only lists.
tests["focus e2e A1-45: focus remove <n> takes that line off and says so"] = function(t)
    local F = ns.Nav.Focus
    if type(F.REMOVED) ~= "string" then return t.ok(false, "no Focus.REMOVED") end
    local c, addon = boot({ { quest = 702 }, { quest = 801 } })
    local focus = focusOf(t, addon)
    t.eq(said(c, "Focus REMOVE 2"), { F.REMOVED:format("Lone Errand") })
    t.eq(F.REMOVED:format("Lone Errand"), "Custom route: Lone Errand is off your list.")
    t.eq(focus.Quests()[801], nil, "the second line is gone")
    t.eq(focus.Quests()[702], true, "the first stays")
    local kept = addon.store:get("char", F.PATH)
    local n = 0
    if type(kept) == "table" then n = #kept end
    t.eq(n, 1, "saved: one line")
    t.eq(said(c, "focus remove 1"), { F.REMOVED:format("Last Steps"), F.FINISHED }, "the last one: the list is empty")
    t.eq(focus.Active(), false)
end

tests["focus e2e A1-45: focus remove with no such line, or no number, says how"] = function(t)
    local F = ns.Nav.Focus
    if type(F.NO_LINE) ~= "string" then return t.ok(false, "no Focus.NO_LINE") end
    local c, addon = boot({ { quest = 702 } })
    local slash = ns.id.slash
    t.eq(said(c, "focus remove 9"), { F.NO_LINE:format("9", slash) })
    t.eq(said(c, "focus remove"), { F.REMOVE_USAGE:format(slash, slash) })
    t.eq(said(c, "focus remove x"), { F.NO_LINE:format("x", slash) })
    t.eq(focusOf(t, addon).Quests()[702], true, "nothing taken off")
    t.ok(F.HELP:find("focus remove <n>", 1, true) ~= nil, "the help names it: " .. F.HELP)
end

return tests
