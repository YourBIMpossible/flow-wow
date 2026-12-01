-- Tests for lead DISPATCH section 1010 M1 (ZFlow/Nav/MinimapPin.lua): the
-- pin's look as data, as Flow's (Modules/Nav/MinimapPin.lua :17-39), and
-- the look carried in the pin's report (UI/MinimapPin.lua). Made-up places.
-- Not tested in game.
local _, ns = ...

local N = ns.Nav
local tests = {}

local MAP = 1411

local function near(a, b)
    return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6
end

local function client()
    local c = ns.make.fakeClient()
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setMinimap({ size = 140, radius = 100, rotates = false })
    return c
end

tests["minimap pin look: eight ring points at the radius"] = function(t)
    t.eq(N.MINIMAP_RING_DOTS, 8)
    t.eq(type(N.MinimapRingPoints), "function")
    if type(N.MinimapRingPoints) ~= "function" then return end
    local pts = N.MinimapRingPoints(8, 11)
    t.eq(#pts, 8, "eight points")
    for i, p in ipairs(pts) do
        t.ok(near(math.sqrt(p.x * p.x + p.y * p.y), 11), "point " .. i .. " at radius 11")
    end
end

tests["minimap pin look: the ring is turned half a step, 22.5 degrees"] = function(t)
    t.eq(N.MINIMAP_RING_TURN, 0.5)
    if type(N.MinimapRingPoints) ~= "function" then return t.ok(false, "no ring points") end
    local first = N.MinimapRingPoints(8, 10)[1]
    local a = math.rad(22.5)
    t.ok(near(first.x, math.cos(a) * 10) and near(first.y, math.sin(a) * 10), "first point at 22.5 degrees")
    for _, p in ipairs(N.MinimapRingPoints(8, 10)) do
        t.ok(math.abs(p.x) > 1, "no point straight above or below the place")
    end
    local plain = N.MinimapRingPoints(8, 10, 0)[1]
    t.ok(near(plain.x, 10) and near(plain.y, 0), "turn 0: the first point due east")
end

tests["minimap pin look: ring in view, dot at the rim"] = function(t)
    t.eq(type(N.MinimapPinLook), "function")
    if type(N.MinimapPinLook) ~= "function" then return end
    t.eq(N.MinimapPinLook(false), "ring")
    t.eq(N.MinimapPinLook(true), "dot")
end

tests["minimap pin look: the report carries the look and the ring; at the rim the dot and no ring"] = function(t)
    local Pin = ns.MinimapPin
    local r = Pin.Update(client(), nil, {}, { map = MAP, x = 0.52, y = 0.5 })
    t.eq(r.shown, true)
    t.eq(type(r.pin), "table", "the report has a pin")
    if type(r.pin) ~= "table" then return end
    t.eq(r.pin.look, "ring")
    t.ok(near(r.pin.x, r.x) and near(r.pin.y, r.y), "the pin's place")
    t.eq(#r.ring, 8, "eight ring points")
    local p = r.ring[1]
    t.ok(near(math.sqrt((p.x - r.x) ^ 2 + (p.y - r.y) ^ 2), N.MINIMAP_RING_RADIUS), "round the pin")

    local far = Pin.Update(client(), nil, {}, { map = MAP, x = 0.95, y = 0.5 })
    t.eq(far.pin.edge, true)
    t.eq(far.pin.look, "dot", "at the rim the dot")
    t.eq(#far.ring, 0, "no ring at the rim")
end

return tests
