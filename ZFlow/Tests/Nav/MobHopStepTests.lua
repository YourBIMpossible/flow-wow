local _, ns = ...

-- Tests for ZFlow/Nav/MobHopStep.lua (FLOW-PARITY A2-25, the arrow hook's
-- logic, lead section 674): which kill target a step has, and which mob
-- group the arrow points at as the player works them. Pure parts. Made-up
-- quests, mobs and times.

local tests = {}

local function HS() return ns.Nav.MobHopStep end

tests["mob hop step: nothing changes until the player first reaches a group"] = function(t)
    local s = {}
    t.eq(HS().Next(s, 3, { now = 10 }), nil, "not in any group yet: the arrow leads the usual way")
    t.eq(s.started, nil)
end

tests["mob hop step: reaching a group starts it; staying idle there moves on"] = function(t)
    local s = {}
    t.eq(HS().Next(s, 3, { inside = 2, now = 100 }), 2, "in group 2: it is the one being worked")
    t.eq(HS().Next(s, 3, { inside = 2, now = 110 }), 2, "still working it")
    local stay = ns.Nav.MobHop.STAY
    t.eq(HS().Next(s, 3, { inside = 2, now = 100 + stay }), 1, "idle a while: on to the first group not worked")
    t.eq(s.worked[2], 100 + stay, "group 2 worked at that time: it rests")
end

tests["mob hop step: a fight or a loot keeps the group being worked"] = function(t)
    local s = {}
    local stay = ns.Nav.MobHop.STAY
    HS().Next(s, 3, { inside = 1, now = 100 })
    t.eq(HS().Next(s, 3, { inside = 1, now = 100 + stay, busy = 100 + stay - 5 }), 1, "a fight just now: stay")
end

tests["mob hop step: walking out of the group moves on to the next not worked"] = function(t)
    local s = {}
    HS().Next(s, 3, { inside = 1, now = 100 })
    t.eq(HS().Next(s, 3, { now = 105 }), 2, "left group 1: on to group 2")
    t.eq(HS().Next(s, 3, { now = 106 }), 2, "walking to it")
    t.eq(HS().Next(s, 3, { inside = 2, now = 120 }), 2)
    t.eq(HS().Next(s, 3, { now = 125 }), 3)
    HS().Next(s, 3, { inside = 3, now = 130 })
    t.eq(HS().Next(s, 3, { now = 135 }), nil, "every group worked: the usual arrow again")
end

tests["mob hop step: the objective done ends the hop"] = function(t)
    local s = {}
    HS().Next(s, 3, { inside = 1, now = 100 })
    t.eq(HS().Next(s, 3, { inside = 1, now = 101, done = true }), nil)
end

tests["mob hop step: the step the arrow walks, pointed at the group"] = function(t)
    local step = { quest = 401, objective = 1, label = "Boars", place = { map = 1, x = 0.1, y = 0.1 } }
    local groups = { { map = 1, x = 0.6, y = 0.5, n = 4 }, { map = 1, x = 0.7, y = 0.5, n = 3 } }
    local out = HS().Point(step, groups, 2, 140)
    t.eq(out.place, { map = 1, x = 0.7, y = 0.5 })
    t.eq(out.radius, ns.Nav.AREA_YARDS, "a mob group is an area: the step carries the area radius")
    t.eq(step.radius, nil, "the step handed in gains no radius")
    t.eq(out.hop, { n = 2, of = 2, yards = 140 })
    t.eq(out.label, "Boars", "the step keeps its own words")
    t.eq(step.place, { map = 1, x = 0.1, y = 0.1 }, "the step handed in is not changed")
end

