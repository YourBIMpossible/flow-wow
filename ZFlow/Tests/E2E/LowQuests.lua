local _, ns = ...

-- End to end (A2-05): low-level (grey) pick-ups are kept off the route
-- unless the low-level quests setting, default off, is on. The whole add-on
-- on a fake client with a made-up Questie. Made-up quests and places; not
-- tested in game.

local tests = {}

local MAP = 1436

local function questie()
    local quests = {
        [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } },
        [621] = { Id = 621, name = "Old Errand", level = 8, requiredLevel = 4, Starts = { NPC = { 9201 } } },
        [622] = { Id = 622, name = "Fresh Task", level = 18, requiredLevel = 12, Starts = { NPC = { 9201 } } },
    }
    local npcs = {
        [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } },
        [9201] = { name = "Marshal", friendlyToFaction = "AH", spawns = { [40] = { { 52, 50 } } } },
    }
    local db = { QuestPointers = {} }
    for id in pairs(quests) do db.QuestPointers[id] = true end
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    return db, zones
end

local LOG = { { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } } }

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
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

local function said(c, text)
    for _, line in ipairs(c.printed or {}) do
        if tostring(line):find(text, 1, true) then return line end
    end
    return nil
end

local function route(c)
    c.slashes[ns.id.slash]("route")
    c.advance(1, 5)
end

tests["low quests: the setting row defaults off"] = function(t)
    local _, addon = boot()
    t.eq(addon.settings:get(ns.Nav.LowQuests.SETTING), false)
    t.eq(addon.use("lowQuests").On(), false)
end

tests["low quests: off, a grey pick-up is left off the route"] = function(t)
    local c = boot()
    route(c)
    t.ok(said(c, "Old Errand") == nil, "the grey quest is not offered")
    t.ok(said(c, "Pick up: Fresh Task (Marshal)") ~= nil, "a quest at your level is offered")
end

tests["low quests: on, the grey pick-up is on the route"] = function(t)
    local c, addon = boot()
    addon.settings:set(ns.Nav.LowQuests.SETTING, true)
    t.eq(addon.use("lowQuests").On(), true)
    route(c)
    t.ok(said(c, "Pick up: Old Errand (Marshal)") ~= nil, "on: the grey quest is offered")
    t.ok(said(c, "Pick up: Fresh Task (Marshal)") ~= nil, "on: the usual quest still is")
end

