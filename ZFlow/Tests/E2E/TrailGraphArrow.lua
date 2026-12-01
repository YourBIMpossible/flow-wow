local _, ns = ...

-- End to end (A1-20): the whole add-on loaded the way the game loads it
-- (ns.offline.addon), on a fake client. The player walks outdoors on a
-- made-up map (1411, 1000 x 1000 yards); the paths walked become a trail
-- graph, and the step the arrow is given (the trails module's Refine, the
-- one UI/Arrow.lua asks) is pointed along a path walked when that beats
-- the straight line, as Flow Modules/Nav/Nav.lua :3600-3725 does. Not
-- tested in game. Look only.

local tests = {}
local MAP = 1411

local function start(opts)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, {})
    c.setScreen(1024, 768)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setClass("WARRIOR"); c.setFaction("Horde")
    c.setIndoors(false)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    if opts and opts.off then addon.settings:set("nav.arrowPaths", false) end
    c.advance(2, 4)
    return c, addon
end

local function at(c, x, y)
    c.setPosition(MAP, x / 1000, y / 1000)
    c.advance(1.1, 2)
end

-- Walks the corners in turn, 12 yards a look (about 11 yd/s, a run).
local function walk(c, corners)
    at(c, corners[1][1], corners[1][2])
    for i = 2, #corners do
        local x0, y0 = corners[i - 1][1], corners[i - 1][2]
        local x1, y1 = corners[i][1], corners[i][2]
        local len = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
        local n = math.max(1, math.ceil(len / 12 - 1e-9))
        for s = 1, n do at(c, x0 + (x1 - x0) * s / n, y0 + (y1 - y0) * s / n) end
    end
end

local function ask(addon, x, y)
    local step = { place = { cont = 1, map = MAP, x = x / 1000, y = y / 1000 } }
    local out = addon.trails.refine(step)
    return out, step
end

local function yards(out)
    return out.place.x * 1000, out.place.y * 1000
end

tests["trail graph arrow e2e: past a cliff walked round, the arrow leads along the trail"] = function(t)
    local c, addon = start()
    walk(c, { { 500, 500 }, { 800, 500 }, { 800, 800 } })
    at(c, 500, 500)
    local out = ask(addon, 800, 800)
    t.eq(out.trail, true, "the step is along a path walked")
    local x, y = yards(out)
    t.ok(x > 510 and x <= 536 and math.abs(y - 500) < 1, ("leads east along the trail (%.1f, %.1f)"):format(x, y))
end

tests["trail graph arrow e2e: a trail twice the straight line or more stays straight"] = function(t)
    local c, addon = start()
    walk(c, { { 500, 500 }, { 900, 500 }, { 900, 700 }, { 700, 700 } })
    at(c, 500, 500)
    local out, step = ask(addon, 700, 700)
    t.ok(out.trail ~= true, "not along the trail")
    t.eq(out.place.x, step.place.x)
    t.eq(out.place.y, step.place.y)
end

tests["trail graph arrow e2e: a lead over 60 degrees off stays straight and is not tried again for 15 s"] = function(t)
    local c, addon = start()
    walk(c, { { 200, 200 }, { 400, 200 }, { 400, 800 } })
    at(c, 200, 200)
    local out = ask(addon, 370, 800)
    t.ok(out.trail ~= true, "a lead 74 degrees off the target stays straight")
    -- Near the corner the lead would be fine, but the key is off for 15 s.
    at(c, 390, 200)
    out = ask(addon, 370, 800)
    t.ok(out.trail ~= true, "not tried again inside 15 s")
    c.advance(14, 2)
    out = ask(addon, 370, 800)
    t.eq(out.trail, true, "tried again after 15 s, and the lead is good now")
end

tests["trail graph arrow e2e: a target under 80 yd stays straight"] = function(t)
    local c, addon = start()
    walk(c, { { 200, 200 }, { 400, 200 } })
    at(c, 200, 200)
    local out = ask(addon, 270, 200)
    t.ok(out.trail ~= true, "70 yd: straight")
end

tests["trail graph arrow e2e: off the path by more than 60 yd plans again"] = function(t)
    local c, addon = start()
    walk(c, { { 104, 100 }, { 500, 100 }, { 500, 496 } })
    walk(c, { { 104, 292 }, { 500, 292 }, { 500, 304 } })
    at(c, 104, 100)
    local out = ask(addon, 500, 496)
    t.eq(out.trail, true)
    local _, y = yards(out)
    t.ok(math.abs(y - 100) < 1, "first along the south trail")
    at(c, 104, 292)
    c.advance(3, 2)
    out = ask(addon, 500, 496)
    t.eq(out.trail, true, "a new way is planned")
    local x2, y2 = yards(out)
    t.ok(math.abs(y2 - 292) < 1 and x2 > 104, ("now along the north trail (%.1f, %.1f)"):format(x2, y2))
