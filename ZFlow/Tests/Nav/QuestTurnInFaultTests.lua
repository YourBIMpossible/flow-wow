-- Owner fault 24 (2026-12-01, batch-21 install, tip 2e6633ad): standing in
-- the Charred Vale with Bloodfury Bloodline complete, the arrow said
-- "Turn in: Maggran Earthbinder / 29 yd N" — a phantom point ~29 yards away.
-- Maggran Earthbinder is at Sun Rock Retreat, Stonetalon Mountains. Cause
-- established from the code: Nav/QuestSpots.lua's learned book held a
-- turn-in spot recorded where the player stood (QS.Changes wrote one
-- whenever a complete quest left a log snapshot and the client's questDone
-- read did not answer a plain false — nil, "not known", counted as handed
-- in; the read is unverified on this client build), and QS.Merge let that
-- learned spot REPLACE the quest data's turn-in spot whenever the data
-- spot had no point on the player's map (QuestSpots better(): a learned
-- spot with a point here wins over a data spot without one). The data spot
-- was point-less on his map because the finisher's spawns live on another
-- map. The fix, per the owner's brief: a turn-in step's point is the
-- turn-in NPC's recorded place from the quest data; a learned spot never
-- supplies one, and a turn-in is recorded only when the client says plainly
-- it was handed in. Where the data has no place, the step says so honestly
-- instead of pointing at where the player happened to stand.
local _, ns = ...

local tests = {}
local N = ns.Nav

local function QS() return N.QuestSpots end

local function row(id, title, texts, complete)
    local r = { id = id, title = title, complete = complete == true, failed = false, objectives = {} }
    for i, text in ipairs(texts or {}) do r.objectives[i] = { text = text, done = complete == true } end
    return r
end

tests["turn-in fault: the data's turn-in spot stands over a learned spot at the player's feet"] = function(t)
    -- The data knows the finisher, but only on another map: no point here,
    -- an away point at the NPC's real place.
    local primary = { [6283] = { objectives = {},
        turnIn = { points = {}, elsewhere = true, name = "Maggran Earthbinder",
                   away = { map = 1412, x = 0.472, y = 0.612 } } } }
    -- The learned book holds a "hand-in" spot 29 yards from the player,
    -- written when the quest left a snapshot at the kill site.
    local learned = { [6283] = { objectives = {},
        turnIn = { points = { { map = 1411, x = 0.529, y = 0.5 } }, elsewhere = false } } }
    local m = QS().Merge(primary, learned)
    t.eq(m[6283].turnIn.points, {}, "no near point is invented for the turn-in")
    t.eq(m[6283].turnIn.away, { map = 1412, x = 0.472, y = 0.612 }, "the NPC's recorded place stands")
    t.eq(m[6283].turnIn.name, "Maggran Earthbinder", "the NPC's name stands")
end

tests["turn-in fault: a quest the data does not know gets no learned turn-in point"] = function(t)
    local learned = { [6283] = { objectives = { [1] = { points = { { map = 1411, x = 0.4, y = 0.4 } } } },
        turnIn = { points = { { map = 1411, x = 0.529, y = 0.5 } }, elsewhere = false } } }
    local m = QS().Merge({}, learned)
    t.eq(m[6283].turnIn, nil, "no turn-in spot: the step must say the place is not known")
    t.eq(m[6283].objectives[1].points[1].x, 0.4, "learned objective spots still fill in")
    local bare = QS().Merge(nil, learned)
    t.eq(bare[6283].turnIn, nil, "the same with no data places at all")
    t.eq(bare[6283].objectives[1].points[1].x, 0.4, "objectives still there")
end

tests["turn-in fault: a hand-in is recorded only when the client says plainly it happened"] = function(t)
    local before = { row(6283, "Bloodfury Bloodline", { "Bloodfury Ripper slain: 1/1" }, true) }
    t.eq(QS().Changes(before, {}), {}, "no answer from the client: nothing recorded")
    t.eq(QS().Changes(before, {}, function() return nil end), {}, "not known is not handed in")
    t.eq(QS().Changes(before, {}, function() return false end), {}, "the client says it was not handed in")
    t.eq(QS().Changes(before, {}, function() return true end),
        { { quest = 6283, objective = 0 } }, "a plain yes records the hand-in")
end

-- The owner's state end to end at the quest watch: the quest complete in
-- the log, the finisher's spawns on another map in the quest data, and the
-- learned book holding a spot where the player stands.
local function watch(t, withQuestie)
    local c = ns.make.fakeClient()
    c.setPosition(1411, 0.5, 0.5)
    c.setMapSize(1411, 1000, 500)
    c.setMapSize(1412, 1000, 500)
    c.setQuestLog({ { id = 6283, title = "Bloodfury Bloodline", complete = true,
        objectives = { { text = "Bloodfury Ripper slain: 1/1", done = true } } } })
    if withQuestie then
        local db = {}
        function db.GetQuest() return { finishedBy = { { "NPC", 11860 } } } end
        function db.GetNPC() return { name = "Maggran Earthbinder",
            spawns = { [99] = { { 47.2, 61.2 } } } } end
        local zones = {}
        function zones:GetUiMapIdByAreaId(area) if area == 99 then return 1412 end return nil end
        c.questieModule = function(name)
            if name == "QuestieDB" then return db end
            if name == "ZoneDB" then return zones end
            return nil
        end
    end
    local book = { [6283] = { [0] = { { map = 1411, x = 0.529, y = 0.5, n = 1 } } } }
    local w = N.QuestWatch(c, { learned = function() return book end })
    return w.step()
end

tests["turn-in fault: the watch's turn-in step points at the finisher's recorded place"] = function(t)
    local step = watch(t, true)
    t.ok(step ~= nil, "a step stands")
    if step == nil then return end
    t.eq(step.place and step.place.map, 1412, "the finisher's map, not the player's")
    t.ok(step.place ~= nil and math.abs(step.place.x - 0.472) < 0.001
        and math.abs(step.place.y - 0.612) < 0.001, "the finisher's recorded place")
    t.eq(step.detail, "Turn in: Maggran Earthbinder")
end

tests["turn-in fault: with no data place the turn-in step is honest words, no point"] = function(t)
    local step = watch(t, false)
    t.ok(step ~= nil, "a step stands")
    if step == nil then return end
    t.eq(step.place, nil, "no invented near point")
    local said = table.concat(step.lines or {}, " ")
    t.ok(said:find("Turn in", 1, true) ~= nil, "it still says the quest is to hand in")
    t.ok(said:find("location unknown", 1, true) ~= nil, "and that the place is not known")
end

return tests