tests["mob hop step: the nearest group in range, not resting, comes next"] = function(t)
    local s = {}
    local MH = ns.Nav.MobHop
    local far = MH.RANGE + 1
    HS().Next(s, 3, { inside = 1, now = 100, yards = { 0, far, 300 } })
    t.eq(HS().After(s, 3, { now = 100, yards = { 0, far, 300 } }), 3, "group 2 is out of range")
    t.eq(HS().Next(s, 3, { now = 105, yards = { 50, far, 300 } }), 3)
    t.eq(HS().Next(s, 3, { inside = 3, now = 110, yards = { 300, far, 0 } }), 3)
    t.eq(HS().Next(s, 3, { now = 115, yards = { 300, far, 50 } }), nil, "1 and 3 rest, 2 out of range")
    t.eq(HS().Next(s, 3, { now = 105 + MH.REST, yards = { 300, far, 50 } }), 1, "group 1 rested: it counts again")
end

tests["mob hop step: a worked group rests for REST seconds"] = function(t)
    local MH = ns.Nav.MobHop
    t.eq(MH.Resting(100, 100 + MH.REST - 1), true)
    t.eq(MH.Resting(100, 100 + MH.REST), false)
    t.eq(MH.Resting(nil, 100), false, "never worked")
end

-- A2-25 part (b), lead section 1009: collect and object objectives, the
-- open objectives looked at, and the stop rules.
local function itemDb(drops, objects)
    return {
        QueryItemSingle = function(id, key)
            if id ~= 77 then return nil end
            if key == "npcDrops" then return drops end
            if key == "objectDrops" then return objects end
            return nil
        end,
    }
end

tests["mob hop step: where a kill, object or collect objective's things are"] = function(t)
    local quest = { ObjectiveData = { { Type = "monster", Id = 9101 }, { Type = "object", Id = 300 },
                                      { Type = "item", Id = 77 }, { Type = "event", Id = 1 } } }
    t.eq(HS().SourcesOf(quest, 1), { npcs = { 9101 }, objects = {} })
    t.eq(HS().SourcesOf(quest, 2), { npcs = {}, objects = { 300 } })
    t.eq(HS().SourcesOf(quest, 3, itemDb({ 11, 12 }, { 40 })), { npcs = { 11, 12 }, objects = { 40 } },
        "an item to collect: the mobs that drop it and the objects that hold it")
    t.eq(HS().SourcesOf(quest, 3, itemDb(nil, nil)), nil, "an item nothing drops: no groups")
    t.eq(HS().SourcesOf(quest, 3), nil, "no Questie: no groups")
    t.eq(HS().SourcesOf(quest, 4), nil, "an event has no things to hop between")
    t.eq(HS().SourcesOf(nil, 1), nil)
end

tests["mob hop step: an item's drops read through GetItem when QueryItemSingle is missing"] = function(t)
    local quest = { ObjectiveData = { { Type = "item", Id = 77 } } }
    local db = { GetItem = function(id) if id == 77 then return { npcDrops = { 5 } } end end }
    t.eq(HS().SourcesOf(quest, 1, db), { npcs = { 5 }, objects = {} })
end

