-- Tests for holding hard and elite quests off the solo route (C-12,
-- ZFlow/Nav/QuestHold.lua). Made-up levels, test only. Not tested in game.
local _, ns = ...

local tests = {}

local function held(over)
    local a = { level = 18, elite = false, myLevel = 18, grouped = false, on = true }
    for k, v in pairs(over or {}) do a[k] = v end
    return ns.Nav.QuestHold.Held(a)
end

tests["quest hold: the rule's numbers"] = function(t)
    t.eq(ns.Nav.QuestHold.HARD_ABOVE, 3)
    t.eq(ns.Nav.QuestHold.ELITE_SOLO_ABOVE, 3)
    t.eq(ns.Nav.QuestHold.SETTING, "nav.holdHard")
end

tests["quest hold: solo, a quest 3 levels above you is held until within 2"] = function(t)
    local h, why = held({ level = 21 })
    t.eq(h, true)
    t.eq(why, "hard: level 21, held until you are 19")
    t.eq((held({ level = 20 })), false)
end

tests["quest hold: solo, an elite quest is held until 3 levels above it"] = function(t)
    local h, why = held({ level = 17, elite = true })
    t.eq(h, true)
    t.eq(why, "elite: held until you are 20")
    t.eq((held({ level = 15, elite = true })), false)
end

tests["quest hold: grouped, nothing is held"] = function(t)
    t.eq((held({ level = 21, grouped = true })), false)
    t.eq((held({ level = 17, elite = true, grouped = true })), false)
end

tests["quest hold: setting off, nothing is held"] = function(t)
    t.eq((held({ level = 21, on = false })), false)
    t.eq((held({ level = 17, elite = true, on = false })), false)
end

tests["quest hold: an unknown tag or level is not held"] = function(t)
    local H = ns.Nav.QuestHold
    t.eq((H.Held({ level = 18, myLevel = 18 })), false)
    t.eq((H.Held({ elite = true, myLevel = 18 })), false)
    t.eq((H.Held({ level = 18, elite = true })), false)
    t.eq((ns.Nav.QuestHold.Held(nil)), false)
end

-- C-12, quests in the log (lead section 967 item 2): Flow's Goals.lua
-- :247-270. A hard quest is not held when every mob it needs is known and
-- within 2 levels of you; an elite quest is held until you are 3 above its
-- highest mob (the quest's level when its mobs' levels are not known).
-- Fails before: mobMax was not read; the log's quests were never held.
tests["quest hold C-12: the mobs' levels, as Flow"] = function(t)
    local h = held({ level = 21, mobMax = 19 })
    t.eq(h, false, "hard, but every mob within 2 of you")
    t.eq((held({ level = 21, mobMax = 21 })), true, "a mob 3 above you")
    t.eq((held({ level = 21 })), true, "mobs not known: the quest's level decides")
    local why
    h, why = held({ level = 20, elite = true, mobMax = 22, myLevel = 24 })
    t.eq({ h, why }, { true, ns.Nav.QuestHold.WHY_ELITE:format(25) }, "elite: 3 above its highest mob")
    t.eq((held({ level = 20, elite = true, mobMax = 22, myLevel = 25 })), false)
end

tests["quest hold C-12: a quest's facts from Questie: level, elite tag, highest mob"] = function(t)
    local H = ns.Nav.QuestHold
    t.eq(type(H.Facts), "function")
    if type(H.Facts) ~= "function" then return end
    local npcs = { [101] = { 19, 20 }, [102] = { 18, 18 } }
    local db = {}
    function db.QueryQuestSingle(id, field)
        if id ~= 9 then return nil end
        if field == "questLevel" then return 21 end
        if field == "objectives" then return { { { 101, "Wolves" } }, nil, { { 501, "Fangs" } } } end
        return nil
    end
    function db.QueryItemSingle(id, field)
        if id == 501 and field == "npcDrops" then return { 102 } end
        return nil
    end
    function db.QueryNPCSingle(id, field)
        local n = npcs[id]
        if not n then return nil end
        if field == "minLevel" then return n[1] end
        if field == "maxLevel" then return n[2] end
        return nil
    end
    function db.IsGroupQuest(id) return id == 9 end
    t.eq(H.Facts(db, 9), { level = 21, elite = true, mobMax = 20 })
    npcs[102] = nil
    t.eq(H.Facts(db, 9), { level = 21, elite = true }, "a mob's level not known: no mobMax")
    t.eq(H.Facts(db, 8), { elite = false }, "only the tag is known")
    t.eq(H.Facts(nil, 9), nil)
end

tests["trip route C-12: an objective step of a held log quest is held with the hold's words"] = function(t)
    local T = ns.Nav.TripRoute
    local rows = { { id = 9, title = "Wolves", complete = false, objectives = { { text = "Wolves: 0/8", done = false } } } }
    local holdOf = function(id) if id == 9 then return "hard: level 21, held until you are 19" end return nil end
    t.eq(T.Held({ quest = 9, objective = 1 }, rows, holdOf), "hard: level 21, held until you are 19")
    t.eq(T.Held({ quest = 9, objective = 1 }, rows), nil, "no hold given: not held")
    t.eq(T.Held({ quest = 9, objective = 1, kind = "pickup" }, rows, holdOf), nil, "only the log's own steps")
end

-- C-12 CHANGES-1 (Plexy, lead section 972): when the hard rule and the elite
-- rule both hold a quest, it is held until the higher of the two levels, and
-- the line says that one (Flow Goals.lua:265-270, held = max). Fails before:
-- the elite line came first and said the lower level.
tests["quest hold C-12: both rules hold: the higher level is said"] = function(t)
    local H = ns.Nav.QuestHold
    -- Elite, level 30, mobs at 20, you at 15: hard until 28, elite until 23.
    local h, why = held({ level = 30, elite = true, mobMax = 20, myLevel = 15 })
    t.eq({ h, why }, { true, H.WHY_HARD:format(30, 28) })
    -- Elite, level 20, mobs at 22, you at 18: not hard (2 above you), elite until 25.
    h, why = held({ level = 20, elite = true, mobMax = 22, myLevel = 18 })
    t.eq({ h, why }, { true, H.WHY_ELITE:format(25) })
    -- Both, elite the higher: level 22, mobs at 24, you at 19: hard until 20, elite until 27.
    h, why = held({ level = 22, elite = true, mobMax = 24, myLevel = 19 })
    t.eq({ h, why }, { true, H.WHY_ELITE:format(27) })
end

return tests
