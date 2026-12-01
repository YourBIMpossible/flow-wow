local _, ns = ...

-- FLOW-PARITY B-50 with the quest arrow's text off (lead DISPATCH 1101
-- item 5). UI/Arrow.lua puts the prepared run's line under the quest
-- arrow's lines only when there are such lines; with "arrow text quest"
-- turned off there are none, so the arrow still shows and points, and no
-- run line (nor any other) is under it. The run itself is untouched and
-- its line is still said by the "dungeon run" word. Made-up quests and
-- places; the whole add-on on the fake client.

local tests = {}
local MAP = 1436

local function questie()
    local quests = { [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } } }
    local npcs = { [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } } }
    local db = {}
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    return db, zones
end

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({ { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

tests["arrow dungeon run text off: the arrow still points, no line is under it, the word still says the run"] = function(t)
    local c, addon = boot()
    local run = addon.use("dungeonRun")
    run.Prepared(7, "Test Mines", nil, 4)
    local arrow = addon.use("arrow")
    arrow.Redraw()
    local a = c.arrows[1]
    local line = run.Line()
    t.ok(type(line) == "string", "the run has a line")
    t.ok(#a.lines > 0, "text on: the arrow has lines")
    c.slashes[ns.id.slash]("arrow text quest")
    arrow.Redraw()
    c.advance(1, 10)
    local draws = a.draws
    c.advance(1, 10)
    t.eq(a.shown, true, "the arrow is still shown")
    t.ok(a.draws > draws, "the arrow is still drawn (pointing)")
    t.eq(a.lines, {}, "no text under the arrow, the run's line neither: " .. table.concat(a.lines, " | "))
    t.ok(type(run.State()) == "table", "the run is kept")
    local before = #c.printed
    c.slashes[ns.id.slash]("dungeon run")
    t.eq(c.printed[before + 1], ns.id.title .. ": " .. line, "the word still says the run")
    c.slashes[ns.id.slash]("arrow text quest")
    arrow.Redraw()
    local back = false
    for _, l in ipairs(a.lines) do
        if l == line then back = true end
    end
    t.ok(back, "text on again: the run's line is back under the arrow")
end

return tests
