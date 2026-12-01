local _, ns = ...

-- C-10 slice 2 (lead section 1025): the hand-in stop says how many bag
-- slots it frees, after its own turn-in words, when frees(quest) gives a
-- line; with no line the stop is as before. Made-up quests. Not tested in game.

local tests = {}

local function T() return ns.Nav.TripRoute end
local HERE = { map = 1, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }
local ROWS = { { id = 2, title = "Bandages", complete = true, failed = false,
                 objectives = { { text = "Linen: 4/4", done = true } } } }
local PLACES = { [2] = { turnIn = { points = { { map = 1, x = 0.55, y = 0.5 } }, name = "Smith" } } }

tests["trip route frees: the hand-in stop says the slots it frees"] = function(t)
    local line = ns.QuestBags.FreesLine(2)
    local stops = T().Stops(ROWS, PLACES, HERE, function(q) if q == 2 then return line end end)
    t.eq(stops[1].detail, ns.Nav.QuestSource.TurnInLine("Smith") .. " " .. line)
end

tests["trip route frees: no line, the stop is as before"] = function(t)
    local want = ns.Nav.QuestSource.TurnInLine("Smith")
    t.eq(T().Stops(ROWS, PLACES, HERE, function() return nil end)[1].detail, want)
    t.eq(T().Stops(ROWS, PLACES, HERE)[1].detail, want, "no frees reader")
    t.eq(T().Stops(ROWS, PLACES, HERE, function() error("boom") end)[1].detail, want, "a failing reader")
end

return tests
