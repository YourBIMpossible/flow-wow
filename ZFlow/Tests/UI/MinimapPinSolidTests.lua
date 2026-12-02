-- Tests for the minimap pin's SOLID look (the owner's settled design,
-- 2026-11-24, and his screenshot of 2026-12-01 20:34 PST): the pin is
-- a solid marker in view and at the rim alike; hollow is the only
-- other look, and only on the character icon. The ring of eight small
-- marks round the place (the section 1010 copy of Flow's look) was
-- rejected on the design day — "looks like the 1980s" — and the owner
-- is looking at it live in that screenshot. Through the fake client's
-- records. Made-up places. Not tested in game.
local _, ns = ...

local Pin = ns.MinimapPin
local N = ns.Nav
local tests = {}

local MAP = 1436

local function client()
    local c = ns.make.fakeClient()
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setMinimap({ size = 140, radius = 100, rotates = false })
    return c
end

local function named(c, suffix)
    for _, h in ipairs(c.minimapPins) do
        if type(h.spec) == "table" and h.spec.name == tostring(ns.id.addon) .. suffix then return h end
    end
    return nil
end

tests["minimap pin solid: the look is the dot in view and at the rim"] = function(t)
    t.eq(N.MinimapPinLook(false), "dot", "in view: the solid dot")
    t.eq(N.MinimapPinLook(true), "dot", "at the rim: the solid dot")
    t.eq(N.MinimapPinLook(nil), "dot", "not said: the solid dot")
end

tests["minimap pin solid: in view the disc stands and no marks are drawn"] = function(t)
    local c = client()
    local r = Pin.Update(c, nil, {}, { map = MAP, x = 0.52, y = 0.5 })
    t.eq(r.shown, true)
    t.eq(r.pin.look, "dot")
    t.eq(#r.ring, 0, "the report carries no ring points")
    local h = named(c, "MinimapPin")
    t.ok(h ~= nil, "the pin was made")
    if not h then return end
    t.eq(h.marksSet, nil, "no ring of marks is drawn")
    t.eq(h.discShown, true, "the solid disc itself stands")
end

tests["minimap pin solid: on the character icon the pin is hollow, and only there"] = function(t)
    local c = client()
    local state = {}
    Pin.Update(c, nil, state, { map = MAP, x = 0.502, y = 0.5 })
    local h = named(c, "MinimapPin")
    t.ok(h ~= nil)
    if not h then return end
    t.eq(h.hollowSet, true, "on the icon: hollow")
    Pin.Update(c, nil, state, { map = MAP, x = 0.52, y = 0.5 })
    t.eq(h.hollowSet, false, "off the icon: solid again")
end

return tests
