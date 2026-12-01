-- Rides (S33): N.RideStep over hand-written tables. Ported from legacy Flow
-- 0.35.377 Modules/Nav/Rides.lua. Made-up npc places, test only. Not
-- tested in game.
local _, ns = ...

local N = ns.Nav

local MOONGLADE, TB = 1450, 1456
local IN_MOONGLADE = { position = { map = MOONGLADE, x = 0.5, y = 0.5 } }
local STEP_TB = { map = TB, x = 0.4, y = 0.4 }

local T = {}

T["data: the two druid rides as legacy Flow has them"] = function(t)
    local by = {}
    for _, r in ipairs(N.RIDES) do by[r.name] = r end
    t.eq(by["Bunthen Plainswind"].from, MOONGLADE)
    t.eq(by["Bunthen Plainswind"].faction, "Horde")
    t.eq(by["Bunthen Plainswind"].how, "he flies druids to Thunder Bluff, free")
    t.eq(by["Silva Fil'naveth"].faction, "Alliance")
    t.eq(by["Silva Fil'naveth"].class, "DRUID")
    t.eq(by["Bunthen Plainswind"].land, nil, "legacy landing coordinates are not ported")
end

T["ride: out of Moonglade for a Horde druid"] = function(t)
    local step, why = N.RideStep(N.RIDES, STEP_TB, IN_MOONGLADE, "DRUID", "Horde", {})
    t.eq(why, nil)
    -- B-26 (lead section 1102): no landing learned, so not measured.
    t.eq(step, { label = "Talk to Bunthen Plainswind", text = true, ride = "Bunthen Plainswind",
                 detail = "he flies druids to Thunder Bluff, free", measured = false })
end

T["ride: the npc's place comes only from learned places on this map"] = function(t)
    local npcs = { ["Bunthen Plainswind"] = { map = MOONGLADE, x = 0.44, y = 0.45 } }
    local step = N.RideStep(N.RIDES, STEP_TB, IN_MOONGLADE, "DRUID", "Horde", npcs)
    t.eq(step.point, { map = MOONGLADE, x = 0.44, y = 0.45 })
    npcs["Bunthen Plainswind"] = { map = 1411, x = 0.44, y = 0.45 }
    t.eq(N.RideStep(N.RIDES, STEP_TB, IN_MOONGLADE, "DRUID", "Horde", npcs).point, nil, "another map: no point")
    npcs["Bunthen Plainswind"] = { map = MOONGLADE, x = 2, y = 0.45 }
    t.eq(N.RideStep(N.RIDES, STEP_TB, IN_MOONGLADE, "DRUID", "Horde", npcs).point, nil, "x out of 0..1: no point")
end

T["no ride: other faction, other class, unknown class or faction"] = function(t)
    local function why(class, faction) return select(2, N.RideStep(N.RIDES, STEP_TB, IN_MOONGLADE, class, faction, {})) end
    t.eq(N.RideStep(N.RIDES, STEP_TB, IN_MOONGLADE, "DRUID", "Alliance", {}).ride, "Silva Fil'naveth", "Alliance gets their own")
    t.eq(why("MAGE", "Horde"), "no ride")
    t.eq(why(nil, "Horde"), "class unknown")
    t.eq(why("DRUID", nil), "faction unknown")
end

T["no ride: step in the same zone, player elsewhere, no target, position unknown"] = function(t)
    local function why(target, here) return select(2, N.RideStep(N.RIDES, target, here, "DRUID", "Horde", {})) end
    t.eq(why({ map = MOONGLADE, x = 0.1, y = 0.1 }, IN_MOONGLADE), "same map")
    t.eq(why(STEP_TB, { position = { map = 1411, x = 0.5, y = 0.5 } }), "no ride")
    t.eq(why({ x = 0.5 }, IN_MOONGLADE), "no target")
    t.eq(why(STEP_TB, {}), "position unknown")
end

