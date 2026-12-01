local _, ns = ...

-- Parity row A1-47, the part left (DISPATCH 967 item 3): Flow's chat line
-- when nothing of the custom route can be done where the player is
-- (Modules/Nav/Focus.lua F.Filter, the idle line): said once when a planned
-- route turns waiting (T.Plan's route.focusWaiting, zflow-plexy-focus-plan), not
-- again while it stays waiting, and again after it was not. The words
-- match the custom route's own (Nav/Focus.lua: "your usual route").
-- T.WaitingLine is pure. Not tested in game.
-- Red before the code: there is no T.WaitingLine.

local tests = {}

local function T() return ns.Nav.TripRoute end

tests["focus waiting: the line once when the route turns waiting"] = function(t)
    local line, now = T().WaitingLine(false, { focusWaiting = true }, "/zflow")
    t.eq(line, "Custom route: none of its quests can be done where you are, so the route shows your usual one"
        .. " for now. /zflow focus clear empties the list.")
    t.eq(now, true)
    local again, still = T().WaitingLine(true, { focusWaiting = true }, "/zflow")
    t.eq(again, nil, "not again while it stays waiting")
    t.eq(still, true)
end

tests["focus waiting: a route on the lines, or none, ends the wait quietly"] = function(t)
    local line, now = T().WaitingLine(true, { custom = true }, "/zflow")
    t.eq(line, nil)
    t.eq(now, false)
    line, now = T().WaitingLine(true, nil, "/zflow")
    t.eq(line, nil, "no route: nothing said")
    t.eq(now, true, "no route planned: the wait is unchanged")
    line = T().WaitingLine(false, { focusWaiting = true }, "/zflow")
    t.ok(line ~= nil, "after a route on the lines, waiting again is said again")
end

tests["focus waiting: the words promise nothing the route does not do"] = function(t)
    local line = T().WaitingLine(false, { focusWaiting = true }, nil)
    t.ok(type(line) == "string" and line:find("shows your usual one for now", 1, true) ~= nil)
    t.eq(line:find("Flow Tracker", 1, true), nil, "no bar to click is named: there is none yet")
    -- DISPATCH 982 (§757): our own words, not Flow's idle sentence.
    t.eq(line:find("nothing in it can be done from here right now", 1, true), nil)
end

-- DISPATCH 969: route.waiting is A2-17's list of waiting pick-ups; it is
-- not the custom route's wait and says nothing here.
tests["focus waiting: A2-17's route.waiting is not read"] = function(t)
    local line, now = T().WaitingLine(false, { waiting = { { quest = 5 } } }, "/zflow")
    t.eq(line, nil)
    t.eq(now, false)
end

return tests
