local _, ns = ...

-- Map toggles (FLOW-PARITY B-13, B-14; lead section 843.2, plan accepted
-- 846.4): the two switches the world map button's menu shows, as Flow's
-- own map buttons do (MapFlights.lua :615-688 for the flight masters,
-- MapOverlay.lua :1261-1292 for the route).
--
-- State only. Each switch is a setting the map drawing already reads:
--   flight masters  nav.mapFlights  (Nav/MapFlights.lua, off as made)
--   route           nav.mapTrail    (UI/MapRouteLines.lua, on as made)
-- The route lines are drawn only while nav.routePanel (UI/RouteList.lua) is
-- on too (MapRouteLines on(), :265-275), so RouteShown() is both (B-13
-- CHANGES-1, lead section 852.5). SetRoute changes nav.mapTrail only.
-- so no new setting and no new default. Both draw on their own ticks, so a
-- change shows at the next one. The menu listing is a lead patch for
-- UI/ArrowMenu.lua (held).
--
--   MT.Items(flightsOn, routeOn) -> { { key, text, checked } } the two rows
--   MT.Declare(k) -> api, module "mapToggles" providing:
--     FlightsShown(), SetFlights(on), RouteShown(), SetRoute(on),
--     MenuItems(), Toggle(key) -> the new state, or nil for another key
-- A1-33 part (1): MT.Declare(k, diag) adds "<slash> map on|off" (Flow's
-- word, Flow d78839f7 Modules/Nav/MapOverlay.lua:1649): on and off SetRoute and say the
-- new state, the bare word says the state. The words are ours.

local MT = {}
ns.MapToggles = MT

MT.NAME = "mapToggles"
MT.FLIGHTS = "map.flights"
MT.ROUTE = "map.route"
MT.FLIGHTS_TEXT = "Flight masters on the map"
MT.ROUTE_TEXT = "Your route on the map"
MT.WORD = "map"
MT.HELP = "the world map draws your route: map on|off"
-- Said by the word before the add-on has started (C-10's NOT_READY pattern).
MT.NOT_READY = "the map word is not ready yet; try again in a moment."

-- The settings each switch reads, looked up when used (the files load in any order).
local function flightsKey()
    local MF = ns.MapFlights
    if type(MF) == "table" then return MF.SETTING end
    return nil
end

local function routeKey()
    local MRL = ns.MapRouteLines
    if type(MRL) == "table" then return MRL.TRAIL_SETTING end
    return nil
end

local function panelKey()
    local RL = ns.RouteList
    if type(RL) == "table" then return RL.SETTING end
    return nil
end

function MT.Items(flightsOn, routeOn)
    return {
        { key = MT.FLIGHTS, text = MT.FLIGHTS_TEXT, checked = flightsOn == true },
        { key = MT.ROUTE, text = MT.ROUTE_TEXT, checked = routeOn == true },
    }
end

function MT.Declare(k, diag)
    local api = {}
    local ctx

    local function get(key, default)
        local s = ctx and ctx.settings
        if key == nil or type(s) ~= "table" or type(s.get) ~= "function" then return default end
        local ok, v = pcall(s.get, s, key)
        if not ok or type(v) ~= "boolean" then return default end
        return v
    end

    local function set(key, on)
        local s = ctx and ctx.settings
        if key == nil or type(s) ~= "table" or type(s.set) ~= "function" then return false end
        local ok = pcall(s.set, s, key, on == true)
        return ok
    end

    function api.FlightsShown() return get(flightsKey(), false) end
    function api.RouteShown() return get(routeKey(), true) and get(panelKey(), true) end
    function api.SetFlights(on) return set(flightsKey(), on) end
    function api.SetRoute(on) return set(routeKey(), on) end

    function api.MenuItems()
        return MT.Items(api.FlightsShown(), api.RouteShown())
    end

    function api.Toggle(key)
        if key == MT.FLIGHTS then
            api.SetFlights(not api.FlightsShown())
            return api.FlightsShown()
        end
        if key == MT.ROUTE then
            api.SetRoute(not api.RouteShown())
            return api.RouteShown()
        end
        return nil
    end

    k:Module({
        name = MT.NAME,
        needs = { "settings" },
        provides = {
            FlightsShown = api.FlightsShown, SetFlights = api.SetFlights,
            RouteShown = api.RouteShown, SetRoute = api.SetRoute,
            MenuItems = api.MenuItems, Toggle = api.Toggle,
        },
        start = function(c) ctx = c end,
        stop = function() ctx = nil end,
    })
    if diag and type(diag.commands) == "table" then
        diag.commands[MT.WORD] = function(rest)
            if not ctx then
                local kc = k.client
                if type(kc) == "table" and type(kc.print) == "function" then
                    pcall(kc.print, ns.id.title .. ": " .. MT.NOT_READY)
                end
                return
            end
            local word = tostring(rest or ""):lower():match("^%s*(%S*)")
            if word == "on" or word == "off" then api.SetRoute(word == "on") end
            local state = "off"
            if api.RouteShown() then state = "on" end
            local line = ns.id.title .. ": the world map draws your route: " .. state
            -- The lines need the route panel's setting too (MapRouteLines on()).
            if get(routeKey(), true) and not get(panelKey(), true) then
                line = line .. ", the route panel is off"
            end
            local c = ctx.client
            if type(c) == "table" then pcall(c.print, line .. " (" .. ns.id.slash .. " " .. MT.WORD .. " on|off).") end
        end
        if type(diag.help) == "table" then diag.help[MT.WORD] = MT.HELP end
    end
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.mapToggles = MT.Declare(ns, ns.diag)
