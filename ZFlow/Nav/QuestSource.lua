local _, ns = ...
-- Z-Flow quest source (S43): which of the player's own quests the quest
-- arrow points at. Pure: plain tables in, a step or nil out; nothing handed
-- in is changed, nothing is remembered. No quest, place or route data is
-- authored here: the rows are the player's quest log and the places are
-- what the reader (Nav/QuestRead.lua) was given at runtime.
--
-- Q.Pick(rows, places, here, focus, opts) -> step or nil
--   rows    the quest log, in its own order:
--           { { id, title, complete, failed, objectives = { { text, done } } } }
--           complete: a plain true when the quest is ready to hand in.
--           failed: a plain true; such a quest is never a step.
--   places  { [id] = { objectives = { [i] = spot }, turnIn = spot } } or nil
--           spot = { points = { { map, x, y } }, elsewhere = bool, name, away }
--           away: one point on another map, { map, x, y }, or absent
--           points are on the map the reader was asked for, x and y shares
--           0..1. elsewhere: a place is known, on another map only. name
--           (turnIn only): who takes the quest in, when that is known.
--           Anything absent is "not known".
--   here    { map, x, y, cont, size = { w, h } in yards or nil }
--           every field may be absent.
--   focus   { quest = id or nil, watched = { id, ... } or nil } or nil:
--           the quest the player picked out, and the watch list of the
--           player, as the client says them (client.questFocus). nil, or a
--           table with neither, is "the player picked nothing".
--   opts    { zoneFirst = bool or nil, resting = fn or nil } or nil.
--           zoneFirst (lead section 187, the setting N.LEAVING_SETTING):
--           only a plain false changes anything: rules 1 to 3 give way to
--           the log order, below. resting(pt) (parity row A1-21, Flow
--           Modules/Nav/Nav.lua:4454-4467 at b657e6e5 N:NearestSpot):
--           a plain true passes that objective point over (just looted
--           there, Nav/NodeRest.lua); turn-in points are never passed over.
--
-- The quest the player picked out comes first (section 131). When
-- focus.quest is a quest in the log that is not failed and has something
-- left, the step is that quest's and no other quest is looked at:
--   its nearest unfinished objective on the map the player is on; for a
--   complete quest the nearest point where it is handed in; else words
--   only for that quest, as in rule 3.
-- A picked quest that is not in the log (handed in, abandoned), is failed,
-- or has nothing left gives no step of its own.
-- Then, when focus.watched names quests that are in the log, rules 1 to 3
-- are asked of those quests alone; when that gives no step, of the whole
-- log. With no focus the answer is that of rules 1 to 3 on the whole log.
--
-- Rules 1 to 3, the first that gives a step:
--   1. the nearest point of an unfinished objective, on the map the player
--      is on, of a quest that is neither complete nor failed;
--   2. the nearest point where a complete quest is handed in, on that map;
--   3. the first quest in the log with something left to do. When its
--      spot has an `away` point (on another map, S44) that is its place:
--      { quest, objective, turnIn, label, detail, place = { map, x, y } }.
--      Else words only (no place, so no needle); its last line is
--      Q.Why's, below.
--   nil when the log has no such quest.
-- With opts.zoneFirst a plain false, rules 1 to 3 are not asked: the step
-- is that of the first quest (of the watched, then of the log) with
-- something left, as for a picked quest (its nearest point on this map
-- when it has one, else its away point or words), even when that leads
-- off this map. The picked quest comes first as before.
-- Nearest is in yards when here.size is known, else in map shares. With the
-- player's x, y not known a point cannot be chosen, so rule 3 answers.
--
--   step with a place: { quest = id, objective = i or nil, turnIn = bool,
--                        label = title, detail = line,
--                        place = { cont, map, x, y } }
--   step without:      { quest, objective, turnIn, label, detail,
--                        lines = { title, line, why }, still = true }
--   the shape Arrow.GuideSource takes as given.quest. detail is the
--   objective's own text, or Q.TurnInLine(name) for a turn-in.
--
-- Q.Why(row, i, spot, facts, here) -> words, kind (FLOW-PARITY A2-12 (a),
-- lead section 1094; Flow Modules/Nav/Goals.lua b657e6e5:488-524
-- ns.quests.Unplaced, in our own words): why a step has no place, from
-- real reads only, the first that holds:
--   "dungeon"       facts.dungeon, the quest's dungeon as the player's own
--                   Questie index files it (Nav/QuestRead.lua QuestiePlaces
--                   is handed the resolver): Q.WHY_DUNGEON
--   "battleground"  objective i's own game text names a mark of honor:
--                   Q.WHY_BATTLEGROUND
--   "elsewhere"     spot.elsewhere while here.map is known: Q.ELSEWHERE
--   "needs"         facts.needs, items the quest needs first that you
--                   carry none of and Questie has no source for: Q.WHY_NEEDS
--   "unknown"       Q.UNKNOWN_PLACE
--   facts is the quest's places entry (places[id]); nil is "nothing read".
--   One Why serves the worded step here and the route's left list
--   (Nav/TripRoute.lua T.Stops).
ns.Nav = ns.Nav or {}
local N = ns.Nav
local Q = {}
N.QuestSource = Q

