local _, ns = ...
-- The minimap area outline as lines (lead DISPATCH, the area OUTLINE):
-- spots near each other are one group (Nav/MobHop.lua MH.Clusters), each
-- spot is a ring of RING points on a circle, and a group's outline is the
-- convex hull of its rings. Compared with Flow's minimap area
-- (Modules/Nav/MinimapPin.lua drawAreaMini, MapOverlay.lua hull and
-- clusters): the same steps; here pure, on points in any one flat unit.
--   AS.Hull(points) -> the convex hull, counter-clockwise, or nil under 3
--   AS.Rings(spots, r) -> RING points round each spot at r
--   AS.Outline(spots, r, gap) -> { hull... }, one per group of spots within
--       gap of a group's middle; each hull carries .spots, its group's
ns.Nav = ns.Nav or {}
local N = ns.Nav
local AS = {}
N.AreaShape = AS

AS.RING = 12

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function cross(o, a, b)
    return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
end

function AS.Hull(points)
    if type(points) ~= "table" then return nil end
    local pts = {}
    for _, p in ipairs(points) do
        if type(p) == "table" and finite(p.x) and finite(p.y) then pts[#pts + 1] = { x = p.x, y = p.y } end
    end
    if #pts < 3 then return nil end
    table.sort(pts, function(a, b)
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end)
    local lower, upper = {}, {}
    for i = 1, #pts do
        local p = pts[i]
        while #lower >= 2 and cross(lower[#lower - 1], lower[#lower], p) <= 0 do lower[#lower] = nil end
        lower[#lower + 1] = p
    end
    for i = #pts, 1, -1 do
        local p = pts[i]
        while #upper >= 2 and cross(upper[#upper - 1], upper[#upper], p) <= 0 do upper[#upper] = nil end
        upper[#upper + 1] = p
    end
    lower[#lower] = nil
    upper[#upper] = nil
    local hull = lower
    for _, p in ipairs(upper) do hull[#hull + 1] = p end
    if #hull < 3 then return nil end
    return hull
end

function AS.Rings(spots, r)
    local out = {}
    if type(spots) ~= "table" or not finite(r) then return out end
    for _, s in ipairs(spots) do
        if type(s) == "table" and finite(s.x) and finite(s.y) then
            for i = 0, AS.RING - 1 do
                local a = 2 * math.pi * i / AS.RING
                out[#out + 1] = { x = s.x + r * math.cos(a), y = s.y + r * math.sin(a) }
            end
        end
    end
    return out
end

function AS.Outline(spots, r, gap)
    local out = {}
    local MH = N.MobHop
    if type(spots) ~= "table" or not MH or type(MH.Clusters) ~= "function" then return out end
    for _, g in ipairs(MH.Clusters(spots, { w = 1, h = 1 }, gap)) do
        local hull = AS.Hull(AS.Rings(g.spots, r))
        if hull then
            hull.spots = g.spots
            out[#out + 1] = hull
        end
    end
    return out
end
