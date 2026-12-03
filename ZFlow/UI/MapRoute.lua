-- The route on the world map (lead section 387, R5): a numbered mark on
-- every stop of the route that is on the map the world map shows, in the
-- same numbers as the list beside the quest log (TL.Rows' rows,
-- each with a tooltip naming the stop; and a small card for that zone: its
-- name, the levels the game gives for it, how many of the route's stops
-- are in it and which comes next. Nothing is drawn, and the card is
-- hidden, when the route has nothing on the shown map. The setting
-- RL.SETTING (UI/RouteList.lua) turns it off with the list.
--
-- It shows only what the route holds and what the game says about the
-- map (client.mapInfo). When the game gives no levels for a map the card
-- says so; no level range is authored here.
--
-- This file names no template, colour, font, size or picture: the marks
-- and the card are the client's (client.routePins, client.mapCard).
--
-- B-19 (lead section 780): a left click on a mark opens that step, as
-- Flow's map marks do (Modules/Nav/MapOverlay.lua:193-208 -> N:ShowStop,
-- Nav.lua:4325-4328): the map's card shows the step (MR.StepCard) instead
-- of the zone, and a second click on the same mark gives the zone back.
-- The click comes from the client's marks (routePins h.onClick, a CLIENT
-- NEED in Core/Client.lua: the mark's OnClick calls fn(n, button)).
-- B-21 (lead section 788): a right click points your own waypoint at the
-- step (Nav/Waypoint.lua W.SetAt, as Alt + click on the map), and a right
-- click on the mark your waypoint is on takes it off (W.Clear), as Flow's
-- "Point the arrow here (your waypoint)" (MapOverlay.lua:193-208,
-- M.PointHere). The rest of Flow's menu (go here next, hide) is not here.
--
-- LOOK ONLY: nothing is moved, targeted, cast or sent. A left click
-- changes what the map's card says; a right click sets or clears your own
-- waypoint (saved data only, nothing in the game changes).
--
--   MR.Pins(rows, map[, shade]) -> pins   (pure) the marks for the shown
--                                map; with a shade ({ you, size, palette,
--                                byDistance }) each mark also carries its
--                                colour (r, g, b), MR.Colour's
--   MR.Colour(row, yards, palette, byDistance, away) -> r, g, b or nil
--                                (pure) the mark's colour, slice 4
--   MR.Card(rows, map, info) -> card or nil   (pure) the zone card
--   MR.StepCard(row) -> card or nil   (pure) one step's card
--   MR.PointLabel(row) -> the waypoint's label, or nil when it would not do
--   MR.Declare(k, diag) -> api   api.Refresh(), api.Shown(),
--                                api.Click(n, button), api.Opened()
-- Not tested in game.
local _, ns = ...

local MR = {}
ns.MapRoute = MR

local N = ns.Nav

-- The arrow's here distance (N.AT_POINT): ArrowView loads before
-- this file and the value is a constant, so it is read once here.
local at = 24
if N and N.AT_POINT then at = N.AT_POINT end

MR.NAME = "mapRoute"
MR.EVERY = 0.25
MR.PIN = "Stop %d: %s"
MR.NO_NAME = "This zone"
MR.LEVELS = "Levels %d to %d"
MR.LEVEL_ONE = "Level %d"
MR.NO_LEVELS = "Level range not known"
MR.STOPS = "%d route stops here"
MR.STOP_ONE = "1 route stop here"
MR.NO_STOPS = "No route stop to walk to here yet"
MR.WAITING = "%d waiting here"
MR.NEXT = "Next here: stop %d. %s"
MR.NEXT_NOW = "Next here: stop %d, where the arrow points. %s"

local function isText(v) return type(v) == "string" and v ~= "" end

local function onMap(r, map)
    return type(r) == "table" and type(r.place) == "table" and map ~= nil and r.place.map == map
end

