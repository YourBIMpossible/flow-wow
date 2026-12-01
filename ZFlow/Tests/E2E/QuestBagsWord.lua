local _, ns = ...

-- C-10 slice 1 end to end (lead section 1021): the word "questbags" typed
-- after the add-on's own command, on the whole add-on loaded on a fake
-- client. It prints the add-on's name with a head, then the list
-- Q.ListLines gives for the answers as of now. Made-up items and quests.
-- Not tested in game.

local tests = {}

local PAW = 725
local GNOLL_Q = 9101

local function start(bagItems)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setItemInfo({ [PAW] = { name = "Gnoll Paw", classID = 12 } })
    c.setBagItems(bagItems)
    c.setQuestLog({ { id = GNOLL_Q, title = "Gnoll Trouble", complete = true,
                      objectives = { { text = "Gnoll Paw: 8/8", done = true } } } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function typed(c)
    local from = #c.printed
    c.slashes[ns.id.slash](ns.QuestBags.WORD)
    local out = {}
    for i = from + 1, #c.printed do out[#out + 1] = c.printed[i] end
    return out
end

tests["quest bags word: prints the grouped list with slots"] = function(t)
    local Q = ns.QuestBags
    local c, addon = start({ { item = PAW, count = 2 }, { item = PAW, count = 8 } })
    local before = addon.problems:count()
    local got = typed(c)
    local lines = Q.ListLines(Q.Group(addon.use("questBags").Answers(),
        { { name = "Gnoll Paw", classID = 12 }, { name = "Gnoll Paw", classID = 12 } }))
    t.eq(lines[1], Q.HEADS[Q.HAND_IN]:format(2, "slots"))
    local want = { ns.id.title .. ": " .. Q.LIST_HEAD }
    for _, l in ipairs(lines) do want[#want + 1] = l end
    t.eq(got, want)
    t.eq(addon.problems:count(), before, "no problem raised")
end

tests["quest bags word: no quest items says so"] = function(t)
    local Q = ns.QuestBags
    local c = start({})
    t.eq(typed(c), { ns.id.title .. ": " .. Q.LIST_HEAD, Q.LIST_NONE })
end

return tests