tests["mob hop step: the open objectives looked at, the one on the arrow first"] = function(t)
    local rows = {
        { id = 401, title = "Boars", objectives = { { text = "Boar slain: 2/8" }, { text = "Done one", done = true } } },
        { id = 402, title = "Hides", complete = true, objectives = { { text = "Hide: 5/5" } } },
        { id = 403, title = "Crates", objectives = { { text = "Crate: 0/4" } } },
    }
    local out = HS().Open(rows, { quest = 403, objective = 1 })
    t.eq(#out, 2, "done objectives and complete quests are left out")
    t.eq(out[1], { quest = 403, objective = 1, key = "403:1", title = "Crate: 0/4" })
    t.eq(out[2], { quest = 401, objective = 1, key = "401:1", title = "Boar slain: 2/8" })
    local many = {}
    for i = 1, 20 do many[i] = { id = i, title = "Q" .. i, objectives = { {} } } end
    local capped = HS().Open(many, { quest = 20, objective = 1 })
    t.eq(#capped, ns.Nav.MobHop.AHEAD)
    t.eq(capped[1].key, "20:1")
    t.eq(capped[2].title, "Q1", "no objective text: the quest's title")
end

tests["mob hop step: on a taxi, dead or a ghost the hop holds"] = function(t)
    local function cl(v)
        return { onTaxi = function() return v.taxi end, dead = function() return v.dead end,
                 ghost = function() return v.ghost end }
    end
    t.eq(HS().Halted(cl({ taxi = true })), "taxi")
    t.eq(HS().Halted(cl({ dead = true })), "dead")
    t.eq(HS().Halted(cl({ ghost = true })), "dead")
    t.eq(HS().Halted(cl({})), nil, "not known is no stop")
    t.eq(HS().Halted(nil), nil)
end

tests["mob hop step: worked groups are kept by id when the groups are planned again"] = function(t)
    local s = { started = true, at = 2, entered = true, since = 5, worked = { [1] = 50 } }
    HS().Remap(s, { "a", "b", "c" }, { "c", "a", "b" })
    t.eq(s.worked, { [2] = 50 }, "group a was worked: still worked at its new place")
    t.eq(s.at, 3, "the group being worked follows its id")
    t.eq(s.entered, true)
    HS().Remap(s, { "c", "a", "b" }, { "c", "a" })
    t.eq(s.at, nil, "the group being worked is gone: none")
    t.eq(s.entered, false)
end

-- Zen's note (f), lead sections 1011 and 1012: yards to a group are yards to
-- its nearest spot, not its middle (Flow H.YardsTo :80-88, H.Inside :90-).
tests["mob hop step: yards to a group are to its nearest spot"] = function(t)
    local size = { w = 1000, h = 1000 }
    local g = { map = 1, x = 0.50, y = 0.50, spots = { { x = 0.45, y = 0.50 }, { x = 0.55, y = 0.50 } } }
    local here = { map = 1, x = 0.40, y = 0.50 }
    t.ok(math.abs(HS().YardsTo(g, here, size) - 50) < 1e-6, "to the spot at 0.45, not the middle")
    t.ok(math.abs(HS().YardsTo({ x = 0.50, y = 0.50 }, here, size) - 100) < 1e-6, "no spots: the middle")
    t.eq(HS().YardsTo(g, nil, size), nil)
end

tests["mob hop step: the group stood in is the nearest within INSIDE of a spot"] = function(t)
    local size = { w = 1000, h = 1000 }
    local far = { map = 1, x = 0.60, y = 0.50, spots = { { x = 0.53, y = 0.50 }, { x = 0.67, y = 0.50 } } }
    local near = { map = 1, x = 0.45, y = 0.50, spots = { { x = 0.51, y = 0.50 }, { x = 0.39, y = 0.50 } } }
    local here = { map = 1, x = 0.50, y = 0.50 }
    local yards = {}
    t.eq(HS().Inside({ far, near }, here, size, yards), 2, "both within a spot; the nearer one")
    t.ok(math.abs(yards[1] - 30) < 1e-6 and math.abs(yards[2] - 10) < 1e-6, "yards to each, by spot")
    t.eq(HS().Inside({ far }, { map = 2, x = 0.53, y = 0.50 }, size, {}), nil, "another map")
    t.eq(HS().Inside({ { map = 1, x = 0.60, y = 0.50 } }, here, size, {}), nil, "middle 100 yd, no spots")
end

-- Lead section 1016 N1: one objective Type switch, Nav/QuestRead.lua's
-- N.ObjectiveSources, read by the arrow's places and the hop alike; an
-- event objective's own Coordinates are a place to hop between.
tests["mob hop step: an event objective hops between its own places"] = function(t)
    local where = { [12] = { { 40, 50 }, { 42, 51 } } }
    local quest = { ObjectiveData = { { Type = "event", Id = 1, Coordinates = where }, { Type = "event", Id = 2 } } }
    t.eq(HS().SourcesOf(quest, 1), { npcs = {}, objects = {}, coords = where })
    t.eq(HS().SourcesOf(quest, 2), nil, "an event with no places: no groups")
end

tests["mob hop step: the objective switch is QuestRead's"] = function(t)
    t.eq(type(ns.Nav.ObjectiveSources), "function")
    t.eq(ns.Nav.ObjectiveSources(nil, { Type = "monster", Id = 5 }), { npcs = { 5 }, objects = {} })
    t.eq(ns.Nav.ObjectiveSources(nil, { Type = "item", Id = 77 }), nil, "no Questie, no drops")
    t.eq(ns.Nav.ObjectiveSources(nil, "x"), nil)
end

tests["mob hop: spawns of npcs, objects and an objective's own places, as one"] = function(t)
    local MH = ns.Nav.MobHop
    local db = {
        QueryNPCSingle = function(id) if id == 5 then return { [12] = { { 1, 2 } } } end end,
        QueryObjectSingle = function(id) if id == 6 then return { [12] = { { 3, 4 } }, [14] = { { 5, 6 } } } end end,
    }
    local got = MH.SpawnsFor(db, { npcs = { 5 }, objects = { 6 }, coords = { [12] = { { 7, 8 } } } })
    t.eq(#got[12], 3)
    t.eq(got[14], { { 5, 6 } })
    t.eq(MH.SpawnsFor(db, nil), {})
end

-- The minimap area outline's feed (lead DISPATCH, the area OUTLINE): the
-- arrow's objective's spawns on the player's map, never routeArea's.
local AREA_MAP = 1436
local function areaDb()
    return {
        GetQuest = function(id)
            if id == 401 then return { ObjectiveData = { { Type = "monster", Id = 9101 } } } end
            return nil
        end,
        QueryNPCSingle = function(id)
            if id == 9101 then return { [12] = { { 40, 40 }, { 42, 41 } }, [14] = { { 10, 10 } } } end
            return nil
        end,
    }
end
local areaZones = { GetUiMapIdByAreaId = function(area)
    if area == 12 then return AREA_MAP end
    if area == 14 then return 1437 end
    return nil
end }

tests["mob hop step: a kill objective's spawns are the area's places, this map only"] = function(t)
    local quest = areaDb().GetQuest(401)
    local pts = HS().AreaPoints(areaDb(), areaZones, quest, 1, AREA_MAP)
    t.eq(pts, { { map = AREA_MAP, x = 0.4, y = 0.4 }, { map = AREA_MAP, x = 0.42, y = 0.41 } })
    t.eq(#HS().AreaPoints(areaDb(), areaZones, quest, 1, AREA_MAP, 1), 1, "capped")
    t.eq(HS().AreaPoints(areaDb(), areaZones, quest, 1, 999), nil, "none on this map")
    t.eq(HS().AreaPoints(areaDb(), areaZones, nil, 1, AREA_MAP), nil)
end

tests["mob hop step: the module's Area follows the arrow's quest step, never routeArea"] = function(t)
    local k, asked = { uses = {} }, {}
    function k.Module(_, m) k.module = m end
    function k.use(name) asked[name] = true return nil end
    local api = HS().Declare(k, nil)
    local c = {
        questieModule = function(name)
            if name == "QuestieDB" then return areaDb() end
            if name == "ZoneDB" then return areaZones end
            return nil
        end,
        position = function() return { map = AREA_MAP, x = 0.5, y = 0.5 } end,
        mapSize = function() return { w = 1000, h = 1000 } end,
    }
    local s = { get = function() return false end }
    k.module.start({ client = c, settings = s })
    local place = { map = AREA_MAP, x = 0.41, y = 0.4 }
    t.eq(api.Area(place), nil, "no quest step seen yet")
    api.Refine({ quest = 401, objective = 1, place = place })
    local pts = api.Area({ cont = 1, map = AREA_MAP, x = 0.41, y = 0.4 })
    t.eq(#(pts or {}), 2, "the objective's spawns on this map")
    t.eq(api.Area({ map = AREA_MAP, x = 0.9, y = 0.9 }), nil, "the arrow points elsewhere: none")
    api.Refine({ label = "not a quest", place = place })
    t.eq(api.Area(place), nil, "a step that is no objective: none")
    t.eq(asked.routeArea, nil, "routeArea is never read")
end

return tests