end

tests["trail graph arrow e2e: the setting off leaves the arrow straight"] = function(t)
    local c, addon = start({ off = true })
    walk(c, { { 500, 500 }, { 800, 500 }, { 800, 800 } })
    at(c, 500, 500)
    local out = ask(addon, 800, 800)
    t.ok(out.trail ~= true, "off: straight")
end

-- Wraps TrailGraph's fn to count calls; returns the counter and an undo.
local function spy(G, name)
    local real = G[name]
    local box = { n = 0 }
    G[name] = function(...) box.n = box.n + 1; return real(...) end
    return box, function() G[name] = real end
end

tests["trail graph arrow e2e: a full map is thinned once, and the walk goes on joined"] = function(t)
    local c, addon = start()
    local G = addon.Nav.TrailGraph
    G.MAX_NODES = 36
    local box, undo = spy(G, "Thin")
    local ok, err = pcall(function()
        walk(c, { { 500, 500 }, { 800, 500 }, { 800, 800 }, { 800, 950 } })
        t.eq(box.n, 1, "thinned once on this map this session")
        at(c, 500, 500)
        local out = ask(addon, 800, 950)
        t.ok(out.trail == true, "the points after the thinning are joined to the trail")
    end)
    undo()
    if not ok then error(err, 0) end
end

tests["trail graph arrow e2e: a target with no worthwhile way is not searched again for REPLAN s"] = function(t)
    local c, addon = start()
    local box, undo = spy(addon.Nav.TrailGraph, "Search")
    local ok, err = pcall(function()
        walk(c, { { 500, 500 }, { 900, 500 }, { 900, 700 }, { 700, 700 } })
        at(c, 500, 500)
        box.n = 0
        ask(addon, 700, 700)
        ask(addon, 700, 700)
        ask(addon, 700, 700)
        t.eq(box.n, 1, "one search for a failed target inside REPLAN")
        c.advance(addon.Nav.TrailGraph.REPLAN + 0.5, 2)
        ask(addon, 700, 700)
        t.eq(box.n, 2, "searched again after REPLAN")
    end)
    undo()
    if not ok then error(err, 0) end
end

tests["trail graph arrow e2e: held targets are let go once their time is up"] = function(t)
    local c, addon = start()
    walk(c, { { 500, 500 }, { 900, 500 }, { 900, 700 }, { 700, 700 } })
    at(c, 500, 500)
    for i = 1, 5 do ask(addon, 700 + i, 700) end
    t.eq(addon.trailPaths.held(), 5, "each failed target is held")
    c.advance(addon.Nav.TrailGraph.HEADING_OFF + 1, 2)
    ask(addon, 650, 650)
    -- The last ask holds its own target, so exactly one is left: all five
    -- stale holds went, not all but one.
    t.eq(addon.trailPaths.held(), 1, "every expired hold is dropped, only the new one stays")
end

tests["trail graph arrow e2e: a stretch flown is not learned, so the arrow stays straight"] = function(t)
    local c, addon = start()
    c.setFlying(true)
    walk(c, { { 500, 500 }, { 800, 500 }, { 800, 800 } })
    c.setFlying(false)
    at(c, 500, 500)
    local out, step = ask(addon, 800, 800)
    t.ok(out.trail ~= true, "no trail learned while flying")
    t.eq(out.place.x, step.place.x)
end

tests["trail graph arrow e2e: a look while not moving records no point"] = function(t)
    local c, addon = start()
    c.setMoving(false)
    walk(c, { { 500, 500 }, { 800, 500 }, { 800, 800 } })
    c.setMoving(true)
    at(c, 500, 500)
    local out, step = ask(addon, 800, 800)
    t.ok(out.trail ~= true, "no trail learned while not moving")
    t.eq(out.place.x, step.place.x)
end

tests["trail graph arrow e2e: moving and not flying still learns the trail"] = function(t)
    local c, addon = start()
    c.setMoving(true)
    c.setFlying(false)
    walk(c, { { 500, 500 }, { 800, 500 }, { 800, 800 } })
    at(c, 500, 500)
    local out = ask(addon, 800, 800)
    t.eq(out.trail, true, "the step is along a path walked")
end

return tests
