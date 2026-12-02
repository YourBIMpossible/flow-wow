-- Tests for the pin's look as data (ZFlow/Nav/MinimapPin.lua) and the
-- look carried in the pin's report (UI/MinimapPin.lua). The look is
-- the owner's settled one (2026-11-24): SOLID markers, hollow only on
-- the character icon — the solid dot in view and at the rim alike.
-- The ring of eight marks round the place (the section 1010 copy of
-- Flow's look) was rejected on the design day and is retired; the
-- owner's minimap screenshot of 2026-12-01 20:34 PST shows it live.
-- Made-up places. Not tested in game.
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

tests["minimap pin look: the dot in view, at the rim, and not said"] = function(t)
    t.eq(type(N.MinimapPinLook), "function")
    if type(N.MinimapPinLook) ~= "function" then return end
    t.eq(N.MinimapPinLook(false), "dot", "in view: the solid dot")
    t.eq(N.MinimapPinLook(true), "dot", "at the rim: the solid dot")
    t.eq(N.MinimapPinLook(nil), "dot", "not said: the solid dot")
    t.eq(N.MinimapRingPoints, nil, "the ring-points data is retired with the look")
end

tests["minimap pin look: the report carries the dot and no ring, in view and at the rim"] = function(t)
    local Pin = ns.MinimapPin
    local r = Pin.Update(client(), nil, {}, { map = MAP, x = 0.52, y = 0.5 })
    t.eq(r.shown, true)
    t.eq(type(r.pin), "table", "the report has a pin")
    if type(r.pin) ~= "table" then return end
    t.eq(r.pin.look, "dot")
    t.ok(near(r.pin.x, r.x) and near(r.pin.y, r.y), "the pin's place")
    t.eq(#r.ring, 0, "no ring points in view")

    local far = Pin.Update(client(), nil, {}, { map = MAP, x = 0.95, y = 0.5 })
    t.eq(far.pin.edge, true)
    t.eq(far.pin.look, "dot", "at the rim the dot")
    t.eq(#far.ring, 0, "no ring at the rim")
end

return tests
