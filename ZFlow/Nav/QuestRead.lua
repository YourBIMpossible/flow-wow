local _, ns = ...
-- Z-Flow quest reads (S43): the player's own quest log through the client,
-- and where its objectives and turn-ins are, asked of the installed Questie
-- at runtime through its public modules. Read-only and look-only: nothing
-- here accepts, hands in or abandons a quest, and nothing of Questie's is
-- set, changed or kept in this addon's files or saved data. A missing
-- Questie, or any error from it, is "not known", never a guess.
--
-- The client reads these lean on (CLIENT NEED; absent reads are "not known"):
--   client.questLog() -> { { id, title, complete, failed,
--                            objectives = { { text, done } } } } or nil
--   client.questieModule(name) -> Questie's module of that name, or nil
--
-- N.QuestLogRows(client) -> rows or nil
--   The log as Q.Pick takes it: rows without an id or a title are left out;
--   nil when the client has no such read, or the read fails.
--
-- N.QuestiePlaces(client, rows, map[, dungeonOf]) -> places or nil
--   places as Q.Pick takes them, with the points on map only; a spot with
--   none there keeps one point on another map (the lowest map) as `away`
--   ({ map, x, y }, S44, lead section 173). nil when
--   Questie is not there or not ready. A quest Questie fails on has no
--   entry. Objective i of the log is taken to be Questie's ObjectiveData[i].
--   A2-12 (a), lead section 1094, for Q.Why: an entry's `dungeon` is what
--   dungeonOf(id) gives (the player's own Questie dungeon index; a name, or
--   nil), and `needs` the names of Questie's requiredSourceItems that the
--   client counts none of (a read of 0; a count not read claims nothing)
--   and that Questie has no drop for (no npcDrops, no objectDrops).
--
-- N.QuestWatch(client, opts) -> { step = fn, refresh = fn }
--   step(): the quest step for where the player is now (Q.Pick), or nil.
--   opts.zoneFirst (optional): a function asked on every step; what it
--   gives is handed to Q.Pick as opts.zoneFirst (lead section 187).
--   opts.learned (optional, S43): a function giving the player's own
--   learned quest spots (Nav/QuestSpots.lua, account QS.PATH); where
--   Questie gives no place on this map they are used (QS.Merge).
--   opts.dungeonOf (optional, A2-12 (a)): the quest's dungeon resolver
--   handed to N.QuestiePlaces; without one, the add-on's own
--   (ns.dungeonVisit DungeonOf) is asked.
--   opts.trip (optional, A1-24): a function giving the trip route module
--   of the caller's kernel; its AutoStep() takes the quest step's place.
--   opts.zones (optional, A1-27): a function giving the zone filter module
--   (Nav/ZoneFilter.lua); without one, the add-on's own (ns.zoneFilter).
--   The quests in the selected zones are picked from first; the others
--   after them (nav.zonesFirst on) or not at all (off). With nothing saved
--   yet, the player's zone and the log's quest zones are seeded.
--   opts.store (optional, F8 (b1), lead section 1163): a function giving
--   the store whose hidden steps (Nav/HiddenSteps.lua, char HS.PATH) the
--   quest arrow passes over (N.HiddenRows); without one, the add-on's own
--   (ns.store). "hidden show" brings them back.
--   opts.pick (optional, F8 (a), lead section 1163): a function giving
--   the quest pick module (Nav/QuestPick.lua: Chosen, Point); without one,
--   the add-on's own (ns.questPick). A quest picked there is the step
--   before anything else, the route's own step included; a pick no longer
--   in the log is forgotten (Point(nil)).
--   The log and the places are read again only after refresh(), when the
--   player's map changes, and now and then while Questie is not ready.
ns.Nav = ns.Nav or {}
local N = ns.Nav

