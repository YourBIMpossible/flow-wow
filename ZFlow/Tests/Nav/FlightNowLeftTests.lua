local _, ns = ...

-- Tests for ZFlow/Nav/FlightNow.lua (parity row A1-18): the pure countdown
-- FN.Left and the words FN.Words gives with it. Made-up places.

local tests = {}

local function FN() return ns.Nav.FlightNow end

tests["flight now left: seconds left, floored at 0"] = function(t)
    t.ok(type(FN().Left) == "function", "FN.Left is there")
    if type(FN().Left) ~= "function" then return end
    t.eq(FN().Left(120, 1000, 1030), 90)
    t.eq(FN().Left(120, 1000, 1000), 120)
    t.eq(FN().Left(120, 1000, 1120), 0)
    t.eq(FN().Left(120, 1000, 1500), 0, "floored at 0")
end

tests["flight now left: nil when it cannot tell"] = function(t)
    if type(FN().Left) ~= "function" then t.ok(false, "no FN.Left"); return end
    t.eq(FN().Left(nil, 1000, 1030), nil, "no time known")
    t.eq(FN().Left(0, 1000, 1030), nil, "no time")
    t.eq(FN().Left(120, nil, 1030), nil, "no start")
    t.eq(FN().Left(120, 1000, nil), nil, "no clock")
    t.eq(FN().Left(120, 1000, 990), nil, "the clock went back")
    t.eq(FN().Left(0 / 0, 1000, 1030), nil, "not a number")
end

tests["flight now words: a pick with time left counts down"] = function(t)
    local title, sub = FN().Words(nil, 120, nil, "Rivermouth", 90)
    t.eq(title, "In the air")
    t.eq(sub, "You picked Rivermouth on the flight map, landing in about 1m 30s")
end

tests["flight now words: a pick with no time left: any moment now"] = function(t)
    local _, sub = FN().Words(nil, 120, "Wolf Pelts", "Rivermouth", 0)
    t.eq(sub, "You picked Rivermouth on the flight map, landing any moment now. Next: Wolf Pelts")
end

tests["flight now words: an unknown time stays unknown"] = function(t)
    local _, sub = FN().Words(nil, nil, nil, "Rivermouth", nil)
    t.eq(sub, "You picked Rivermouth on the flight map")
    local _, bare = FN().Words(nil, nil, nil, nil, nil)
    t.eq(bare, FN().UNKNOWN)
end

tests["flight now words: the route's advice is never counted down"] = function(t)
    local _, sub = FN().Words("Rivermouth", 120, nil, nil, 90)
    t.eq(sub, "The route's flight from here goes to Rivermouth (about 2m 00s last time)")
end

tests["flight now words: a resumed trip with no pick says Still in the air"] = function(t)
    t.eq(FN().LEFT, "landing in about %s")
    t.eq(FN().SOON, "landing any moment now")
    local title = FN().Words(nil, nil, nil, nil, nil, true)
    t.eq(title, "Still in the air")
end

return tests