-- The setting row the quest arrow's source is switched by. The row is the
-- lead's to add to Settings/Model.lua: bool, on by default.
Q.SETTING = "quest.arrow"

-- Player-visible words, authored here.
Q.UNKNOWN_PLACE = "location unknown"
Q.ELSEWHERE = "on another map"
-- A2-12 (a): why a step has no place, when a read says so.
Q.WHY_DUNGEON = "inside %s: plan a dungeon run to go there"
Q.WHY_BATTLEGROUND = "won in battlegrounds, not found at a place"
Q.WHY_NEEDS = "first get %s; where to find it is not known yet"
-- The game's own words for a battleground mark, as an objective names it.
Q.BG_MARK = "mark of honor"
Q.TURN_IN = "Turn in"
Q.TURN_IN_TO = "Turn in: %s"
-- F-028: a turn-in that may not be ready is held, in words, and says why.
Q.HELD_LINE = "Turn-in held: %s"
Q.HELD_NOT_READ = "objectives not read yet"
Q.HELD_PREREQ = "a quest before it is not done"

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function Q.TurnInLine(name)
    if type(name) == "string" and name ~= "" then return Q.TURN_IN_TO:format(name) end
    return Q.TURN_IN
end

local function usable(row)
    return type(row) == "table" and row.id ~= nil and type(row.title) == "string" and row.failed ~= true
end

function Q.HeldLine(why) return Q.HELD_LINE:format(tostring(why)) end

-- F-028: why a complete quest's turn-in is held, or nil when it is ready.
-- An empty objective list is ready only when Questie says the quest has
-- no objectives (places[id].objectiveCount == 0); an objective with no
-- text has not been read yet; places[id].prereqMissing (a quest before it
-- read as not done) holds it too. A row with no objectives list at all is
-- taken as given.
function Q.TurnInHold(row, places)
    if type(row) ~= "table" or row.complete ~= true then return nil end
    local p = type(places) == "table" and places[row.id] or nil
    if type(p) ~= "table" then p = nil end
    local list = row.objectives
    if type(list) == "table" then
        if #list == 0 then
            if not (p and p.objectiveCount == 0) then return Q.HELD_NOT_READ end
        else
            for _, o in ipairs(list) do
                if type(o) ~= "table" or type(o.text) ~= "string" or o.text == "" then return Q.HELD_NOT_READ end
            end
        end
    end
    if p and p.prereqMissing == true then return Q.HELD_PREREQ end
    return nil
end

-- The step of a held turn-in: words only, no place, so no needle.
local function heldStep(row, why)
    local line = Q.HeldLine(why)
    return { quest = row.id, objective = nil, turnIn = true, held = true, label = row.title, detail = line,
             lines = { row.title, line }, still = true }
end

