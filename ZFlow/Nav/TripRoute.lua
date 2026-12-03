local _, ns = ...
-- Z-Flow trip routes (lead dispatch P-TRIP: S39/S43 quest routes, S40
-- dungeon runs). A route is an ordered list of stops the quest arrow walks
-- one at a time; the slash word lists it with distances and lets the
-- player skip a stop. WAYPOINTS ONLY: nothing here accepts, hands in,
-- targets, casts, moves the player or sends chat.
--
-- Quest route (`<slash> route`): the player's quest log (N.QuestLogRows),
-- placed by Questie at runtime (N.QuestiePlaces) and, where Questie gives
-- no place on this map, by the spots the player learned (Nav/QuestSpots.lua).
-- One stop per open objective and per complete quest's turn-in that has a
-- point on the player's map (its point nearest the player). ORDER: nearest
-- next from where the player stands, then shortened by N.RoutePlan (one run
-- turned around or one stop moved while that makes the whole shorter); the
-- player's own trip times (Nav/Legs.lua) where known, else straight lines.
-- A stop drops out by itself once its objective is done or its quest has
-- left the log.
-- Dungeon run (the Dungeon Quests window's Plan the run): the steps of
-- ns.DungeonRead R.Run, walked as given; a stop is passed when the player
-- reaches it.
--
-- Pure:
--   T.Stops(rows, places, here[, frees]) -> stops, left, others (A1-24 r1:
--     the steps with places on other maps, { stop, choices, line })
--     frees(quest) -> line or nil: C-10 slice 2 (lead section 1025), added
--     after a turn-in stop's own words; a failing reader adds nothing
--   T.Plan(rows, places, here, legs) -> route or nil, why
--   T.Live(stop, rows) -> bool
--   T.Held(stop, rows) -> why or nil   (lead section 372) a turn-in stop
--     already on the route, checked again each re-read: held while its
--     quest is no longer complete (and, where Nav/QuestSource.lua has it,
--     while Q.TurnInHold holds it). A held stop is not walked; the route
--     lists it as a held line with its reason, and it is walked again once
--     it is ready.
--   T.Lines(route, at) -> lines
-- B-31 (lead section 470): here.casts = { [map] = true }, maps a travel
--   spell the player knows reaches. A step with no point on this map whose
--   other-map point (Questie's spot.away) is on such a map becomes a stop
--   (stop.cast = true) in place of a "not on this map" line; T.Plan puts
--   it in before the first leg longer than N.TRAVEL_SPELL_YARDS, as
--   N.Trip.Order does. The arrow says to cast; nothing casts.
-- Pick-ups (lead section 375 item 7, TN-1): with the pick-up setting on,
-- quests the player can take now whose giver stands on this map
-- (Nav/RoutePickups.lua, read once per plan, the nearest few) join the
-- quest route as optional stops "Pick up: <quest> (<giver>)", kept only
-- when on the way (N.RoutePlan's optional rule, TN-2), else listed as
-- skipped. A pick-up stop drops out once its quest is in the log. Why
-- there are none (no Questie) is one line under the route.
--   T.Plan(rows, places, here, legs, pickups, note, store, keep, lines, weigh, frees, maps)   keep: B-42 T.PartyKeep;
--     maps (A1-24 r1): { cornersOf }, the other maps of the continent as stops after this one
--     lines: T.FocusLines(k), the custom route (DISPATCH 966)
--     weigh: A2-15/A2-16, weights for the planner (T.Weights), XP order only
--     store (optional): the steps hidden there stay off (T.Unhidden, A1-28)
--   T.Need(text, done) -> line or nil   (S43, lead section 391 item 4) how
--     many of the thing an objective still needs, read from the quest log's
--     own objective text ("Gnoll Paw: 4/8" -> "You still need 4 of Gnoll
--     Paw."). Nil when the objective is done or its count cannot be read:
--     never a made-up number. An objective stop carries it as stop.need,
--     read again with the log; the step and the list say it in place of the
--     raw count.
--   T.Left(text, done) -> n or nil   the same count as a number.
-- Group visits (fault 9, third slice; upstream Modules/Nav/Planner.lua's
--   group visits, 0.35.329): a kill or collect step whose spots lie in
--   several groups is planned as a visit to each of its nearest groups
--   (up to T.GROUP_MAX_VISITS), so the route threads through the groups
--   of several quests instead of counting the step as its nearest spot.
--   T.Stops carries the step's spots (up to T.GROUP_SPOTS, nearest first)
--   as stop.spots and the count still needed as stop.toGet;
--   T.Plan splits such a step into its visits (T.ExpandVisits over
--   T.Groups / T.VisitsFor) while nav.groupVisits is on, and a turn-in
--   stop that ever shares a plan with its quest's visits is held after
--   the last visit (T.VisitAfter, the after web for N.RoutePlan). The
--   step is still one line on the route's lists (Nav/TrackerList.lua).
-- Module "tripRoute" provides Step, Plan, Run, Skip, Off, Lines, View.
-- Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local T = {}
N.TripRoute = T

T.NAME = "tripRoute"
T.WORD = "route"
T.HELP = "plan your quests on this map in order and walk them with the arrow; route skip, route new, route off;"
    .. " route mode quests|optimal|complete; route sort xp|distance; route steps <number>|all;"
    .. " route include quests|newquests|training|professions|town on|off, all or none"
T.SETTING = "quest.route"
T.ARRIVE_YARDS = 10      -- a run stop is reached this close
T.ARRIVE_SHARE = 0.01    -- the same when the map's size is not known
T.AREA_MAX = 8           -- N43: points of a stop's spot kept as its area
T.REREAD = 1             -- seconds between looks at the quest log
-- Owner's report (lead section 562 item 7): "There's no route on the map."
-- As in Flow (Modules/Nav/Nav.lua choose(): the plan is made by itself and
-- made again when the steps change, every 8 s once you moved 30 yards, and
-- every 60 s), the quest route is planned by itself from the quest log,
-- with no word. It is shown on the map and in the Router (View). The arrow
-- keeps its own pick until the player plans with the route word (see the
-- module's auto()).
-- Lead section 564 R6: the route is kept in saved data (per character,
-- T.SAVED), the one planned by itself and the one the player walks, with
-- how far along it is. At login it is there again before anything is
-- planned: a walked route (the word, Plan the run) is walked on; the one
-- planned by itself is planned again at the first look, from the log.
T.AUTO_EVERY = 2         -- seconds between looks for a new plan
T.AUTO_SOON = 8          -- seconds: no sooner than this, and only once you moved
T.AUTO_MOVED = 30        -- yards moved that count (Flow's 30)
T.AUTO_LATE = 60         -- seconds: planned again at the latest (Flow's 60)
-- char: { kind, label, auto, at, stops = { { quest, objective, turnIn, kind, label, detail, gone, place } } }
T.SAVED = "nav.tripRoute"


T.WHY_NO_MAP = "Your map is not known yet; try again in a moment."
T.WHY_NO_LOG = "Your quest log could not be read."
T.WHY_NONE = "No quest step on this map has a known place: no route."
T.WHY_OFF = "Routes are switched off in the settings."
-- Not under "quest.route": that path is a setting itself, and a path may
-- not sit under another setting's.
T.PICKUP_SETTING = "quest.routePickups"
-- FLOW-PARITY A2-11 (Flow Modules/Items/Vendor.lua:804 navGoal "merchant",
-- Modules/Hearth.lua:282 navGoal "hearth", route kind "town"): a sell stop
-- at the nearest vendor this character has seen when the bags fill, and a
-- set-hearthstone stop at the seen inn near most of the route's stops.
-- Steps only: the player sells and sets the home; nothing is done for them.
T.TOWN_SETTING = "quest.routeTown"
T.SELL_FULL = 1          -- free slots: this few, the sell stop is planned even as a detour (Flow full)
T.SELL_NEAR = 3          -- free slots: this few, the sell stop is taken only when on the way (Flow BAGS_NEARLY_FULL)
T.SELL_FULL_LABEL = "Bags full: sell at %s"
T.SELL_FULL_PLAIN = "Bags full: sell at a vendor"
T.SELL_LABEL = "Sell at %s (bags nearly full)"
T.SELL_PLAIN = "Sell at a vendor (bags nearly full)"
T.SELL_DETAIL = "Sell what you choose; nothing is sold for you."
T.HEARTH_LABEL = "Set hearthstone: %s"
T.HEARTH_PLAIN = "Set hearthstone at this inn"
T.HEARTH_DETAIL = "Talk to the innkeeper and make this inn your home; nothing is set for you."
-- FLOW-PARITY A2-10 (Flow route kind "town", repair): while the repair
-- warning is on, the repair step (Nav/RepairStep.lua: the nearest repair
-- vendor seen or imported) is a stop of the route, not only the arrow's
-- fallback once the route is done.
T.REPAIR_DETAIL = "Repair at the vendor; nothing is repaired for you."
-- FLOW-PARITY A2-08 (Flow Goals.lua route kind "training", riding): at
-- the riding level without riding, the riding trainer is a stop when
-- Nav/RidingStep.lua has its place on this map: one seen (of your faction,
-- your race's first; lead section 1001), else the one named for your race
-- where your Questie puts it. Elsewhere or not known: no stop and no
-- needle, a line under the route that says so.
T.RIDING_DETAIL = "Learn it at the trainer; nothing is trained for you."
T.RIDING_UNSEEN = "place not seen yet: ask a city guard for the riding trainer"
T.RIDING_OTHER = "not on this map: %s"
-- A2-08 (a), lead section 1125: the mount vendor's stop (Nav/MountMilestone.lua).
T.MOUNT_DETAIL = "Buy it from the vendor; nothing is bought for you."
-- FLOW-PARITY A2-07 (lead section 1000; Flow Modules/Gear/WeaponSkills.lua
-- navGoal "weaponskill", route kind "training"): the weapon master the
-- weapon master step points at (Nav/WeaponMasterStep.lua: a weapon you were
-- shown and have not trained) is a stop when its place is on this map.
-- Elsewhere or not known: a line under the route, no place made up. No
-- price is carried: none is read (Flow's flat 10 silver is a guess).
T.WEAPON_DETAIL = "Learn %s from them; nothing is trained for you."
T.WEAPON_DETAIL_PLAIN = "Learn the weapon skill from them; nothing is trained for you."
T.WEAPON_UNSEEN = "place not known yet: a city guard can point you to one"
-- Plexy's CHANGES-1 (lead section 1003): a master the player has not visited
-- (step.unvisited: from Questie or Flow's list) carries the step's own
-- caution as its detail (step.detail), else these words; only a master
-- the player saw is said to teach the skill.
T.WEAPON_UNVISITED = "Not visited yet: which weapons they teach is not known."
-- FLOW-PARITY A2-09 (lead section 1003; Flow Goals.lua:684 navGoal
-- "errands", route kind "professions"): the trainer of a profession at its
-- cap, or whose next rank is ready, as Z-Flow's own trainer step finds it
-- (Nav/ProfStep.lua N.ProfStepFrom: a trainer seen for that profession, of
-- your faction), is a stop when on this map; on another map, a line under
-- the route. Trainer steps only. No price: none is read for a rank.
T.PROF_DETAIL = "Train the next %s rank there; nothing is trained for you."
T.PROF_DETAIL_PLAIN = "Train the next rank there; nothing is trained for you."
T.PROF_OTHER = "on another map"
-- Rank price (lead section 1011): with the price read at the trainer for
-- this cap (N.ProfStep's step.cost), the stop says it and carries it.
-- Lazy's nits (lead section 1015): the price is the one read, exact (no
-- "about"); 0 is not said; with no profession named it is still said.
T.PROF_DETAIL_COST = "Train the next %s rank there for %s; nothing is trained for you."
T.PROF_DETAIL_PLAIN_COST = "Train the next rank there for %s; nothing is trained for you."
T.WEAPON_OTHER = "not on this map: %s"
-- FLOW-PARITY A1-24 (lead sections 693 and 697): the arrow walks the route
-- planned by itself, as legacy Flow's arrow walks its plan (Nav.lua choose(),
-- :3536-3575). On by default, as in Flow; off, the arrow keeps its own pick
-- and the route is only shown on the map and in the Router.
T.WALK_SETTING = "nav.routeWalk"
T.NOT_HERE = "not on this map"
-- The kinds of Q.Why (Nav/QuestSource.lua) the left list says in place of
-- T.NOT_HERE (A2-12 (a)).
T.WHY_SAID = { dungeon = true, battleground = true, needs = true }
-- A2-04 (lead section 967): a class quest whose giver is in another zone.
T.ELSEWHERE = "its giver is in %s"
T.ELSEWHERE_UNNAMED = "its giver is in another zone"
T.NO_DISTANCE = "distance not known"
T.DONE = "Route done."
-- Twin's flag (lead section 993): one line for every route word whose choice
-- could not be saved (mode, sort, include, steps); the route keeps the
-- choice it had, since it reads the saved one.
T.NOT_KEPT = "That choice couldn't be saved, so the route keeps the one it had."
-- FLOW-PARITY A1-24 r3 (lead sections 1139, 1141; Flow b657e6e5 Nav.lua
-- :851-991): the zones are the zone filter's picks (Nav/ZoneFilter.lua,
-- char nav.zonesOn, A1-27), which owns the zones word; the route keeps
-- r.zones and T.ZoneLine for its listing. This map's steps always stay.
T.ZONE_OUT = "not picked"
T.STEP_ONE = "1 step"
T.STEPS = "%d steps"
T.LEVEL_ONE = "level %d"
T.LEVELS = "levels %d-%d"
T.CLEARED = "Route cleared."
T.HEADER = "Route: %d stops (%s)"
T.RUN_SAID = "Run planned: %d stops; the arrow walks it."
-- FLOW-PARITY A1-31 (lead sections 1132, 1136; Flow b657e6e5 Nav.lua
-- :3316-3325, Dungeons.lua:1138-1153), over Nav/DungeonFirst.lua:
--   T.RunStops(steps) -> stops   R.Run's steps as route stops (as api.Run)
--   T.DungeonOrder(stops, o) -> stops, first, inside
--     o.run = { name, only, steps = route stops }: a run kept but left
--       (only ~= true) leads the route, its givers then its entrance
--       (DF.First); first is T.RUN_FIRST with its name.
--     o.here (the dungeon you are in), o.ready, o.dungeonOf(quest): inside a
--       dungeon only its quests and party stops (DF.Inside); inside is the
--       why when the route is kept whole (DF.NONE_HERE, DF.NOT_READ).
--   api.Plan applies it after the hub tour; the route's View carries first
--   and inside, and the route word says them.
T.RUN_FIRST = "Dungeon run first: %s."
T.HELD_LINE = "Turn-in held: %s"
T.HELD_NOT_COMPLETE = "not complete any more"
T.LEFT = "%s left the route: its quest is no longer in your log."
T.UNDER_MINUTE = "under a minute"    -- S34: a leg's time on its step
T.ONE_MINUTE = "about 1 minute"
T.MINUTES = "about %d minutes"
T.UNDER_SECS = 45                     -- seconds: shorter legs are "under a minute"
T.NEED_ONE = "You still need 1 %s."
T.NEED_MANY = "You still need %d of %s."

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

local function scale(here)
    if type(here.size) == "table" and finite(here.size.w) and finite(here.size.h)
        and here.size.w > 0 and here.size.h > 0 then
        return here.size.w, here.size.h, true
    end
    return 1, 1, false
end

-- The point of a spot on here.map nearest the player (the first when the
-- player's x, y are not known), or nil.
local function pointOf(spot, here)
    if type(spot) ~= "table" or type(spot.points) ~= "table" then return nil end
    local w, h = scale(here)
    local canMeasure = finite(here.x) and finite(here.y)
    local best, bestD
    for _, pt in ipairs(spot.points) do
        if type(pt) == "table" and pt.map == here.map and finite(pt.x) and finite(pt.y) then
            if not canMeasure then return pt end
            local dx, dy = (pt.x - here.x) * w, (pt.y - here.y) * h
            local d = dx * dx + dy * dy
            if best == nil or d < bestD then best, bestD = pt, d end
        end
    end
    return best
end

-- B-31: a copy of the spot's other-map point when a known travel spell
-- (here.casts) reaches its map, or nil. Lead section 474: any of the
-- spot's other maps (spot.aways), the lowest such map when several are;
-- spot.away alone when aways is not there.
local function castPoint(spot, here)
    if type(spot) ~= "table" or type(here.casts) ~= "table" then return nil end
    local best
    local function try(a)
        if type(a) ~= "table" or a.map == here.map or here.casts[a.map] ~= true then return end
        if not (finite(a.x) and finite(a.y)) then return end
        if best == nil or (type(a.map) == "number" and type(best.map) == "number" and a.map < best.map) then best = a end
    end
    try(spot.away)
    for _, a in pairs(type(spot.aways) == "table" and spot.aways or {}) do try(a) end
    if not best then return nil end
    return { map = best.map, x = best.x, y = best.y }
end

-- N43: the spot's points on here.map as the stop's area, pt (its nearest)
-- first, no more than T.AREA_MAX; copies.
local function areaOf(spot, here, pt)
    local out = { { map = pt.map, x = pt.x, y = pt.y } }
    for _, p in ipairs(spot.points) do
        if #out >= T.AREA_MAX then break end
        if type(p) == "table" and p ~= pt and p.map == here.map and finite(p.x) and finite(p.y) then
            out[#out + 1] = { map = p.map, x = p.x, y = p.y }
        end
    end
    return out
end

-- Fault 9, third slice: the spot's points on here.map, nearest the
-- player first, no more than T.GROUP_SPOTS; copies. The full set the
-- group visits group (T.Groups), where areaOf keeps only the first
-- T.AREA_MAX as the stop's display area. Nil when the spot has none.
local function spotsOf(spot, here)
    if type(spot) ~= "table" or type(spot.points) ~= "table" then return nil end
    local out = {}
    for _, p in ipairs(spot.points) do
        if type(p) == "table" and p.map == here.map and finite(p.x) and finite(p.y) then
            out[#out + 1] = { map = p.map, x = p.x, y = p.y }
        end
    end
    if #out == 0 then return nil end
    if finite(here.x) and finite(here.y) then
        local w, h = scale(here)
        local d2 = {}
        for _, p in ipairs(out) do
            local dx, dy = (p.x - here.x) * w, (p.y - here.y) * h
            d2[p] = dx * dx + dy * dy
        end
        table.sort(out, function(a, b)
            if d2[a] ~= d2[b] then return d2[a] < d2[b] end
            return false
        end)
    end
    for i = #out, T.GROUP_SPOTS + 1, -1 do out[i] = nil end
    return out
end

local function spotOf(places, id, i)
    local p = type(places) == "table" and places[id] or nil
    if type(p) ~= "table" then return nil end
    if i == nil then return p.turnIn end
    return type(p.objectives) == "table" and p.objectives[i] or nil
end

-- The count an objective's own text gives: its name and how many are
-- still needed, or nil when the text has no count or none are needed.
local function needCount(text, done)
    if done == true or type(text) ~= "string" then return nil end
    local name, have, want = text:match("^%s*(.-)%s*:%s*(%d+)%s*/%s*(%d+)%s*$")
    if not name then
        have, want, name = text:match("^%s*(%d+)%s*/%s*(%d+)%s+(.-)%s*$")
    end
    have, want = tonumber(have), tonumber(want)
    if not (name and name ~= "" and have and want) then return nil end
    local still = want - have
    if still <= 0 then return nil end
    return name, still
end

function T.Need(text, done)
    local name, still = needCount(text, done)
    if not name then return nil end
    if still == 1 then return T.NEED_ONE:format(name) end
    return T.NEED_MANY:format(still, name)
end

-- How many of the thing an objective still needs, as a number: the same
-- read as T.Need, for the group visits' count of visits (T.VisitsFor).
function T.Left(text, done)
    local _, still = needCount(text, done)
    return still
end

-- Lead section 967: whether a log quest is held now, and why: a hard or
-- elite quest (C-12, Nav/QuestHold) first, else a battleground quest while
-- that setting is off and the route mode (bgMode) does not take them
-- (A2-06, Nav/BattlegroundQuests). Each guarded.
local function holdOf(quest, bgMode)
    local H = N.QuestHold
    if type(H) == "table" and type(H.ForQuest) == "function" then
        local ok, why = pcall(H.ForQuest, quest)
        if ok and type(why) == "string" and why ~= "" then return why end
    end
    local B = N.BattlegroundQuests
    if type(B) == "table" and type(B.ForQuest) == "function" then
        local ok, why = pcall(B.ForQuest, quest, bgMode)
        if ok and type(why) == "string" and why ~= "" then return why end
    end
    return nil
end

-- The need line of a stop's objective in these rows, or nil.
local function needOf(stop, rows)
    if type(stop) ~= "table" or stop.turnIn or stop.objective == nil or stop.kind ~= nil then return nil end
    for _, row in ipairs(type(rows) == "table" and rows or {}) do
        if type(row) == "table" and row.id == stop.quest then
            local o = type(row.objectives) == "table" and row.objectives[stop.objective] or nil
            return type(o) == "table" and T.Need(o.text, o.done) or nil
        end
    end
    return nil
end

function T.RunStops(steps)
    local out = {}
    if type(steps) ~= "table" then return out end
    for _, s in ipairs(steps) do
        if type(s) == "table" and type(s.place) == "table" then
            out[#out + 1] = { kind = s.kind or "run", quest = s.quest, label = s.label, detail = s.detail,
                              optional = s.optional,
                              place = { map = s.place.map, x = s.place.x, y = s.place.y } }
        end
    end
    return out
end

function T.DungeonOrder(stops, o)
    local DF = N.DungeonFirst
    local out, firstLine, insideWhy = stops, nil, nil
    if type(out) ~= "table" then out = {} end
    if type(o) ~= "table" or type(DF) ~= "table" then return out, nil, nil end
    local run = o.run
    if type(run) == "table" and run.only ~= true and type(run.steps) == "table" then
        local leads = false
        for _, s in ipairs(run.steps) do
            if type(s) == "table" and DF.RUN_KINDS[s.kind] and s.optional ~= true then leads = true end
        end
        if leads then
            out = DF.First(out, run.steps)
            if type(run.name) == "string" and run.name ~= "" then firstLine = T.RUN_FIRST:format(run.name) end
        end
    end
    if o.here ~= nil then out, insideWhy = DF.Inside(out, o.dungeonOf, o.here, o.ready) end
    return out, firstLine, insideWhy
end

-- A1-13 (lead section 826): "do this next" from the step card. The n-th
-- step shown from the one the route is at (gone steps are not shown, as
-- View) moves to the front, as PartyRoute's api.First and Flow's N:Select
-- (Modules/Nav/Nav.lua:4224 at b657e6e5). -> true when it moved.
function T.First(stops, at, n)
    if type(stops) ~= "table" or type(at) ~= "number" or type(n) ~= "number" or n <= 1 then return false end
    local seen, from = 0, nil
    for i = at, #stops do
        local s = stops[i]
        if type(s) == "table" and not s.gone then
            seen = seen + 1
            if seen == n then from = i break end
        end
    end
    if from == nil then return false end
    local s = table.remove(stops, from)
    table.insert(stops, at, s)
    return true
end

-- A1-24 r1: a step's places on other maps (Questie's away and aways), as
-- Nav/RouteMaps.lua RM.Order takes them; empty when there are none.
local function otherPlaces(spot, here)
    local out = {}
    if type(spot) ~= "table" then return out end
    local function add(a)
        if type(a) == "table" and a.map ~= nil and a.map ~= here.map and finite(a.x) and finite(a.y) then
            out[#out + 1] = { map = a.map, x = a.x, y = a.y }
        end
    end
    add(spot.away)
    if type(spot.aways) == "table" then
        for _, a in pairs(spot.aways) do add(a) end
    end
    return out
end

function T.Stops(rows, places, here, frees)
    local Q = N.QuestSource
    local stops, left, others = {}, {}, {}
    here = type(here) == "table" and here or {}
    local function add(row, i, detail, need)
        local spot = spotOf(places, row.id, i)
        local pt = pointOf(spot, here)
        local away = castPoint(spot, here)
        if pt then
            local stop = { quest = row.id, objective = i, turnIn = i == nil, label = row.title,
                           detail = detail, need = need, place = { map = pt.map, x = pt.x, y = pt.y },
                           area = areaOf(spot, here, pt) }
            if i ~= nil then
                -- Fault 9, third slice: the step's full spots on this
                -- map and the count still needed, for the group visits
                -- (T.ExpandVisits in T.Plan). One spot is nothing to
                -- group, so the spots ride only when there are several.
                stop.toGet = T.Left(detail)
                local spots = spotsOf(spot, here)
                if spots and #spots > 1 then stop.spots = spots end
            end
            stops[#stops + 1] = stop
        elseif away then
            stops[#stops + 1] = { quest = row.id, objective = i, turnIn = i == nil, label = row.title,
                                  detail = detail, need = need, cast = true, place = away,
                                  area = { { map = away.map, x = away.x, y = away.y } } }
        else
            -- A2-12 (a), lead section 1094: a reason read (a dungeon, a
            -- battleground mark, something needed first) says itself;
            -- otherwise the route's own words.
            local why = T.NOT_HERE
            if type(Q) == "table" and type(Q.Why) == "function" then
                local facts = nil
                if type(places) == "table" then facts = places[row.id] end
                local ok, words, kind = pcall(Q.Why, row, i, spot, facts, here)
                if ok and T.WHY_SAID[kind] and type(words) == "string" then why = words end
            end
            local line = { quest = row.id, label = row.title, detail = detail, why = why }
            left[#left + 1] = line
            -- A1-24 r1: the step's places on other maps, for T.Plan to
            -- make it a stop when the maps allow (Nav/RouteMaps.lua).
            local choices = otherPlaces(spot, here)
            if #choices > 0 then
                others[#others + 1] = { line = line, choices = choices,
                    stop = { quest = row.id, objective = i, turnIn = i == nil, label = row.title,
                             detail = detail, need = need } }
            end
        end
    end
    for _, row in ipairs(type(rows) == "table" and rows or {}) do
        if type(row) == "table" and row.id ~= nil and type(row.title) == "string" and row.failed ~= true then
            local why = row.complete == true and Q.TurnInHold(row, places) or nil
            if why then
                -- F-028: a turn-in that may not be ready is a line, not a stop.
                local line = Q.HeldLine(why)
                left[#left + 1] = { quest = row.id, label = row.title, detail = line, why = line }
            elseif row.complete == true then
                local spot = spotOf(places, row.id, nil)
                local detail = Q.TurnInLine(type(spot) == "table" and spot.name or nil)
                if type(frees) == "function" then
                    local okF, line = pcall(frees, row.id)
                    if okF and type(line) == "string" and line ~= "" then
                        if type(detail) == "string" then detail = detail .. " " .. line else detail = line end
                    end
                end
                add(row, nil, detail)
            else
                for i, o in ipairs(type(row.objectives) == "table" and row.objectives or {}) do
                    if type(o) == "table" and o.done ~= true then
                        add(row, i, type(o.text) == "string" and o.text or nil, T.Need(o.text, o.done))
                    end
                end
            end
        end
    end
    return stops, left, others
end

-- Parity row A1-28 (lead section 794): the steps the player hid from the
-- arrow's menu stay off the route. The list is kept by Nav/HiddenSteps.lua;
-- while that file is not loaded, or it fails, every step stays, so a fault
-- there never empties the route.
function T.Unhidden(stops, store)
    local HS = N.HiddenSteps
    if type(HS) ~= "table" or type(HS.Filter) ~= "function" or store == nil then return stops end
    local ok, kept = pcall(HS.Filter, stops, store)
    if ok and type(kept) == "table" then return kept end
    return stops
end

-- S34 (lead dispatch section 395 item 2): a leg's seconds. A leg is in
-- yards at a run (N.Legs.RUN yards a second): the straight line, or the
-- player's own timed trip (flight or boat wait included) turned into such
-- yards by N.Legs.YardsOf, so ordering by yards is ordering by seconds.
function T.Seconds(yards)
    if not finite(yards) or yards < 0 then return nil end
    local L = N.Legs
    local speed = type(L) == "table" and finite(L.RUN) and L.RUN > 0 and L.RUN or 7
    return yards / speed
end

-- The words for a leg's seconds, or nil when they are not known.
function T.TimeWords(secs)
    if not finite(secs) or secs < 0 then return nil end
    if secs < T.UNDER_SECS then return T.UNDER_MINUTE end
    local m = math.max(1, math.floor(secs / 60 + 0.5))
    if m == 1 then return T.ONE_MINUTE end
    return T.MINUTES:format(m)
end

local function townName(v) return type(v) == "string" and v ~= "" and #v <= 40 and not v:find("[%c|%%]") end

-- Free slots in plain bags (family 0, as Flow counts them), or nil when
-- the bags were not read.
function T.FreeSlots(bags)
    if type(bags) ~= "table" then return nil end
    local free, any = 0, false
    for _, b in ipairs(bags) do
        if type(b) == "table" and finite(b.free) and (b.family == nil or b.family == 0) then
            free, any = free + b.free, true
        end
    end
    return any and free or nil
end

-- Pure: the town stops, in the shape T.Plan takes as extras.
--   o = { map, free (free slots or nil), vendor = { name, map, x, y },
--         inn = { name, map, x, y } (H.Home's best inn, or nil),
--         repair = RepairStep's step { label, place } (or nil),
--         riding = RidingStep's step { label, name, place } (or nil),
--         weaponMaster = WeaponMasterStep's step { label, name, skill,
--                        place } (or nil; A2-07),
--         profTrainer = { label, prof, place } or { label, prof,
--                       elsewhere } (N.ProfStepFrom's step and its
--                       profession, or nil; A2-09) }
-- -> stops, aside: aside are { label, why } lines for a stop whose place is
-- not known on this map (the riding trainer or weapon master not seen here).
-- A place not on this map gives no stop: nothing is guessed.
function T.Town(o)
    o = type(o) == "table" and o or {}
    local out = {}
    local function here(p)
        return type(p) == "table" and p.map == o.map and finite(p.x) and finite(p.y)
    end
    local v = o.vendor
    if finite(o.free) and o.free <= T.SELL_NEAR and here(v) then
        local full = o.free <= T.SELL_FULL
        local label
        if townName(v.name) then
            label = (full and T.SELL_FULL_LABEL or T.SELL_LABEL):format(v.name)
        else
            label = full and T.SELL_FULL_PLAIN or T.SELL_PLAIN
        end
        out[#out + 1] = { kind = "sell", label = label, detail = T.SELL_DETAIL, must = full or nil,
                          place = { map = v.map, x = v.x, y = v.y } }
    end
    local r = o.repair
    if type(r) == "table" and here(r.place) then
        out[#out + 1] = { kind = "repair", label = townName(r.label) and r.label or "Repair", detail = T.REPAIR_DETAIL,
                          must = true, place = { map = r.place.map, x = r.place.x, y = r.place.y } }
    end
    local aside = {}
    local rd = o.riding
    if type(rd) == "table" then
        local label = townName(rd.label) and rd.label or "Riding trainer"
        if here(rd.place) then
            out[#out + 1] = { kind = "riding", label = label, detail = T.RIDING_DETAIL, must = true,
                              place = { map = rd.place.map, x = rd.place.x, y = rd.place.y } }
        elseif townName(rd.name) then
            aside[#aside + 1] = { label = label, why = T.RIDING_OTHER:format(rd.name) }
        else
            aside[#aside + 1] = { label = label, why = T.RIDING_UNSEEN }
        end
    end
    -- A2-08 (a): the mount vendor, after riding.
    local mt = o.mount
    if type(mt) == "table" and mt.kind == "mount" then
        local label = "Mount vendor"
        if townName(mt.label) then label = mt.label end
        if here(mt.place) then
            out[#out + 1] = { kind = "mount", label = label, detail = T.MOUNT_DETAIL, must = true,
                              place = { map = mt.place.map, x = mt.place.x, y = mt.place.y } }
        elseif townName(mt.name) then
            aside[#aside + 1] = { label = label, why = T.RIDING_OTHER:format(mt.name) }
        end
    end
    local wm = o.weaponMaster
    if type(wm) == "table" then
        local label = "Weapon master"
        if townName(wm.label) then label = wm.label end
        if here(wm.place) then
            local detail = T.WEAPON_DETAIL_PLAIN
            local unvisited = nil
            if wm.unvisited == true then
                unvisited = true
                detail = T.WEAPON_UNVISITED
                if type(wm.detail) == "string" and wm.detail ~= "" and not wm.detail:find("[%c|]") then
                    detail = wm.detail
                end
            elseif townName(wm.skill) then
                detail = T.WEAPON_DETAIL:format(wm.skill)
            end
            out[#out + 1] = { kind = "weaponMaster", label = label, detail = detail, must = true,
                              unvisited = unvisited,
                              place = { map = wm.place.map, x = wm.place.x, y = wm.place.y } }
        elseif townName(wm.name) then
            aside[#aside + 1] = { label = label, why = T.WEAPON_OTHER:format(wm.name) }
        else
            aside[#aside + 1] = { label = label, why = T.WEAPON_UNSEEN }
        end
    end
    local pt = o.profTrainer
    if type(pt) == "table" then
        -- Twin's CHANGES (lead section 1007): the label is built here from
        -- the profession, not the step's own (which on another map ends in
        -- its " - other map" mark, said again by T.PROF_OTHER).
        local label = "Profession trainer"
        if townName(pt.prof) and townName(pt.prof .. " trainer") then
            label = pt.prof .. " trainer"
        elseif townName(pt.label) and pt.elsewhere == nil then
            label = pt.label
        end
        if here(pt.place) then
            local detail = T.PROF_DETAIL_PLAIN
            local cost = nil
            if finite(pt.cost) and pt.cost >= 0 and math.floor(pt.cost) == pt.cost then cost = pt.cost end
            local price = nil
            if cost and cost > 0 and ns.Prices and type(ns.Prices.Coin) == "function" then
                price = ns.Prices.Coin(cost)
            end
            if townName(pt.prof) and price then
                detail = T.PROF_DETAIL_COST:format(pt.prof, price)
            elseif townName(pt.prof) then
                detail = T.PROF_DETAIL:format(pt.prof)
            elseif price then
                detail = T.PROF_DETAIL_PLAIN_COST:format(price)
            end
            out[#out + 1] = { kind = "profTrainer", label = label, detail = detail, must = true, cost = cost,
                              place = { map = pt.place.map, x = pt.place.x, y = pt.place.y } }
        elseif type(pt.elsewhere) == "table" or type(pt.place) == "table" then
            aside[#aside + 1] = { label = label, why = T.PROF_OTHER }
        end
    end
    -- E-21: the bank put-away step (Items/BankPutAway.lua), an errand at
    -- a banker on this map. Not a must: Flow's navGoal was optional
    -- (weight 1), so the planner keeps it only when it is on the way
    -- (RoutePlan's TN-2 rule for extras that are not musts).
    local bk = o.bank
    if type(bk) == "table" and here(bk.place) then
        local label = "Bank"
        if townName(bk.label) then label = bk.label end
        local detail
        if type(bk.text) == "string" and bk.text ~= label then detail = bk.text end
        out[#out + 1] = { kind = "bank", label = label, detail = detail,
                          place = { map = bk.place.map, x = bk.place.x, y = bk.place.y } }
    end
    local inn = o.inn
    if here(inn) then
        out[#out + 1] = { kind = "hearth", label = townName(inn.name) and T.HEARTH_LABEL:format(inn.name) or T.HEARTH_PLAIN,
                          detail = T.HEARTH_DETAIL, must = true, place = { map = inn.map, x = inn.x, y = inn.y } }
    end
    return out, aside
end

-- FLOW-PARITY A1-25: the route modes, a port of legacy Flow's N:Mode and
-- N.ModeKinds (Modules/Nav/Nav.lua:1415-1446). "quests": your log only;
-- "optimal" (the default): pick-ups and town stops too, the hub tour
-- first; "complete": everything, pick-ups far below your level too. Each
-- mode only sets the switches this route already has.
T.MODES = { "quests", "optimal", "complete" }
-- Lead section 713: a Settings row's place must start with settings. (Core/
-- Settings.lua); these are the rows' own places, read and written by the
-- route word, the rows, the route menu and the store watch alike.
T.MODE_PATH = "settings.nav.routeMode"   -- account
-- Lead section 651 (Muse's MUSE-TO-WHITE-ROUTE-MODES.md): the same choice
-- as a Settings row and in the route menu. The Settings kit shows a choice
-- by its saved value, so the saved value is the words the player reads;
-- T.ModeOf turns them (or the typed word) back into the mode.
T.MODE_KEY = "nav.routeMode"
T.MODE_LABELS = { quests = "My quests only", optimal = "Today's route", complete = "Everything" }
function T.ModeOf(v)
    for _, m in ipairs(T.MODES) do
        if v == m or v == T.MODE_LABELS[m] then return m end
    end
    return "optimal"
end
T.MODE_HOW = "Pick one with the route word: mode quests, mode optimal or mode complete."
T.MORE = "... and %d more stops."
T.MODE_SAID = {
    quests = "Route: the quests in your log only.",
    optimal = "Route: your quests, quests to pick up on the way and town stops.",
    complete = "Route: everything, quests far below your level and battleground quests too.",
}
-- battleground (row A1-25b): Everything offers battleground quests as if
-- their row were ticked, as legacy Flow's "complete" route did
-- (b657e6e5:Modules/Nav/Nav.lua:1350,1354, lowQuests and battlegrounds on
-- only for "complete"). Other routes leave it to the row.
function T.ModeFlags(mode)
    if mode == "quests" then return { pickups = false, town = false, low = false, hub = false, battleground = false } end
    if mode == "complete" then return { pickups = true, town = true, low = true, hub = true, battleground = true } end
    return { pickups = true, town = true, low = false, hub = true, battleground = false }
end

-- FLOW-PARITY A1-30: the hub tour first, a port of legacy Flow's
-- N.HubBusiness and N:PickupKeys (Nav.lua:3149-3197). Turn-ins and quests
-- to pick up within radius yards of the player come first, nearest first;
-- pick-ups only as many as the quest log has room for (free free slots,
-- plus one for each turn-in, which frees one; nil: room not known, every
-- close pick-up). Close town stops (T.TOWN_KINDS) count with the turn-ins.
-- Objectives and cast stops are never hub business; the rest keep their
-- planned order.
-- A tuning choice, not a game fact: legacy Flow's HUB_RADIUS (Nav.lua:3125),
-- how close counts as "this hub's business".
T.HUB_YARDS = 250
local function yardsTo(s, here, size)
    if s.cast or type(s.place) ~= "table" or not finite(s.place.x) or not finite(s.place.y) then return nil end
    local dx, dy = (s.place.x - here.x) * size.w, (s.place.y - here.y) * size.h
    return math.sqrt(dx * dx + dy * dy)
end

function T.HubFirst(stops, here, size, radius, free)
    local out = {}
    for i, s in ipairs(type(stops) == "table" and stops or {}) do out[i] = s end
    if type(here) ~= "table" or not finite(here.x) or not finite(here.y) or type(size) ~= "table"
        or not finite(size.w) or not finite(size.h) then
        return out
    end
    radius = finite(radius) and radius or T.HUB_YARDS
    local turnins, pickups = {}, {}
    for i, s in ipairs(out) do
        local d = yardsTo(s, here, size)
        if d and d <= radius then
            -- Town stops (sell, repair, riding, hearth) are the hub's business
            -- too, as in Flow, so a near vendor is not put behind a turn-in
            -- (lead section 655; Tests/E2E/TripRouteTownDone.lua).
            if s.turnIn == true or T.TOWN_KINDS[s.kind] then turnins[#turnins + 1] = { i = i, d = d }
            elseif s.kind == "pickup" then pickups[#pickups + 1] = { i = i, d = d } end
        end
    end
    local function near(a, b) return a.d < b.d end
    table.sort(pickups, near)
    local hub = {}
    for _, e in ipairs(turnins) do hub[#hub + 1] = e end
    local room = #pickups
    if finite(free) then room = math.max(0, math.min(room, free + #turnins)) end
    for j = 1, room do hub[#hub + 1] = pickups[j] end
    if #hub == 0 then return out end
    table.sort(hub, near)
    local taken, ordered = {}, {}
    for _, e in ipairs(hub) do
        taken[e.i] = true
        ordered[#ordered + 1] = out[e.i]
    end
    for i, s in ipairs(out) do
        if not taken[i] then ordered[#ordered + 1] = s end
    end
    return ordered
end

-- FLOW-PARITY A1-26: the kinds of stop the route takes (Flow's
-- "/flow nav include"; Nav/RouteKinds.lua over the account's saved kinds,
-- where Import/FromFlow.lua puts Flow's nav.kinds). T.Plan leaves out the
-- stops of a kind the player turned off; a stop no kind claims stays.
T.KINDS_PATH = "settings.nav.kinds"      -- account
T.KINDS_SAID = "Route takes: %s."
T.KINDS_HOW = "Change it with the route word: include quests on|off, include newquests on|off,"
    .. " include lowquests on|off, include training on|off, include professions on|off,"
    .. " include town on|off, include all or include none."
T.KINDS_BAD = "No kind called %s: quests, newquests, lowquests, training, professions or town."
T.KIND_WORDS = { quests = "quests", newquests = "newQuests", lowquests = "lowQuests",
                 training = "training", professions = "professions", town = "town" }
-- A2-05: low-level quests are one switch, the setting nav.lowQuests
-- (Nav/LowQuests.lua): the include word writes it, and the route reads
-- pick-ups that far below only while it is on (RoutePickups), so T.Plan
-- keeps the low ones it is given (the read already decided).

-- The saved kinds (account), or nil when none or no store.
function T.Kinds(store)
    if type(store) ~= "table" or type(store.get) ~= "function" then return nil end
    local ok, v = pcall(store.get, store, "account", T.KINDS_PATH)
    if ok and type(v) == "table" then return v end
    return nil
end

-- The route word's include part: kinds -> the new kinds (nil: unchanged)
-- and the line to say. word: a kind, all or none; onOff: on or off.
-- lowOn (A2-05): the setting nav.lowQuests now; when given, the lowQuests
-- kind is read as it, so the line never says an old on/off.
-- A2-05 (Twin item 5; lead section 986): write the low-level setting, only
-- when it changes (was: its value now). true when written or when there is
-- nothing to write, false when the write could not be made.
T.LOW_NOT_SAVED = "Low-level quests could not be saved; the setting is unchanged."
function T.SaveLow(settings, on, was)
    if type(on) ~= "boolean" or on == was then return true end
    local LQ = N.LowQuests
    if type(settings) ~= "table" or type(settings.set) ~= "function" or type(LQ) ~= "table" then return false end
    local ok, done = pcall(settings.set, settings, LQ.SETTING, on)
    return ok and done ~= false
end

function T.Include(kinds, word, onOff, lowOn)
    local RK = N.RouteKinds
    if type(RK) ~= "table" then return nil, T.KINDS_HOW end
    if type(lowOn) == "boolean" then
        local copy = {}
        if type(kinds) == "table" then
            for k2, v in pairs(kinds) do copy[k2] = v end
        end
        copy.lowQuests = lowOn
        kinds = copy
    end
    word = tostring(word or ""):lower()
    if word == "" then
        return nil, T.KINDS_SAID:format(RK.Summary(kinds)) .. " " .. T.KINDS_HOW
    end
    local now
    if word == "all" or word == "none" then
        now = RK.Set(kinds, word, true)
    else
        local key = T.KIND_WORDS[word]
        if key == nil then return nil, T.KINDS_BAD:format(word) end
        onOff = tostring(onOff or ""):lower()
        if onOff ~= "on" and onOff ~= "off" then return nil, T.KINDS_HOW end
        now = RK.Set(kinds, key, onOff == "on")
    end
    if type(now) ~= "table" then return nil, T.KINDS_HOW end
    return now, T.KINDS_SAID:format(RK.Summary(now))
end

-- The stops (and pick-ups) of a kind the saved kinds leave out are gone.
-- A pick-up with no kind is one to pick up, as T.Plan makes it.
local function ofKinds(stops, kinds, pickup)
    local RK = N.RouteKinds
    if type(RK) ~= "table" or type(RK.KindOf) ~= "function" then return stops end
    local out = {}
    for _, s in ipairs(stops) do
        local probe = s
        if pickup and type(s) == "table" and s.kind == nil then probe = { kind = "pickup", quest = s.quest } end
        local key = RK.KindOf(probe)
        if key == nil or RK.Includes(kinds, key) then out[#out + 1] = s end
    end
    return out
end

-- FLOW-PARITY A1-29: sort by XP. The XP is the player's own Questie's
-- (QuestXP:GetQuestLogRewardXP(questId), Questie 12.12.0
-- Database/QuestXP/QuestieXP.lua:93, read through client.questieModule;
-- no XP data ships here). 0, nil or a read that raises is not known.
T.SORT_PATH = "settings.nav.routeSort"   -- account
T.SORT_SAID = {
    xp = "Route: each quest's XP (from the game or Questie) weighed against the walk; with about the same walk, the one worth more comes first.",
    distance = "Route: shortest walk first.",
}
T.SORT_HOW = "Pick one with the route word: sort xp or sort distance."
T.SORT_NO_XP = "No XP is known for these quests (from the game or Questie), so the route stays shortest first."
T.SORT_KEY = "nav.routeSort"
T.SORTS = { "distance", "xp" }
T.SORT_LABELS = { distance = "Shortest first", xp = "Most XP first" }
-- A2-05: Flow's lowQuests tip: while low-level quests are on the route goes
-- by the shortest path, since XP would always leave them for last.
T.SORT_LOW = "Low-level quests are on, so the route stays shortest first."
function T.SortBy(sort, lowOn)
    if lowOn == true then return "distance" end
    return sort
end

function T.SortOf(v)
    if v == "xp" or v == T.SORT_LABELS.xp then return "xp" end
    return "distance"
end

-- FLOW-PARITY A2-16: a quest's XP from the game's own reward read first
-- (client.questRewardXp(id): GetQuestLogRewardXP, as legacy Flow's
-- XpValue.lua:34-38 reads it; a CLIENT NEED, used when the client has it),
-- then the player's Questie (T.XpOf). 0, nil or a read that raises is not
-- known. Flow's estimate by quest level (XpValue.lua:20-32) is not used:
-- a number not read from the game or Questie is never said (section 611).
T.XP_PART = "%d XP"
function T.XpFrom(game, questie)
    return function(id)
        if id == nil then return nil end
        if type(game) == "function" then
            local ok, xp = pcall(game, id)
            if ok and finite(xp) and xp > 0 then return xp end
        end
        if type(questie) == "function" then
            local ok, xp = pcall(questie, id)
            if ok and finite(xp) and xp > 0 then return xp end
        end
        return nil
    end
end

function T.XpOf(mod)
    return function(id)
        if type(mod) ~= "table" or type(mod.GetQuestLogRewardXP) ~= "function" or id == nil then return nil end
        local ok, xp = pcall(mod.GetQuestLogRewardXP, mod, id)
        if ok and finite(xp) and xp > 0 then return xp end
        return nil
    end
end

-- FLOW-PARITY A2-15: near steps first, the rule of legacy Flow's
-- Modules/Nav/NearFirst.lua on ref origin/buff-fishing-prof-path (it is not
-- on origin/HEAD d78839f7; F.Multiplier, :46-52): a stop up to NEAR_YARDS
-- away counts as it is; beyond, it counts NEAR_SPAN yards for one more
-- time, at most NEAR_MAX times. Flow's tuning, not a game fact. As in Flow
-- (F.Applies, :36-43) it reweighs the XP order only: shortest first already
-- goes by travel alone. Flow's extra weight for item-drop steps is left
-- out: a stop here does not know whether its objective is a drop.
T.NEAR_YARDS, T.NEAR_SPAN, T.NEAR_MAX = 300, 700, 3
function T.NearMul(d)
    if not finite(d) or d <= T.NEAR_YARDS then return 1 end
    return math.min(T.NEAR_MAX, 1 + (d - T.NEAR_YARDS) / T.NEAR_SPAN)
end

-- A2-15 + A2-16 (lead section 969): the XP order and near first are the
-- planner's (Nav/RoutePlan.lua weights), not a re-sort after it
-- (ZFLOW-TARGET.md:118). A stop's weight, 1 or more (heavier = later):
--   XP, our rule from real XP only (the game's reward, then Questie): the
--     most XP of the route's quests over the quest's XP, at most XP_MAX_W.
--     A stop whose XP is not known, or no quest, weighs 1 for XP.
--   near first (setting NEAR_SETTING, on by default, as Flow's
--     /flow nearfirst): times T.NearMul of its yards from you, when your
--     place and the map's size are known.
-- Flow's extra weight for item-drop steps (NearFirst.lua :13-15) is left
-- out: a stop here does not carry whether its objective is a drop.
--   T.Weights(stops, xpOf[, here, size, nearOn]) -> { w, ... } by stop
T.XP_MAX_W = 3
T.NEAR_SETTING = "nav.nearFirst"
function T.Weights(stops, xpOf, here, size, nearOn)
    local out, xs, most = {}, {}, nil
    if type(stops) ~= "table" then return out end
    for i, st in ipairs(stops) do
        local xp = nil
        if type(xpOf) == "function" and type(st) == "table" and st.quest ~= nil then
            local ok, v = pcall(xpOf, st.quest)
            if ok and finite(v) and v > 0 then xp = v end
        end
        xs[i] = xp
        if xp and (most == nil or xp > most) then most = xp end
    end
    -- A2-15 CHANGES-1: no XP known for any stop: no weights at all, the
    -- shortest walk (what T.SORT_NO_XP says), near first on or off.
    if most == nil then
        for i = 1, #stops do out[i] = 1 end
        return out
    end
    local measure = nearOn == true and type(here) == "table" and finite(here.x) and finite(here.y)
        and type(size) == "table" and finite(size.w) and finite(size.h)
    for i, st in ipairs(stops) do
        local wt = 1
        if xs[i] and most then wt = math.min(T.XP_MAX_W, most / xs[i]) end
        if measure and type(st) == "table" then wt = wt * T.NearMul(yardsTo(st, here, size)) end
        out[i] = wt
    end
    return out
end

-- FLOW-PARITY A1-29: how many steps show. The first n of the route (nil:
-- all) and how many more there are.
-- Fault 9, second slice: upstream's Steps choices 1 and 3 join the ones
-- as made, and "Area" (only the steps around you, Nav/TrackerList.lua's
-- TL.AreaView) closes the list, as upstream's does.
T.SHOWN_PATH = "settings.nav.routeShown" -- account
T.SHOWN_KEY = "nav.routeShown"
T.SHOWN_ALL = "All"
T.SHOWN_AREA = "Area"
T.SHOWN_CHOICES = { "1", "3", "5", "10", "15", "20", T.SHOWN_ALL, T.SHOWN_AREA }
function T.Shown(route, n)
    if type(route) ~= "table" or type(route.stops) ~= "table" then return nil end
    local out = {}
    for key, v in pairs(route) do out[key] = v end
    out.stops = {}
    local total = #route.stops
    local upto = total
    if finite(n) and n >= 1 then upto = math.min(total, math.floor(n)) end
    for i = 1, upto do out.stops[i] = route.stops[i] end
    out.more = total - upto
    return out
end

-- Fault 9, second slice: "Finish the area you're in first"
-- (nav.areaFirst; upstream Modules/Nav/Nav.lua's setting and
-- Modules/Nav/Planner.lua's area rule, its constants kept: AREA 300,
-- AREA_PICKUP 600, AREA_SAVE 400, AREA_SAVE_FRAC 0.25). Off unless
-- ticked: the route follows the shortest whole trip.
T.AREA_KEY = "nav.areaFirst"
T.AREA_PATH = "settings.nav.areaFirst" -- account
T.AREA_YARDS = 300
T.AREA_PICKUP_YARDS = 600
T.AREA_SAVE = 400
T.AREA_SAVE_FRAC = 0.25

-- The saved choice, from the store T.Plan is handed (as T.Kinds reads).
function T.AreaOn(store)
    if type(store) ~= "table" or type(store.get) ~= "function" then return false end
    local ok, v = pcall(store.get, store, "account", T.AREA_PATH)
    if ok then return v == true end
    return false
end

-- Fault 9, third slice: group visits (nav.groupVisits; upstream
-- Modules/Nav/Planner.lua's group visits, 0.35.329, its constants
-- kept: GROUP_YARDS 60, PER_GROUP 4, MAX_VISITS 3, MAX_EXTRA 8,
-- GROUP_SPOTS 60). On unless the player turns it off.
T.GROUP_KEY = "nav.groupVisits"
T.GROUP_PATH = "settings.nav.groupVisits" -- account
T.GROUP_YARDS = 60     -- spots this close to a group's middle are one group
T.GROUP_PER = 4        -- what one group is taken to yield
T.GROUP_MAX_VISITS = 3 -- visits planned for one step
T.GROUP_MAX_EXTRA = 8  -- extra visits in one plan (the order's size is what costs time)
T.GROUP_SPOTS = 60     -- a step's nearest spots looked at

-- The saved choice, from the store T.Plan is handed. On unless the
-- player turned it off, as in Flow (P.GroupsOn).
function T.GroupsOn(store)
    if type(store) ~= "table" or type(store.get) ~= "function" then return true end
    local ok, v = pcall(store.get, store, "account", T.GROUP_PATH)
    if ok and v == false then return false end
    return true
end

-- Is the stop in the area around here? here { map, x, y }; w, h the
-- map's size in yards. The stop's place first, then its area points (a
-- stop's place is its nearest point, but a turn-in's is its receiver).
-- A pick-up counts from further out (upstream's AREA_PICKUP).
function T.AreaNear(stop, here, w, h)
    if type(stop) ~= "table" or type(here) ~= "table" or here.map == nil then return false end
    if not (finite(here.x) and finite(here.y) and finite(w) and finite(h)) then return false end
    local r = T.AREA_YARDS
    if stop.kind == "pickup" then r = T.AREA_PICKUP_YARDS end
    local function near(p)
        if type(p) ~= "table" or p.map ~= here.map then return false end
        if not (finite(p.x) and finite(p.y)) then return false end
        local dx, dy = (p.x - here.x) * w, (p.y - here.y) * h
        return dx * dx + dy * dy <= r * r
    end
    if near(stop.place) then return true end
    if type(stop.area) == "table" then
        for _, p in ipairs(stop.area) do
            if near(p) then return true end
        end
    end
    return false
end

-- The after web for N.RoutePlan: every place outside the area comes
-- after every place in it. near: { [place index] = true }; n places in
-- all. nil when the web would say nothing (none in, or none out).
function T.AreaAfter(near, n)
    if type(near) ~= "table" or not finite(n) or n < 2 then return nil end
    local inside, outside = {}, 0
    for i = 1, n do
        if near[i] == true then
            inside[#inside + 1] = i
        else
            outside = outside + 1
        end
    end
    if #inside == 0 or outside == 0 then return nil end
    local after = {}
    for i = 1, n do
        if near[i] ~= true then
            local list = {}
            for j, m in ipairs(inside) do list[j] = m end
            after[i] = list
        end
    end
    return after
end

-- Upstream P.AreaKeepsFree: the free trip (one that leaves the area
-- early) is kept only when it saves a lot — at least AREA_SAVE yards,
-- or AREA_SAVE_FRAC of the kept trip, whichever is more.
function T.AreaKeepsFree(free, kept)
    if not (finite(free) and finite(kept)) then return false end
    return free < kept - math.max(T.AREA_SAVE, T.AREA_SAVE_FRAC * kept)
end

-- Pure: a step's spots into groups, in the order given (nearest first,
-- as T.Stops leaves them: so the groups come out nearest first too). A
-- spot joins the first group whose middle is within T.GROUP_YARDS; the
-- middle moves as spots join (upstream P.Groups). points: { { map, x,
-- y } } on one map; w, h: its size in yards.
--   -> { { x, y, points = { pt } } }   (x, y: the group's middle, in
-- shares; the points are the ones given, not copies)
function T.Groups(points, w, h)
    local out = {}
    if type(points) ~= "table" then return out end
    for _, pt in ipairs(points) do
        if type(pt) == "table" and finite(pt.x) and finite(pt.y) then
            local home
            for _, g in ipairs(out) do
                local dx, dy = (pt.x - g.x) * w, (pt.y - g.y) * h
                if dx * dx + dy * dy <= T.GROUP_YARDS * T.GROUP_YARDS then
                    home = g
                    break
                end
            end
            if not home then
                home = { x = pt.x, y = pt.y, points = {} }
                out[#out + 1] = home
            end
            local n = #home.points
            home.x = (home.x * n + pt.x) / (n + 1)
            home.y = (home.y * n + pt.y) / (n + 1)
            home.points[n + 1] = pt
        end
    end
    return out
end

-- Pure: how many visits a step gets (upstream P.VisitsFor). toGet: how
-- many are still to get (nil: not known, counted as two visits' worth);
-- groups: how many groups its spots lie in.
function T.VisitsFor(toGet, groups)
    if (groups or 0) < 2 then return 1 end
    local want = 2
    if toGet then want = math.ceil(toGet / T.GROUP_PER) end
    return math.max(1, math.min(want, T.GROUP_MAX_VISITS, groups))
end

-- Pure: the stops with each quest step whose spots lie in several
-- groups split into one stop a group (its visits). The first visit
-- stands where the step stood in the list, the rest follow it; the
-- planner orders them like any stops. budget: how many extra stops
-- the plan may gain. A visit stop is a copy of the step's stop with its
-- place at the group's nearest spot (the spots are nearest first, as
-- T.Stops leaves them), its area the group's spots, and visit = which
-- visit it is; the step's spots are spent. The stops handed in are not
-- changed.
function T.ExpandVisits(stops, here, budget)
    local out = {}
    if type(stops) ~= "table" then return out end
    if type(here) ~= "table" then here = {} end
    local w, h = scale(here)
    local left = 0
    if finite(budget) and budget > 0 then left = math.floor(budget) end
    for _, s in ipairs(stops) do
        local groups
        if left > 0 and type(s) == "table" and s.kind == nil and s.turnIn ~= true and s.quest ~= nil
            and type(s.spots) == "table" and #s.spots > 1 then
            groups = T.Groups(s.spots, w, h)
        end
        local visits = 1
        if groups then visits = math.min(T.VisitsFor(s.toGet, #groups), 1 + left) end
        if groups and visits >= 2 then
            for j = 1, visits do
                local g = groups[j]
                local first = g.points[1]
                local v = {}
                for key, val in pairs(s) do v[key] = val end
                v.place = { map = first.map, x = first.x, y = first.y }
                local area = { { map = first.map, x = first.x, y = first.y } }
                for _, p in ipairs(g.points) do
                    if #area >= T.AREA_MAX then break end
                    if p ~= first then area[#area + 1] = { map = p.map, x = p.x, y = p.y } end
                end
                v.area = area
                v.visit = j
                v.spots = nil
                out[#out + 1] = v
            end
            left = left - (visits - 1)
        else
            out[#out + 1] = s
        end
    end
    return out
end

-- The after web for N.RoutePlan from the visits: a quest's turn-in
-- stop comes after every visit stop of that quest (upstream: what
-- depends on a step comes after its last visit). stops: the plan's
-- stops; same: { [place index] = stop index }; n: how many places.
-- nil when no turn-in shares the plan with its quest's visits.
function T.VisitAfter(stops, same, n)
    if type(stops) ~= "table" or type(same) ~= "table" or not finite(n) then return nil end
    local after
    for i = 1, n do
        local s = stops[same[i]]
        if type(s) == "table" and s.turnIn == true and s.quest ~= nil then
            local deps
            for j = 1, n do
                local v = stops[same[j]]
                if type(v) == "table" and v.visit ~= nil and v.turnIn ~= true and v.quest == s.quest then
                    if not deps then deps = {} end
                    deps[#deps + 1] = j
                end
            end
            if deps then
                if not after then after = {} end
                after[i] = deps
            end
        end
    end
    return after
end

-- Two after webs as one: every entry of both, a place's lists joined.
local function afterUnion(a, b)
    if not a then return b end
    if not b then return a end
    local out = {}
    for i, list in pairs(a) do
        local joined = {}
        for _, j in ipairs(list) do joined[#joined + 1] = j end
        out[i] = joined
    end
    for i, list in pairs(b) do
        local joined = out[i]
        if not joined then
            joined = {}
            out[i] = joined
        end
        local have = {}
        for _, j in ipairs(joined) do have[j] = true end
        for _, j in ipairs(list) do
            if not have[j] then joined[#joined + 1] = j end
        end
    end
    return out
end

-- B-42 (lead section 843.2): the party route's filter, as Flow's
-- PartyHelp.lua H.Keep (:381-399) on the route: a function of the steps,
-- or nil when there is no party route. A filter that errors, or gives back
-- no list, keeps every step.
function T.PartyKeep(k)
    if type(k) ~= "table" or type(k.use) ~= "function" then return nil end
    local pr = k.use("partyRoute")
    if type(pr) ~= "table" or type(pr.Filter) ~= "function" then return nil end
    return function(steps)
        local ok, kept = pcall(pr.Filter, steps)
        if ok and type(kept) == "table" then return kept end
        return steps
    end
end

-- A2-17 (lead section 967): copies of the waiting pick-ups (RoutePickups
-- Read's third answer) as held steps for the View: each needs a quest, a
-- held reason and a place (the View's readers use place.map); anything
-- else is left out.
function T.WaitingStops(list)
    local out = {}
    if type(list) ~= "table" then return out end
    for _, w in ipairs(list) do
        if type(w) == "table" and w.quest ~= nil and type(w.held) == "string" and w.held ~= ""
            and type(w.place) == "table" then
            out[#out + 1] = { quest = w.quest, kind = "pickup", label = w.label, held = w.held,
                              place = { map = w.place.map, x = w.place.x, y = w.place.y } }
        end
    end
    return out
end

-- C-10 slice 2 (lead section 1025): the quest bags module's frees line
-- reader (Items/QuestBags.lua FreesFor), or nil when it is not there.
function T.FreesOf(k)
    if type(k) ~= "table" or type(k.use) ~= "function" then return nil end
    local okU, qb = pcall(k.use, "questBags")
    if not okU or type(qb) ~= "table" or type(qb.FreesFor) ~= "function" then return nil end
    return qb.FreesFor
end

-- DISPATCH 966 item 1 (Zen's option b): the custom route's quests
-- ({ [quest] = true }, Nav/Focus.lua Quests()) while one is on, else nil.
function T.FocusLines(k)
    if type(k) ~= "table" or type(k.use) ~= "function" then return nil end
    local f = k.use("focus")
    if type(f) ~= "table" or type(f.Active) ~= "function" or type(f.Quests) ~= "function" then return nil end
    local okA, on = pcall(f.Active)
    if not okA or on ~= true then return nil end
    local okQ, quests = pcall(f.Quests)
    if not okQ or type(quests) ~= "table" or next(quests) == nil then return nil end
    return quests
end

-- The stops on the custom route's lines, and the stops no quest claims
-- (town stops); any = a quest stop of the lines is among them.
local function onLines(stops, lines)
    local out, any = {}, false
    for _, s in ipairs(stops) do
        if type(s) == "table" and s.quest == nil then
            out[#out + 1] = s
        elseif type(s) == "table" and lines[s.quest] then
            out[#out + 1] = s
            any = true
        end
    end
    return out, any
end

-- A1-47 (DISPATCH 967): said when a planned route turns waiting, after
-- Flow's idle line (Modules/Nav/Focus.lua F.Filter) in our own words
-- (DISPATCH 982). Flow's "click the bar" is not said: there is no bar
-- yet.
T.FOCUS_WAITING = "Custom route: none of its quests can be done where you are, so the route shows your usual one"
    .. " for now."
T.FOCUS_CLEAR = " %s focus clear empties the list."

-- Pure: was = waiting before; route = the route just planned (nil: none);
-- its route.focusWaiting (route.waiting is A2-17's pick-ups, DISPATCH 969).
-- -> the line to say or nil, and waiting now.
function T.WaitingLine(was, route, slash)
    if type(route) ~= "table" then return nil, was end
    local now = route.focusWaiting == true
    if not now or was == true then return nil, now end
    local line = T.FOCUS_WAITING
    if type(slash) == "string" and slash ~= "" then line = line .. T.FOCUS_CLEAR:format(slash) end
    return line, now
end

-- lines: T.FocusLines; with lines, only their quests are planned (Flow
-- Modules/Nav/Focus.lua F.Filter): route.custom = true. None of them here:
-- the usual route, route.focusWaiting = true (Flow's F.idle; route.waiting is A2-17's).
-- A2-04: the class quests RoutePickups found in other zones, as entries
-- left off the route ({ quest, label, why }), the zone named by nameOf(map)
-- when it can. Anything without a quest is left out.
function T.ElsewhereLeft(list, nameOf)
    local out = {}
    if type(list) ~= "table" then return out end
    for _, e in ipairs(list) do
        if type(e) == "table" and e.quest ~= nil then
            local name = nil
            if type(nameOf) == "function" and e.map ~= nil then
                local ok, v = pcall(nameOf, e.map)
                if ok and type(v) == "string" and v ~= "" then name = v end
            end
            local why = T.ELSEWHERE_UNNAMED
            if name then why = T.ELSEWHERE:format(name) end
            out[#out + 1] = { quest = e.quest, label = e.label, why = why }
        end
    end
    return out
end

-- A2-15 + A2-16: weigh(stops, here, size) -> weights by stop (T.Weights),
-- or nil: the shortest walk.
-- A1-24 r1 (lead section 1115): maps = { cornersOf = fn(map) -> client
-- mapCorners } makes the steps on other maps of your continent stops after
-- this map's (Nav/RouteMaps.lua), nearest first by world yards; without
-- maps, or for a map with no corners, they stay lines as before.
-- A1-24 r2: maps.off = { [map] = true } leaves those zones' steps as lines
-- (this map's never); r3: maps.picked = the zone filter's picks ({ [map] =
-- true }; nil or empty: every zone), any other map is left out the same way; maps.first = entries as RM.Order takes them, class
-- quests whose giver is on another map (A2-04 (a)), placed before the other
-- maps' stops; maps.nameOf(map), maps.levelOf(quest) for r.zones = { { map,
-- name, steps, low, high, here | off } }, this map first, then by name.
-- Lazy's N2: a stop reached by a leg into another map has no time (secs nil,
-- noTime true): Nav/Travel.lua gives none for such a leg.
local function zoneOf(maps, map, key)
    if type(maps) ~= "table" or type(maps[key]) ~= "function" then return nil end
    local ok, v = pcall(maps[key], map)
    if ok then return v end
    return nil
end

local function zonesOf(maps, here, stops, entries, off)
    local byMap, order = {}, {}
    local function count(map, quest)
        if map == nil then return end
        local z = byMap[map]
        if z == nil then
            local name = zoneOf(maps, map, "nameOf")
            if type(name) ~= "string" or name == "" then name = "map " .. tostring(map) end
            z = { map = map, name = name, steps = 0 }
            if map == here.map then z.here = true elseif off[map] then z.off = true end
            byMap[map] = z
            order[#order + 1] = z
        end
        z.steps = z.steps + 1
        local lv = nil
        if quest ~= nil then lv = zoneOf(maps, quest, "levelOf") end
        if finite(lv) then
            if z.low == nil or lv < z.low then z.low = lv end
            if z.high == nil or lv > z.high then z.high = lv end
        end
    end
    for _, s in ipairs(stops) do
        if type(s) == "table" and type(s.place) == "table" and s.place.map == here.map then count(here.map, s.quest) end
    end
    for _, e in ipairs(entries) do
        local p = nil
        if type(e.choices) == "table" then p = e.choices[1] end
        if type(p) == "table" then count(p.map, e.stop.quest) end
    end
    table.sort(order, function(a, b)
        if a.here ~= b.here then return a.here == true end
        return a.name < b.name
    end)
    return order
end

-- The entries whose places are not all on zones left out, with those
-- places only; an entry with none left stays a line.
local function onZones(entries, off)
    local out = {}
    for _, e in ipairs(entries) do
        local kept = {}
        local choices = {}
        if type(e.choices) == "table" then choices = e.choices end
        for _, p in ipairs(choices) do
            if type(p) == "table" and not off[p.map] then kept[#kept + 1] = p end
        end
        if #kept > 0 then out[#out + 1] = { stop = e.stop, choices = kept, line = e.line } end
    end
    return out
end

-- A1-24 r4 (Lazy's CHANGES 1, lead section 1150): the zones of the log's
-- quests (logZones = { [zone] = { steps, quests = { id ... } } }, from
-- N.QuestZone before the zone filter's split) join r.zones, so a zone the
-- picks leave out is still listed (off when maps.picked does not hold it)
-- and can be named to turn it back on. Pure: zones is changed in place.
function T.LogZones(zones, logZones, maps, hereMap)
    if type(zones) ~= "table" or type(logZones) ~= "table" then return zones end
    local have = {}
    for _, z in ipairs(zones) do
        if type(z) == "table" and z.map ~= nil then have[z.map] = true end
    end
    local picked = nil
    if type(maps) == "table" and type(maps.picked) == "table" and next(maps.picked) ~= nil then picked = maps.picked end
    for map, e in pairs(logZones) do
        if not have[map] and map ~= hereMap and type(e) == "table" then
            local name = nil
            if type(maps) == "table" and type(maps.nameOf) == "function" then
                local okN, v = pcall(maps.nameOf, map)
                if okN then name = v end
            end
            if type(name) ~= "string" or name == "" then name = "map " .. tostring(map) end
            local z = { map = map, name = name, steps = e.steps or 0 }
            local quests = {}
            if type(e.quests) == "table" then quests = e.quests end
            for _, id in ipairs(quests) do
                local lv = nil
                if type(maps) == "table" and type(maps.levelOf) == "function" then
                    local okL, v = pcall(maps.levelOf, id)
                    if okL then lv = v end
                end
                if finite(lv) then
                    if z.low == nil or lv < z.low then z.low = lv end
                    if z.high == nil or lv > z.high then z.high = lv end
                end
            end
            if picked and picked[map] ~= true then z.off = true end
            zones[#zones + 1] = z
        end
    end
    table.sort(zones, function(a, b)
        if a.here ~= b.here then return a.here == true end
        return a.name < b.name
    end)
    return zones
end

-- A1-24 r3: one zone of r.zones as a listing line, for the zone filter's
-- word: "  <zone>: N steps, levels a-b" (", not picked" for a map the picks
-- leave out). Pure.
function T.ZoneLine(z)
    if type(z) ~= "table" or type(z.name) ~= "string" or not finite(z.steps) then return nil end
    local steps = T.STEPS:format(z.steps)
    if z.steps == 1 then steps = T.STEP_ONE end
    local parts = { steps }
    if finite(z.low) and finite(z.high) then
        if z.low == z.high then
            parts[#parts + 1] = T.LEVEL_ONE:format(z.low)
        else
            parts[#parts + 1] = T.LEVELS:format(z.low, z.high)
        end
    end
    if z.off then parts[#parts + 1] = T.ZONE_OUT end
    return "  " .. z.name .. ": " .. table.concat(parts, ", ")
end

function T.Plan(rows, places, here, legs, pickups, note, store, keep, lines, weigh, frees, maps)
    here = type(here) == "table" and here or {}
    if here.map == nil then return nil, T.WHY_NO_MAP end
    local stops, left, others = T.Stops(rows, places, here, frees)
    stops = T.Unhidden(stops, store)
    -- B-42: only the steps the party route keeps.
    if type(keep) == "function" then stops = keep(stops) end
    pickups = type(pickups) == "table" and pickups or {}
    -- A1-26: the kinds of stop the player left out stay off.
    local kinds = {}
    for k2, v in pairs(T.Kinds(store) or {}) do kinds[k2] = v end
    kinds.lowQuests = true
    stops = ofKinds(stops, kinds, false)
    pickups = ofKinds(pickups, kinds, true)
    -- The custom route: only its lines' quests, while any can be done here.
    local custom, focusWaiting = nil, nil
    if type(lines) == "table" and next(lines) ~= nil then
        local mine, anyStop = onLines(stops, lines)
        local minePick, anyPick = onLines(pickups, lines)
        if anyStop or anyPick then
            stops, pickups, custom = mine, minePick, true
        else
            focusWaiting = true
        end
    end
    -- A1-24 r1: the other maps' steps, through the same filters (hidden,
    -- the party route, the kinds left out); none on a custom route.
    local extra = {}
    if type(maps) == "table" and type(maps.cornersOf) == "function" and type(others) == "table" and #others > 0
        and not custom and not focusWaiting then
        local list = {}
        for _, e in ipairs(others) do list[#list + 1] = e.stop end
        list = T.Unhidden(list, store)
        if type(keep) == "function" then list = keep(list) end
        list = ofKinds(list, kinds, false)
        local alive = {}
        for _, s in ipairs(list) do alive[s] = true end
        for _, e in ipairs(others) do
            if alive[e.stop] then extra[#extra + 1] = e end
        end
    end
    -- A1-24 r2: class quests on other maps first (the same filters as the
    -- pick-ups), then the zones left out.
    local firsts = {}
    if type(maps) == "table" and type(maps.cornersOf) == "function" and type(maps.first) == "table"
        and not custom and not focusWaiting then
        local list = {}
        for _, e in ipairs(maps.first) do
            if type(e) == "table" and type(e.stop) == "table" then list[#list + 1] = e.stop end
        end
        list = T.Unhidden(list, store)
        if type(keep) == "function" then list = keep(list) end
        list = ofKinds(list, kinds, true)
        local alive = {}
        for _, s in ipairs(list) do alive[s] = true end
        for _, e in ipairs(maps.first) do
            if type(e) == "table" and alive[e.stop] then firsts[#firsts + 1] = e end
        end
    end
    local off = {}
    if type(maps) == "table" and type(maps.off) == "table" then
        for m, v in pairs(maps.off) do
            if v == true and m ~= here.map then off[m] = true end
        end
    end
    -- r3: a map not among the zone filter's picks is left out too.
    local picked = nil
    if type(maps) == "table" and type(maps.picked) == "table" and next(maps.picked) ~= nil then
        picked = maps.picked
    end
    if picked then
        local function mark(e)
            if type(e.choices) ~= "table" then return end
            for _, p in ipairs(e.choices) do
                if type(p) == "table" and p.map ~= nil and p.map ~= here.map and picked[p.map] ~= true then
                    off[p.map] = true
                end
            end
        end
        for _, e in ipairs(firsts) do mark(e) end
        for _, e in ipairs(extra) do mark(e) end
    end
    local zoneEntries = {}
    for _, e in ipairs(firsts) do zoneEntries[#zoneEntries + 1] = e end
    for _, e in ipairs(extra) do zoneEntries[#zoneEntries + 1] = e end
    local zones = zonesOf(maps, here, stops, zoneEntries, off)
    firsts = onZones(firsts, off)
    extra = onZones(extra, off)
    if #stops == 0 and #pickups == 0 and #extra == 0 and #firsts == 0 then return nil, T.WHY_NONE end
    local w, h, yards = scale(here)
    -- No more than the planner takes: the nearest ones, room kept for the pick-ups.
    local room = N.ROUTE_MAX - #pickups
    if #stops > room and finite(here.x) and finite(here.y) then
        local castYards = N.TRAVEL_SPELL_YARDS or 120
        local function far(s)
            if s.cast then return castYards * castYards end
            local dx, dy = (s.place.x - here.x) * w, (s.place.y - here.y) * h
            return dx * dx + dy * dy
        end
        table.sort(stops, function(a, b) return far(a) < far(b) end)
        for i = #stops, room + 1, -1 do stops[i] = nil end
    end
    local optional = {}
    for _, p in ipairs(pickups) do
        if type(p) == "table" and type(p.place) == "table" and #stops < N.ROUTE_MAX then
            stops[#stops + 1] = { kind = p.kind or "pickup", quest = p.quest, label = tostring(p.label),
                                  detail = p.detail, place = { map = p.place.map, x = p.place.x, y = p.place.y } }
            optional[#stops] = not p.must or nil
        end
    end
    -- Fault 9, third slice: group visits (nav.groupVisits): a quest step
    -- whose spots lie in several groups becomes a visit to each of its
    -- nearest groups, as many as the plan's budget of extra stops
    -- (T.GROUP_MAX_EXTRA, and never past the planner's own cap).
    if T.GroupsOn(store) then
        local budget = math.min(T.GROUP_MAX_EXTRA, N.ROUTE_MAX - #stops)
        if budget > 0 then stops = T.ExpandVisits(stops, here, budget) end
    end
    -- B-31: the cast stops are not planned on this map; they go in before
    -- the first leg longer than the cast (a leg not known is never short).
    local list, same, opt, cast = {}, {}, {}, {}
    local byStop = nil
    if type(weigh) == "function" then
        local okW, ws = pcall(weigh, stops, here, { w = w, h = h })
        if okW and type(ws) == "table" then byStop = ws end
    end
    local weights = {}
    for i, s in ipairs(stops) do
        if s.cast then
            cast[#cast + 1] = s
        else
            list[#list + 1] = s.place
            same[#list] = i
            if optional[i] then opt[#list] = true end
            if byStop then weights[#list] = byStop[i] end
        end
    end
    local route, why
    if #list > 0 then
        local planLegs = nil
        if yards then planLegs = legs end
        -- A turn-in that shares the plan with its quest's visits comes
        -- after the last visit (T.VisitAfter); no such pair, no web.
        local visitAfter = T.VisitAfter(stops, same, #list)
        route, why = N.RoutePlan(list, here.map, { w = w, h = h }, here, planLegs, visitAfter, opt, weights)
        if not route then return nil, tostring(why) end
        -- Fault 9, second slice: finish the area first (nav.areaFirst),
        -- when the player turned it on: plan again with every stop
        -- outside the area held after every stop in it, and keep that
        -- plan unless the free one saves a lot of walking
        -- (T.AreaKeepsFree, upstream's rule).
        if T.AreaOn(store) then
            local near = {}
            for i = 1, #list do
                if T.AreaNear(stops[same[i]], here, w, h) then near[i] = true end
            end
            local after = afterUnion(visitAfter, T.AreaAfter(near, #list))
            if after then
                local kept = N.RoutePlan(list, here.map, { w = w, h = h }, here, planLegs, after, opt, weights)
                if kept and not T.AreaKeepsFree(route.total, kept.total) then route = kept end
            end
        end
    else
        route = { stops = {}, left = {}, label = N.ROUTE_STRAIGHT }
    end
    local ordered = {}
    local castYards = N.TRAVEL_SPELL_YARDS or 120
    local castIn = #cast == 0
    for _, rs in ipairs(route.stops) do
        local s = stops[same[rs.index]]
        s.leg = yards and rs.leg or nil
        s.secs = s.leg and T.Seconds(s.leg) or nil
        if not castIn and not (finite(s.leg) and s.leg <= castYards) then
            for _, c in ipairs(cast) do ordered[#ordered + 1] = c end
            castIn = true
        end
        ordered[#ordered + 1] = s
    end
    if not castIn then
        for _, c in ipairs(cast) do ordered[#ordered + 1] = c end
    end
    for _, l in ipairs(type(route.left) == "table" and route.left or {}) do
        local s = type(l) == "table" and stops[same[l.index]] or nil
        if s and s.kind == "pickup" then
            left[#left + 1] = { quest = s.quest, label = s.label, why = N.RoutePickups.SKIPPED }
        end
    end
    -- A1-24 r1: then the other maps, from where this map's part ends; r2:
    -- the class quests first (A2-04 (a)).
    if #extra > 0 or #firsts > 0 then
        local from = { map = here.map, x = here.x, y = here.y }
        for i = #ordered, 1, -1 do
            local p = ordered[i].place
            if not ordered[i].cast and type(p) == "table" and p.map == here.map then
                from = p
                break
            end
        end
        local spare = N.ROUTE_MAX - #ordered
        local prevMap = from.map
        local done = {}
        -- Lazy's N2: a leg into another map has no time.
        local function placeAll(batch)
            for _, s in ipairs(batch) do
                if spare <= 0 then break end
                if type(s.place) == "table" and s.place.map ~= prevMap then
                    s.secs, s.noTime = nil, true
                else
                    s.secs = T.Seconds(s.leg)
                end
                if type(s.place) == "table" then
                    prevMap = s.place.map
                    from = s.place
                end
                ordered[#ordered + 1] = s
                done[s] = true
                spare = spare - 1
            end
        end
        if #firsts > 0 then
            local okF, placedFirst = pcall(N.RouteMaps.Order, firsts, from, maps.cornersOf)
            if okF and type(placedFirst) == "table" then placeAll(placedFirst) end
        end
        local okO, placed = pcall(N.RouteMaps.Order, extra, from, maps.cornersOf)
        if okO and type(placed) == "table" then
            placeAll(placed)
            local kept = {}
            local gone = {}
            for _, e in ipairs(extra) do
                if done[e.stop] then gone[e.line] = true end
            end
            for _, l in ipairs(left) do
                if not gone[l] then kept[#kept + 1] = l end
            end
            left = kept
        end
    end
    if #ordered == 0 then return nil, T.WHY_NONE end
    return { kind = "quests", stops = ordered, yards = yards, label = route.label, left = left, note = note,
             custom = custom, focusWaiting = focusWaiting, zones = zones }
end

-- Twin's plan, note 1 (lead sections 545 and 552): a town stop is done when
-- the thing is done, not when you stand at it.
T.TOWN_KINDS = { sell = true, hearth = true, repair = true, riding = true, weaponMaster = true, mount = true,
                 profTrainer = true, bank = true }

-- Pure: is this town stop done? true, false, or nil when it cannot be told.
--   now = { free   = free bag slots, or nil when the bags are not read,
--           repair = true while a repair is still due, false when not, nil unknown,
--           riding = the same for the riding trainer,
--           weaponMaster = the same for the weapon master (A2-07),
--           profTrainer = the same for the profession trainer (A2-09),
--           bank   = the same for the bank put-away step (E-21),
--           home   = { map, x, y }: where your home is, as saved when you
--                    set it (Nav/HearthSeen.lua), or nil when not known,
--           sizeOf = fn(map) -> { w, h } in yards, or nil }
-- sell: done with more room than T.SELL_NEAR. repair, riding, weaponMaster:
-- done when no longer due (for the weapon master: trained, or no weapon
-- shown wants it). hearth: done when your home stands at the stop's inn, within
-- N.HearthAdvice.SAME yards (the rule H.Home has for "home already"). The
-- game names a home by its place and an inn by its keeper, so the two
-- names are never compared (the Checks run on GitHub, 45518104985).
function T.TownDone(stop, now)
    if type(stop) ~= "table" or not T.TOWN_KINDS[stop.kind] then return nil end
    now = type(now) == "table" and now or {}
    if stop.kind == "sell" then
        if not finite(now.free) then return nil end
        return now.free > T.SELL_NEAR
    end
    if stop.kind == "repair" or stop.kind == "riding" or stop.kind == "weaponMaster"
        or stop.kind == "profTrainer" or stop.kind == "mount" or stop.kind == "bank" then
        local due = now[stop.kind]
        if due == true then return false end
        if due == false then return true end
        return nil
    end
    local home, p = now.home, stop.place
    if type(home) ~= "table" or home.map == nil or not finite(home.x) or not finite(home.y) then return nil end
    if type(p) ~= "table" or p.map == nil or not finite(p.x) or not finite(p.y) then return nil end
    if home.map ~= p.map then return false end
    local size
    if type(now.sizeOf) == "function" then
        local ok, v = pcall(now.sizeOf, p.map)
        if ok then size = v end
    end
    if type(size) ~= "table" or not finite(size.w) or not finite(size.h) or size.w <= 0 or size.h <= 0 then return nil end
    local dx, dy = (home.x - p.x) * size.w, (home.y - p.y) * size.h
    local same = N.HearthAdvice and N.HearthAdvice.SAME or 60
    return math.sqrt(dx * dx + dy * dy) <= same
end

-- Twin's plan, note 3 (lead sections 545 and 552): the places the inn for
-- the set-hearthstone stop is chosen from are the route's own stops, each
-- on its own map: the quest steps and pick-ups it plans. Never a town stop,
-- and never a spot the route does not go to (an objective already done, the
-- turn-in of a quest not finished).
function T.InnSpots(stops)
    local out = {}
    for _, s in ipairs(type(stops) == "table" and stops or {}) do
        if type(s) == "table" and not T.TOWN_KINDS[s.kind] and type(s.place) == "table"
            and s.place.map ~= nil and finite(s.place.x) and finite(s.place.y) then
            out[#out + 1] = { map = s.place.map, x = s.place.x, y = s.place.y }
        end
    end
    return out
end

function T.Live(stop, rows)
    if type(stop) ~= "table" then return false end
    if stop.kind == "pickup" then
        -- TN-1: a pick-up is done once its quest is in the log.
        for _, row in ipairs(type(rows) == "table" and rows or {}) do
            if type(row) == "table" and row.id == stop.quest then return false end
        end
        return true
    end
    if stop.quest == nil or stop.kind ~= nil then return true end -- a town stop: gone when done (api.Step)
    for _, row in ipairs(type(rows) == "table" and rows or {}) do
        if type(row) == "table" and row.id == stop.quest then
            if row.failed == true then return false end
            if stop.turnIn then return true end
            if row.complete == true then return false end
            local o = type(row.objectives) == "table" and row.objectives[stop.objective] or nil
            return type(o) == "table" and o.done ~= true
        end
    end
    return false
end

-- Lead section 967 (C-12, A2-06): holdOf(quest) -> words or nil; an
-- objective step of a log quest it holds is held with them.
function T.Held(stop, rows, holdOf)
    if type(stop) ~= "table" or stop.quest == nil or stop.kind ~= nil then return nil end
    if stop.turnIn ~= true then
        if type(holdOf) ~= "function" then return nil end
        local ok, why = pcall(holdOf, stop.quest)
        if ok and type(why) == "string" and why ~= "" then return why end
        return nil
    end
    for _, row in ipairs(type(rows) == "table" and rows or {}) do
        if type(row) == "table" and row.id == stop.quest then
            if row.complete ~= true then return T.HELD_NOT_COMPLETE end
            local Q = N.QuestSource
            if type(Q) == "table" and type(Q.TurnInHold) == "function" then
                local ok, why = pcall(Q.TurnInHold, row, nil)
                if ok and type(why) == "string" then return why end
            end
            return nil
        end
    end
    return nil
end

-- Lead section 375: whether the stop's quest is still in the log (rows
-- read); a stop with no quest is.
function T.InLog(stop, rows)
    if type(stop) ~= "table" or stop.quest == nil or type(rows) ~= "table" then return true end
    for _, row in ipairs(rows) do
        if type(row) == "table" and row.id == stop.quest then return true end
    end
    return false
end

function T.Lines(route, at)
    if type(route) ~= "table" or type(route.stops) ~= "table" then return {} end
    local shown = 0
    for _, s in ipairs(route.stops) do
        if not s.left then shown = shown + 1 end
    end
    local lines = { T.HEADER:format(shown, tostring(route.label or N.ROUTE_STRAIGHT)) }
    local held = {}
    for i, s in ipairs(route.stops) do
        if s.held and not s.gone and not s.left then
            held[#held + 1] = "  " .. tostring(s.label) .. " - " .. T.HELD_LINE:format(tostring(s.held))
        end
        local dist = (finite(s.leg) and route.yards ~= false) and (tostring(math.floor(s.leg + 0.5)) .. " yd")
            or T.NO_DISTANCE
        local parts = { tostring(s.label) }
        if s.need ~= nil then
            parts[#parts + 1] = tostring(s.need)
        elseif s.detail ~= nil then
            parts[#parts + 1] = tostring(s.detail)
        end
        -- A2-16: the quest's XP when the game or Questie gave it.
        if finite(s.xp) and s.xp > 0 then parts[#parts + 1] = T.XP_PART:format(math.floor(s.xp + 0.5)) end
        parts[#parts + 1] = dist
        local secs = route.yards ~= false and (finite(s.secs) and s.secs or (finite(s.leg) and T.Seconds(s.leg))) or nil
        -- A1-24 r2 (Lazy's N2): a leg into another map has no time.
        if s.noTime then secs = nil end
        local time = secs and T.TimeWords(secs)
        if time then parts[#parts + 1] = time end
        if s.gone then parts[#parts + 1] = "done" end
        -- A stop whose quest left the log is off the list (lead section 375).
        if not s.left and not (s.held and not s.gone) then
            lines[#lines + 1] = (i == at and "> " or "") .. i .. ". " .. table.concat(parts, " - ")
        end
    end
    for _, line in ipairs(held) do lines[#lines + 1] = line end
    if route.note ~= nil then lines[#lines + 1] = "  " .. tostring(route.note) end
    -- A1-31: the run first, or why the route is not cut to the dungeon.
    if route.first ~= nil then lines[#lines + 1] = "  " .. tostring(route.first) end
    if route.inside ~= nil then lines[#lines + 1] = "  " .. tostring(route.inside) end
    for _, l in ipairs(type(route.left) == "table" and route.left or {}) do
        local what = type(l) == "table" and (tostring(l.label) .. (l.detail and (" - " .. tostring(l.detail)) or "")
            .. " - " .. tostring(l.why or T.NOT_HERE)) or tostring(l)
        lines[#lines + 1] = "  " .. what
    end
    return lines
end

-- Straight yards between run stops on one map with a known size; the first
-- from where the player stands.
local function runLegs(stops, client)
    local at = ask(client, "position")
    local last = type(at) == "table" and { map = at.map, x = at.x, y = at.y } or nil
    local yards = true
    for _, s in ipairs(stops) do
        local p = s.place
        local size = type(p) == "table" and ask(client, "mapSize", p.map) or nil
        if type(last) == "table" and type(p) == "table" and last.map == p.map and type(size) == "table"
            and finite(size.w) and finite(size.h) and finite(last.x) and finite(last.y) then
            local dx, dy = (p.x - last.x) * size.w, (p.y - last.y) * size.h
            s.leg = math.sqrt(dx * dx + dy * dy)
        else
            yards = false
        end
        last = p
    end
    return yards
end

-- Pure: the route as kept in saved data, or nil. Only plain fields: no
-- function, no table of the planner's own.
function T.Keep(route, at)
    if type(route) ~= "table" or type(route.stops) ~= "table" then return nil end
    local stops = {}
    for _, s in ipairs(route.stops) do
        local p
        if type(s) == "table" then p = s.place end
        if type(p) == "table" and p.map ~= nil and finite(p.x) and finite(p.y) then
            stops[#stops + 1] = { quest = s.quest, objective = s.objective, turnIn = s.turnIn or nil,
                kind = s.kind, label = s.label, detail = s.detail, gone = s.gone or nil,
                visit = s.visit or nil,
                place = { map = p.map, x = p.x, y = p.y } }
        end
    end
    if #stops == 0 then return nil end
    local keep = { kind = route.kind, label = route.label, auto = route.auto or nil, stops = stops }
    -- DISPATCH 969: the custom route's two facts stay with the route.
    if route.custom == true then keep.custom = true end
    if route.focusWaiting == true then keep.focusWaiting = true end
    if finite(at) then keep.at = at end
    return keep
end

-- Pure: a kept route made a route again, and where along it; nil when it
-- is not one (a missing or broken saved table is no route).
function T.Restore(kept)
    if type(kept) ~= "table" or type(kept.stops) ~= "table" then return nil end
    if kept.kind ~= "quests" and kept.kind ~= "run" then return nil end
    local stops = {}
    for _, s in ipairs(kept.stops) do
        local p
        if type(s) == "table" then p = s.place end
        if type(p) == "table" and p.map ~= nil and finite(p.x) and finite(p.y) then
            stops[#stops + 1] = { quest = s.quest, objective = s.objective, turnIn = s.turnIn == true or nil,
                kind = s.kind, label = s.label, detail = s.detail, gone = s.gone == true or nil,
                visit = s.visit or nil,
                place = { map = p.map, x = p.x, y = p.y } }
        end
    end
    if #stops == 0 then return nil end
    local at = 1
    if finite(kept.at) and kept.at >= 1 and kept.at <= #stops then at = math.floor(kept.at) end
    local back = { kind = kept.kind, label = kept.label, stops = stops, left = {}, yards = false }
    if kept.auto == true then back.auto = true end
    if kept.custom == true then back.custom = true end
    if kept.focusWaiting == true then back.focusWaiting = true end
    return back, at
end

-- The quest log as far as the route's steps go: each quest, whether it is
-- complete or failed, and which objectives are done. Counts going up do not
-- change it: a step is planned the same until its objective is done.
function T.LogSignature(rows)
    if type(rows) ~= "table" then return nil end
    local parts = {}
    for _, row in ipairs(rows) do
        if type(row) == "table" and row.id ~= nil then
            local done = {}
            for i, o in ipairs(type(row.objectives) == "table" and row.objectives or {}) do
                done[i] = (type(o) == "table" and o.done == true) and "1" or "0"
            end
            parts[#parts + 1] = tostring(row.id) .. (row.complete == true and "c" or "")
                .. (row.failed == true and "f" or "") .. ":" .. table.concat(done)
        end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

function T.Declare(k, diag)
    local api = {}
    local ctx
    local route, at, readAt = nil, 1, nil
    -- Section 562 item 7: the route planned by itself. held: the player said
    -- "route off" (this session); the plan's log, time and place.
    local autoHeld, autoSig, autoAt, autoPos = false, nil, nil, nil
    -- A1-47: the last planned route was waiting (T.WaitingLine).
    local focusWaiting = false
    -- Section 564 R6: what was last written to T.SAVED.
    local savedKey
    -- Lead section 838 (b): how many times First moved a step (keepRoute's key).
    local reordered = 0

    local function client() return ctx and ctx.client or k.client end

    local function walkOn()
        local s = ctx and ctx.settings
        if type(s) ~= "table" or type(s.get) ~= "function" then return true end
        local ok, v = pcall(s.get, s, T.WALK_SETTING)
        return not (ok and v == false)
    end

    local function on()
        local s = ctx and ctx.settings
        if type(s) ~= "table" or type(s.get) ~= "function" then return true end
        local ok, v = pcall(s.get, s, T.SETTING)
        return not (ok and v == false)
    end

    -- A1-25: the mode the route word picked (account), optimal when none.
    local function mode()
        local st = ctx and ctx.store
        if type(st) ~= "table" or type(st.get) ~= "function" then return "optimal" end
        local ok, v = pcall(st.get, st, "account", T.MODE_PATH)
        if ok then return T.ModeOf(v) end
        return "optimal"
    end

    local function sortBy()
        local st = ctx and ctx.store
        if type(st) ~= "table" or type(st.get) ~= "function" then return "distance" end
        local ok, v = pcall(st.get, st, "account", T.SORT_PATH)
        if ok then return T.SortOf(v) end
        return "distance"
    end

    local function shownCount()
        local st = ctx and ctx.store
        if type(st) ~= "table" or type(st.get) ~= "function" then return nil end
        local ok, v = pcall(st.get, st, "account", T.SHOWN_PATH)
        -- A number as text ("5", the Settings list; the word's own count too).
        local n
        if ok then n = tonumber(v) end
        if finite(n) and n >= 1 then return n end
        return nil
    end

    local function pickupsOn()
        if not T.ModeFlags(mode()).pickups then return false end
        local s = ctx and ctx.settings
        if type(s) ~= "table" or type(s.get) ~= "function" then return true end
        local ok, v = pcall(s.get, s, T.PICKUP_SETTING)
        return not (ok and v == false)
    end

    local function townOn()
        if not T.ModeFlags(mode()).town then return false end
        local s = ctx and ctx.settings
        if type(s) ~= "table" or type(s.get) ~= "function" then return true end
        local ok, v = pcall(s.get, s, T.TOWN_SETTING)
        return not (ok and v == false)
    end

    -- A2-09: the profession trainer step (N.ProfStepFrom) and its
    -- profession, or nil; off with the profession arrow's own setting.
    local function profTrainerOf(c)
        if type(N.ProfStepFrom) ~= "function" or not ctx then return nil end
        if ctx.settings and N.PROF_SETTING and ctx.settings:get(N.PROF_SETTING) == false then return nil end
        local ok, st = pcall(N.ProfStepFrom, c, ctx.store)
        if not ok or type(st) ~= "table" then return nil end
        local prof = nil
        if type(N.ProfCovers) == "function" then prof = N.ProfCovers(st) end
        return { label = st.label, prof = prof, place = st.place, elsewhere = st.elsewhere, cost = st.cost }
    end

    -- A2-09: true while a profession trainer step is due, false when not,
    -- nil when it cannot be told.
    local function profTrainerDue(c)
        if type(N.ProfStepFrom) ~= "function" or not ctx then return nil end
        -- Off with the profession arrow's setting, as profTrainerOf: not known.
        if ctx.settings and N.PROF_SETTING and ctx.settings:get(N.PROF_SETTING) == false then return nil end
        local ok, st = pcall(N.ProfStepFrom, c, ctx.store)
        if not ok then return nil end
        return st ~= nil
    end

    -- Note 1: what T.TownDone asks, read as townStops reads it. A module
    -- that is not there or a read that raises leaves its part not known.
    local function townNow(c)
        local now = { free = T.FreeSlots(ask(c, "bags")) }
        local function due(name)
            local m = k.use and k.use(name)
            if type(m) ~= "table" or type(m.Step) ~= "function" then return nil end
            local ok, st = pcall(m.Step)
            if not ok then return nil end
            return st ~= nil
        end
        now.repair, now.riding = due("repairStep"), due("ridingStep")
        -- A2-08 (a): the mount stop is due while the milestone's step is the mount's.
        local mm = k.use and k.use("mountMilestone")
        if type(mm) == "table" and type(mm.Step) == "function" then
            local okM, st = pcall(mm.Step)
            if okM then now.mount = type(st) == "table" and st.kind == "mount" end
        end
        now.weaponMaster = due("weaponMasterStep")
        now.profTrainer = profTrainerDue(c)
        -- E-21: the bank stop is due while the put-away step is offered.
        now.bank = due("bankPutAway")
        -- Where your home is, as townStops reads it: the place saved under
        -- the name the game gives your home now.
        local bind = ask(c, "bindLocation")
        if type(bind) == "string" and bind ~= "" and ctx then
            local okP, place = pcall(ctx.store.get, ctx.store, "char", N.HEARTH_BIND or "learned.places.bind")
            if okP and type(place) == "table" and place.name == bind then
                now.home = { map = place.map, x = place.x, y = place.y }
            end
        end
        now.sizeOf = function(map) return ask(c, "mapSize", map) end
        return now
    end

    -- A2-11: the town stops for this plan, read once. stops are the
    -- quest places (for the inn near most of them).
    -- B-52 (lead section 1013): the steps the town stops are made from, read
    -- once, for townStops and for the dungeon run's get-ready steps
    -- (api.TownParts, DungeonRead R.ReadyFor), so both follow one rule.
    --   -> { map (where you are), free (free bag slots or nil), vendor (the
    --        nearest seen, or nil), repair, riding, weaponMaster, bank
    --        (each module's own Step), profTrainer (profTrainerOf) }
    local function townParts(c)
        local parts = { free = T.FreeSlots(ask(c, "bags")), profTrainer = profTrainerOf(c) }
        local pos = ask(c, "position")
        if type(pos) == "table" then parts.map = pos.map end
        if ctx and N.Nearest then
            local okV, v = pcall(N.Nearest, "vendor", c, ctx.store)
            if okV then parts.vendor = v end
        end
        local function stepOf(name)
            local m = k.use and k.use(name)
            if type(m) ~= "table" or type(m.Step) ~= "function" then return nil end
            local ok, st = pcall(m.Step)
            if ok then return st end
            return nil
        end
        parts.repair = stepOf("repairStep")
        parts.riding = stepOf("ridingStep")
        -- A2-08 (a): the mount vendor's step, when the milestone is at the mount.
        local mm = stepOf("mountMilestone")
        if type(mm) == "table" and mm.kind == "mount" then parts.mount = mm end
        -- A2-07: the weapon master step's own (off with its setting, then nil).
        parts.weaponMaster = stepOf("weaponMasterStep")
        -- E-21: the bank put-away step's own (nil while nothing is worth
        -- the stop, no banker is known, or its setting is off).
        parts.bank = stepOf("bankPutAway")
        return parts
    end

    local function townStops(c, here, stops)
        if not townOn() or not ctx then return {}, {} end
        local parts = townParts(c)
        local vendor = parts.vendor
        local inn
        local H = N.HearthAdvice
        -- The hearth setting off (H.On), no set-hearthstone stop (A1-33 r1).
        if H and type(H.Home) == "function" and H.On(ctx.settings) then
            local name = ask(c, "bindLocation")
            local bind = { name = type(name) == "string" and name ~= "" and name or nil }
            local okP, place = pcall(ctx.store.get, ctx.store, "char", N.HEARTH_BIND or "learned.places.bind")
            if bind.name and okP and type(place) == "table" and place.name == bind.name then
                bind.map, bind.x, bind.y = place.map, place.x, place.y
            end
            local services = ns.ServiceSeen and ns.ServiceSeen.PLACES or "learned.places.services"
            local okS, seen = pcall(ctx.store.get, ctx.store, "char", services)
            local okH, _, why, best = pcall(H.Home, { bind = bind, stops = stops,
                inns = H.Inns(okS and seen or nil), size = function(map) return ask(c, "mapSize", map) end })
            if okH and why == "set home" then inn = best end
        end
        return T.Town({ map = here.map, free = parts.free, vendor = vendor, inn = inn,
                        repair = parts.repair, riding = parts.riding, weaponMaster = parts.weaponMaster,
                        mount = parts.mount,
                        profTrainer = parts.profTrainer, bank = parts.bank })
    end

    function api.TownParts()
        return townParts(client())
    end

    local function hereNow()
        local c = client()
        local pos = ask(c, "position")
        local here = {}
        if type(pos) == "table" then here.map, here.x, here.y = pos.map, pos.x, pos.y end
        if here.map ~= nil then
            local size = ask(c, "mapSize", here.map)
            if type(size) == "table" then here.size = { w = size.w, h = size.h } end
        end
        return here
    end

    -- B-31: the maps of the steps' other-map points that a travel spell the
    -- client says is known reaches (a spell still to learn is not counted).
    local function castMaps(c, places)
        local out = {}
        if type(N.TravelSpellStepFrom) ~= "function" then return out end
        local function probe(a)
            if type(a) ~= "table" or a.map == nil or out[a.map] ~= nil then return end
            local ok, step = pcall(N.TravelSpellStepFrom, { map = a.map, x = a.x, y = a.y }, c)
            if ok and type(step) == "table" and not step.learn then out[a.map] = true else out[a.map] = false end
        end
        local function look(spot)
            if type(spot) ~= "table" then return end
            probe(spot.away)
            for _, a in pairs(type(spot.aways) == "table" and spot.aways or {}) do probe(a) end
        end
        for _, e in pairs(type(places) == "table" and places or {}) do
            if type(e) == "table" then
                look(e.turnIn)
                for _, o in pairs(type(e.objectives) == "table" and e.objectives or {}) do look(o) end
            end
        end
        for m, v in pairs(out) do
            if v ~= true then out[m] = nil end
        end
        return out
    end

    -- A1-31: what T.DungeonOrder needs: the kept run (Nav/DungeonRun.lua)
    -- with its steps, and the dungeon you are in (Nav/DungeonVisit.lua).
    local function dungeonOpts()
        local o = {}
        local dv = k.use and k.use("dungeonVisit")
        local runs = k.use and k.use("dungeonRun")
        if type(runs) == "table" and type(runs.State) == "function" and type(dv) == "table"
            and type(dv.RunSteps) == "function" then
            local okS, state = pcall(runs.State)
            if okS and type(state) == "table" and state.key ~= nil and state.only ~= true then
                local okR, steps = pcall(dv.RunSteps, state.key, state.wing)
                if okR and type(steps) == "table" then
                    o.run = { name = state.name, only = state.only, steps = T.RunStops(steps) }
                end
            end
        end
        if type(dv) == "table" and type(dv.Here) == "function" then
            local okH, inDungeon = pcall(dv.Here)
            if okH and inDungeon ~= nil then
                o.here = inDungeon
                local okReady, ready = pcall(dv.Ready)
                o.ready = okReady and ready == true
                o.dungeonOf = dv.QuestDungeon
            end
        end
        return o
    end

    function api.Plan()
        if not on() then return nil, T.WHY_OFF end
        local c = client()
        local rows = N.QuestLogRows(c)
        if rows == nil then return nil, T.WHY_NO_LOG end
        local here = hereNow()
        if here.map == nil then return nil, T.WHY_NO_MAP end
        local places = N.QuestiePlaces(c, rows, here.map, function(id)
            local dv = ns.dungeonVisit
            if type(dv) ~= "table" or type(dv.DungeonOf) ~= "function" then return nil end
            return dv.DungeonOf(id)
        end)
        -- A1-27: the zones are seeded only from Questie's own places.
        local fromQuestie = places ~= nil
        local QS = N.QuestSpots
        if QS and ctx then
            places = QS.Merge(places, QS.Places(ctx.store:get("account", QS.PATH), rows, here.map))
        end
        -- A1-27 (Nav/ZoneFilter.lua, lead section 1120): the quests of the
        -- selected zones; the others only once those have none left (setting
        -- nav.zonesFirst on), else left out. The same split as the arrow's.
        -- A1-24 r4: every log quest's zone, before the split, for r.zones.
        local logZones = {}
        if type(N.QuestZone) == "function" then
            for _, row in ipairs(rows) do
                local okQ, z = pcall(N.QuestZone, row, places)
                if okQ and z ~= nil then
                    local e = logZones[z]
                    if e == nil then
                        e = { steps = 0, quests = {} }
                        logZones[z] = e
                    end
                    e.steps = e.steps + 1
                    e.quests[#e.quests + 1] = row.id
                end
            end
        end
        if type(N.ZoneRows) == "function" then
            local zone = ask(c, "zone")
            local hereZone
            if type(zone) == "table" then hereZone = zone.zone end
            local zf
            if k.use then zf = k.use("zoneFilter") end
            local mine, rest = N.ZoneRows(rows, places, hereZone, zf, fromQuestie)
            if type(mine) == "table" then
                rows = mine
                if #mine == 0 and rest ~= nil then rows = rest end
            end
        end
        here.casts = castMaps(c, places)
        local legs
        local L = k.use and k.use("legs")
        if L and type(L.Planner) == "function" then
            local ok, fn = pcall(L.Planner, here.map)
            if ok and type(fn) == "function" then legs = fn end
        end
        -- TN-1: the pick-ups, read once per plan.
        local pickups, note, waiting
        local elsewhere = {}
        local RP = N.RoutePickups
        if RP and pickupsOn() then
            local log = {}
            for _, row in ipairs(rows) do
                if type(row) == "table" and row.id ~= nil then log[row.id] = true end
            end
            -- A2-04: the account's learned class quests, for "leads to <spell>".
            local classSpells = nil
            local CQ = ns.ClassQuests
            local class = ask(c, "class")
            if ctx and type(ctx.store) == "table" and type(CQ) == "table" and type(class) == "string" then
                local okS, all = pcall(ctx.store.get, ctx.store, "account", CQ.PATH)
                if okS and type(all) == "table" and type(all[class]) == "table" then classSpells = all[class] end
            end
            pickups, note, waiting = RP.Read(c, here, log, { low = T.ModeFlags(mode()).low,
                battleground = T.ModeFlags(mode()).battleground,
                classSpells = classSpells, elsewhere = elsewhere })
        end
        -- A1-28: the steps the player hid stay off (T.Unhidden).
        local store
        if ctx then store = ctx.store end
        local function extrasOf(town)
            local extras = {}
            for _, p in ipairs(town) do extras[#extras + 1] = p end
            for _, p in ipairs(type(pickups) == "table" and pickups or {}) do extras[#extras + 1] = p end
            return extras
        end
        -- Note 3: the route is planned first with no inn. The inn is then
        -- chosen from that route's own stops (T.InnSpots), and only when
        -- one is chosen is the route planned again with its stop in. One
        -- more plan for each route word, never one a frame.
        local town, aside = townStops(c, here, nil)
        -- A2-16: each quest stop's XP, the game's reward read first, then
        -- Questie; A2-15 + A2-16: in the XP order the planner weighs by it.
        local okMod, mod = pcall(c.questieModule, "QuestXP")
        if not okMod then mod = nil end
        local xpOf = T.XpFrom(function(id) return ask(c, "questRewardXp", id) end, T.XpOf(mod))
        -- A2-05: while low-level quests are on the route stays shortest
        -- first (T.SortBy), so the planner gets no XP weights.
        local low = T.ModeFlags(mode()).low == true
        local LQ = N.LowQuests
        if not low and type(LQ) == "table" and type(LQ.On) == "function" then low = LQ.On() == true end
        local weigh = nil
        if T.SortBy(sortBy(), low) == "xp" then
            local nearOn = true
            local s0 = ctx and ctx.settings
            if type(s0) == "table" and type(s0.get) == "function" then
                local okN, v = pcall(s0.get, s0, T.NEAR_SETTING)
                if okN and v == false then nearOn = false end
            end
            weigh = function(list, at, size) return T.Weights(list, xpOf, at, size, nearOn) end
        end
        local keep = T.PartyKeep(k)
        local lines = T.FocusLines(k)
        local frees = T.FreesOf(k)
        -- A1-24 r1: the other maps of the continent, through the map corners.
        local maps = nil
        if type(N.RouteMaps) == "table" then
            maps = { cornersOf = function(m) return ask(c, "mapCorners", m) end }
            -- A1-24 r3: the zone filter's picks (Nav/ZoneFilter.lua), the
            -- zones' names and quest levels, and the class quests elsewhere
            -- first.
            local zf = k.use and k.use("zoneFilter")
            if type(zf) == "table" and type(zf.Selected) == "function" then
                local okZ, sel = pcall(zf.Selected)
                if okZ and type(sel) == "table" then maps.picked = sel end
            end
            maps.nameOf = function(m)
                local info = ask(c, "mapInfo", m)
                if type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
                return ask(c, "mapName", m)
            end
            local okDb, qdb = pcall(c.questieModule, "QuestieDB")
            if okDb and type(qdb) == "table" then
                maps.levelOf = function(id)
                    if type(qdb.QueryQuestSingle) == "function" then
                        local okL, lv = pcall(qdb.QueryQuestSingle, id, "questLevel")
                        if okL and finite(lv) then return lv end
                    end
                    return nil
                end
            end
            local firsts = {}
            for _, e in ipairs(elsewhere) do
                if type(e) == "table" and e.quest ~= nil and type(e.awayPlace) == "table" then
                    firsts[#firsts + 1] = {
                        stop = { kind = "pickup", quest = e.quest, label = tostring(e.label), classQuest = true },
                        choices = { e.awayPlace } }
                end
            end
            maps.first = firsts
        end
        local r, why = T.Plan(rows, places or {}, here, legs, extrasOf(town), note, store, keep, lines, weigh, frees,
            maps)
        if not r then return nil, why, note end
        -- A route planned by the player: the one planned by itself may come
        -- back once this one ends.
        autoHeld = false
        local withInn, asideInn = townStops(c, here, T.InnSpots(r.stops))
        local hasInn = false
        for _, p in ipairs(withInn) do
            if type(p) == "table" and p.kind == "hearth" then hasInn = true end
        end
        if hasInn then
            local again = T.Plan(rows, places or {}, here, legs, extrasOf(withInn), note, store, keep, lines, weigh,
                frees, maps)
            if again then r, aside = again, asideInn end
        end
        if type(r.zones) == "table" then pcall(T.LogZones, r.zones, logZones, maps, here.map) end
        -- A1-47: once, when the custom route has nothing to do here.
        local id = k.id or ns.id
        local slash = nil
        if type(id) == "table" then slash = id.slash end
        local waitLine
        waitLine, focusWaiting = T.WaitingLine(focusWaiting, r, slash)
        if waitLine and type(c) == "table" and type(c.print) == "function" then
            local said = waitLine
            if type(id) == "table" and type(id.title) == "string" then said = id.title .. ": " .. said end
            pcall(c.print, said)
        end
        for _, a in ipairs(aside or {}) do
            r.left = type(r.left) == "table" and r.left or {}
            r.left[#r.left + 1] = a
        end
        -- A2-17 (lead section 967): pick-ups held by an "after X" need, shown
        -- as held steps with that reason; never walked.
        r.waiting = T.WaitingStops(waiting)
        -- A2-04: class quests in other zones, listed off the route.
        -- A1-24 r2: one placed on the route is not listed off it too.
        local onRoute = {}
        for _, s in ipairs(r.stops) do
            if type(s) == "table" and s.kind == "pickup" and s.quest ~= nil then onRoute[s.quest] = true end
        end
        local offRoute = {}
        for _, e in ipairs(elsewhere) do
            if type(e) == "table" and not onRoute[e.quest] then offRoute[#offRoute + 1] = e end
        end
        local away = T.ElsewhereLeft(offRoute, function(m) return ask(c, "mapName", m) end)
        if #away > 0 and type(r.left) ~= "table" then r.left = {} end
        for _, e in ipairs(away) do r.left[#r.left + 1] = e end
        -- A1-29: sort by XP, from the player's Questie. A1-30: else the hub
        -- tour first. Room in the quest log is not read yet (a CLIENT NEED),
        -- so every close pick-up joins the tour. A stop moved gets its
        -- straight-line leg again.
        local w, h, known = scale(here)
        local moved
        local nKnown = 0
        for _, s in ipairs(r.stops) do
            if s.quest ~= nil then s.xp = xpOf(s.quest) end
            if finite(s.xp) then nKnown = nKnown + 1 end
        end
        if sortBy() == "xp" and low then r.note = T.SORT_LOW end
        if T.SortBy(sortBy(), low) == "xp" then
            -- The XP order is the planner's (weigh, above).
            if nKnown == 0 then r.note = T.SORT_NO_XP end
        elseif T.ModeFlags(mode()).hub and known then
            moved = T.HubFirst(r.stops, here, { w = w, h = h }, T.HUB_YARDS, nil)
        end
        -- A1-31: a run kept but left first, after the hub tour; inside a
        -- dungeon only its quests. Read once per plan, never per frame.
        do
            local okO, opts = pcall(dungeonOpts)
            if okO and type(opts) == "table" then
                local okD, ordered, firstLine, insideWhy = pcall(T.DungeonOrder, moved or r.stops, opts)
                if okD and type(ordered) == "table" then
                    moved = ordered
                    r.first, r.inside = firstLine, insideWhy
                end
            end
        end
        do
            if moved then
                local changed = #moved ~= #r.stops
                for i, s in ipairs(moved) do
                    if s ~= r.stops[i] then changed = true end
                end
                if changed then
                    local fx, fy = here.x, here.y
                    for _, s in ipairs(moved) do
                        if not known then
                            s.leg, s.secs = nil, nil
                        elseif not s.cast and finite(fx) and finite(s.place.x) then
                            local dx, dy = (s.place.x - fx) * w, (s.place.y - fy) * h
                            s.leg = math.sqrt(dx * dx + dy * dy)
                            s.secs = T.Seconds(s.leg)
                            fx, fy = s.place.x, s.place.y
                        end
                    end
                    r.stops = moved
                end
            end
        end
        route, at, readAt = r, 1, ask(c, "now")
        return r
    end

    -- run: what ns.DungeonRead R.Run gives. Answers the sentence to show.
    function api.Run(run)
        if not on() then return T.WHY_OFF end
        if type(run) ~= "table" or type(run.steps) ~= "table" or #run.steps == 0 then return T.WHY_NONE end
        local stops = {}
        for i, s in ipairs(run.steps) do
            stops[i] = { kind = s.kind or "run", quest = s.quest, label = s.label, detail = s.detail,
                         logQuest = s.logQuest == true or nil,
                         place = { map = s.place.map, x = s.place.x, y = s.place.y } }
        end
        local yards = runLegs(stops, client())
        local left = {}
        for _, name in ipairs(type(run.left) == "table" and run.left or {}) do
            if type(name) == "table" then
                -- TN-2: a stop the trip skipped comes with its own why.
                left[#left + 1] = { label = tostring(name.label), detail = name.detail, why = tostring(name.why) }
            else
                left[#left + 1] = { label = tostring(name), why = "giver's place not known" }
            end
        end
        route, at, readAt = { kind = "run", stops = stops, yards = yards,
                              label = tostring(run.title or N.ROUTE_STRAIGHT), left = left }, 1, nil
        return T.RUN_SAID:format(#stops)
    end

    function api.Off()
        route, at = nil, 1
        -- Said off by the player: not planned again by itself this session.
        autoHeld = true
    end

    -- The first stop from at on that is not gone; the route ends past the last.
    local function settle()
        while route and route.stops[at] and route.stops[at].gone do at = at + 1 end
        if route and route.stops[at] == nil then route, at = nil, 1 end
    end

    -- A1-13: the n-th step shown goes first (T.First); the arrow follows it.
    -- Lead section 838 (b): each move counts in keepRoute's key, so the new
    -- order is saved at the next tick. Planning again rebuilds the order.
    -- A1-44 (lead section 1059; Flow Modules/Nav/Focus.lua b657e6e5:514-540,
    -- whose hook on N:Select makes every "Go here next" add the step's quest
    -- line): one rule for every caller, no setting. A quest step's quest
    -- also goes on your custom route (focus.Add, under pcall: it says its
    -- own ADDED line and plans again, and refuses a quest already on a
    -- line); the step is then found again in the route as planned and put
    -- first. A town stop (no quest) only moves first.
    local function sameStop(a, b)
        return a.quest == b.quest and a.objective == b.objective and a.turnIn == b.turnIn
            and a.kind == b.kind and a.label == b.label
    end

    local function shownAt(want)
        local seen = 0
        for i = at, #route.stops do
            local s = route.stops[i]
            if type(s) == "table" and not s.gone then
                seen = seen + 1
                if sameStop(s, want) then return seen end
            end
        end
        return nil
    end

    function api.First(n)
        if not route then return false end
        local picked = nil
        if type(n) == "number" and n > 1 then
            local seen = 0
            for i = at, #route.stops do
                local s = route.stops[i]
                if type(s) == "table" and not s.gone then
                    seen = seen + 1
                    if seen == n then picked = s break end
                end
            end
        end
        if picked == nil then return false end
        -- Twin's N1 (lead section 1068; Flow Modules/Nav/Focus.lua
        -- b657e6e5:524-527): while you follow a party member's shared route
        -- (partyRoute Following), the step moves but no line is added.
        local following = false
        if type(k.use) == "function" then
            local okP, party = pcall(k.use, "partyRoute")
            if okP and type(party) == "table" and type(party.Following) == "function" then
                local okF, v = pcall(party.Following)
                following = okF and v == true
            end
        end
        if not following and type(picked.quest) == "number" and type(k.use) == "function" then
            local okU, focus = pcall(k.use, "focus")
            if okU and type(focus) == "table" and type(focus.Add) == "function" then
                pcall(focus.Add, picked.quest)
            end
        end
        -- Planning again may have changed the route: find the step anew.
        if not route then return false end
        local now = shownAt(picked)
        if now == nil then return false end
        if now == 1 then
            reordered = reordered + 1
            return true
        end
        local moved = T.First(route.stops, at, now)
        if moved then reordered = reordered + 1 end
        return moved
    end

    function api.Skip()
        if not route then return nil end
        at = at + 1
        settle()
        return route and route.stops[at] or nil
    end

    local function reached(s, here)
        local p = s.place
        if type(p) ~= "table" or here.map ~= p.map or not (finite(here.x) and finite(here.y)) then return false end
        local w, h, yards = scale(here)
        local dx, dy = (p.x - here.x) * w, (p.y - here.y) * h
        local d = math.sqrt(dx * dx + dy * dy)
        return d < (yards and T.ARRIVE_YARDS or T.ARRIVE_SHARE)
    end

    local function tell(line)
        local c = client()
        if type(c) ~= "table" or type(c.print) ~= "function" then return end
        local id = k.id or ns.id
        c.print(id.title .. ": " .. tostring(line))
    end

    -- Lead section 375: a stop whose quest left the log (abandoned or handed
    -- in, in any order) leaves the route, one line per quest. On a run only
    -- the trip hand-in stops (logQuest) are checked: pick-up givers are not
    -- in the log yet. Answers whether any left.
    local function dropLeft(rows)
        local told, any = {}, false
        for _, s in ipairs(route.stops) do
            -- A pick-up's quest is not in the log yet: it is no step that left
            -- it (T.Live drops it once it is in). Only a quest step can leave.
            local check = (route.kind == "quests" and s.kind ~= "pickup") or s.logQuest == true
            if check and not s.gone and not T.InLog(s, rows) then
                s.gone, s.left, any = true, true, true
                -- The route planned by itself says nothing in chat.
                if not told[s.quest] and not route.auto then
                    told[s.quest] = true
                    tell(T.LEFT:format(tostring(s.label)))
                end
            end
        end
        return any
    end

    -- The next stop of the route as it is now, the log read again when due;
    -- nil with none. The route planned by itself and the walked one alike.
    local function nextStop()
        if not route or not on() then return nil end
        local c = client()
        local now = ask(c, "now")
        local rows
        if not finite(now) or not finite(readAt) or now - readAt >= T.REREAD then
            readAt = now
            rows = N.QuestLogRows(c)
        end
        if rows and dropLeft(rows) and route.kind == "run" then
            local trip = k.use and k.use("trip")
            if trip and type(trip.Prune) == "function" then pcall(trip.Prune, rows) end
        end
        if route.kind == "quests" then
            local here = hereNow()
            -- Note 1: a town stop reached is gone when it is done, or when it
            -- cannot be told (as before). Reached and not done, it stays
            -- first (s.seen); walking away from it then lets it go, so no
            -- stop sticks for ever.
            local town
            for _, s in ipairs(route.stops) do
                if T.TOWN_KINDS[s.kind] and not s.gone then
                    if reached(s, here) then
                        town = town or townNow(c)
                        if T.TownDone(s, town) == false then s.seen = true else s.gone = true end
                    elseif route.auto and (s.kind == "repair" or s.kind == "riding" or s.kind == "weaponMaster"
                        or s.kind == "profTrainer" or s.kind == "bank") then
                        -- Planned by itself, the route is walked in the quest
                        -- arrow's slot behind the repair and riding steps
                        -- (A1-24): a stop for one no longer due is gone, so
                        -- the quest comes back once you repaired or trained.
                        town = town or townNow(c)
                        if T.TownDone(s, town) == true then s.gone = true end
                    elseif s.seen then
                        s.gone = true
                    end
                end
            end
            if rows then
                for _, s in ipairs(route.stops) do
                    if not T.Live(s, rows) then
                        s.gone = true
                    else
                        -- A2-06: the route mode's battleground flag, as the pick-ups.
                        local bgMode = T.ModeFlags(mode()).battleground == true
                        s.held = T.Held(s, rows, function(q) return holdOf(q, bgMode) end)
                        if not s.turnIn then s.need = needOf(s, rows) end
                    end
                end
            end
        else
            local here = hereNow()
            while route and route.stops[at] and reached(route.stops[at], here) do
                route.stops[at].gone = true
                at = at + 1
                settle()
            end
        end
        settle()
        -- A held stop stays on the route but is not walked (lead section 372).
        local s
        for i = at, route and #route.stops or 0 do
            local o = route.stops[i]
            if not o.gone and not o.held then
                s = o
                break
            end
        end
        if not s then return nil end
        return { quest = s.quest, objective = s.objective, turnIn = s.turnIn, label = s.label,
                 detail = s.need or s.detail, need = s.need,
                 place = { map = s.place.map, x = s.place.x, y = s.place.y } }
    end

    -- The route the player planned (the word, Plan the run): the arrow's
    -- step ahead of its own pick, as before. Planned by itself: not here.
    function api.Step()
        if route and route.auto then return nil end
        return nextStop()
    end

    -- A1-24 (lead sections 697 and 739): the route planned by itself, walked
    -- in the quest arrow's own slot only (Nav/QuestRead.lua step(), where
    -- Q.Pick answers), so repair, flight, service, corpse, waypoint, follow
    -- and errand steps stay ahead of it, as in Flow. nil unless a route
    -- planned by itself is there and nav.routeWalk is on.
    function api.AutoStep()
        if not route or not route.auto or not walkOn() then return nil end
        return nextStop()
    end

    -- A1-29: with a count picked by the route word, the first that many
    -- stops from the current one, then how many more.
    function api.Lines()
        if not route then return nil end
        local n = shownCount()
        if not n then return T.Lines(route, at) end
        local rest = {}
        for key, v in pairs(route) do rest[key] = v end
        rest.stops = {}
        for i = at, #route.stops do rest.stops[#rest.stops + 1] = route.stops[i] end
        local shown = T.Shown(rest, n)
        local lines = T.Lines(shown, 1)
        if type(lines) == "table" and shown.more > 0 then lines[#lines + 1] = T.MORE:format(shown.more) end
        return lines
    end

    -- G48 (Nav/PartyRoute.lua): a copy of the stops still to walk, or nil.
    function api.Current()
        -- Planned by itself: not walked, so not the route the others follow.
        if not route or route.auto then return nil end
        local stops = {}
        for i = at, #route.stops do
            local s = route.stops[i]
            if not s.gone and not s.held then
                local area
                if type(s.area) == "table" then
                    area = {}
                    for j, p in ipairs(s.area) do area[j] = { map = p.map, x = p.x, y = p.y } end
                end
                stops[#stops + 1] = { label = s.label, detail = s.detail, quest = s.quest,
                                      place = { map = s.place.map, x = s.place.x, y = s.place.y }, area = area }
            end
        end
        if #stops == 0 then return nil end
        -- DISPATCH 969: custom = the route follows the custom route;
        -- focusWaiting = it has nothing to do here (A1-46's fact 3).
        return { kind = route.kind, label = route.label, stops = stops,
                 custom = route.custom, focusWaiting = route.focusWaiting }
    end

    -- Look only (UI/RouteList.lua, UI/MapRoute.lua): a copy of every stop from
    -- the current one on, held ones too, and what was left off the route, or
    -- nil with no route. Changes nothing.
    function api.View()
        if not route then return nil end
        local stops, left = {}, {}
        for i = at, #route.stops do
            local s = route.stops[i]
            if not s.gone then
                stops[#stops + 1] = { quest = s.quest, objective = s.objective, turnIn = s.turnIn, kind = s.kind,
                                      label = s.label, detail = s.detail, held = s.held, xp = s.xp, visit = s.visit,
                                      place = { map = s.place.map, x = s.place.x, y = s.place.y } }
            end
        end
        for _, l in ipairs(type(route.left) == "table" and route.left or {}) do
            if type(l) == "table" then
                left[#left + 1] = { quest = l.quest, label = l.label, detail = l.detail, why = l.why }
            end
        end
        for _, w in ipairs(T.WaitingStops(route.waiting)) do stops[#stops + 1] = w end
        return { kind = route.kind, label = route.label, note = route.note, stops = stops, left = left,
                 custom = route.custom, focusWaiting = route.focusWaiting, first = route.first,
                 inside = route.inside, zones = route.zones }
    end

    local function say(lines)
        for _, line in ipairs(lines) do tell(line) end
    end

    -- The words' saved choices (account); nothing is saved without a store.
    -- True only when the store said it saved (store:set -> true, or false and
    -- a reason); a refusal or an error is false, and the word says T.NOT_KEPT.
    local function keep(path, value)
        local st = ctx and ctx.store
        if type(st) ~= "table" or type(st.set) ~= "function" then return false end
        local ok, done = pcall(st.set, st, "account", path, value)
        return ok and done == true
    end

    function api.Word(rest)
        local word = tostring(rest or ""):lower():match("^%s*(%S*)")
        if word == "off" or word == "clear" then
            api.Off()
            say({ T.CLEARED })
            return
        end
        if word == "skip" or word == "next" then
            if api.Skip() then say(api.Lines()) else say({ T.DONE }) end
            return
        end
        -- A1-25 and A1-29: route mode <quests|optimal|complete>, route steps <n|all>.
        local arg = tostring(rest or ""):lower():match("^%s*%S+%s+(%S+)")
        if word == "mode" then
            if arg ~= "quests" and arg ~= "optimal" and arg ~= "complete" then
                say({ T.MODE_SAID[mode()], T.MODE_HOW })
                return
            end
            if not keep(T.MODE_PATH, T.MODE_LABELS[arg]) then
                say({ T.NOT_KEPT })
                return
            end
            say({ T.MODE_SAID[arg] })
            api.Plan()
            say(api.Lines() or { T.DONE })
            return
        end
        if word == "sort" then
            if arg ~= "xp" and arg ~= "distance" then
                say({ T.SORT_SAID[sortBy()], T.SORT_HOW })
                return
            end
            if not keep(T.SORT_PATH, T.SORT_LABELS[arg]) then
                say({ T.NOT_KEPT })
                return
            end
            say({ T.SORT_SAID[arg] })
            local r = api.Plan()
            if r and r.note == T.SORT_NO_XP then say({ T.SORT_NO_XP }) end
            say(api.Lines() or { T.DONE })
            return
        end
        if word == "include" then
            local st
            if ctx then st = ctx.store end
            local what, onOff = tostring(rest or ""):lower():match("^%s*%S+%s*(%S*)%s*(%S*)")
            local lowOn = nil
            local LQ0 = N.LowQuests
            if type(LQ0) == "table" and type(LQ0.On) == "function" then lowOn = LQ0.On() == true end
            local now, line = T.Include(T.Kinds(st), what, onOff, lowOn)
            if now == nil then
                say({ line })
                return
            end
            -- Lead section 995: the kinds are saved first. When the store
            -- won't save them the word says NOT_KEPT and stops before the
            -- low-level write, so nothing has changed and the line is true.
            -- (The kinds' own lowQuests is never read as the truth: the
            -- setting is, T.Include reads it over the saved one.)
            if not keep(T.KINDS_PATH, now) then
                say({ T.NOT_KEPT })
                return
            end
            -- A2-05: low-level quests are the setting nav.lowQuests, written
            -- only when the word changes it, and only once the kinds are
            -- saved. A write that fails leaves them as they were: the summary
            -- says them so, then that it failed.
            local settings = nil
            if ctx then settings = ctx.settings end
            local saved = T.SaveLow(settings, now.lowQuests, lowOn)
            local RK = N.RouteKinds
            if not saved then
                now.lowQuests = lowOn
                if type(RK) == "table" then line = T.KINDS_SAID:format(RK.Summary(now)) end
            end
            say({ line })
            if not saved then say({ T.LOW_NOT_SAVED }) end
            api.Plan()
            say(api.Lines() or { T.DONE })
            return
        end
        if word == "steps" then
            local n = tonumber(arg)
            local kept
            if n and n >= 1 then
                kept = keep(T.SHOWN_PATH, tostring(math.floor(n)))
            else
                kept = keep(T.SHOWN_PATH, nil)
            end
            if not kept then
                say({ T.NOT_KEPT })
                return
            end
            say(api.Lines() or { T.DONE })
            return
        end
        -- The route planned by itself is planned again by the word, as one the
        -- arrow walks.
        if word == "new" or not route or route.auto then
            local r, why, note = api.Plan()
            if not r then
                -- One line with nothing planned (Tests/E2E/TripEdges.lua): why
                -- there are no pick-ups follows on the same line.
                say({ note and (tostring(why) .. " " .. tostring(note)) or why })
                return
            end
        end
        say(api.Lines() or { T.DONE })
        -- S30 (Nav/FlightStep.lua): a flight path to learn that is within
        -- reach is said under the list. Words only.
        if route and ctx then
            local okUse, flightStep = pcall(ctx.use, "flightStep")
            if okUse and type(flightStep) == "table" and type(flightStep.Line) == "function" then
                local okLine, line = pcall(flightStep.Line)
                if okLine and type(line) == "string" then tell(line) end
            end
        end
    end

    if diag and type(diag.commands) == "table" then
        diag.commands[T.WORD] = function(rest) api.Word(rest) end
        if type(diag.help) == "table" then diag.help[T.WORD] = T.HELP end
    end

    k:Setting({ key = T.SETTING, scope = "account", type = "bool", default = true,
        label = "Walk a planned route with the arrow", group = "travel.route",
        help = "Shows when you plan a route with the route word or Plan the run: the quest arrow walks its stops in order.",
        synonyms = { "route", "quest", "dungeon", "run", "order", "plan" } })

    k:Setting({ key = T.TOWN_SETTING, scope = "account", type = "bool", default = true,
        -- Twin, lead section 545: this row gates all the town stops (townOn(): the sell
        -- stop, the repair stop, the riding trainer stop, the weapon master stop (A2-07),
        -- the profession trainer stop (A2-09) and the set-hearthstone stop), so the
        -- label and the help name them all.
        label = "Add town stops: selling, repair, riding and profession trainers, weapon master, hearthstone",
        group = "travel.route",
        help = "Acts when you plan a quest route with the route word. It adds a vendor you have seen when your bags fill,"
            .. " a repair vendor you have seen when your gear is worn, the riding trainer you have seen when riding is due,"
            .. " a weapon master when you were shown a weapon you have not trained,"
            .. " the trainer of a profession at its cap that you have seen,"
            .. " and a seen inn near most of your quests to set your hearthstone."
            .. " You sell, repair, train and set it; nothing is done for you.",
        -- Not "sell": that word and "junk" each belong to the bags topic alone, and the
        -- settings topic word goes there (Tests/E2E/SettingsTopics.lua; White, lead section 539).
        -- Not "repair" either: it is already a synonym of rows in the bags topic
        -- (Settings/Rows.lua repair.warnBelow, repair.costLine). The search still finds
        -- this row by "selling" and "repair" in its label.
        synonyms = { "route", "selling", "vendor", "bags", "hearth", "inn", "town" } })

    k:Setting({ key = T.WALK_SETTING, scope = "account", type = "bool", default = true,
        label = "The arrow walks the planned route", group = "travel.route",
        help = "On: the arrow takes you to the planned route's stops in order, the route shown on the map."
            .. " Off: the route is only shown, and the arrow picks your next quest step itself.",
        synonyms = { "route", "arrow", "walk", "follow", "planned", "order" } })

    k:Setting({ key = T.PICKUP_SETTING, scope = "account", type = "bool", default = true,
        label = "Add quests to pick up on the way", group = "travel.route",
        help = "Acts when you plan a quest route with the route word: quests you can take now whose giver stands on this map (from Questie) are added as stops when on the way, else listed as skipped. Nothing is accepted for you.",
        synonyms = { "route", "pick", "pickup", "giver", "new", "quest" } })

    -- Section 562 item 7: the route on the map with no word. The routes'
    -- setting and the Router's (nav.routePanel, which also shows the map
    -- lines) must both be on. A route the player planned, or a dungeon run,
    -- is never replaced.
    local function panelOn()
        local RL, s = ns.RouteList, ctx and ctx.settings
        if type(RL) ~= "table" or type(s) ~= "table" or type(s.get) ~= "function" then return true end
        local ok, v = pcall(s.get, s, RL.SETTING)
        if ok and v == false then return false end
        return true
    end

    local function movedFar(here)
        if type(autoPos) ~= "table" or type(here) ~= "table" or here.map ~= autoPos.map then return true end
        if not finite(here.x) or not finite(here.y) then return false end
        -- Planned while the place on the map was not known (Twin's note 1):
        -- there is nothing to measure from, so plan again.
        if not finite(autoPos.x) or not finite(autoPos.y) then return true end
        local w, h = scale(here)
        local dx, dy = (here.x - autoPos.x) * w, (here.y - autoPos.y) * h
        return math.sqrt(dx * dx + dy * dy) >= T.AUTO_MOVED
    end

    local function auto()
        if not ctx then return end
        if route and not route.auto then return end
        if autoHeld or not on() or not panelOn() then
            if route and route.auto then route, at = nil, 1 end
            return
        end
        local c = client()
        local rows = N.QuestLogRows(c)
        if rows == nil then return end
        local sig = T.LogSignature(rows)
        local now = ask(c, "now")
        local here = hereNow()
        local due = sig ~= autoSig
        if not due and finite(now) and finite(autoAt) and now >= autoAt then
            local since = now - autoAt
            if since >= T.AUTO_LATE then
                due = true
            elseif since >= T.AUTO_SOON then
                -- Nothing planned yet (Questie loading, no place known): asked
                -- again; else only once you moved.
                due = route == nil or movedFar(here)
            end
        end
        if not due then return end
        autoSig, autoAt = sig, now
        autoPos = { map = here.map, x = here.x, y = here.y }
        local r = api.Plan()
        if r then
            r.auto = true
        elseif route and route.auto then
            route, at = nil, 1
        end
    end

    -- Section 564 R6: the route kept in saved data when it changed: a new
    -- route, a stop gone, a step on, no route.
    local function keepRoute()
        if not ctx then return end
        local gone = 0
        for _, s in ipairs(route and route.stops or {}) do
            if s.gone then gone = gone + 1 end
        end
        local key = tostring(route) .. "|" .. tostring(at) .. "|" .. gone .. "|" .. reordered
        if key == savedKey then return end
        local ok, done, why = pcall(ctx.store.set, ctx.store, "char", T.SAVED, T.Keep(route, at))
        if not ok then
            k.problems:add(T.NAME, "keep", tostring(done))
        elseif done ~= true then
            k.problems:add(T.NAME, "keep", tostring(why))
        else
            savedKey = key
        end
    end

    -- Lead section 651: Muse's three rows, under "The way there".
    local modeChoices, sortChoices = {}, {}
    for i, m in ipairs(T.MODES) do modeChoices[i] = T.MODE_LABELS[m] end
    for i, s in ipairs(T.SORTS) do sortChoices[i] = T.SORT_LABELS[s] end
    k:Setting({ key = T.MODE_KEY, scope = "account", type = "choice", choices = modeChoices,
        default = T.MODE_LABELS.optimal, path = T.MODE_PATH,
        label = "What the route includes", group = "travel.route",
        help = "My quests only: only the quests in your log. No pick-ups, no town stops, no hub tour."
            .. " Today's route: today's route, with nearby turn-ins and pick-ups first."
            .. " Everything: today's route, plus pick-ups far below your level and battleground quests.",
        synonyms = { "route", "mode", "includes", "quests", "everything", "pick" } })
    k:Setting({ key = T.SORT_KEY, scope = "account", type = "choice", choices = sortChoices,
        default = T.SORT_LABELS.distance, path = T.SORT_PATH,
        label = "Order the route by", group = "travel.route",
        help = "Shortest first: the nearest stops first, so you walk the least."
            .. " Most XP first: each quest's XP (from the game or Questie) is weighed against the walk;"
            .. " with about the same walk, the one worth more comes first.",
        synonyms = { "route", "order", "sort", "xp", "experience", "distance", "shortest" } })
    k:Setting({ key = T.NEAR_SETTING, scope = "account", type = "bool", default = true,
        label = "Near steps first", group = "travel.route",
        help = "With Most XP first: a step more than 300 yards from you counts as worth less the further it is,"
            .. " so the route finishes what is around you first. Shortest first is not changed.",
        synonyms = { "near", "close", "route", "order", "xp", "far" } })
    k:Setting({ key = T.SHOWN_KEY, scope = "account", type = "choice", choices = T.SHOWN_CHOICES,
        default = T.SHOWN_ALL, path = T.SHOWN_PATH,
        label = "How many stops to show", group = "travel.route",
        help = "The route lists this many stops, then says how many more there are."
            .. " Area: only the steps around you and around your next step — in the tracker,"
            .. " the list beside the quest log and on the world map.",
        synonyms = { "route", "stops", "steps", "count", "list", "many" } })
    k:Setting({ key = T.AREA_KEY, scope = "account", type = "bool", default = false, path = T.AREA_PATH,
        label = "Finish the area you're in first", group = "travel.route",
        help = "The route clears the steps around you (within 300 yards; quests to pick up within 600)"
            .. " before it sends you further, unless going further first saves a lot of walking."
            .. " Off: the route follows the shortest whole trip.",
        synonyms = { "area", "first", "finish", "near", "route" } })
    k:Setting({ key = T.GROUP_KEY, scope = "account", type = "bool", default = true, path = T.GROUP_PATH,
        label = "Plan a visit to each group of a quest's mobs", group = "travel.route",
        help = "A kill or collect step whose spots lie in several groups is planned as a visit to each"
            .. " of its nearest groups (up to three), so the route threads through the groups of several"
            .. " quests. The step is still one line on the route. Off: each such step counts as one spot,"
            .. " as it used to.",
        synonyms = { "group", "visits", "mobs", "route", "groups" } })

    -- Section 651: a mode or sort changed anywhere (Settings, the route
    -- menu, the word) plans the current quest route again at once. With no
    -- route yet the choice waits for the next plan. Fault 9, second
    -- slice: the area-first choice is watched the same way; third slice:
    -- the group-visits choice too.
    local cancelWatch = {}
    -- A route planned by itself stays one when planned again for a new
    -- mode or order (section 562 item 7 with section 651).
    local function replan()
        if route and route.kind == "quests" then
            local wasAuto = route.auto == true
            local ok, r = pcall(api.Plan)
            if not ok then
                k.problems:add(T.NAME, "replan", tostring(r))
            elseif wasAuto and type(r) == "table" then
                r.auto = true
            elseif wasAuto then
                -- A1-27: planned by itself, and nothing to plan now (the
                -- selected zones' quests are elsewhere): the old route
                -- goes, so the quest arrow picks again.
                route = nil
            end
        end
    end

    k:Module({
        name = T.NAME,
        needs = { "client", "store", "settings" },
        provides = { Step = api.Step, AutoStep = api.AutoStep, Plan = api.Plan, Run = api.Run, Skip = api.Skip, Off = api.Off,
                     TownParts = api.TownParts,
                     First = api.First,
                     Lines = api.Lines, Current = api.Current, View = api.View,
                     -- A1-26: the arrow menu's include rows go through the word.
                     Word = api.Word,
                     -- DISPATCH 969: a custom route change plans the route again.
                     Replan = function() replan() end },
        ticks = { { every = T.AUTO_EVERY, when = "always", run = function()
            auto()
            keepRoute()
        end } },
        start = function(c)
            ctx = c
            if type(c.store) == "table" and type(c.store.watch) == "function" then
                for _, path in ipairs({ T.MODE_PATH, T.SORT_PATH, T.AREA_PATH, T.GROUP_PATH }) do
                    cancelWatch[#cancelWatch + 1] = c.store:watch("account", path, replan)
                end
            end
            -- The route kept from the last session, there again at once.
            local ok, kept = pcall(c.store.get, c.store, "char", T.SAVED)
            if ok then
                local r, from = T.Restore(kept)
                if r then
                    route, at = r, from
                    settle()
                end
            end
        end,
        stop = function()
            for _, cancel in ipairs(cancelWatch) do pcall(cancel) end
            cancelWatch = {}
            route, at = nil, 1
        end,
    })
    return api
end

ns.tripRoute = T.Declare(ns, ns.diag)
