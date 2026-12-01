local _, ns = ...

-- Tests for ZFlow/Nav/AreaShape.lua: the minimap area outline as lines
-- (lead DISPATCH, the area OUTLINE). Pure: made-up points in minimap
-- units.

local tests = {}

local function AS() return ns.Nav.AreaShape end

local function cross(o, a, b)
    return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
end

tests["area shape: a square gives a convex counter-clockwise hull"] = function(t)
    local hull = AS().Hull({ { x = 0, y = 0 }, { x = 10, y = 0 }, { x = 10, y = 10 }, { x = 0, y = 10 } })
    t.ok(type(hull) == "table", "a hull")
    if type(hull) ~= "table" then return end
    t.eq(#hull, 4)
    for i = 1, #hull do
        local a, b, c = hull[i], hull[i % #hull + 1], hull[(i + 1) % #hull + 1]
        t.ok(cross(a, b, c) > 0, "turns left at " .. i)
    end
end

tests["area shape: under 3 points gives nil"] = function(t)
    t.eq(AS().Hull({}), nil)
    t.eq(AS().Hull({ { x = 0, y = 0 }, { x = 1, y = 1 } }), nil)
    t.eq(AS().Hull(nil), nil)
end

tests["area shape: inner points are dropped"] = function(t)
    local hull = AS().Hull({ { x = 0, y = 0 }, { x = 10, y = 0 }, { x = 5, y = 5 }, { x = 3, y = 4 },
        { x = 10, y = 10 }, { x = 0, y = 10 } })
    t.eq(#hull, 4)
    for _, p in ipairs(hull) do
        t.ok(not (p.x == 5 and p.y == 5) and not (p.x == 3 and p.y == 4), "no inner point")
    end
end

tests["area shape: rings are 12 points on a circle round each spot"] = function(t)
    local pts = AS().Rings({ { x = 1, y = 2 } }, 5)
    t.eq(#pts, 12)
    for _, p in ipairs(pts) do
        t.ok(math.abs(math.sqrt((p.x - 1) ^ 2 + (p.y - 2) ^ 2) - 5) < 1e-6, "on the circle")
    end
end

tests["area shape: two far groups give 2 outlines"] = function(t)
    local spots = { { x = 0, y = 0 }, { x = 4, y = 0 }, { x = 100, y = 100 }, { x = 104, y = 100 } }
    local out = AS().Outline(spots, 3, 9)
    t.eq(#out, 2)
    for _, hull in ipairs(out) do t.ok(#hull >= 3, "each a hull") end
    t.eq(#AS().Outline({ { x = 0, y = 0 }, { x = 4, y = 0 } }, 3, 9), 1, "near spots: one outline")
    t.eq(#AS().Outline({}, 3, 9), 0)
end

-- Lazy CH1: the outline clipped to the round minimap, as Flow fills only
-- inside it (Modules/Nav/MinimapPin.lua :218-271, SpansInto :175-202).
tests["area shape: clip keeps a shape inside, cuts one across the rim"] = function(t)
    local sq = { { x = -1, y = -1 }, { x = 1, y = -1 }, { x = 1, y = 1 }, { x = -1, y = 1 } }
    t.eq(#AS().Clip(sq, 10), 4, "inside: as it was")
    local big = { { x = -5, y = 5 }, { x = 5, y = 5 }, { x = 5, y = 20 }, { x = -5, y = 20 } }
    local out = AS().Clip(big, 10)
    t.ok(type(out) == "table" and #out >= 4, "cut")
    local top = -math.huge
    for _, p in ipairs(out or {}) do
        t.ok(p.x * p.x + p.y * p.y <= 100 + 1e-6, "inside the rim")
        if p.y > top then top = p.y end
    end
    t.ok(top > 9.9, "follows the rim")
    t.eq(AS().Clip({ { x = 20, y = 20 }, { x = 30, y = 20 }, { x = 30, y = 30 } }, 10), nil, "outside: nil")
end

return tests
