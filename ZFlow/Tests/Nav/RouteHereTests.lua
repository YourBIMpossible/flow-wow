local _, ns = ...
-- A2-20 (lead section 674): the tracker's "here" mode, data half
-- (Nav/RouteHere.lua). Ported from legacy Flow's rule (Modules/Nav/Nav.lua
-- N.IsHere / N.HereStops, N.HERE_YARDS = 150): the next step, and every step
-- within the yards of the player or of the next step, in route order.
-- Made-up stops and places; not tested in game.

local tests = {}

local function RH() return ns.Nav.RouteHere end

-- A 1000 x 1000 yard map: a share of 0.1 is 100 yards.
local HERE = { map = 1, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }

local function stop(label, map, x, y, area)
    return { label = label, place = { map = map, x = x, y = y }, area = area }
end

local function labels(list)
    local out = {}
    for i, s in ipairs(list) do out[i] = s.label end
    return table.concat(out, ",")
end

tests["route here: the next step is always here"] = function(t)
    local list = RH().Stops({ stop("far", 1, 0.9, 0.9) }, HERE)
    t.eq(labels(list), "far")
end

tests["route here: steps near the player or the next step, in route order"] = function(t)
    local stops = {
        stop("next", 1, 0.9, 0.9),        -- far from the player, always here
        stop("away", 1, 0.1, 0.1),        -- 565 yards from both
        stop("byMe", 1, 0.55, 0.5),       -- 50 yards from the player
        stop("byNext", 1, 0.95, 0.9),     -- 50 yards from the next step
    }
    t.eq(labels(RH().Stops(stops, HERE)), "next,byMe,byNext")
end

tests["route here: the yards edge is inside, one past it is not"] = function(t)
    local stops = { stop("next", 1, 0.5, 0.5), stop("edge", 1, 0.5, 0.35), stop("past", 1, 0.5, 0.849) }
    local list = RH().Stops(stops, { map = 1, x = 0.5, y = 0.2, size = { w = 1000, h = 1000 } })
    -- edge: 150 yards from the player; past: 349 from the next step and 649 from the player
    t.eq(labels(list), "next,edge")
    t.eq(RH().YARDS, 150, "Flow's N.HERE_YARDS")
end

tests["route here: a step on another map is not here"] = function(t)
    local stops = { stop("next", 1, 0.5, 0.5), stop("other", 2, 0.5, 0.5) }
    t.eq(labels(RH().Stops(stops, HERE)), "next")
end

tests["route here: an area point near the player counts"] = function(t)
    local area = { { map = 1, x = 0.1, y = 0.1 }, { map = 1, x = 0.52, y = 0.5 } }
    local stops = { stop("next", 1, 0.9, 0.9), stop("roam", 1, 0.1, 0.1, area) }
    t.eq(labels(RH().Stops(stops, HERE)), "next,roam")
end

tests["route here: with no map size nothing is measured, only the next step"] = function(t)
    local stops = { stop("next", 1, 0.5, 0.5), stop("byMe", 1, 0.5, 0.5) }
    t.eq(labels(RH().Stops(stops, { map = 1, x = 0.5, y = 0.5 })), "next")
end

tests["route here: no player position still measures from the next step"] = function(t)
    local stops = { stop("next", 1, 0.5, 0.5), stop("byNext", 1, 0.52, 0.5), stop("away", 1, 0.1, 0.1) }
    t.eq(labels(RH().Stops(stops, { map = 1, size = { w = 1000, h = 1000 } })), "next,byNext")
end

