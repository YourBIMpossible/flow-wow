local _, ns = ...

-- The run-time segment on the Dungeon Quests detail facts line
-- (R-05's drawing; the design Muse drafted 2026-11-26 and the
-- lead cleared to build 2026-11-29): the data's own words from
-- the dungeonVisit api's LastLine(name), unchanged; a dungeon
-- with no recorded run shows no segment at all — the api's
-- "time not known yet" wording is not drawn in the window.
-- The window reads no saved data itself. Red before the code:
-- DungeonMenu knows no run-time segment.

local M = ns.DungeonMenuWindow
local V = ns.DungeonVisit
local tests = {}

local function visit(line)
    return { LastLine = function(name) return line end }
end

tests["dungeon time: a known run's line stands as the segment, in the data's words"] = function(t)
    t.eq(M.TimeText(visit("Last run here: 12 minutes"), "Wailing Caverns"),
        "Last run here: 12 minutes", "one run: the last line")
    t.eq(M.TimeText(visit("Your runs here: about 20 minutes (3 runs)."), "Wailing Caverns"),
        "Your runs here: about 20 minutes (3 runs).", "more runs: the average line, unshortened")
end

tests["dungeon time: no recorded run, no segment"] = function(t)
    t.eq(M.TimeText(visit(V.LAST_UNKNOWN), "Wailing Caverns"), nil,
        "the api's not-known wording is hidden, not drawn")
    t.eq(M.TimeText(visit(nil), "Wailing Caverns"), nil, "the api gives nothing: no segment")
    t.eq(M.TimeText(nil, "Wailing Caverns"), nil, "no visit api: no segment")
    t.eq(M.TimeText({}, "Wailing Caverns"), nil, "an api without the call: no segment")
    t.eq(M.TimeText(visit("Last run here: 12 minutes"), ""), nil, "no dungeon named: no segment")
    t.eq(M.TimeText({ LastLine = function() error("boom") end }, "Wailing Caverns"), nil,
        "a failing read: no segment, and the window stands")
end

return tests