-- Slice 4: the colour of one mark, from the one contract (Nav/
-- RouteColor.lua RC.Of), the colour the trail's first leg takes. The
-- state is the mark's: "away" when the shown map is not the player's
-- (every mark grey), "here" for the current stop under N.AT_POINT
-- yards (the arrow's own rule), else "zone" (the distance ramp at the
-- yards). nil when the contract is not loaded (the mark then keeps
-- the client's fallback colour).
function MR.Colour(row, yards, palette, byDistance, away)
    local RC = ns.RouteColor
    if type(RC) ~= "table" or type(RC.Of) ~= "function" then return nil end
    local state = "zone"
    if away then
        state = "away"
    elseif type(row) == "table" and row.now == true and type(yards) == "number"
        and yards < at then
        state = "here"
    end
    local r, g, b = RC.Of({ state = state }, yards, palette, byDistance)
    return r, g, b
end

-- The marks for the map shown: the numbered rows on it, in route order.
-- shade (slice 4, optional): { you = your place, size = the map's size
-- in yards, palette, byDistance } — with it, each mark carries its
-- colour (r, g, b); the yards are the trail's own sums (MRL.Yards).
function MR.Pins(rows, map, shade)
    local pins = {}
    for _, r in ipairs(type(rows) == "table" and rows or {}) do
        if r.n and onMap(r, map) then
            local pin = { n = r.n, x = r.place.x, y = r.place.y, now = r.now == true,
                text = MR.PIN:format(r.n, tostring(r.text)), sub = r.sub }
            if type(shade) == "table" then
                local MRL = ns.MapRouteLines
                local yards
                if type(MRL) == "table" and type(MRL.Yards) == "function" then
                    yards = MRL.Yards(shade.you, r.place, shade.size)
                end
                local away = type(shade.you) == "table" and shade.you.map ~= nil and shade.you.map ~= map
                local cr, cg, cb = MR.Colour(r, yards, shade.palette, shade.byDistance, away)
                if cr then pin.r, pin.g, pin.b = cr, cg, cb end
            end
            pins[#pins + 1] = pin
        end
    end
    return pins
end

-- The zone card, or nil when the route has nothing on this map.
-- info: { name, low, high } from client.mapInfo, or nil.
function MR.Card(rows, map, info)
    local stops, waiting, first = 0, 0, nil
    for _, r in ipairs(type(rows) == "table" and rows or {}) do
        if onMap(r, map) then
            if r.n then
                stops = stops + 1
                first = first or r
            else
                waiting = waiting + 1
            end
        end
    end
    if stops == 0 and waiting == 0 then return nil end
    info = type(info) == "table" and info or {}
    local lines = {}
    if type(info.low) == "number" and type(info.high) == "number" then
        lines[#lines + 1] = info.low == info.high and MR.LEVEL_ONE:format(info.low)
            or MR.LEVELS:format(info.low, info.high)
    else
        lines[#lines + 1] = MR.NO_LEVELS
    end
    if stops == 0 then
        lines[#lines + 1] = MR.NO_STOPS
    else
        lines[#lines + 1] = stops == 1 and MR.STOP_ONE or MR.STOPS:format(stops)
    end
    if waiting > 0 then lines[#lines + 1] = MR.WAITING:format(waiting) end
    if first then
        lines[#lines + 1] = (first.now and MR.NEXT_NOW or MR.NEXT):format(first.n, tostring(first.text))
    end
    return { title = isText(info.name) and info.name or MR.NO_NAME, lines = lines,
        stops = stops, waiting = waiting, next = first and first.n or nil }
end

-- One step's card: its number and words, what it is, how far.
function MR.StepCard(row)
    if type(row) ~= "table" or row.n == nil then return nil end
    local lines = {}
    if isText(row.sub) then lines[#lines + 1] = row.sub end
    if isText(row.dist) then lines[#lines + 1] = row.dist end
    return { title = MR.PIN:format(row.n, tostring(row.text)), lines = lines }
end

-- The label your waypoint gets from a step: its words, when the waypoint
-- can take them (Nav/Waypoint.lua: no "|", no control character, at most
-- W.LABEL_MAX bytes); nil otherwise (the waypoint then has no label).
function MR.PointLabel(row)
    if type(row) ~= "table" or not isText(row.text) then return nil end
    local W = ns.Nav and ns.Nav.Waypoint
    local max = 40
    if type(W) == "table" and type(W.LABEL_MAX) == "number" then max = W.LABEL_MAX end
    if row.text:find("[%c|]") or #row.text > max then return nil end
    return row.text
end

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

-- A colour share as the redraw signature says it (an if, not the
-- and-or form).
local function fmt(v)
    if v then return string.format("%.3f", v) end
    return ""
end

function MR.Declare(k, diag)
    local api = {}
    local ctx
    local pins, card
    local lastSig
    local drawn = false
    local opened            -- the mark number whose step the card shows
    local onMapRows = {}    -- [n] = the route row of each mark on the shown map

    local function client() return ctx and ctx.client or k.client end

    local function on()
        local RL = ns.RouteList
        local s = ctx and ctx.settings
        if not RL or type(s) ~= "table" or type(s.get) ~= "function" then return true end
        local ok, v = pcall(s.get, s, RL.SETTING)
        return not (ok and v == false)
    end

    -- Fault 9, second slice: "On the map, show only my waypoint while
    -- one is set" (nav.mapWaypointOnly, UI/MapRouteLines.lua): with a
    -- waypoint of your own set and the choice on, the marks and the
    -- zone card stay off the map too, so the waypoint shows alone.
    -- The marks have no pointed-at state, so pointing never lifts it.
    local function waypointOnly()
        local MRL = ns.MapRouteLines
        local key = MRL and MRL.WAYPOINT_SETTING
        if type(key) ~= "string" then return false end
        local s = ctx and ctx.settings
        if type(s) ~= "table" or type(s.get) ~= "function" then return false end
        local ok, v = pcall(s.get, s, key)
        if ok and v == false then return false end
        return ask(client(), "waypoint") ~= nil
    end

    -- The Steps choice "Area" (nav.routeShown, Nav/TripRoute.lua).
    local function areaChosen()
        local T = ns.Nav and ns.Nav.TripRoute
        if type(T) ~= "table" then return false end
        local s = ctx and ctx.settings
        if type(s) ~= "table" or type(s.get) ~= "function" then return false end
        local ok, v = pcall(s.get, s, "nav.routeShown")
        if ok then return v == T.SHOWN_AREA end
        return false
    end

    -- Where the player stands, with the map's size (RouteHere's here).
    local function hereNow()
        local c = client()
        local pos = ask(c, "position")
        local here = {}
        if type(pos) == "table" then here.map, here.x, here.y = pos.map, pos.x, pos.y end
        if here.map ~= nil then
            local size = ask(c, "mapSize", here.map)
            if type(size) == "table" then here.size = { w = size.w, h = size.h } end
        end
        return here
    end

    local function view()
        local r = k.use and k.use("tripRoute")
        if not (r and type(r.View) == "function") then return nil end
        local ok, v = pcall(r.View)
        if ok and type(v) == "table" then return v end
        return nil
    end

    local function clear()
        if not drawn then return end
        if pins then pcall(pins.clear) end
        if card then pcall(card.hide) end
        drawn, lastSig, opened, onMapRows = false, nil, nil, {}
    end

    function api.Shown()
        return drawn
    end

    function api.Opened() return opened end

    -- A click on mark n: a left click opens its step, or closes it when it
    -- is the one open. Anything else does nothing.
    -- B-21: your waypoint on the step of mark n, or off it when it is
    -- already there.
    local function point(row)
        local W = ns.Nav and ns.Nav.Waypoint
        local store = k.store
        if ctx and ctx.store then store = ctx.store end
        if type(W) ~= "table" or type(row.place) ~= "table" then return false end
        local slot = W.Slot(store)
        if not slot then return false end
        local wp = W.Get(slot)
        local p = row.place
        if type(wp) == "table" and wp.map == p.map and math.abs(wp.x - p.x) < 0.005 and math.abs(wp.y - p.y) < 0.005 then
            W.Clear(slot)
            return true
        end
        return W.SetAt(slot, p.map, p.x, p.y, MR.PointLabel(row)) ~= nil
    end

    function api.Click(n, button)
        if not drawn or onMapRows[n] == nil then return false end
        if button == "RightButton" then return point(onMapRows[n]) end
        if button ~= nil and button ~= "LeftButton" then return false end
        if opened == n then
            opened = nil
        else
            opened = n
        end
        lastSig = nil
        api.Refresh()
        return true
    end

    -- The tick: the marks and the card follow the route and the shown map.
    function api.Refresh()
        if not ctx then return end
        if not on() then
            clear()
            return
        end
        -- The waypoint alone on the map (waypointOnly, above).
        if waypointOnly() then
            clear()
            return
        end
        local c = client()
        if not pins then
            pins = ask(c, "routePins")
            if type(pins) ~= "table" then
                pins = nil
            elseif type(pins.onClick) == "function" then
                pcall(pins.onClick, function(n, button) api.Click(n, button) end)
            end
        end
        if not pins then return end
        local okMap, map = pcall(pins.map)
        local TL = ns.Nav and ns.Nav.TrackerList
        local rows
        if okMap and map ~= nil and TL then
            -- The Steps choice "Area": only the steps around you are marked.
            local v = view()
            if v and areaChosen() then v = TL.AreaView(v, hereNow()) end
            rows = TL.Rows(v, nil, TL.ALL)
        end
        if not rows then
            clear()
            return
        end
        -- Slice 4: the marks' shade — your place and the shown map's
        -- size (the yards), the arrow's palette and its one-colour
        -- setting, read as the trail reads them.
        local palette, byDistance
        local s = ctx and ctx.settings
        if type(s) == "table" and type(s.get) == "function" then
            local okP, p = pcall(s.get, s, "arrow.palette")
            if okP and type(p) == "string" then palette = p end
            local okB, b = pcall(s.get, s, "arrow.byDistance")
            if okB and b == false then byDistance = false end
        end
        local marks = MR.Pins(rows, map, { you = ask(c, "position"), size = ask(c, "mapSize", map),
            palette = palette, byDistance = byDistance })
        local zone = MR.Card(rows, map, ask(c, "mapInfo", map))
        if not zone then
            clear()
            return
        end
        onMapRows = {}
        for _, r in ipairs(rows) do
            if r.n and onMap(r, map) then onMapRows[r.n] = r end
        end
        if opened ~= nil and onMapRows[opened] == nil then opened = nil end
        local shown = { title = zone.title, lines = zone.lines }
        if opened ~= nil then shown = MR.StepCard(onMapRows[opened]) end
        local sig = { tostring(map), shown.title, tostring(opened) }
        for _, l in ipairs(shown.lines) do sig[#sig + 1] = l end
        for _, p in ipairs(marks) do
            sig[#sig + 1] = table.concat({ p.n, p.x, p.y, tostring(p.text), tostring(p.sub), tostring(p.now),
                fmt(p.r), fmt(p.g), fmt(p.b) }, "|")
        end
        sig = table.concat(sig, "\n")
        if drawn and sig == lastSig then return end
        pcall(pins.draw, marks)
        if not card then
            card = ask(c, "mapCard")
            if type(card) ~= "table" then card = nil end
        end
        if card then pcall(card.show, shown) end
        drawn, lastSig = true, sig
    end

    k:Module({
        name = MR.NAME,
        needs = { "client", "settings", "store" },
        ticks = { { every = MR.EVERY, when = "always", run = function() api.Refresh() end } },
        start = function(c) ctx = c end,
        stop = function()
            drawn = true
            clear()
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.mapRoute = MR.Declare(ns, ns.diag)