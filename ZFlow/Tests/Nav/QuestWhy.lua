local _, ns = ...

-- FLOW-PARITY A2-12 (a) (lead section 1094; Zen-3's PLAN A2-12, from-zen
-- RESULTS ~:13056-13062; Flow Modules/Nav/Goals.lua b657e6e5:488-524
-- ns.quests.Unplaced): a step with no place says why, in our own words,
-- from real reads only:
--   inside a dungeon        the quest's dungeon, from the dungeon index the
--                           player's own Questie built (handed in)
--   from battlegrounds      the objective's own game text names a mark of
--                           honor
--   needs something first   Questie's required source items the player
--                           carries none of (a read of 0) and that Questie
--                           has no source for either
--   on another map / not known, as before.
-- One Q.Why serves the arrow's worded step (Q.Pick rule 3) and the route's
-- "Not on the route" list (T.Stops). Made-up quests, items and dungeon.
-- Fails before: the words were only "location unknown" / "on another map".

local N = ns.Nav
local T = {}

local function Q() return N.QuestSource end

local function row(id, text)
    return { id = id, title = "Quest " .. id, objectives = { { text = text or "Thing: 0/1", done = false } } }
end

-- ------------------------------------------------------------------ pure
T["quest why A2-12: each reason in its own words, in order"] = function(t)
    if type(Q().Why) ~= "function" then return t.ok(false, "no QuestSource.Why") end
    local here = { map = 1411 }
    local r = row(1)
    local w, kind = Q().Why(r, 1, nil, { dungeon = "Stone Halls" }, here)
    t.eq({ w, kind }, { Q().WHY_DUNGEON:format("Stone Halls"), "dungeon" })
    w, kind = Q().Why(row(2, "Mark of Honor: 0/3"), 1, nil, nil, here)
    t.eq({ w, kind }, { Q().WHY_BATTLEGROUND, "battleground" })
    w, kind = Q().Why(r, 1, nil, { needs = { "Old Key" } }, here)
    t.eq({ w, kind }, { Q().WHY_NEEDS:format("Old Key"), "needs" })
    w = Q().Why(r, 1, nil, { needs = { "Old Key", "Blue Gem", "Rope" } }, here)
    t.eq(w, Q().WHY_NEEDS:format("Old Key, Blue Gem and Rope"))
    w, kind = Q().Why(r, 1, { elsewhere = true }, nil, here)
    t.eq({ w, kind }, { Q().ELSEWHERE, "elsewhere" })
    w, kind = Q().Why(r, 1, { elsewhere = true }, nil, {})
    t.eq({ w, kind }, { Q().UNKNOWN_PLACE, "unknown" }, "elsewhere only while your map is known")
    w, kind = Q().Why(r, 1, nil, nil, here)
    t.eq({ w, kind }, { Q().UNKNOWN_PLACE, "unknown" })
    -- The dungeon is said first: a dungeon quest's place is inside it.
    w = Q().Why(row(3, "Mark of Honor: 0/3"), 1, { elsewhere = true }, { dungeon = "Stone Halls", needs = { "Old Key" } },
        here)
    t.eq(w, Q().WHY_DUNGEON:format("Stone Halls"))
    -- A turn-in has no objective text: no battleground reason from it.
    w = Q().Why(row(2, "Mark of Honor: 0/3"), nil, nil, nil, here)
    t.eq(w, Q().UNKNOWN_PLACE)
    t.ok(not Q().WHY_DUNGEON:find("Flow", 1, true) and not Q().WHY_NEEDS:find("Flow", 1, true)
        and not Q().WHY_BATTLEGROUND:find("Flow", 1, true), "no line names Flow")
end

