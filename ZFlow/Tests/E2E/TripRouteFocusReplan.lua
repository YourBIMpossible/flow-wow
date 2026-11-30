local _, ns = ...

-- Zen's CHANGES-2 on zflow-plexy-focus-plan (DISPATCH 969): a custom route
-- change plans the route again at once. A route the player planned (the
-- route word) is planned again with the lines and stays the player's; a
-- route planned by itself stays one. Add: the route at once holds only the
-- line's quest stops (View.custom); Clear: the usual route. A line that
-- cannot be done here: the usual route, View.focusWaiting. Whole add-on on
-- a fake client with a made-up Questie; made-up quests. Not tested in game.
-- Red before the fix: nothing replans on a focus change, and View carries
-- neither custom nor focusWaiting.

local tests = {}

local MAP = 1436

local function questie()
    local quests = {
        [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } },
        [402] = { ObjectiveData = { { Type = "monster", Id = 9102 } } },
    }
    local npcs = {
        [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } },
        [9102] = { name = "Herb Thing", spawns = { [40] = { { 20, 50 } } } },
    }
    local db = {}
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    return db, zones
end

local LOG = {
    { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } },
    { id = 402, title = "Herbs", objectives = { { text = "Herbs: 0/5" } } },
}

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog(LOG)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

local function quests(view)
    local out, seen = {}, {}
    if type(view) ~= "table" or type(view.stops) ~= "table" then return out end
    for _, s in ipairs(view.stops) do
        if s.quest ~= nil and not seen[s.quest] then
            seen[s.quest] = true
            out[#out + 1] = s.quest
        end
    end
    table.sort(out)
    return out
end

local function mods(t, addon)
    local route, focus = addon.use("tripRoute"), addon.use("focus")
    t.ok(type(route) == "table" and type(focus) == "table", "the route and focus modules are there")
    return route, focus
end

tests["focus replan: Add, and the planned route at once holds only the line; Clear, the usual route"] = function(t)
    local c, addon = boot()
    local route, focus = mods(t, addon)
    if not route or not focus then return end
    c.slashes[ns.id.slash]("route")
    t.eq(quests(route.View()), { 401, 402 }, "the usual route, planned by the player")
    focus.Add(401)
    local v = route.View()
    t.eq(quests(v), { 401 }, "at once: only the line's quest")
    t.eq(v and v.custom, true)
    t.ok(route.Current() ~= nil, "still the player's route (Current answers only for one)")
    focus.Clear()
    v = route.View()
    t.eq(quests(v), { 401, 402 }, "cleared: the usual route at once")
    t.eq(v and v.custom, nil)
end

tests["focus replan: a line with nothing to do here: the usual route, focusWaiting"] = function(t)
    local c, addon = boot()
    local route, focus = mods(t, addon)
    if not route or not focus then return end
    c.slashes[ns.id.slash]("route")
    focus.Add(999)
    local v = route.View()
    t.eq(quests(v), { 401, 402 }, "nothing of the line here: the usual route")
    t.eq(v and v.focusWaiting, true)
    t.eq(v and v.custom, nil)
    local cur = route.Current()
    t.eq(cur and cur.focusWaiting, true, "Current carries it too")
end

tests["focus replan: removing a line plans again too"] = function(t)
    local c, addon = boot()
    local route, focus = mods(t, addon)
    if not route or not focus then return end
    c.slashes[ns.id.slash]("route")
    focus.Add(401)
    t.eq(quests(route.View()), { 401 })
    focus.RemoveLine(401)
    t.eq(quests(route.View()), { 401, 402 })
end

return tests
