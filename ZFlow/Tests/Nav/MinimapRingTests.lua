-- Tests for ZFlow/Nav/MinimapRing.lua: the compass ring's pure math —
-- the bearing to a place on the player's map, where a bearing sits on
-- the ring inside the minimap's rim (round, or on a square minimap's
-- edge), where the four compass letters stand, and the ring's own
-- outline. Made-up places, test only. Not tested in game.
local _, ns = ...

local N = ns.Nav
local tests = {}

local MAP = 1411

local function near(a, b)
    return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6
end

-- The player in the middle of a 1000 yard map.
local function here()
    return { position = { map = MAP, x = 0.5, y = 0.5 }, size = { w = 1000, h = 1000 } }
end

tests["minimap ring bearing: the four points of the compass"] = function(t)
    t.eq(type(N.MinimapRingBearing), "function")
    if type(N.MinimapRingBearing) ~= "function" then return end
    local b, d = N.MinimapRingBearing({ map = MAP, x = 0.5, y = 0.45 }, here())
    t.ok(near(b, 0), "north is bearing 0")
    t.ok(near(d, 50), "50 yards north")
    b, d = N.MinimapRingBearing({ map = MAP, x = 0.55, y = 0.5 }, here())
    t.ok(near(b, math.pi / 2), "east is a quarter turn clockwise")
    t.ok(near(d, 50))
    b = N.MinimapRingBearing({ map = MAP, x = 0.5, y = 0.55 }, here())
    t.ok(near(b, math.pi), "south is half a turn")
    b = N.MinimapRingBearing({ map = MAP, x = 0.45, y = 0.5 }, here())
    t.ok(near(b, 3 * math.pi / 2), "west is three quarters, never negative")
    b, d = N.MinimapRingBearing({ map = MAP, x = 0.55, y = 0.45 }, here())
    t.ok(near(b, math.pi / 4), "north-east is an eighth")
    t.ok(near(d, math.sqrt(5000)), "the diagonal distance")
end

tests["minimap ring bearing: what has no bearing gives none, and says why"] = function(t)
    if type(N.MinimapRingBearing) ~= "function" then return t.ok(false, "no bearing function") end
    local b, why = N.MinimapRingBearing(nil, here())
    t.eq(b, nil)
    t.eq(why, "no target")
    b, why = N.MinimapRingBearing({ map = MAP, x = 0.5 }, here())
    t.eq(b, nil)
    t.eq(why, "no target")
    b, why = N.MinimapRingBearing({ map = 9999, x = 0.5, y = 0.5 }, here())
    t.eq(b, nil)
    t.eq(why, "other map")
    b, why = N.MinimapRingBearing({ map = MAP, x = 0.5, y = 0.5 }, here())
    t.eq(b, nil)
    t.eq(why, "on the spot")
    b, why = N.MinimapRingBearing({ map = MAP, x = 0.6, y = 0.5 }, {})
    t.eq(b, nil)
    t.eq(why, "position unknown")
    b, why = N.MinimapRingBearing({ map = MAP, x = 0.6, y = 0.5 },
        { position = { map = MAP, x = 0.5, y = 0.5 } })
    t.eq(b, nil)
    t.eq(why, "size unknown")
end

tests["minimap ring point: a bearing on the ring, north up"] = function(t)
    t.eq(type(N.MinimapRingPoint), "function")
    if type(N.MinimapRingPoint) ~= "function" then return end
    local mini = { rotates = false }
    local p = N.MinimapRingPoint(0, nil, mini, 60)
    t.ok(near(p.x, 0) and near(p.y, 60), "north at the top")
    p = N.MinimapRingPoint(math.pi / 2, nil, mini, 60)
    t.ok(near(p.x, 60) and near(p.y, 0), "east at the right")
    p = N.MinimapRingPoint(math.pi, nil, mini, 60)
    t.ok(near(p.x, 0) and near(p.y, -60), "south at the bottom")
    p = N.MinimapRingPoint(3 * math.pi / 2, nil, mini, 60)
    t.ok(near(p.x, -60) and near(p.y, 0), "west at the left")
end