T["quest why A2-12: the arrow's worded step carries the reason as its last line"] = function(t)
    if type(Q().Why) ~= "function" then return t.ok(false, "no QuestSource.Why") end
    local rows = { row(10, "Ogre slain: 0/1") }
    local places = { [10] = { objectives = {}, dungeon = "Stone Halls" } }
    local step = Q().Pick(rows, places, { map = 1411, x = 0.5, y = 0.5 })
    t.ok(type(step) == "table" and step.still == true, "words only")
    if type(step) ~= "table" or type(step.lines) ~= "table" then return end
    t.eq(step.lines[#step.lines], Q().WHY_DUNGEON:format("Stone Halls"))
    local plain = Q().Pick(rows, { [10] = { objectives = {} } }, { map = 1411, x = 0.5, y = 0.5 })
    t.eq(plain.lines[#plain.lines], Q().UNKNOWN_PLACE, "nothing read: as before")
end

T["quest why A2-12: the route's left list says the reason; other unplaced steps as before"] = function(t)
    if type(Q().Why) ~= "function" then return t.ok(false, "no QuestSource.Why") end
    local TR = N.TripRoute
    local rows = { row(10, "Ogre slain: 0/1"), row(11, "Mark of Honor: 0/3"), row(12, "Herbs: 0/4") }
    local places = { [10] = { objectives = {}, dungeon = "Stone Halls" }, [11] = { objectives = {} },
                     [12] = { objectives = {} } }
    local _, left = TR.Stops(rows, places, { map = 1411, x = 0.5, y = 0.5 })
    local by = {}
    for _, l in ipairs(left) do by[l.quest] = l.why end
    t.eq(by[10], Q().WHY_DUNGEON:format("Stone Halls"))
    t.eq(by[11], Q().WHY_BATTLEGROUND)
    t.eq(by[12], TR.NOT_HERE, "no reason read: the route's own words")
end

-- ----------------------------------------------------------- the reads
local function questie()
    local quests = {
        [20] = { ObjectiveData = { { Type = "object", Id = 5009 } }, requiredSourceItems = { 7101, 7102, 7103 } },
        [21] = { ObjectiveData = { { Type = "monster", Id = 9009 } } },
    }
    local items = {
        [7101] = { name = "Old Key" },                       -- no source: needed first
        [7102] = { name = "Blue Gem", npcDrops = { 9010 } }, -- has a source: not this reason
        [7103] = { name = "Rope" },                          -- carried: not needed
    }
    local db = {}
    function db.GetQuest(id) return quests[id] end
    function db:GetNPC() return nil end
    function db:GetObject() return nil end
    function db:GetItem(id) return items[id] end
    local mods = { QuestieDB = db, ZoneDB = {} }
    return function(name) return mods[name] end
end

T["quest why A2-12: the reads: what is needed first, and the dungeon handed in"] = function(t)
    if type(Q().Why) ~= "function" then return t.ok(false, "no QuestSource.Why") end
    local c = ns.make.fakeClient()
    c.setZone(1, 1411); c.setPosition(1411, 0.5, 0.5); c.setMapSize(1411, 1000, 500)
    c.questieModule = questie()
    c.setItemCount(7101, 0); c.setItemCount(7102, 0); c.setItemCount(7103, 1)
    local rows = { { id = 20, title = "Q20", objectives = { { text = "Crate: 0/1" } } },
                   { id = 21, title = "Q21", objectives = { { text = "Ogre slain: 0/1" } } } }
    local asked = {}
    local places = N.QuestiePlaces(c, rows, 1411, function(id)
        asked[#asked + 1] = id
        if id == 21 then return "Stone Halls" end
        return nil
    end)
    t.eq(places[20].needs, { "Old Key" })
    t.eq(places[20].dungeon, nil)
    t.eq(places[21].dungeon, "Stone Halls")
    t.eq(places[21].needs, nil)
    -- A count not read is not "none carried".
    local c2 = ns.make.fakeClient()
    c2.setZone(1, 1411); c2.setPosition(1411, 0.5, 0.5); c2.setMapSize(1411, 1000, 500)
    c2.questieModule = questie()
    local p2 = N.QuestiePlaces(c2, rows, 1411, function() error("test: the index raises") end)
    t.eq(p2[20].needs, nil, "no count read: nothing claimed")
    t.eq(p2[21].dungeon, nil, "a resolver that raises: no dungeon")
end

T["quest why A2-12: no Questie: the words as before"] = function(t)
    if type(Q().Why) ~= "function" then return t.ok(false, "no QuestSource.Why") end
    local c = ns.make.fakeClient()
    c.setZone(1, 1411); c.setPosition(1411, 0.5, 0.5); c.setMapSize(1411, 1000, 500)
    c.questLog = function() return { { id = 21, title = "Q21", objectives = { { text = "Ogre slain: 0/1" } } } } end
    local w = N.QuestWatch(c, { dungeonOf = function() return "Stone Halls" end })
    local step = w.step()
    t.ok(type(step) == "table" and type(step.lines) == "table", "a worded step")
    if type(step) == "table" and type(step.lines) == "table" then
        t.eq(step.lines[#step.lines], Q().UNKNOWN_PLACE, "no Questie read: nothing claimed")
    end
end

T["quest why A2-12 e2e: the quest watch hands the dungeon index in"] = function(t)
    if type(Q().Why) ~= "function" then return t.ok(false, "no QuestSource.Why") end
    local c = ns.make.fakeClient()
    c.setZone(1, 1411); c.setPosition(1411, 0.5, 0.5); c.setMapSize(1411, 1000, 500)
    c.questieModule = questie()
    c.questLog = function() return { { id = 21, title = "Q21", objectives = { { text = "Ogre slain: 0/1" } } } } end
    local w = N.QuestWatch(c, { dungeonOf = function(id) if id == 21 then return "Stone Halls" end end })
    local step = w.step()
    t.ok(type(step) == "table" and type(step.lines) == "table", "a worded step")
    if type(step) == "table" and type(step.lines) == "table" then
        t.eq(step.lines[#step.lines], Q().WHY_DUNGEON:format("Stone Halls"))
    end
end

-- The arrow builds its quest watch with no dungeonOf (UI/Arrow.lua, the
-- lead's): the watch asks the add-on's own dungeon index then
-- (ns.dungeonVisit DungeonOf). Stands in for Z-Flow's own function only,
-- restored after.
T["quest why A2-12: with none handed in, the add-on's dungeon index is asked"] = function(t)
    if type(Q().Why) ~= "function" then return t.ok(false, "no QuestSource.Why") end
    local dv = ns.dungeonVisit
    t.ok(type(dv) == "table" and type(dv.DungeonOf) == "function", "the dungeon visit module gives DungeonOf")
    if type(dv) ~= "table" or type(dv.DungeonOf) ~= "function" then return end
    local real = dv.DungeonOf
    dv.DungeonOf = function(id) if id == 21 then return "Stone Halls" end end
    local ok, err = pcall(function()
        local c = ns.make.fakeClient()
        c.setZone(1, 1411); c.setPosition(1411, 0.5, 0.5); c.setMapSize(1411, 1000, 500)
        c.questieModule = questie()
        c.questLog = function() return { { id = 21, title = "Q21", objectives = { { text = "Ogre slain: 0/1" } } } } end
        local step = N.QuestWatch(c, {}).step()
        local last = nil
        if type(step) == "table" and type(step.lines) == "table" then last = step.lines[#step.lines] end
        t.eq(last, Q().WHY_DUNGEON:format("Stone Halls"))
    end)
    dv.DungeonOf = real
    t.ok(ok, tostring(err))
end

-- Lazy's N1 on 19e0a78c (lead section 1097): the dungeon words ask the
-- player to plan the run; nothing goes there by itself.
T["quest why A2-12: the dungeon words say to plan a run"] = function(t)
    if type(Q().Why) ~= "function" then return t.ok(false, "no QuestSource.Why") end
    t.eq(Q().WHY_DUNGEON, "inside %s: plan a dungeon run to go there")
end

return T
