local _, ns = ...

-- C-10 slice 2 end to end (lead section 1025): on the whole add-on on a fake
-- client, the module's FreesFor(quest) is the frees line for a quest ready to
-- hand in, counted from the bag read's stacks; a bag read with no count says
-- nothing. Made-up items and quests. Not tested in game.

local tests = {}

local PAW, GNOLL_Q = 725, 9101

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

tests["quest bags frees e2e: two read stacks free two slots"] = function(t)
    local _, addon = start({ { item = PAW, count = 5 }, { item = PAW, count = 3 } })
    t.eq(addon.use("questBags").FreesFor(GNOLL_Q), ns.QuestBags.FreesLine(2))
end

tests["quest bags frees e2e: no count read, no line"] = function(t)
    local _, addon = start({ { item = PAW } })
    t.eq(addon.use("questBags").FreesFor(GNOLL_Q), nil)
    t.eq(addon.use("questBags").FreesFor(4242), nil, "a quest with no items")
end

return tests
