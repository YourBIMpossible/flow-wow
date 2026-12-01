-- Tests for A2-23 (ZFlow/UI/MinimapPin.lua): the pin's own look now hands
-- the current route step's area (UI/RouteArea.lua's Points) to the area
-- strip, so the strip is drawn in the game and not only when a test
-- passes the area in by hand. Driven through the module's look with a
-- small kernel. Made-up places. Not tested in game.
local _, ns = ...

local Pin = ns.MinimapPin
local tests = {}

local MAP = 1438

local function client()
    local c = ns.make.fakeClient()
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setMinimap({ size = 140, radius = 100, rotates = false })
    return c
end

local function areaStep()
    local points = {
        { map = MAP, x = 0.51, y = 0.50 },
        { map = MAP, x = 0.51, y = 0.51 },
        { map = MAP, x = 0.52, y = 0.51 },
    }
    return { kind = "quests", stops = { { label = "Boars", place = points[1], area = points } } }
end

local function pointStep()
    local p = { map = MAP, x = 0.52, y = 0.50 }
    return { kind = "quests", stops = { { label = "Boar", place = p, area = { p } } } }
end

-- A kernel with the arrow and the trip route; route() gives the current
-- step. uses, when given, replaces or adds modules (false removes one).
local function kernel(route, settings, uses)
    local k = { uses = {}, calls = 0 }
    function k.Setting() end
    function k.Module(_, m) k.module = m end
    function k.use(name) return k.uses[name] end
    k.uses.arrow = { Heading = function() return { map = MAP, x = 0.52, y = 0.5 } end }
    k.uses.tripRoute = { Current = function() k.calls = k.calls + 1; return route() end }
    for name, m in pairs(uses or {}) do
        if m == false then k.uses[name] = nil else k.uses[name] = m end
    end
    local api = Pin.Declare(k)
    local c = client()
    local s = { values = settings or {} }
    function s.get(self, key) return self.values[key] end
    local sched = {}
    function sched.every() end
    k.module.start({ client = c, store = { get = function() return nil end }, settings = s, sched = sched })
    return api, s, c, k
end

local function dumpArea(a)
    local out = {}
    local list = {}
    if type(a) == "table" then
        list = a
        if a.points then list = a.points end
    end
    for i, p in ipairs(list) do
        if type(p) == "table" then out[i] = tostring(p[1] or p.x) .. "," .. tostring(p[2] or p.y) end
    end
    return table.concat(out, ";")
end

local function strip(c) return (c.minimapStrips or {})[1] end

tests["minimap pin area: a step with an area draws the strip"] = function(t)
    local api, _, c, k = kernel(areaStep)
    local r = api.update()
    t.eq(k.calls, 1, "the route step was read")
    t.eq(type(r.area), "table", "the report has the area")
    local h = strip(c)
    t.ok(h ~= nil and h.shown == true, "the strip is shown")
    if not h then return end
    -- area-r3 outlines the group (Nav/AreaShape.lua), so more than the
    -- three places; the outline is closed by its first point again.
    local n = #h.points
    t.ok(n >= 4, "an outline and its first point again")
    if n >= 4 then t.ok(h.points[1][1] == h.points[n][1] and h.points[1][2] == h.points[n][2], "closed") end
end

tests["minimap pin area: a step without an area draws no strip and is still pinned"] = function(t)
    local api, _, c = kernel(pointStep)
    local r = api.update()
    t.eq(r.shown, true, "the pin still shows")
    t.eq(r.area, nil, "no area in the report")
    local h = strip(c)
    t.ok(h == nil or h.shown == false, "no strip on show")
end

tests["minimap pin area: turning the pin off hides the strip"] = function(t)
    local api, s, c = kernel(areaStep)
    api.update()
    local h = strip(c)
    t.ok(h ~= nil and h.shown == true, "shown first")
    if not h then return end
    s.values[Pin.SETTING] = false
    api.update()
    t.eq(h.shown, false, "off: the strip is hidden")
end

tests["minimap pin area: the same area standing still is not drawn again"] = function(t)
    local api, _, c = kernel(areaStep)
    api.update()
    api.update()
    api.update()
    local h = strip(c)
    t.ok(h ~= nil, "a strip was made")
    if not h then return end
    t.eq(h.draws, 1, "drawn once while nothing changed")
end

-- Twin N2: the objective's area (Nav/MobHopStep.lua) wins over the route
-- step's; the route is not read at all while it is there.
tests["minimap pin area: the objective's area beats the route step's"] = function(t)
    local mine = {
        { map = MAP, x = 0.53, y = 0.50 },
        { map = MAP, x = 0.53, y = 0.51 },
    }
    local asked = 0
    local hop = { Area = function() asked = asked + 1; return mine end }
    local api, _, _, k = kernel(areaStep, nil, { mobHopStep = hop })
    local r = api.update()
    t.eq(type(r.area), "table", "an area is reported")
    if type(r.area) ~= "table" then return end
    t.ok(asked >= 1, "drawn from the objective's points")
    local route = kernel(areaStep)
    t.ok(dumpArea(r.area) ~= dumpArea(route.update().area), "not the route step's area")
    t.eq(k.calls, 0, "the route step was not read")
end

-- Twin N2: the same points hand back the same list; changed points a new one.
tests["minimap pin area: the cached list is the same table while unchanged"] = function(t)
    local cache = {}
    local step = areaStep()
    local a = Pin.AreaOf(cache, step)
    t.eq(type(a), "table", "a list")
    t.eq(Pin.AreaOf(cache, areaStep()), a, "same points: the same table")
    local moved = areaStep()
    moved.stops[1].area[1] = { map = MAP, x = 0.40, y = 0.40 }
    moved.stops[1].place = moved.stops[1].area[1]
    local b = Pin.AreaOf(cache, moved)
    t.ok(b ~= nil and b ~= a, "moved points: a new table")
end

-- Twin N2: with no trip route, or one that throws, the pin still shows
-- and no area is drawn.
tests["minimap pin area: no trip route draws no strip"] = function(t)
    local api, _, c = kernel(areaStep, nil, { tripRoute = false })
    local r = api.update()
    t.eq(r.shown, true, "the pin still shows")
    t.eq(r.area, nil, "no area")
    local h = strip(c)
    t.ok(h == nil or h.shown == false, "no strip on show")
end

tests["minimap pin area: a trip route that throws draws no strip"] = function(t)
    local bad = { Current = function() error("boom") end }
    local api, _, c = kernel(areaStep, nil, { tripRoute = bad })
    local r = api.update()
    t.eq(r.shown, true, "the pin still shows")
    t.eq(r.area, nil, "no area")
    local h = strip(c)
    t.ok(h == nil or h.shown == false, "no strip on show")
end

return tests
