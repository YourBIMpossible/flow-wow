local _, ns = ...

local tests = {}

-- A2-06, quests in the log (lead section 967 item 3): as Flow's Goals.lua
-- :904-908, a battleground quest already in the log is held off the route
-- too while the setting is off, not only the pick-ups. The kind is read
-- from the player's Questie (zoneOrSort, B.Is). Fails before: no ForQuest;
-- T.Held never held an objective step.
tests["battleground quests A2-06: a log quest filed under a battleground is held while the setting is off"] = function(t)
    local B = ns.Nav.BattlegroundQuests
    t.eq(type(B.Facts), "function")
    if type(B.Facts) ~= "function" then return end
    local db = {}
    function db.QueryQuestSingle(id, field)
        if field ~= "zoneOrSort" then return nil end
        if id == 1 then return 3277 end
        if id == 2 then return 12 end
        return nil
    end
    t.eq(B.Facts(db, 1), true, "Warsong Gulch")
    t.eq(B.Facts(db, 2), false, "Elwynn Forest")
    t.eq(B.Facts(db, 3), nil, "not known")
    t.eq(B.Facts(nil, 1), nil)
    t.eq(B.Why(true, false), B.WHY, "a battleground quest, setting off: held")
    t.eq(B.Why(true, true), nil, "setting on: not held")
    t.eq(B.Why(false, false), nil)
    t.eq(B.Why(nil, false), nil, "not known: not held")
end

tests["trip route A2-06: an objective step of a held log quest is held with the given words"] = function(t)
    local T = ns.Nav.TripRoute
    local rows = { { id = 1, title = "Warsong", complete = false, objectives = { { text = "x", done = false } } } }
    local holdOf = function(id) if id == 1 then return "held: a battleground quest" end return nil end
    t.eq(T.Held({ quest = 1, objective = 1 }, rows, holdOf), "held: a battleground quest")
    t.eq(T.Held({ quest = 1, objective = 1 }, rows), nil)
    t.eq(T.Held({ quest = 1, objective = 1, kind = "pickup" }, rows, holdOf), nil, "only the log's own steps")
end

-- A2-06 CHANGES-1 (Plexy, lead section 989): the hold agrees with the
-- pick-ups' P.BattlegroundsOn: the setting OR the route mode's flag (the
-- "Everything" route). A quest offered as a pick-up there is not then held
-- in the log. Fails before: ForQuest read the setting only.
tests["battleground quests A2-06: the route mode's flag lets them through, as for pick-ups"] = function(t)
    local B = ns.Nav.BattlegroundQuests
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    local db = {}
    function db.QueryQuestSingle(id, field)
        if field == "zoneOrSort" and id == 1 then return 3277 end
        return nil
    end
    c.setQuestieModule("QuestieDB", db)
    local k = ns.Kernel({}, c)
    B.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN")
    t.eq(B.ForQuest(1), B.WHY, "setting off, no mode flag: held")
    t.eq(B.ForQuest(1, false), B.WHY, "mode flag off: held")
    t.eq(B.ForQuest(1, true), nil, "the Everything route: not held, as its pick-ups")
    k.settings:set(B.SETTING, true)
    t.eq(B.ForQuest(1, false), nil, "setting on: not held")
end

return tests