T["yards: to the npc on this map when its size is known, and the legacy text"] = function(t)
    local npcs = { ["Bunthen Plainswind"] = { map = MOONGLADE, x = 0.5, y = 0.64 } }
    local size = function(m) return m == MOONGLADE and { w = 1000, h = 1000 } or nil end
    local step = N.RideStep(N.RIDES, STEP_TB, IN_MOONGLADE, "DRUID", "Horde", npcs, size)
    t.eq(step.yards, 140)
    t.eq(N.RideText(step), "140 yd to Bunthen Plainswind: he flies druids to Thunder Bluff, free")
    local unsized = N.RideStep(N.RIDES, STEP_TB, IN_MOONGLADE, "DRUID", "Horde", npcs, nil)
    t.eq(unsized.yards, nil, "no size: no yards, never guessed")
    t.eq(N.RideText(unsized), "Bunthen Plainswind: he flies druids to Thunder Bluff, free")
    t.eq(N.RideText(nil), "")
end

T["is ride: a ride master by name, for Flight paths (S30)"] = function(t)
    t.eq(N.IsRide("Bunthen Plainswind"), true)
    t.eq(N.IsRide("Silva Fil'naveth"), true)
    t.eq(N.IsRide("Tal"), false)
    t.eq(N.IsRide(nil), false)
end

T["module: 'rides' provides IsRide through ns.use"] = function(t)
    local spec
    local k = { Module = function(_, s) spec = s end }
    N.RidesDeclare(k)
    t.eq(spec.name, "rides")
    t.eq(type(spec.provides.IsRide), "function")
    t.eq(spec.provides.IsRide("Bunthen Plainswind"), true)
end

-- FLOW-PARITY B-26 (lead section 1102; Zen-3's PLAN B-26, from-zen RESULTS
-- ~:13177-13181; Flow Modules/Nav/Rides.lua b657e6e5:36-38 R.Cost, with
-- R.SPEEDUP 4.5 and R.TALK 40): a ride is weighed against walking in world
-- yards (client.mapCorners): to the master, the talk, the flight at 4.5
-- times running, and on from the landing the player's own flight showed
-- (account learned.rides). A ride that does not beat walking is not
-- suggested; with no landing or no corners it is named as before, marked
-- not measured. Made-up corners and landing.
-- Fails before: there is no N.RideCost and no weighing.
local CORNERS = {
    [MOONGLADE] = { cont = 1, ox = 0, oy = 0, ex = 1000, ey = 0, sx = 0, sy = 1000 },
    [TB] = { cont = 1, ox = 5000, oy = 0, ex = 5500, ey = 0, sx = 5000, sy = 500 },
    [1420] = { cont = 1, ox = 5000, oy = 600, ex = 6000, ey = 600, sx = 5000, sy = 1600 },
}
local function corners(map) return CORNERS[map] end
local NPCS = { ["Bunthen Plainswind"] = { map = MOONGLADE, x = 0.45, y = 0.5 } }
local LANDED = { ["Bunthen Plainswind"] = { map = TB, x = 0.47, y = 0.5 } }

T["ride cost B-26: to the master, the talk, the flight at 4.5, and on"] = function(t)
    if type(N.RideCost) ~= "function" then return t.ok(false, "no N.RideCost") end
    t.eq(N.RideCost(50, 900, 100), 50 + 40 + 900 / 4.5 + 100)
    t.eq({ N.RIDE_SPEEDUP, N.RIDE_TALK }, { 4.5, 40 }, "Flow's numbers")
    t.eq(N.RideCost(nil, 900, 100), nil, "a leg not known: no cost")
    t.eq(N.RideCost(50, 0 / 0, 100), nil)
end

T["ride B-26: a long walk takes the ride, measured; a short one walks"] = function(t)
    if type(N.RideCost) ~= "function" then return t.ok(false, "no N.RideCost") end
    local far = { map = 1420, x = 0.5, y = 0.5 }
    local step, why = N.RideStep(N.RIDES, far, IN_MOONGLADE, "DRUID", "Horde", NPCS, nil, LANDED, corners)
    t.eq(why, nil)
    t.eq(step and step.measured, true, "weighed")
    t.ok(step ~= nil and step.cost ~= nil and step.walk ~= nil and step.cost < step.walk, "the ride is shorter")
    -- A step just past Moonglade's edge, on a map beside it: walking wins.
    CORNERS[1421] = { cont = 1, ox = 1000, oy = 0, ex = 2000, ey = 0, sx = 1000, sy = 1000 }
    local near = { map = 1421, x = 0.05, y = 0.5 }
    local none, whyNear = N.RideStep(N.RIDES, near, IN_MOONGLADE, "DRUID", "Horde", NPCS, nil, LANDED, corners)
    t.eq({ none, whyNear }, { nil, "walking is shorter" })
    CORNERS[1421] = nil