-- The objectives of a row still to do: { { i, text } }.
local function open(row)
    local out = {}
    if type(row.objectives) ~= "table" then return out end
    for i, o in ipairs(row.objectives) do
        if type(o) == "table" and o.done ~= true then
            out[#out + 1] = { i = i, text = type(o.text) == "string" and o.text or nil }
        end
    end
    return out
end

local function spotOf(places, id, i)
    local p = type(places) == "table" and places[id] or nil
    if type(p) ~= "table" then return nil end
    local spot
    if i == nil then spot = p.turnIn
    elseif type(p.objectives) == "table" then spot = p.objectives[i] end
    return type(spot) == "table" and spot or nil
end

-- The nearest point of a spot on the player's map: the point and how far,
-- squared (yards with a size, else shares).
-- skip(pt) a plain true: that point is passed over (resting).
-- Every point resting: nil, and the pick moves on to another objective
-- or quest until one grows back (Zen CHANGES-2 nit (c)).
local function nearest(spot, here, skip)
    if type(spot) ~= "table" or type(spot.points) ~= "table" then return nil end
    local w, h = 1, 1
    if type(here.size) == "table" and finite(here.size.w) and finite(here.size.h) then
        w, h = here.size.w, here.size.h
    end
    local best, bestD
    for _, pt in ipairs(spot.points) do
        local usable = type(pt) == "table" and pt.map == here.map and finite(pt.x) and finite(pt.y)
        if usable and type(skip) == "function" then
            local ok, resting = pcall(skip, pt)
            if ok and resting == true then usable = false end
        end
        if usable then
            local dx, dy = (pt.x - here.x) * w, (pt.y - here.y) * h
            local d = dx * dx + dy * dy
            if not best or d < bestD then best, bestD = pt, d end
        end
    end
    return best, bestD
end

-- A1-09: an objective with more than one point (spawns spread over a
-- place) is an area; Arrow.GuideSource says Arrow.AREA_TEXT within
-- N.AREA_YARDS of its nearest point. The step carries that radius, so
-- Guide reports the player here in the area band and the arrow view
-- enters its ring state there. A turn-in is never an area.
local function placed(row, i, detail, pt, here, spot)
    local step = { quest = row.id, objective = i, turnIn = i == nil, label = row.title, detail = detail,
                   place = { cont = here.cont, map = pt.map, x = pt.x, y = pt.y } }
    if i ~= nil and type(spot) == "table" and type(spot.points) == "table" and #spot.points > 1 then
        step.area = true
        step.radius = N.AREA_YARDS
    end
    return step
end

-- Who takes a quest in, from its turn-in spot, or nil.
local function nameOf(spot)
    if type(spot) == "table" then return spot.name end
    return nil
end

-- "A", "A and B", "A, B and C".
local function andList(list)
    if #list == 1 then return list[1] end
    return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

local function names(v)
    local out = {}
    if type(v) ~= "table" then return out end
    for _, n in ipairs(v) do
        if type(n) == "string" and n ~= "" then out[#out + 1] = n end
    end
    return out
end

function Q.Why(row, i, spot, facts, here)
    if type(facts) ~= "table" then facts = {} end
    if type(here) ~= "table" then here = {} end
    if type(facts.dungeon) == "string" and facts.dungeon ~= "" then
        return Q.WHY_DUNGEON:format(facts.dungeon), "dungeon"
    end
    local o = nil
    if i ~= nil and type(row) == "table" and type(row.objectives) == "table" then o = row.objectives[i] end
    if type(o) == "table" and type(o.text) == "string" and o.text:lower():find(Q.BG_MARK, 1, true) then
        return Q.WHY_BATTLEGROUND, "battleground"
    end
    if here.map ~= nil and type(spot) == "table" and spot.elsewhere == true then return Q.ELSEWHERE, "elsewhere" end
    local needs = names(facts.needs)
    if #needs > 0 then return Q.WHY_NEEDS:format(andList(needs)), "needs" end
    return Q.UNKNOWN_PLACE, "unknown"
end

local function worded(row, i, detail, spot, here, places)
    -- S44 (lead section 173): a point on another map is the step's place,
    -- with no `still`, so the arrow can turn to it and ask for a way there
    -- (Nav/Travel.lua). Its continent is not known here and is left out.
    -- Only while the player's own map is known (section 175): with it not
    -- known, the words as before.
    local away = nil
    if here.map ~= nil and type(spot) == "table" then away = spot.away end
    if type(away) == "table" and away.map ~= nil and finite(away.x) and finite(away.y) then
        return { quest = row.id, objective = i, turnIn = i == nil, label = row.title, detail = detail,
                 place = { map = away.map, x = away.x, y = away.y } }
    end
    -- Why there is no place (A2-12 (a)); elsewhere only while the map the
    -- player is on is known.
    local facts = nil
    if type(places) == "table" then facts = places[row.id] end
    local why = Q.Why(row, i, spot, facts, here)
    local lines = { row.title }
    if detail ~= nil then lines[#lines + 1] = detail end
    lines[#lines + 1] = why
    return { quest = row.id, objective = i, turnIn = i == nil, label = row.title, detail = detail,
             lines = lines, still = true }
end

-- The step of one quest alone: its nearest unfinished objective on this
-- map, for a complete quest its nearest turn-in, else that quest in words.
-- nil when the quest has nothing left to do.
local function ofQuest(row, places, here, canPoint, skip)
    if row.complete == true then
        local why = Q.TurnInHold(row, places)
        if why then return heldStep(row, why) end
        local spot = spotOf(places, row.id, nil)
        local pt = canPoint and nearest(spot, here) or nil
        if pt then return placed(row, nil, Q.TurnInLine(spot.name), pt, here) end
        return worded(row, nil, Q.TurnInLine(nameOf(spot)), spot, here, places)
    end
    local todo = open(row)
    if #todo == 0 then return nil end
    if canPoint then
        local best, bestD
        for _, o in ipairs(todo) do
            local spot = spotOf(places, row.id, o.i)
            local pt, d = nearest(spot, here, skip)
            if pt and (not best or d < bestD) then
                best, bestD = placed(row, o.i, o.text, pt, here, spot), d
            end
        end
        if best then return best end
    end
    local o = todo[1]
    return worded(row, o.i, o.text, spotOf(places, row.id, o.i), here, places)
end

-- Rules 1 to 3 over these rows.
local function byRules(rows, places, here, canPoint, skip)
    if canPoint then
        -- 1. the nearest unfinished objective on this map.
        local best, bestD
        for _, row in ipairs(rows) do
            if usable(row) and row.complete ~= true then
                for _, o in ipairs(open(row)) do
                    local spot = spotOf(places, row.id, o.i)
                    local pt, d = nearest(spot, here, skip)
                    if pt and (not best or d < bestD) then
                        best, bestD = placed(row, o.i, o.text, pt, here, spot), d
                    end
                end
            end
        end
        if best then return best end
        -- 2. the nearest turn-in of a complete quest on this map.
        for _, row in ipairs(rows) do
            if usable(row) and row.complete == true and Q.TurnInHold(row, places) == nil then
                local spot = spotOf(places, row.id, nil)
                local pt, d = nearest(spot, here)
                if pt and (not best or d < bestD) then
                    best, bestD = placed(row, nil, Q.TurnInLine(spot.name), pt, here), d
                end
            end
        end
        if best then return best end
    end

    -- 3. words only: the first quest in the log with something left to do.
    for _, row in ipairs(rows) do
        if usable(row) then
            if row.complete == true then
                local why = Q.TurnInHold(row, places)
                if why then return heldStep(row, why) end
                local spot = spotOf(places, row.id, nil)
                return worded(row, nil, Q.TurnInLine(nameOf(spot)), spot, here, places)
            end
            local o = open(row)[1]
            if o then return worded(row, o.i, o.text, spotOf(places, row.id, o.i), here, places) end
        end
    end
    return nil
end

-- The log order (opts.zoneFirst a plain false): the step of the first
-- usable quest that has one.
local function byLog(rows, places, here, canPoint, skip)
    for _, row in ipairs(rows) do
        if usable(row) then
            local step = ofQuest(row, places, here, canPoint, skip)
            if step then return step end
        end
    end
    return nil
end

-- Answers the step, and where it came from: "picked" (the quest the
-- player picked out), "watched" (the watch list) or "log" (the whole
-- log). No step: nil alone.
function Q.Pick(rows, places, here, focus, opts)
    if type(rows) ~= "table" then return nil end
    here = type(here) == "table" and here or {}
    local canPoint = here.map ~= nil and finite(here.x) and finite(here.y)
    local order = byRules
    if type(opts) == "table" and opts.zoneFirst == false then order = byLog end
    local skip
    if type(opts) == "table" and type(opts.resting) == "function" then skip = opts.resting end

    if type(focus) == "table" then
        -- The quest the player picked out, when it is still to be done.
        if focus.quest ~= nil then
            for _, row in ipairs(rows) do
                if usable(row) and row.id == focus.quest then
                    local step = ofQuest(row, places, here, canPoint, skip)
                    if step then return step, "picked" end
                    break
                end
            end
        end
        -- Then the quests the player watches, before the rest of the log.
        if type(focus.watched) == "table" then
            local on = {}
            for _, id in ipairs(focus.watched) do on[id] = true end
            local mine = {}
            for _, row in ipairs(rows) do
                if type(row) == "table" and row.id ~= nil and on[row.id] then mine[#mine + 1] = row end
            end
            if #mine > 0 then
                local step = order(mine, places, here, canPoint, skip)
                if step then return step, "watched" end
            end
        end
    end
    local step = order(rows, places, here, canPoint, skip)
    if step then return step, "log" end
    return nil
end
