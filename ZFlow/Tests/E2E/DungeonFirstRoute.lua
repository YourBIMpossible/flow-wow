local _, ns = ...

-- FLOW-PARITY A1-31 end to end (lead sections 1132, 1136; Zen-3's PLAN
-- A1-31): the whole add-on on a fake client, with a made-up Questie.
--   (a) a dungeon run kept but left (Nav/DungeonRun.lua only = false) leads
--       the planned quest route: its giver, then its entrance, then the
--       rest; the route says so.
--   (b) inside a dungeon with none of its quests on the route, the route is
--       kept whole and says why; the dungeon you are in is read by
--       Nav/DungeonVisit.lua (api.Here, api.Ready, api.QuestDungeon).
-- Made-up quests, people and places; not tested in game.
-- Red before: the planner never put a kept run first, and DungeonVisit
-- had no Here, Ready or QuestDungeon.
local tests = {}

local MAP, DM = 1436, 1581

local function questie()
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [401] = { Id = 401, name = "Boars", level = 18, requiredLevel = 14, zoneOrSort = 40,
            ObjectiveData = { { Type = "monster", Id = 9101 } } },
    }
    local npcs = {
        [501] = { name = "Gryan", friendlyToFaction = "A", spawns = { [40] = { { 30, 40 } } } },
        [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } },
    }
    local db = { QuestPointers = { [101] = true, [401] = true } }
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    function db.QueryQuestSingle(id, field)
        local q = quests[id]
        if not q then return nil end
        if field == "questLevel" then return q.level end
        return q[field]
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    function zones:GetDungeons()
        return { [DM] = { "The Deadmines", {}, nil, { { 40, 42.5, 71.8 } } } }
    end
    return db, zones
end

-- opts: char (saved), instance ({ inside, kind } or false: not known), name
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, opts.char or {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    c.setQuestDone(101, false)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    if opts.instance == false then
        c.setInstance(nil)
    else
        c.setInstance(opts.instance or { inside = false, kind = "none" })
    end
    if opts.name then c.setInstanceName(opts.name) end
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({ { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 40)
    -- The dungeon index is read in slices: asked once, then read.
    local dv = addon.use("dungeonVisit")
    if type(dv) == "table" and type(dv.Ready) == "function" then dv.Ready() end
    c.advance(5, 60)
    return c, addon
end

local function kept(only)
    return { nav = { dungeonRun = { key = DM, name = "The Deadmines", only = only, total = 2 } } }
end

local function plan(addon)
    local tr = addon.use("tripRoute")
    if type(tr) ~= "table" then return nil end
    tr.Plan()
    return tr.View()
end

tests["dungeon first A1-31 (a): a run kept but left leads the planned route"] = function(t)
    local _, addon = boot({ char = kept(false) })
    local base = addon.problems:count()
    local view = plan(addon)
    local stops = {}
    if type(view) == "table" and type(view.stops) == "table" then stops = view.stops end
    t.eq(stops[1] and stops[1].kind, "giver", "the run's giver first")
    t.ok(stops[1] ~= nil and tostring(stops[1].label):find("Red Silk", 1, true) ~= nil, stops[1] and stops[1].label)
    t.eq(stops[2] and stops[2].kind, "entrance", "then its entrance")
    t.ok(#stops >= 3, "then the rest of the route")
    t.eq(view and view.first, ns.Nav.TripRoute.RUN_FIRST:format("The Deadmines"), "the route says so")
    t.eq(addon.problems:count(), base, "no new problem")
end

tests["dungeon first A1-31 (a): no run kept, or a run on its own route: the order as before"] = function(t)
    local _, addon = boot()
    local view = plan(addon)
    local stops = {}
    if type(view) == "table" and type(view.stops) == "table" then stops = view.stops end
    t.ok(stops[1] ~= nil and stops[1].kind ~= "giver" and stops[1].kind ~= "entrance", "no run: no run first")
    t.eq(view and view.first, nil)
    local _, addon2 = boot({ char = kept(true) })
    local view2 = plan(addon2)
    t.eq(view2 and view2.first, nil, "only = true is the run's own route, planned by Plan the run")
end

tests["dungeon first A1-31 (b): inside a dungeon with none of its quests, the whole route and why"] = function(t)
    local _, addon = boot({ instance = { inside = true, kind = "party" }, name = "The Deadmines" })
    local view = plan(addon)
    local stops = {}
    if type(view) == "table" and type(view.stops) == "table" then stops = view.stops end
    t.ok(#stops >= 1, "the route is kept")
    t.eq(view and view.inside, ns.Nav.DungeonFirst.NONE_HERE, "and says why")
end

tests["dungeon first A1-31 (b): the dungeon you are in: inside, outside, not known"] = function(t)
    local _, addon = boot({ instance = { inside = true, kind = "party" }, name = "The Deadmines" })
    local dv = addon.use("dungeonVisit")
    if type(dv) ~= "table" or type(dv.Here) ~= "function" then return t.ok(false, "no dungeonVisit Here") end
    t.eq(dv.Ready(), true, "the index read")
    t.eq(dv.Here(), DM, "inside: its key")
    t.eq(dv.QuestDungeon(101), DM, "a quest filed under it")
    t.eq(dv.QuestDungeon(401), nil, "a quest of no dungeon")
    local _, out = boot()
    t.eq(out.use("dungeonVisit").Here(), nil, "outside")
    local _, unknown = boot({ instance = false })
    t.eq(unknown.use("dungeonVisit").Here(), nil, "not known is not inside")
end

return tests
