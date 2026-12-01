-- Tests for the A2-23 wiring in ZFlow/UI/MinimapPin.lua: the pin's look
-- drawn through the client's handles (lead DISPATCH section 1023). In
-- view the pin is a ring of marks (h.marks, offsets from the pin's own
-- middle); at the rim the marks are cleared and the dot is back. The
-- profession place gets a pin of its own; the area outline is a strip
-- (client.minimapStrip) from the minimap's middle. Through the fake
-- client's records. Made-up places. Not tested in game.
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

local function near(a, b) return math.abs(a - b) < 1e-6 end

local function named(c, suffix)
    for _, h in ipairs(c.minimapPins) do
        if type(h.spec) == "table" and h.spec.name == tostring(ns.id.addon) .. suffix then return h end
    end
    return nil
end

tests["minimap pin draw: in view the ring is drawn as marks from the pin's middle"] = function(t)
    local c = client()
    local r = Pin.Update(c, nil, {}, { map = MAP, x = 0.52, y = 0.5 })
    t.eq(r.pin.look, "ring")
    local h = named(c, "MinimapPin")
    t.ok(h ~= nil, "the pin was made")
    if not h then return end
    t.ok(h.marksSet ~= nil, "marks are drawn")
    if not h.marksSet then return end
    local want = N.MinimapRingPoints(N.MINIMAP_RING_DOTS, N.MINIMAP_RING_RADIUS)
    t.eq(#h.marksSet.points, #want, "one mark per ring point")
    local same = true
    for i, p in ipairs(want) do
        local got = h.marksSet.points[i]
        if not (got and near(got[1], p.x) and near(got[2], p.y)) then same = false end
    end
    t.ok(same, "the raw ring offsets, not the ring minus the pin")
    t.eq(h.marksSet.r, r.r, "in the pin's colour")
end

tests["minimap pin draw: at the rim the marks are cleared and the dot is back"] = function(t)
    local c = client()
    local state = {}
    Pin.Update(c, nil, state, { map = MAP, x = 0.52, y = 0.5 })
    local r = Pin.Update(c, nil, state, { map = MAP, x = 0.9, y = 0.5 })
    t.eq(r.pin.look, "dot")
    local h = named(c, "MinimapPin")
    t.ok(h ~= nil and h.marksSet == nil, "no marks at the rim")
end

tests["minimap pin draw: the profession place has a pin of its own"] = function(t)
    local c = client()
    local state = {}
    local r = Pin.Update(c, nil, state, { map = MAP, x = 0.52, y = 0.5 }, nil, nil, nil,
        { prof = { place = { map = MAP, x = 0.5, y = 0.47 } } })
    t.eq(type(r.prof), "table")
    local h = named(c, "MinimapProf")
    t.ok(h ~= nil, "a second pin, named for the profession")
    if not h then return end
    t.eq(h.shown, true)
    t.ok(near(h.x, r.prof.x) and near(h.y, r.prof.y), "placed at the profession place")
    Pin.Update(c, nil, state, { map = MAP, x = 0.52, y = 0.5 })
    t.eq(h.shown, false, "hidden when there is no profession place")
end

-- The area (lead DISPATCH, the area OUTLINE): extra.area = { points,
-- yards }; each group of spots on this map is outlined as a closed line.
local function area(points) return { points = points, yards = 45 } end

local function shownStrips(c)
    local n = 0
    for _, s in ipairs(c.minimapStrips) do if s.shown then n = n + 1 end end
    return n
end

tests["minimap pin draw: the area outline is a closed strip from the minimap's middle"] = function(t)
    local c = client()
    local state = {}
    local pts = { { map = MAP, x = 0.49, y = 0.49 }, { map = MAP, x = 0.51, y = 0.49 }, { map = MAP, x = 0.51, y = 0.51 } }
    local r = Pin.Update(c, nil, state, { map = MAP, x = 0.52, y = 0.5 }, nil, nil, nil, { area = area(pts) })
    t.eq(type(r.area), "table", "the report has the area")
    local s = c.minimapStrips[1]
    t.ok(s ~= nil, "a strip was made")
    if not s then return end
    t.eq(s.shown, true)
    t.eq(#r.area, 1, "one outline")
    t.ok(#s.points >= 4, "an outline, closed")
    t.eq(#s.points, #r.area[1] + 1, "its corners and back to the first")
    t.ok(near(s.points[1][1], r.area[1][1].x) and near(s.points[1][2], r.area[1][1].y), "from the minimap's middle")
    t.ok(near(s.points[#s.points][1], s.points[1][1]) and near(s.points[#s.points][2], s.points[1][2]), "closed")
    Pin.Update(c, nil, state, { map = MAP, x = 0.52, y = 0.5 })
    t.eq(shownStrips(c), 0, "hidden with no area")
end

tests["minimap pin draw: two far groups are two strips"] = function(t)
    local c = client()
    c.setMinimap({ size = 140, radius = 400, rotates = false })
    local pts = { { map = MAP, x = 0.4, y = 0.5 }, { map = MAP, x = 0.6, y = 0.5 } }
    local r = Pin.Update(c, nil, {}, { map = MAP, x = 0.52, y = 0.5 }, nil, nil, nil, { area = area(pts) })
    t.eq(#(r.area or {}), 2, "two outlines")
    t.eq(shownStrips(c), 2, "one strip each")
end

tests["minimap pin draw: places on another map are left out"] = function(t)
    local c = client()
    local pts = { { map = 1437, x = 0.49, y = 0.49 }, { map = 1437, x = 0.51, y = 0.49 } }
    local r = Pin.Update(c, nil, {}, { map = MAP, x = 0.52, y = 0.5 }, nil, nil, nil, { area = area(pts) })
    t.eq(r.area, nil, "no outline")
    t.eq(shownStrips(c), 0, "no strip drawn")
end

-- Lazy CH1: as Flow's drawAreaMini (Modules/Nav/MinimapPin.lua :218-271),
-- a spot within radius + r is kept and the shape is clipped to the round
-- minimap; a spot beyond that is left out.
tests["minimap pin draw: a group with a spot at the rim is drawn, clipped"] = function(t)
    local c = client()
    local pts = { { map = MAP, x = 0.5, y = 0.5 }, { map = MAP, x = 0.5, y = 0.4 } }
    local r = Pin.Update(c, nil, {}, { map = MAP, x = 0.52, y = 0.5 }, nil, nil, nil, { area = area(pts) })
    t.eq(#(r.area or {}), 1, "one outline")
    t.eq(shownStrips(c), 1, "one strip drawn")
    local top, inside = -math.huge, true
    for _, p in ipairs((r.area or {})[1] or {}) do
        if p.x * p.x + p.y * p.y > 70 * 70 + 1e-6 then inside = false end
        if p.y > top then top = p.y end
    end
    t.ok(inside, "every corner inside the minimap")
    t.ok(top > 69, "the outline reaches the rim")
end

tests["minimap pin draw: a spot beyond radius + r is left out"] = function(t)
    local c = client()
    local pts = { { map = MAP, x = 0.5, y = 0.3 } }
    local r = Pin.Update(c, nil, {}, { map = MAP, x = 0.52, y = 0.5 }, nil, nil, nil, { area = area(pts) })
    t.eq(r.area, nil, "no outline")
    t.eq(shownStrips(c), 0, "no strip drawn")
end

-- Lazy N1: a slot whose strip the client refused does not stop the others.
tests["minimap pin draw: a refused strip does not stop the next slot"] = function(t)
    local c = client()
    c.setMinimap({ size = 140, radius = 400, rotates = false })
    local make = c.minimapStrip
    c.minimapStrip = function(spec)
        if spec.name == tostring(ns.id.addon) .. "MinimapArea" then return nil end
        return make(spec)
    end
    local pts = { { map = MAP, x = 0.4, y = 0.5 }, { map = MAP, x = 0.6, y = 0.5 } }
    local r = Pin.Update(c, nil, {}, { map = MAP, x = 0.52, y = 0.5 }, nil, nil, nil, { area = area(pts) })
    t.eq(#(r.area or {}), 2, "two outlines")
    t.eq(shownStrips(c), 1, "the second slot still drawn")
end

-- Lazy N2: as Flow, math.max(3, ...): at a wide zoom a ring is never a dot.
tests["minimap pin draw: the smallest ring is 3"] = function(t)
    local c = client()
    c.setMinimap({ size = 140, radius = 40000, rotates = false })
    local pts = { { map = MAP, x = 0.5, y = 0.5 } }
    local r = Pin.Update(c, nil, {}, { map = MAP, x = 0.52, y = 0.5 }, nil, nil, nil, { area = area(pts) })
    local o = (r.area or {})[1] or {}
    t.ok(#o >= 3, "an outline")
    for _, p in ipairs(o) do
        t.ok(math.abs(math.sqrt(p.x * p.x + p.y * p.y) - 3) < 0.01, "at 3 from the spot")
    end
end

tests["minimap pin draw: no frames, no lines: nothing breaks"] = function(t)
    local c = client()
    c.setFrames(false)
    local pts = area({ { map = MAP, x = 0.49, y = 0.49 }, { map = MAP, x = 0.51, y = 0.49 } })
    local ok, r = pcall(Pin.Update, c, nil, {}, { map = MAP, x = 0.52, y = 0.5 }, nil, nil, nil,
        { prof = { place = { map = MAP, x = 0.5, y = 0.47 } }, area = pts })
    t.ok(ok, "no error: " .. tostring(r))
    local c2 = client()
    c2.minimapStrip = function() return nil end
    local ok2 = pcall(Pin.Update, c2, nil, {}, { map = MAP, x = 0.52, y = 0.5 }, nil, nil, nil, { area = pts })
    t.ok(ok2, "a client with no lines")
end

return tests