tests["minimap ring point: a turning minimap turns the point by the facing"] = function(t)
    if type(N.MinimapRingPoint) ~= "function" then return t.ok(false, "no point function") end
    local mini = { rotates = true }
    -- Facing east (the client's facing for east is -pi/2, as the pin's
    -- own tests have it): a place to the east is ahead, at the top.
    local p = N.MinimapRingPoint(math.pi / 2, -math.pi / 2, mini, 60)
    t.ok(near(p.x, 0) and near(p.y, 60), "east ahead is at the top")
    p = N.MinimapRingPoint(0, -math.pi / 2, mini, 60)
    t.ok(near(p.x, -60) and near(p.y, 0), "north is to the left")
    local q, why = N.MinimapRingPoint(0, nil, mini, 60)
    t.eq(q, nil, "no facing: no point")
    t.eq(why, "facing unknown")
    local r = N.MinimapRingPoint(0, nil, { rotates = false }, 60)
    t.ok(r ~= nil, "north up needs no facing")
end

tests["minimap ring point: a square minimap puts the point on its edge"] = function(t)
    if type(N.MinimapRingPoint) ~= "function" then return t.ok(false, "no point function") end
    local mini = { rotates = false, square = true }
    local p = N.MinimapRingPoint(math.pi / 4, nil, mini, 60)
    t.ok(near(p.x, 60) and near(p.y, 60), "north-east in the corner")
    p = N.MinimapRingPoint(math.atan2(1, 2), nil, mini, 60)
    t.ok(near(p.x, 30) and near(p.y, 60), "mostly north: on the top edge")
    p = N.MinimapRingPoint(0, nil, mini, 60)
    t.ok(near(p.x, 0) and near(p.y, 60), "north at the top side's middle")
end

tests["minimap ring letters: the four letters at their points"] = function(t)
    t.eq(type(N.MinimapRingLetters), "function")
    if type(N.MinimapRingLetters) ~= "function" then return end
    local ls = N.MinimapRingLetters(nil, { rotates = false }, 63)
    t.eq(#ls, 4)
    t.eq(ls[1].letter, "N")
    t.ok(near(ls[1].x, 0) and near(ls[1].y, 63), "N at the top")
    t.eq(ls[2].letter, "E")
    t.ok(near(ls[2].x, 63) and near(ls[2].y, 0), "E at the right")
    t.eq(ls[3].letter, "S")
    t.ok(near(ls[3].x, 0) and near(ls[3].y, -63), "S at the bottom")
    t.eq(ls[4].letter, "W")
    t.ok(near(ls[4].x, -63) and near(ls[4].y, 0), "W at the left")
    -- The letters are compass letters, not screen directions: on a
    -- turning minimap they turn with it.
    ls = N.MinimapRingLetters(-math.pi / 2, { rotates = true }, 63)
    t.ok(near(ls[1].x, -63) and near(ls[1].y, 0), "facing east, N stands at the left")
    t.eq(N.MinimapRingLetters(nil, { rotates = true }, 63), nil, "no facing: no letters")
    ls = N.MinimapRingLetters(nil, { rotates = false, square = true }, 63)
    t.ok(near(ls[1].x, 0) and near(ls[1].y, 63), "square: N at the top side's middle")
    t.ok(near(ls[2].x, 63) and near(ls[2].y, 0), "square: E at the right side's middle")
end

tests["minimap ring outline: a closed ring of points at the radius"] = function(t)
    t.eq(type(N.MinimapRingOutline), "function")
    if type(N.MinimapRingOutline) ~= "function" then return end
    local pts = N.MinimapRingOutline({ rotates = false }, 55, 24)
    t.eq(#pts, 25, "24 segments and the closing point")
    t.ok(near(pts[1].x, pts[25].x) and near(pts[1].y, pts[25].y), "closed")
    for i, p in ipairs(pts) do
        t.ok(near(math.sqrt(p.x * p.x + p.y * p.y), 55), "point " .. i .. " at the radius")
    end
    local sq = N.MinimapRingOutline({ rotates = false, square = true }, 55, 24)
    t.eq(#sq, 5, "a square: four corners and the closing point")
    t.ok(near(sq[1].x, 55) and near(sq[1].y, 55), "the first corner")
    t.ok(near(sq[3].x, -55) and near(sq[3].y, -55), "the opposite corner")
    t.ok(near(sq[5].x, sq[1].x) and near(sq[5].y, sq[1].y), "closed")
end

return tests