-- A2-05 wiring (Zen builder 1, lead sections 969, 978): the route word's
-- include part for low-level quests is the setting nav.lowQuests
-- (TripRoute's include word), and with them on an XP sort plans shortest
-- first and says T.SORT_LOW. The include-word case fails before (lowquests
-- was no kind of the word); the sort case pins behaviour T.SortBy already
-- had (d70ba02f).
tests["low quests: the include word turns the setting on and off, and says it"] = function(t)
    local c, addon = boot()
    c.slashes[ns.id.slash]("route include lowquests on")
    c.advance(1, 5)
    t.eq(addon.settings:get(ns.Nav.LowQuests.SETTING), true, "the word turned the setting on")
    t.ok(said(c, ns.Nav.RouteKinds.WITH_LOW) ~= nil, "the summary says low-level quests are on")
    c.slashes[ns.id.slash]("route include lowquests off")
    c.advance(1, 5)
    t.eq(addon.settings:get(ns.Nav.LowQuests.SETTING), false, "and off again")
end

tests["low quests: on, sort xp stays shortest first and says why"] = function(t)
    local c, addon = boot()
    addon.settings:set(ns.Nav.LowQuests.SETTING, true)
    c.slashes[ns.id.slash]("route sort xp")
    c.advance(1, 5)
    t.ok(said(c, ns.Nav.TripRoute.SORT_LOW) ~= nil, "the route says it stays shortest first")
end

-- Lead section 986 (Twin): through the real include word, a settings write
-- that raises. Turning low-level quests on says the summary as things are
-- (not on) and then that it could not be saved; a word that does not change
-- low-level quests writes nothing, so it says no such line. Fails before:
-- the "on" summary was said, and every include word wrote the setting.
local function failingSet(addon)
    local real = addon.settings.set
    addon.settings.set = function() error("store closed") end
    return function() addon.settings.set = real end
end

tests["low quests: lowquests on with a failing write: not saved, no on summary"] = function(t)
    local c, addon = boot()
    local restore = failingSet(addon)
    local before = #c.printed
    c.slashes[ns.id.slash]("route include lowquests on")
    c.advance(1, 5)
    restore()
    local said = {}
    for i = before + 1, #c.printed do said[#said + 1] = tostring(c.printed[i]) end
    local all = table.concat(said, " / ")
    t.ok(all:find(ns.Nav.TripRoute.LOW_NOT_SAVED, 1, true) ~= nil, "not saved: " .. all)
    t.ok(all:find(ns.Nav.RouteKinds.WITH_LOW, 1, true) == nil, "no on summary: " .. all)
    t.ok(all:find(ns.Nav.TripRoute.KINDS_SAID:format("everything"), 1, true) ~= nil, "the summary as it is: " .. all)
    t.eq(addon.settings:get(ns.Nav.LowQuests.SETTING), false, "still off")
end

tests["low quests: include quests off with a failing write: the quests summary, no not-saved line"] = function(t)
    local c, addon = boot()
    local restore = failingSet(addon)
    local before = #c.printed
    c.slashes[ns.id.slash]("route include quests off")
    c.advance(1, 5)
    restore()
    local said = {}
    for i = before + 1, #c.printed do said[#said + 1] = tostring(c.printed[i]) end
    local all = table.concat(said, " / ")
    t.ok(all:find(ns.Nav.TripRoute.KINDS_SAID:format("all but quests"), 1, true) ~= nil, "the quests summary: " .. all)
    t.ok(all:find(ns.Nav.TripRoute.LOW_NOT_SAVED, 1, true) == nil, "no not-saved line: " .. all)
end

-- Lead section 995 (second ruling): the kinds are saved first; when the
-- store refuses them the word says NOT_KEPT and stops before the low-level
-- write, so nothing changed and the line is true. Fails before: the
-- low-level setting was written first and changed.
tests["low quests: kinds save fails: NOT_KEPT, no low write, setting unchanged"] = function(t)
    local c, addon = boot()
    local realStore = addon.store.set
    addon.store.set = function(self, scope, path, value)
        if path == ns.Nav.TripRoute.KINDS_PATH then return false, "made-up refusal" end
        return realStore(self, scope, path, value)
    end
    local realSettings = addon.settings.set
    local lowWrites = 0
    addon.settings.set = function(self, key, value)
        if key == ns.Nav.LowQuests.SETTING then lowWrites = lowWrites + 1 end
        return realSettings(self, key, value)
    end
    local before = #c.printed
    c.slashes[ns.id.slash]("route include lowquests on")
    c.advance(1, 5)
    addon.store.set = realStore
    addon.settings.set = realSettings
    local said = {}
    for i = before + 1, #c.printed do said[#said + 1] = tostring(c.printed[i]) end
    local all = table.concat(said, " / ")
    t.ok(all:find(ns.Nav.TripRoute.NOT_KEPT, 1, true) ~= nil, "kinds not saved: " .. all)
    t.ok(all:find(ns.Nav.TripRoute.LOW_NOT_SAVED, 1, true) == nil, "no low line, nothing was written: " .. all)
    t.ok(all:find(ns.Nav.TripRoute.KINDS_SAID:format(""):sub(1, 12), 1, true) == nil, "no summary: " .. all)
    t.eq(lowWrites, 0, "no low-level write")
    t.eq(addon.settings:get(ns.Nav.LowQuests.SETTING), false, "still off")
end

-- Lead section 995: the kinds saved, the low-level write fails: the summary
-- from the real values (not on), then LOW_NOT_SAVED, in that order.
tests["low quests: low write fails, kinds saved: the summary, then not saved"] = function(t)
    local c, addon = boot()
    local restore = failingSet(addon)
    local before = #c.printed
    c.slashes[ns.id.slash]("route include lowquests on")
    c.advance(1, 5)
    restore()
    local summaryAt, lowAt, keptAt
    for i = before + 1, #c.printed do
        local l = tostring(c.printed[i])
        if not summaryAt and l:find(ns.Nav.TripRoute.KINDS_SAID:format("everything"), 1, true) then summaryAt = i end
        if not lowAt and l:find(ns.Nav.TripRoute.LOW_NOT_SAVED, 1, true) then lowAt = i end
        if l:find(ns.Nav.TripRoute.NOT_KEPT, 1, true) then keptAt = i end
    end
    t.ok(summaryAt ~= nil and lowAt ~= nil and summaryAt < lowAt, "the summary, then not saved")
    t.eq(keptAt, nil, "the kinds were saved")
    t.eq(addon.settings:get(ns.Nav.LowQuests.SETTING), false, "still off")
end

return tests
