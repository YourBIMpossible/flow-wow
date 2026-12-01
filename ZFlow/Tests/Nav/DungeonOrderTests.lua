local _, ns = ...

-- FLOW-PARITY A1-31 (lead sections 1132, 1136; Zen-3's PLAN A1-31; Flow
-- b657e6e5 Modules/Nav/Nav.lua:3316-3325, Dungeons.lua:1138-1153): the quest
-- route's two dungeon rules, as Nav/TripRoute.lua applies them after the
-- planner (T.DungeonOrder, over Nav/DungeonFirst.lua's DF.First and
-- DF.Inside).
--   (a) a run kept but left (only = false) leads the route: its givers,
--       then its entrance; only = true or no run: no change.
--   (b) inside a dungeon only its quests (and party stops) are routed; none
--       of its quests, or its quests not read: the whole route and why.
--   (c) the route says the run comes first.
-- Red before: there is no T.DungeonOrder.
local tests = {}

local function T() return ns.Nav.TripRoute end

local function stop(kind, quest, label)
    return { kind = kind, quest = quest, label = label, place = { map = 1, x = 0.5, y = 0.5 } }
end

local function labels(list)
    local out = {}
    for i, s in ipairs(list) do out[i] = s.label end
    return out
end

local RUN_STEPS = {
    { kind = "giver", quest = 101, label = "Pick up Red Silk", place = { map = 1, x = 0.3, y = 0.4 } },
    { kind = "entrance", label = "The Deadmines", place = { map = 1, x = 0.4, y = 0.7 } },
}

tests["dungeon order A1-31 (a): a run kept but left leads the route, givers then entrance"] = function(t)
    if type(T().DungeonOrder) ~= "function" then return t.ok(false, "no T.DungeonOrder") end
    local stops = { stop(nil, 401, "Boars"), stop("pickup", 101, "Red Silk (pick up)"), stop(nil, 402, "Herbs") }
    local out, first, inside = T().DungeonOrder(stops,
        { run = { name = "The Deadmines", only = false, steps = RUN_STEPS } })
    t.eq(labels(out), { "Pick up Red Silk", "The Deadmines", "Boars", "Herbs" },
        "the run first; its pick-up not said twice")
    t.eq(first, T().RUN_FIRST:format("The Deadmines"))
    t.eq(inside, nil)
    local same, none = T().DungeonOrder(stops, { run = { name = "The Deadmines", only = true, steps = RUN_STEPS } })
    t.eq(labels(same), labels(stops), "a run on its own route: no change here")
    t.eq(none, nil)
    t.eq(labels((T().DungeonOrder(stops, {}))), labels(stops), "no run: no change")
    t.eq(labels((T().DungeonOrder(stops, { run = { name = "X", only = false, steps = {} } }))), labels(stops),
        "a run whose steps are not read: no change")
end

tests["dungeon order A1-31 (b): inside a dungeon only its quests and party stops"] = function(t)
    if type(T().DungeonOrder) ~= "function" then return t.ok(false, "no T.DungeonOrder") end
    local stops = { stop(nil, 1, "In One"), stop(nil, 3, "Elsewhere"), stop("party", nil, "Party"),
                    stop(nil, 2, "In Two") }
    local of = { [1] = 36, [2] = 36, [3] = 40 }
    local function dungeonOf(id) return of[id] end
    local out, first, inside = T().DungeonOrder(stops, { dungeonOf = dungeonOf, here = 36, ready = true })
    t.eq(labels(out), { "In One", "Party", "In Two" })
    t.eq({ first, inside }, { nil, nil })
    local whole, _, why = T().DungeonOrder(stops, { dungeonOf = dungeonOf, here = 99, ready = true })
    t.eq(labels(whole), labels(stops), "none of its quests: the whole route")
    t.eq(why, ns.Nav.DungeonFirst.NONE_HERE)
    local wait, _, notRead = T().DungeonOrder(stops, { dungeonOf = dungeonOf, here = 36, ready = false })
    t.eq(labels(wait), labels(stops), "its quests not read: the whole route")
    t.eq(notRead, ns.Nav.DungeonFirst.NOT_READ)
    t.eq(labels((T().DungeonOrder(stops, { dungeonOf = dungeonOf, here = nil, ready = true }))), labels(stops),
        "outside: no change")
end

tests["dungeon order A1-31 (c): the words name no add-on"] = function(t)
    if type(T().RUN_FIRST) ~= "string" then return t.ok(false, "no T.RUN_FIRST") end
    t.eq(T().RUN_FIRST, "Dungeon run first: %s.")
    t.ok(not T().RUN_FIRST:find("Flow", 1, true))
end

return tests
