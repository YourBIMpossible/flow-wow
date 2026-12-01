local _, ns = ...

-- End to end (A2-18 l2, lead section 1010): the route tracker's title-bar
-- menu as data (Nav/TrackerMenu.lua TM.TitleItems) on the whole add-on with
-- a fake client. Each entry is { key, words, enabled, action }; TM.Do is
-- what acts, through the settings the tracker and UI/QuestTrackers.lua
-- already read. Made-up places; not tested in game.

local tests = {}

local MAP = 1436

local function boot(questie)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    c.setQuestLog({})
    if questie then c.setQuestieModule("QuestieTracker", {}) end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    addon.store:set("char", ns.Nav.SERVICES, {
        ["svc:1"] = { name = "Bob", map = MAP, x = 0.8, y = 0.5, kinds = { vendor = true } },
    })
    c.slashes[ns.id.slash]("trip add vendor"); c.advance(2, 10)
    c.slashes[ns.id.slash]("trip go"); c.advance(2, 10)
    return c, addon
end

local function TM() return ns.Nav.TrackerMenu end

local function items(c, addon)
    local deps = { client = c, settings = addon.settings }
    return TM().TitleItems(TM().TitleState(deps)), deps
end

local function entry(list, key)
    for _, it in ipairs(list) do
        if it.key == key then return it end
    end
    return nil
end

local function window(c) return c.kitWindows()[ns.RouteTracker.ID] end

tests["tracker title menu e2e: the entries, in order, with their words"] = function(t)
    local c, addon = boot(true)
    local list = items(c, addon)
    local keys = {}
    for _, it in ipairs(list) do keys[#keys + 1] = it.key end
    t.eq(table.concat(keys, ","), "tracker,here,game,questie")
    t.eq(entry(list, "tracker").words, "Hide the route tracker")
    t.eq(entry(list, "here").words, "Only the steps around you")
    t.eq(entry(list, "game").words, "Show the game's quest tracker")
    t.eq(entry(list, "questie").words, "Show Questie's quest tracker")
    for _, it in ipairs(list) do
        t.eq(it.enabled, true, it.key .. " can be done")
        t.eq(type(it.action), "string", it.key .. " names its action")
    end
    t.eq(entry(list, "here").checked, false)
    t.eq(entry(list, "game").checked, true)
end

tests["tracker title menu e2e: each entry acts through TM.Do"] = function(t)
    local c, addon = boot(true)
    local list, deps = items(c, addon)
    t.eq(TM().Do(entry(list, "here"), nil, deps), true, "here on")
    c.advance(2, 10)
    t.eq(addon.settings:get(ns.RouteTracker.HERE_SETTING), true)
    t.ok(window(c).title:find("around you", 1, true) ~= nil, "the title counts the steps here")
    t.eq(TM().Do(entry(list, "game"), nil, deps), true, "game tracker off")
    c.advance(2, 10)
    t.eq(c.trackerHidden("game"), true, "the game's tracker is hidden")
    t.eq(TM().Do(entry(list, "questie"), nil, deps), true, "Questie's tracker off")
    c.advance(2, 10)
    t.eq(c.trackerHidden("questie"), true, "Questie's tracker is hidden")
    t.eq(TM().Do(entry(list, "tracker"), nil, deps), true, "tracker hidden")
    c.advance(2, 10)
    t.eq(window(c).shown, false, "the window is closed")
    list = items(c, addon)
    t.eq(entry(list, "tracker").words, "Show the route tracker", "and the entry turns round")
    t.eq(entry(list, "here").checked, true)
    t.eq(entry(list, "game").checked, false)
end

tests["tracker title menu e2e: what the client cannot do is listed, not enabled"] = function(t)
    local c, addon = boot(false)
    c.showQuestWatch = nil
    local list, deps = items(c, addon)
    t.eq(entry(list, "game").enabled, false, "no call for the game's tracker")
    t.eq(entry(list, "questie").enabled, false, "no Questie")
    t.eq(TM().Do(entry(list, "game"), nil, deps), false, "a disabled entry does nothing")
    t.eq(addon.settings:get("nav.gameTracker"), true, "the setting is unchanged")
end

tests["tracker title menu: no docking entry"] = function(t)
    for _, it in ipairs(TM().TitleItems({ canGame = true, canQuestie = true })) do
        t.ok(not tostring(it.key):find("dock"), it.key)
    end
end

return tests