tests["route here: nothing planned is an empty list"] = function(t)
    t.eq(#RH().Stops(nil, HERE), 0)
    t.eq(#RH().Stops({}, HERE), 0)
    t.eq(#RH().Stops({ stop("next", 1, 0.5, 0.5) }, nil), 1)
end

tests["route here: the list is copies, the stops are not changed"] = function(t)
    local s = stop("next", 1, 0.5, 0.5)
    local list = RH().Stops({ s }, HERE)
    list[1].label = "changed"
    t.eq(s.label, "next")
    t.eq(list[1].index, 1, "each carries its place on the route")
end

-- A2-20 wiring (lead section 969 item 5), as Flow's RouteTracker.lua :170-175
-- and :478-499: with "here" on (off unless chosen), the tracker lists the
-- route's steps around you (RouteHere) and its title says "N here, M steps".
-- Fails before: RouteHere had no caller; no RT.HereView, RT.Title or setting.
tests["route tracker A2-20: here mode lists the steps around you, the title counts them"] = function(t)
    local RT = ns.RouteTracker
    t.eq(type(RT.HereView), "function")
    if type(RT.HereView) ~= "function" then return end
    local here = { map = 1, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }
    local view = { stops = {
        { quest = 1, label = "Next", place = { map = 1, x = 0.9, y = 0.9 } },
        { quest = 2, label = "Near", place = { map = 1, x = 0.51, y = 0.5 } },
        { quest = 3, label = "Far", place = { map = 1, x = 0.1, y = 0.1 } },
    }, left = { { quest = 9, label = "Elsewhere", why = "x" } } }
    local hv, nHere, total = RT.HereView(view, here)
    t.eq(total, 3)
    t.eq(nHere, 2, "the next step and the near one")
    local labels = {}
    for i, st in ipairs(hv.stops) do labels[i] = st.label end
    t.eq(labels, { "Next", "Near" })
    t.eq(#hv.left, 1, "what is off the route stays listed")
    t.eq(#view.stops, 3, "the view is not changed")
    t.eq(RT.Title("Z", 2, 3, true), "Z: " .. RT.HEADER .. "  " .. RT.HERE_COUNT:format(2, 3))
    t.eq(RT.Title("Z", 2, 3, false), "Z: " .. RT.HEADER)
    t.eq(RT.HERE_SETTING, "nav.trackerHere")
    t.eq(RT.HereView(nil, here), nil)
end

-- A2-20 follow-up (Twin, lead section 978): as Flow's RouteTracker.lua
-- :478-479, the here count is in the title only when the route has steps;
-- none says no count, never "0 around you of 0 steps". Fails before: it did.
tests["route tracker A2-20: no steps, no count in the title"] = function(t)
    local RT = ns.RouteTracker
    t.eq(RT.Title("Z", 0, 0, true), "Z: " .. RT.HEADER, "no steps: no count")
    t.eq(RT.Title("Z", 0, 3, true), "Z: " .. RT.HEADER .. "  " .. RT.HERE_COUNT:format(0, 3), "steps, none here: the count")
end

-- A2-20 follow-up (Twin, lead section 983.2): with the quest route's View()
-- empty, the tracker lists the walked route (Current: a trip or a dungeon
-- run), and here mode filters that too: the stop over 150 yd off is
-- dropped and the title counts it. The tracker on a kernel with a stand-in
-- tripRoute. Fails before 9b26739b: only the view was filtered.
local function tracker(kind)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setZone(1, 1436); c.setPosition(1436, 0.5, 0.5); c.setMapSize(1436, 1000, 1000)
    local walked = { kind = kind, stops = {
        { label = "Near " .. kind, place = { map = 1436, x = 0.52, y = 0.5 } },
        { label = "Far " .. kind, place = { map = 1436, x = 0.9, y = 0.5 } },
    } }
    local k = ns.Kernel({}, c)
    k:Module({ name = "tripRoute", provides = {
        View = function() return { stops = {}, left = {} } end,
        Current = function() return walked end,
    } })
    ns.RouteTracker.Declare(k, nil)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN")
    k.settings:set(ns.RouteTracker.HERE_SETTING, true)
    c.advance(ns.RouteTracker.EVERY + 1, 5)
    return c.kitWindows()[ns.RouteTracker.ID]
end

local function texts(w)
    local out = {}
    local function walk(parts)
        if type(parts) ~= "table" then return end
        for _, p in ipairs(parts) do
            if type(p) == "table" then
                if type(p.text) == "string" then out[#out + 1] = p.text end
                walk(p.children)
            end
        end
    end
    if type(w) == "table" then walk(w.parts) end
    return table.concat(out, " / ")
end

tests["route tracker A2-20: here mode filters a trip or a run when the view is empty"] = function(t)
    for _, kind in ipairs({ "trip", "run" }) do
        local w = tracker(kind)
        t.ok(type(w) == "table", kind .. ": the window is drawn")
        if type(w) == "table" then
            local all = texts(w)
            t.ok(all:find("Near " .. kind, 1, true) ~= nil, kind .. ": the near stop is listed: " .. all)
            t.ok(all:find("Far " .. kind, 1, true) == nil, kind .. ": the far stop is dropped: " .. all)
            t.eq(w.title, ns.RouteTracker.Title(ns.id.title, 1, 2, true), kind .. ": the title counts it")
        end
    end
end

tests["route tracker A2-20: one choice of what the tracker lists (section 762)"] = function(t)
    local RT = ns.RouteTracker
    t.eq(type(RT.Source), "function")
    if type(RT.Source) ~= "function" then return end
    local cur = { stops = { { label = "x" } } }
    t.eq(RT.Source({ stops = {}, left = {} }, cur), cur, "empty view: the walked route")
    local v = { stops = { { label = "v" } } }
    t.eq(RT.Source(v, cur), v, "a view with stops")
    local held = { stops = {}, left = { { label = "l" } } }
    t.eq(RT.Source(held, cur), held, "a view with steps that cannot be placed")
    t.eq(RT.Source(nil, cur), cur)
    t.eq(RT.Source(nil, nil), nil)
end

-- Plexy (lead section 1009, section 757): the here count is in our own
-- words, not Flow's ("%d here, %d steps", Flow RouteTracker.lua:479).
-- Fails before: the constant was Flow's words.
tests["route tracker A2-20: the here count is in our own words"] = function(t)
    local RT = ns.RouteTracker
    t.eq(RT.HERE_COUNT, "%d around you of %d steps")
    t.eq(RT.HERE_COUNT:format(2, 5), "2 around you of 5 steps")
    t.ok(not RT.Title("Z", 2, 5, true):find("here, ", 1, true), "not Flow's words in the title")
end

return tests