-- No more points than this are kept for one objective or turn-in.
N.QUEST_POINTS_MAX = 200
N.QUEST_AWAY_MAPS = 8     -- lead section 474: other maps kept, one point each
-- No more creatures or objects than this are looked up for one of them.
N.QUEST_SOURCES_MAX = 20
-- While Questie is not ready, it is asked again after this many steps.
N.QUEST_RETRY_STEPS = 20
-- Every this many steps the quest log is read again, quietly, and the
-- places are asked again only when the log is not as it was. So the
-- arrow follows the log even when no event came. The idea (a quiet
-- read on a timer, compared with the last one) is the one our own older
-- addon used; the code is new. Whether the events alone are enough on
-- this client has not been seen: needs game test.
N.QUEST_REREAD_STEPS = 20

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

function N.QuestLogRows(client)
    local log = ask(client, "questLog")
    if type(log) ~= "table" then return nil end
    local rows = {}
    for _, r in ipairs(log) do
        if type(r) == "table" and r.id ~= nil and type(r.title) == "string" and r.title ~= "" then
            local row = { id = r.id, title = r.title, complete = r.complete == true, failed = r.failed == true,
                          objectives = {} }
            if type(r.objectives) == "table" then
                for i, o in ipairs(r.objectives) do
                    local text = type(o) == "table" and type(o.text) == "string" and o.text ~= "" and o.text or nil
                    row.objectives[i] = { text = text, done = type(o) == "table" and o.done == true }
                end
            end
            rows[#rows + 1] = row
        end
    end
    return rows
end

-- A function of a Questie module, called both ways it is written in
-- Questie: db.Fn(id), then db:Fn(id). An error is no answer.
local function call(mod, name, id)
    if type(mod) ~= "table" or type(mod[name]) ~= "function" then return nil end
    local ok, v = pcall(mod[name], id)
    if ok and v ~= nil then return v end
    ok, v = pcall(mod[name], mod, id)
    if ok then return v end
    return nil
end

-- Adds the points of a spawn table ({ [areaId] = { { x, y }, ... } }, x and
-- y 0..100) to a spot: those on map are kept, others only noted.
local function addSpawns(spot, spawns, zones, map, areaMap)
    if type(spawns) ~= "table" then return end
    for area, list in pairs(spawns) do
        if type(list) == "table" then
            local m = areaMap[area]
            if m == nil then
                m = call(zones, "GetUiMapIdByAreaId", area) or false
                areaMap[area] = m
            end
            for _, pt in ipairs(list) do
                if m and type(pt) == "table" and finite(pt[1]) and finite(pt[2])
                    and pt[1] >= 0 and pt[1] <= 100 and pt[2] >= 0 and pt[2] <= 100 then
                    if m == map then
                        if #spot.points < N.QUEST_POINTS_MAX then
                            spot.points[#spot.points + 1] = { map = m, x = pt[1] / 100, y = pt[2] / 100 }
                        end
                    else
                        spot.other = true
                        -- S44: one point on another map, kept so the step
                        -- has a place to point and travel to. The areas come
                        -- in no set order, so the one on the lowest map is
                        -- kept (its first point): the same one every time.
                        -- Which is nearest is not known here.
                        -- (With no map asked for, nothing is "another map":
                        -- no away point then, section 175.)
                        local a = spot.away
                        if map ~= nil and (a == nil or (type(m) == "number" and type(a.map) == "number" and m < a.map)) then
                            spot.away = { map = m, x = pt[1] / 100, y = pt[2] / 100 }
                        end
                        -- Lead section 474: the first point of each other
                        -- map too (up to N.QUEST_AWAY_MAPS), so a map a
                        -- travel spell reaches is not hidden behind a
                        -- lower one. spot.away stays as it was.
                        if map ~= nil and type(m) == "number" then
                            spot.aways = spot.aways or {}
                            if spot.aways[m] == nil then
                                local n = 0
                                for _ in pairs(spot.aways) do n = n + 1 end
                                if n < N.QUEST_AWAY_MAPS then
                                    spot.aways[m] = { map = m, x = pt[1] / 100, y = pt[2] / 100 }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function addFrom(spot, db, fn, ids, zones, map, areaMap)
    if type(ids) == "number" then ids = { ids } end
    if type(ids) ~= "table" then return end
    for n, id in ipairs(ids) do
        if n > N.QUEST_SOURCES_MAX then break end
        local thing = call(db, fn, id)
        if type(thing) == "table" then
            addSpawns(spot, thing.spawns, zones, map, areaMap)
            if spot.name == nil and type(thing.name) == "string" and thing.name ~= "" then spot.name = thing.name end
        end
    end
end

local function closed(spot, keepName)
    local out = { points = spot.points, elsewhere = #spot.points == 0 and spot.other == true }
    if keepName then out.name = spot.name end
    -- (Only when there is no point on this map: one on this map is nearer.)
    if #spot.points == 0 and spot.away ~= nil then out.away = spot.away end
    if #spot.points == 0 and spot.aways ~= nil then out.aways = spot.aways end
    return out
end

local function idList(v)
    local out = {}
    if type(v) == "number" then v = { v } end
    if type(v) ~= "table" then return out end
    for _, id in ipairs(v) do
        if type(id) == "number" then out[#out + 1] = id end
    end
    return out
end

local function itemDrops(db, id)
    local item = call(db, "GetItem", id)
    if type(item) == "table" then return idList(item.npcDrops), idList(item.objectDrops) end
    if type(db) ~= "table" or type(db.QueryItemSingle) ~= "function" then return {}, {} end
    local npcs, objects
    local okN, n = pcall(db.QueryItemSingle, id, "npcDrops")
    if okN then npcs = n end
    local okO, o = pcall(db.QueryItemSingle, id, "objectDrops")
    if okO then objects = o end
    return idList(npcs), idList(objects)
end

-- Lead section 1016 N1: the one switch on a Questie objective's Type,
-- read by the arrow's places here and by Nav/MobHopStep.lua.
--   N.ObjectiveSources(db, o) -> { npcs, objects, coords } or nil
--     npcs, objects: Questie ids (a kill objective's mob, an object to
--     use, an item's npcDrops and objectDrops); coords: the objective's
--     own Coordinates (an "event" objective's places), a spawn table.
--     nil when there is nothing at all.
function N.ObjectiveSources(db, o)
    if type(o) ~= "table" then return nil end
    local out = { npcs = {}, objects = {} }
    if o.Type == "monster" then
        out.npcs = idList(o.Id)
    elseif o.Type == "object" then
        out.objects = idList(o.Id)
    elseif o.Type == "item" and type(o.Id) == "number" then
        out.npcs, out.objects = itemDrops(db, o.Id)
    end
    if type(o.Coordinates) == "table" and next(o.Coordinates) ~= nil then out.coords = o.Coordinates end
    if #out.npcs == 0 and #out.objects == 0 and out.coords == nil then return nil end
    return out
end

local function objectiveSpot(db, zones, o, map, areaMap)
    local spot = { points = {} }
    local src = N.ObjectiveSources(db, o)
    if src == nil then return closed(spot) end
    addFrom(spot, db, "GetNPC", src.npcs, zones, map, areaMap)
    addFrom(spot, db, "GetObject", src.objects, zones, map, areaMap)
    -- A place the objective carries itself (an "event" objective does).
    addSpawns(spot, src.coords, zones, map, areaMap)
    return closed(spot)
end

local function turnInSpot(db, zones, quest, map, areaMap)
    local spot = { points = {} }
    local f = quest.Finisher or quest.Finishes
    if type(f) == "table" then
        addFrom(spot, db, "GetNPC", f.NPC, zones, map, areaMap)
        addFrom(spot, db, "GetObject", f.GameObject, zones, map, areaMap)
        if f.Type == "monster" then addFrom(spot, db, "GetNPC", f.Id, zones, map, areaMap) end
        if f.Type == "object" then addFrom(spot, db, "GetObject", f.Id, zones, map, areaMap) end
        if spot.name == nil and type(f.Name) == "string" and f.Name ~= "" then spot.name = f.Name end
    end
    if type(quest.finishedBy) == "table" then
        addFrom(spot, db, "GetNPC", quest.finishedBy[1], zones, map, areaMap)
        addFrom(spot, db, "GetObject", quest.finishedBy[2], zones, map, areaMap)
    end
    return closed(spot, true)
end

-- F-028: Questie's quests before this one, asked of the client's done read
-- (client.questDone). preQuestGroup: every one must be done; preQuestSingle:
-- one is enough. true only when the reads say so; a read that gives
-- nothing is not known, and not known is never "missing".
local function prereqMissing(client, quest)
    local group = quest.preQuestGroup
    if type(group) == "table" then
        for _, id in ipairs(group) do
            if ask(client, "questDone", id) == false then return true end
        end
    end
    local single = quest.preQuestSingle
    if type(single) == "table" and #single > 0 then
        local allNo = true
        for _, id in ipairs(single) do
            if ask(client, "questDone", id) ~= false then allNo = false end
        end
        if allNo then return true end
    end
    return nil
end

-- The names of the items a quest needs first that you carry none of and
-- that Questie has no source for (A2-12 (a)); nil for none.
local function needsFirst(client, db, quest)
    local list = quest.requiredSourceItems
    if type(list) ~= "table" then return nil end
    local out, seen = {}, {}
    for _, id in ipairs(list) do
        if type(id) == "number" and id > 0 and not seen[id] then
            seen[id] = true
            local count = ask(client, "itemCount", id)
            local item = call(db, "GetItem", id)
            local npcs, objects = itemDrops(db, id)
            if count == 0 and #npcs == 0 and #objects == 0 and type(item) == "table"
                and type(item.name) == "string" and item.name ~= "" then
                out[#out + 1] = item.name
            end
        end
    end
    if #out == 0 then return nil end
    return out
end

-- The quest's dungeon from the resolver handed in, or nil.
local function dungeonName(dungeonOf, id)
    if type(dungeonOf) ~= "function" then return nil end
    local ok, name = pcall(dungeonOf, id)
    if ok and type(name) == "string" and name ~= "" then return name end
    return nil
end

function N.QuestiePlaces(client, rows, map, dungeonOf)
    if type(rows) ~= "table" then return nil end
    local db = ask(client, "questieModule", "QuestieDB")
    -- Before Questie has loaded its data the module is there but empty.
    if type(db) ~= "table" or type(db.GetQuest) ~= "function" then return nil end
    local zones = ask(client, "questieModule", "ZoneDB")
    local places, areaMap = {}, {}
    for _, row in ipairs(rows) do
        local ok, entry = pcall(function()
            local quest = call(db, "GetQuest", row.id)
            if type(quest) ~= "table" then return nil end
            local e = { objectives = {} }
            if type(quest.ObjectiveData) == "table" then
                for i in ipairs(row.objectives or {}) do
                    if quest.ObjectiveData[i] ~= nil then
                        e.objectives[i] = objectiveSpot(db, zones, quest.ObjectiveData[i], map, areaMap)
                    end
                end
            end
            e.turnIn = turnInSpot(db, zones, quest, map, areaMap)
            -- F-028: how many objectives Questie says the quest has, and
            -- whether a quest before it is read as not done.
            if type(quest.ObjectiveData) == "table" then e.objectiveCount = #quest.ObjectiveData end
            e.prereqMissing = prereqMissing(client, quest)
            e.needs = needsFirst(client, db, quest)
            e.dungeon = dungeonName(dungeonOf, row.id)
            return e
        end)
        if ok and entry then places[row.id] = entry end
    end
    return places
end

-- The log rows as one text: two logs with the same text need no new
-- places. nil for no rows.
local function signature(rows)
    if type(rows) ~= "table" then return nil end
    local parts = {}
    for _, row in ipairs(rows) do
        parts[#parts + 1] = tostring(row.id) .. (row.complete and " c" or "") .. (row.failed and " f" or "")
        for _, o in ipairs(row.objectives) do
            parts[#parts + 1] = (o.done and "+" or "-") .. (o.text or "")
        end
    end
    return table.concat(parts, "\n")
end

-- The picked objective's points to the nodeRest module (Nav/NodeRest.lua
-- Watch "quest"); none for a turn-in, words, or no step.
local function watchQuest(rest, picked, places)
    if type(rest) ~= "table" or type(rest.Watch) ~= "function" then return end
    local points
    if type(picked) == "table" and picked.turnIn ~= true and picked.objective ~= nil
        and picked.place ~= nil and type(places) == "table" then
        local p = places[picked.quest]
        local spot
        if type(p) == "table" and type(p.objectives) == "table" then spot = p.objectives[picked.objective] end
        if type(spot) == "table" and type(spot.points) == "table" then points = spot.points end
    end
    pcall(rest.Watch, "quest", points)
end

-- A1-27: the zone of a quest's step, from the map of its spot's first
-- point (Questie's ZoneDB uiMapID, read above), or of its point on
-- another map. The turn-in for a complete quest, else its first open
-- objective with a place. nil: not known (the quest is never left out).
local function spotMap(spot)
    if type(spot) ~= "table" then return nil end
    if type(spot.points) == "table" then
        local pt = spot.points[1]
        if type(pt) == "table" and pt.map ~= nil then return pt.map end
    end
    if type(spot.away) == "table" then return spot.away.map end
    return nil
end

function N.QuestZone(row, places)
    if type(row) ~= "table" or type(places) ~= "table" then return nil end
    local p = places[row.id]
    if type(p) ~= "table" then return nil end
    if row.complete == true then return spotMap(p.turnIn) end
    if type(p.objectives) ~= "table" or type(row.objectives) ~= "table" then return nil end
    for i, o in ipairs(row.objectives) do
        if not (type(o) == "table" and o.done == true) then
            local map = spotMap(p.objectives[i])
            if map ~= nil then return map end
        end
    end
    return nil
end

-- A1-27: N.ZoneRows(rows, places, hereZone, zones, fromQuestie) -> mine, rest
--   mine: the rows in the selected zones (and those with no known zone);
--   rest: the others when nav.zonesFirst is on, to be taken after mine;
--   nil when left out. zones is the zone filter module (Selected, Seed,
--   Order); without one, every row is mine. With nothing saved yet, the
--   zone the player stands in (hereZone) and the log's quest zones are
--   seeded first (Flow N.FirstZones); no seed unless Questie's own places
--   were read (fromQuestie true: learned spots alone are only some of the
--   log's zones, and the seed is never redone) and hereZone is known.
function N.ZoneRows(rows, places, hereZone, zones, fromQuestie)
    if type(rows) ~= "table" or type(zones) ~= "table" or type(zones.Order) ~= "function" then return rows, nil end
    local function zoneOfRow(row) return N.QuestZone(row, places) end
    local ZF = N.ZoneFilter
    if fromQuestie == true and places ~= nil and hereZone ~= nil and type(ZF) == "table" and type(zones.Selected) == "function"
        and type(zones.Seed) == "function" then
        local okS, sel = pcall(zones.Selected)
        if okS and sel == nil then
            local _, summary = ZF.Order(rows, nil, false, zoneOfRow)
            pcall(zones.Seed, ZF.FirstZones(summary, hereZone))
        end
    end
    local okO, ordered, _, _, own = pcall(zones.Order, rows, zoneOfRow)
    if not okO or type(ordered) ~= "table" or type(own) ~= "number" then return rows, nil end
    local mine, rest = {}, {}
    for i, row in ipairs(ordered) do
        if i <= own then mine[#mine + 1] = row else rest[#rest + 1] = row end
    end
    if #rest == 0 then return mine, nil end
    return mine, rest
end

-- F8 (b1): N.HiddenRows(rows, isHidden) -> rows   pure
--   The rows with the steps the player hid passed over: a hidden objective
--   (key "q:<id>:<i>") counts as done, a quest whose every objective is
--   then done (and is not complete) is left out, and a complete quest
--   whose hand-in ("q:<id>:in") is hidden is left out. New tables; rows is
--   not changed. isHidden not a function: rows as they are.
function N.HiddenRows(rows, isHidden)
    if type(rows) ~= "table" or type(isHidden) ~= "function" then return rows end
    local function hidden(key)
        local ok, v = pcall(isHidden, key)
        return ok and v == true
    end
    local out = {}
    for _, row in ipairs(rows) do
        if type(row) == "table" then
            local id = tostring(row.id)
            if row.complete == true then
                if not hidden("q:" .. id .. ":in") then out[#out + 1] = row end
            else
                local copy = { id = row.id, title = row.title, complete = row.complete, failed = row.failed,
                               objectives = {} }
                local left = false
                local objectives = row.objectives
                if type(objectives) ~= "table" then objectives = {} end
                for i, o in ipairs(objectives) do
                    local done = type(o) == "table" and o.done == true
                    if not done and hidden("q:" .. id .. ":" .. tostring(i)) then done = true end
                    if not done then left = true end
                    local text = nil
                    if type(o) == "table" then text = o.text end
                    copy.objectives[i] = { text = text, done = done }
                end
                if left or #copy.objectives == 0 then out[#out + 1] = copy end
            end
        end
    end
    return out
end

function N.QuestWatch(client, opts)
    local zoneFirst = type(opts) == "table" and type(opts.zoneFirst) == "function" and opts.zoneFirst or nil
    local learned = type(opts) == "table" and type(opts.learned) == "function" and opts.learned or nil
    local tripOf = type(opts) == "table" and type(opts.trip) == "function" and opts.trip or nil
    local zonesOf
    if type(opts) == "table" and type(opts.zones) == "function" then zonesOf = opts.zones end
    if zonesOf == nil then zonesOf = function() return ns.zoneFilter end end
    local storeOf
    if type(opts) == "table" and type(opts.store) == "function" then storeOf = opts.store end
    if storeOf == nil then storeOf = function() return ns.store end end
    local pickOf
    if type(opts) == "table" and type(opts.pick) == "function" then pickOf = opts.pick end
    if pickOf == nil then pickOf = function() return ns.questPick end end
    -- A2-12 (a): the quest's dungeon; the add-on's own index when none is
    -- handed in (the arrow hands none).
    local dungeonOf = nil
    if type(opts) == "table" and type(opts.dungeonOf) == "function" then dungeonOf = opts.dungeonOf end
    if dungeonOf == nil then
        dungeonOf = function(id)
            local dv = ns.dungeonVisit
            if type(dv) ~= "table" or type(dv.DungeonOf) ~= "function" then return nil end
            return dv.DungeonOf(id)
        end
    end
    local Q = N.QuestSource
    local rows, places, map
    -- A1-27: whether Questie's own places were read (not learned ones alone).
    local fromQuestie = false
    local stale, waited, since = true, 0, 0
    local last = {}

    local function refresh() stale = true end

    -- F8 (a): the quest the player picked in the arrow menu, when it is
    -- still in the log; one that left it is forgotten.
    local function pickedQuest()
        local okP, pick = pcall(pickOf)
        if not okP or type(pick) ~= "table" or type(pick.Chosen) ~= "function" then return nil end
        local okC, id = pcall(pick.Chosen)
        if not okC or id == nil then return nil end
        for _, row in ipairs(rows) do
            if row.id == id and row.failed ~= true then return id end
        end
        if type(pick.Point) == "function" then pcall(pick.Point, nil) end
        return nil
    end

    -- A1-27: the rows of the selected zones, and the rest when they come
    -- after (nil when left out).
    -- F8 (b1): the log with the steps the player hid passed over.
    local function visible()
        local HS = N.HiddenSteps
        local okS, store = pcall(storeOf)
        if not okS or store == nil or type(HS) ~= "table" or type(HS.IsHidden) ~= "function" then return rows end
        return N.HiddenRows(rows, function(key) return HS.IsHidden(store, key) end)
    end

    local function zoneSplit(hereZone, shown)
        local okZ, zones = pcall(zonesOf)
        if not okZ then zones = nil end
        return N.ZoneRows(shown, places, hereZone, zones, fromQuestie)
    end

    local function step()
        local at = ask(client, "position")
        local here = {}
        if type(at) == "table" then here.map, here.x, here.y = at.map, at.x, at.y end
        if here.map ~= map then stale = true end
        if places == nil then
            waited = waited + 1
            if waited >= N.QUEST_RETRY_STEPS then stale = true end
        end
        since = since + 1
        if not stale and since >= N.QUEST_REREAD_STEPS then
            since = 0
            if signature(N.QuestLogRows(client)) ~= signature(rows) then stale = true end
        end
        if stale then
            stale, waited, since, map = false, 0, 0, here.map
            rows = N.QuestLogRows(client)
            places = nil
            if rows then places = N.QuestiePlaces(client, rows, map, dungeonOf) end
            fromQuestie = places ~= nil
            local QS = N.QuestSpots
            if rows and learned and QS then
                local okL, book = pcall(learned)
                local mine = okL and QS.Places(book, rows, map) or nil
                places = QS.Merge(places, mine)
            end
        end
        last = {}
        if rows == nil then return nil end
        local zone = ask(client, "zone")
        here.cont = type(zone) == "table" and zone.cont or nil
        if type(zone) == "table" then here.zone = zone.zone end
        if here.map ~= nil then
            local size = ask(client, "mapSize", here.map)
            if type(size) == "table" then here.size = { w = size.w, h = size.h } end
        end
        -- Which quest the player follows is asked on every step: one cheap
        -- read, so a change shows on the next step with no event needed.
        -- The log and the places stay as read until said to have changed.
        local focus = ask(client, "questFocus")
        local zf
        if zoneFirst then
            local okZ, v = pcall(zoneFirst)
            if okZ then zf = v end
        end
        -- A1-24 (lead section 739): the route planned by itself takes this,
        -- the quest arrow's own pick's place in the step chain, when the
        -- player has it walked (Nav/TripRoute.lua AutoStep).
        -- F8 (a): the picked quest first, before the route's own step.
        local chosen = pickedQuest()
        if chosen ~= nil then
            local nodeRest, resting = ns.nodeRest, nil
            if type(nodeRest) == "table" and type(nodeRest.Resting) == "function" then resting = nodeRest.Resting end
            local pickedStep, how = Q.Pick(visible(), places, here, { quest = chosen },
                { zoneFirst = zf, resting = resting })
            if pickedStep ~= nil and how == "picked" then
                watchQuest(nodeRest, pickedStep, places)
                last = { quest = pickedStep.quest, from = "chosen" }
                return pickedStep
            end
        end
        local trip
        if tripOf then
            local okT, v = pcall(tripOf)
            if okT then trip = v end
        end
        if type(trip) == "table" and type(trip.AutoStep) == "function" then
            local okA, auto = pcall(trip.AutoStep)
            if okA and type(auto) == "table" then
                watchQuest(ns.nodeRest, nil, nil)
                last = { quest = auto.quest, from = "route" }
                return auto
            end
        end
        -- Parity row A1-21 (Flow Modules/Nav/Nav.lua:4454-4477 at
        -- b657e6e5): a quest point just looted at rests (Nav/NodeRest.lua)
        -- and the pick passes it over; the picked objective's points are
        -- handed to it, so a loot window there rests the nearest.
        local rest = ns.nodeRest
        local resting
        if type(rest) == "table" and type(rest.Resting) == "function" then resting = rest.Resting end
        if type(focus) ~= "table" then focus = nil end
        local pickOpts = { zoneFirst = zf, resting = resting }
        local mine, others = zoneSplit(here.zone, visible())
        local picked, from = Q.Pick(mine, places, here, focus, pickOpts)
        if picked == nil and others ~= nil then picked, from = Q.Pick(others, places, here, focus, pickOpts) end
        watchQuest(rest, picked, places)
        last = { quest = picked and picked.quest or nil, from = from }
        return picked
    end

    -- What the last step was made from, for the arrow's own report: how
    -- many log rows (nil: the log was not read), whether Questie gave
    -- places, the map, the quest of the step and where it came from.
    local function state()
        return { rows = rows and #rows or nil, places = places ~= nil, map = map,
                 quest = last.quest, from = last.from }
    end

    return { step = step, refresh = refresh, state = state }
end