end

T["ride B-26: no landing, no corners or no master's place: named, not measured, no error"] = function(t)
    if type(N.RideCost) ~= "function" then return t.ok(false, "no N.RideCost") end
    local far = { map = 1420, x = 0.5, y = 0.5 }
    local a = N.RideStep(N.RIDES, far, IN_MOONGLADE, "DRUID", "Horde", NPCS, nil, {}, corners)
    t.eq(a and a.measured, false, "no landing")
    local b = N.RideStep(N.RIDES, far, IN_MOONGLADE, "DRUID", "Horde", NPCS, nil, LANDED, function() return nil end)
    t.eq(b and b.measured, false, "no corners")
    local c = N.RideStep(N.RIDES, far, IN_MOONGLADE, "DRUID", "Horde", {}, nil, LANDED, corners)
    t.eq(c and c.measured, false, "the master's place not known")
    local d = N.RideStep(N.RIDES, far, IN_MOONGLADE, "DRUID", "Horde", NPCS, nil, LANDED, function() error("test: raises") end)
    t.eq(d and d.measured, false, "corners that raise")
    t.ok(not N.RIDE_NOT_MEASURED:find("Flow", 1, true), "our own words")
end

T["ride landing B-26: a flight from the master's place landing on the ride's map is learned"] = function(t)
    if type(N.RideLanding) ~= "function" then return t.ok(false, "no N.RideLanding") end
    local ride = N.RIDES[1]
    local at = { map = MOONGLADE, x = 0.45, y = 0.5 }
    local landed = { map = TB, x = 0.47, y = 0.5 }
    local size = function() return { w = 1000, h = 1000 } end
    t.eq(N.RideLanding(N.RIDES, at, landed, NPCS, size, "DRUID", "Horde"), ride.name)
    t.eq(N.RideLanding(N.RIDES, { map = MOONGLADE, x = 0.9, y = 0.9 }, landed, NPCS, size, "DRUID", "Horde"), nil,
        "boarded far from the master")
    t.eq(N.RideLanding(N.RIDES, at, { map = 1411, x = 0.5, y = 0.5 }, NPCS, size, "DRUID", "Horde"), nil,
        "landed on another map")
    t.eq(N.RideLanding(N.RIDES, at, landed, {}, size, "DRUID", "Horde"), nil, "the master's place not known")
    t.eq(N.RideLanding(N.RIDES, at, landed, NPCS, size, "MAGE", "Horde"), nil, "not this class's ride")
end

-- Twin's CH1 (lead section 1108): the landing sampler reads where you are only
-- for a class and faction that has a ride; a warrior's client is never asked.
-- Fails before: every character's position and taxi read were asked twice a
-- second.
T["rides B-26 r2: a class with no ride does no client reads"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Horde")
    c.setZone(1, MOONGLADE); c.setPosition(MOONGLADE, 0.5, 0.5); c.setOnTaxi(false)
    local reads = 0
    local position, onTaxi = c.position, c.onTaxi
    c.position = function(...) reads = reads + 1; return position(...) end
    c.onTaxi = function(...) reads = reads + 1; return onTaxi(...) end
    local k = ns.Kernel({}, c)
    N.RidesDeclare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(3, 12)
    t.eq(reads, 0, "no position or taxi read for a warrior")
    -- A druid of that faction is sampled.
    local d = ns.make.fakeClient()
    d.setSaved(ns.id.accountDB, {}); d.setSaved(ns.id.charDB, {})
    d.setClass("DRUID"); d.setFaction("Horde")
    d.setZone(1, MOONGLADE); d.setPosition(MOONGLADE, 0.5, 0.5); d.setOnTaxi(false)
    local dReads = 0
    local dPosition = d.position
    d.position = function(...) dReads = dReads + 1; return dPosition(...) end
    local k2 = ns.Kernel({}, d)
    N.RidesDeclare(k2)
    k2:Boot()
    d.fire("ADDON_LOADED", ns.id.addon); d.fire("PLAYER_LOGIN"); d.fire("PLAYER_ENTERING_WORLD")
    d.advance(3, 12)
    t.ok(dReads > 0, "a Horde druid is sampled")
end

return T
