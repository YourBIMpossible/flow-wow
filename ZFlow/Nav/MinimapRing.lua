local _, ns = ...
-- Z-Flow minimap compass ring, the pure part: where the ring's dots
-- and letters stand, as plain data. Pure Lua 5.1: no client calls, no
-- frames, nothing saved, nothing printed. Unknown stays unknown: a
-- place that cannot be related to the player gives no bearing, and a
-- bearing that cannot be placed gives no point. Not tested in game.
--
-- The design (arrow/minimap audit READY, section 5; the owner's
-- placement rule from his screenshot of 2026-12-01 20:34 PST): the
-- ring sits INSIDE the minimap's rim, clear of the buttons other
-- addons park on the rim itself. The caller works out the two radii
-- (the dots' ring and the letters' ring, both inside the edge) from
-- the minimap's size and hands them here; this file does the angles.
--
--   N.MinimapRingBearing(target, here) -> bearing, distance
--                                       | nil, reason
--     target  { map, x, y }: the place; x, y shares 0..1 of the map
--     here    { position = { map, x, y },   where the player is
--               size = { w, h } }           that map in yards
--     bearing: radians clockwise from north, in [0, 2*pi)
--     reason: "no target" | "position unknown" | "other map" |
--             "size unknown" | "on the spot" (the place is the
--             player's own spot: it has a distance, 0, but no way)
--     Only the player's own map: a place on another map has no
--     bearing here, as the minimap pin itself has none (N.MinimapPin
--     answers "other map" the same way).
--
--   N.MinimapRingPoint(bearing, facing, mini, radius) -> { x, y }
--                                                      | nil, reason
--     mini    { rotates, square }: the minimap read's own words
--     facing: radians as the client reports it (client.facing());
--             read only on a minimap that turns — there, the way the
--             player faces is up, so the display bearing is the
--             bearing plus the facing (the same turn N.MinimapPin
--             applies to its offsets, and N.ArrowTurn's rule)
--     The point: x to the right, y up, from the minimap's middle.
--     Round: on the circle at radius. Square: the same ray pushed
--     out to the square's edge at radius, so the dots follow the
--     square edge (the owner's square-minimap rule, 2026-11-24).
--     reason: "facing unknown" (the minimap turns, no facing read),
--             "no bearing" (the bearing or radius is not a number).
--
--   N.MinimapRingLetters(facing, mini, radius)
--       -> { { letter = "N", x, y }, E, S, W in that order } | nil
--     The letters at the four cardinal bearings, through the same
--     point math: they are compass letters, not screen directions,
--     so on a turning minimap they turn with it. nil when any point
--     cannot be placed (a turning minimap with no facing read).
--
--   N.MinimapRingOutline(mini, radius, segments) -> { { x, y }, ... }
--     The ring's own line as points from the minimap's middle,
--     closed (the first point stands again at the end). Round:
--     segments + 1 points round the circle. Square: the four
--     corners of the square at radius, and the closing point. The
--     line is fixed to the frame — it does not turn with a turning
--     minimap, whose own shape does not turn either.
ns.Nav = ns.Nav or {}
local N = ns.Nav

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function share(v)
    return finite(v) and v >= 0 and v <= 1
end

local function above0(v)
    return finite(v) and v > 0
end

function N.MinimapRingBearing(target, here)
    if type(target) ~= "table" or target.map == nil or not (share(target.x) and share(target.y)) then
        return nil, "no target"
    end
    if type(here) ~= "table" then here = {} end
    local at = here.position
    if type(at) ~= "table" or at.map == nil or not (finite(at.x) and finite(at.y)) then
        return nil, "position unknown"
    end
    if at.map ~= target.map then return nil, "other map" end
    local size = here.size
    if type(size) ~= "table" or not (above0(size.w) and above0(size.h)) then
        return nil, "size unknown"
    end
    -- Yards east and north of the player, as N.MinimapPin has them.
    local east = (target.x - at.x) * size.w
    local north = (at.y - target.y) * size.h
    local distance = math.sqrt(east * east + north * north)
    if distance <= 0 then return nil, "on the spot" end
    local bearing = math.atan2(east, north)
    if bearing < 0 then bearing = bearing + 2 * math.pi end
    return bearing, distance
end

function N.MinimapRingPoint(bearing, facing, mini, radius)
    if not finite(bearing) or not above0(radius) then return nil, "no bearing" end
    if type(mini) ~= "table" then mini = {} end
    local db = bearing
    if mini.rotates == true then
        if not finite(facing) then return nil, "facing unknown" end
        db = bearing + facing
    end
    local x, y = math.sin(db), math.cos(db)
    if mini.square == true then
        local m = math.max(math.abs(x), math.abs(y))
        if m <= 0 then return nil, "no bearing" end
        return { x = x * radius / m, y = y * radius / m }
    end
    return { x = x * radius, y = y * radius }
end

local CARDINALS = {
    { letter = "N", bearing = 0 },
    { letter = "E", bearing = math.pi / 2 },
    { letter = "S", bearing = math.pi },
    { letter = "W", bearing = 3 * math.pi / 2 },
}

function N.MinimapRingLetters(facing, mini, radius)
    local out = {}
    for i, c in ipairs(CARDINALS) do
        local p = N.MinimapRingPoint(c.bearing, facing, mini, radius)
        if not p then return nil end
        out[i] = { letter = c.letter, x = p.x, y = p.y }
    end
    return out
end

function N.MinimapRingOutline(mini, radius, segments)
    if not above0(radius) then return {} end
    if type(mini) == "table" and mini.square == true then
        return {
            { x = radius, y = radius },
            { x = radius, y = -radius },
            { x = -radius, y = -radius },
            { x = -radius, y = radius },
            { x = radius, y = radius },
        }
    end
    local n = 24
    if finite(segments) and segments >= 3 then n = math.floor(segments) end
    local out = {}
    for i = 0, n do
        local a = i * 2 * math.pi / n
        out[i + 1] = { x = math.sin(a) * radius, y = math.cos(a) * radius }
    end
    return out
end
