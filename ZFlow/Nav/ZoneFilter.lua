local _, ns = ...
-- Z-Flow: the zone filter, selected zones first (parity row A1-27, lead
-- sections 488, 507 and 1120). The zones you pick are yours; the quest
-- arrow's steps in them come first. The other zones' steps come after them
-- with the setting ZF.SETTING on, and are left out (still in your log)
-- with it off (the default, as Flow's).
-- The picks are per character (store "char", ZF.PATH); not picked yet (nil,
-- or an empty pick table): every zone is yours. A character with nothing
-- saved yet (nil, not an empty table) is seeded once with its first zones:
-- the zone it stands in and the zones of the quests in its log
-- (ZF.FirstZones, Flow N.FirstZones). Nav/QuestRead.lua N.QuestWatch reads
-- the picks on every step.
-- Compared with Flow b657e6e5 Modules/Nav/Nav.lua N.ZoneFilter (:797-830),
-- the route's use of it (:612-643), N.FirstZones (:871), N.ZonesFirstOn and
-- N.SelectedZones (:906-914): the same split, seed and words. Flow also
-- counts steps to accept and the levels per zone; Z-Flow's quest rows carry
-- no level, so the line has none. Flow's zone ticks are a window; here the
-- slash words only (a picker waits for a Muse spec). Not tested in game.
--
-- Pure:
--   ZF.Order(stops, selected, first, zoneOf) -> ordered, summary, left, mine
--     stops     a list (the quest log rows, or the like)
--     selected  { [zone] = true }; nil or empty: every zone
--     first     true: other zones after; else they are left out
--     zoneOf(stop) -> zone or nil (a stop with no zone always stays)
--     summary   { { zone, steps, off, later } }, most steps first
--     mine      how many of ordered are in the selected zones (they lead)
--   ZF.FirstZones(summary, here) -> { [zone] = true } or nil
-- Module "zoneFilter" provides Selected(), SetZoneOn(zone, on), First(),
-- Order(stops, zoneOf), Seed(set).
-- Words: /zflow route zones; /zflow route zones first on|off.
-- FLOW-PARITY A1-24 r3 (lead sections 1139, 1141, CH-5): /zflow route zones
-- also lists each zone of the quest route with its steps and levels
-- (Nav/TripRoute.lua r.zones, T.ZoneLine); route zones <zone> on|off picks a
-- zone or leaves it out, by its name in any case, through SetZoneOn (the
-- zone you are in always stays picked); route zones all picks none (every
-- zone is yours); route zones here picks only the zone you are in.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local ZF = {}
N.ZoneFilter = ZF

ZF.NAME = "zoneFilter"
ZF.PATH = "nav.zonesOn"
ZF.SETTING = "nav.zonesFirst"
ZF.WORD = "route"
ZF.SUBWORD = "zones"
-- Player-visible words.
ZF.SAID_ON = "Picked zones lead: on. Quests outside your picked zones follow once those are done."
ZF.SAID_OFF = "Picked zones lead: off. Quests outside your picked zones stay off the quest arrow"
    .. " and remain in your log."
ZF.SAID_ZONES = "Your selected zones: %s."
ZF.SAID_NONE = "Your selected zones: none picked yet, so every zone is yours."
ZF.HELP = "route zones: your selected zones; route zones first on|off: their quests first, or the other zones left out;"
    .. " route zones <zone> on|off, all or here: pick your zones;"
-- A1-24 r3 (CH-5), in the same words as the picks above.
ZF.ZONE_ON = "%s is one of your picked zones now."
ZF.ZONE_OFF = "%s is not picked now: its quests stay in your log."
ZF.ZONE_ALWAYS = "%s is the zone you are in: it always stays picked."
ZF.ZONES_ALL = "No zone is picked now, so every zone is yours."
ZF.ZONES_HERE = "Only the zone you are in is picked now."
ZF.ZONE_UNKNOWN = "%s is not a zone of your route now; %s route zones lists them."
ZF.ZONES_HOW = "Say route zones <zone> on or off, route zones all, or route zones here."
ZF.ROUTE_HEAD = "Zones of your quests:"

local function zoneOfStop(zoneOf, s)
    if type(zoneOf) ~= "function" then return nil end
    return zoneOf(s)
end

function ZF.Order(stops, selected, first, zoneOf)
    local byZone, summary, mine, later, left = {}, {}, {}, {}, 0
    if type(selected) ~= "table" or next(selected) == nil then selected = nil end
    if type(stops) ~= "table" then stops = {} end
    for _, s in ipairs(stops) do
        local zone = zoneOfStop(zoneOf, s)
        local out = zone ~= nil and selected ~= nil and selected[zone] ~= true
        if zone ~= nil then
            local z = byZone[zone]
            if not z then
                z = { zone = zone, steps = 0, off = out and not first, later = out and first == true }
                byZone[zone] = z
                summary[#summary + 1] = z
            end
            z.steps = z.steps + 1
        end
        if not out then mine[#mine + 1] = s
        elseif first then later[#later + 1] = s
        else left = left + 1 end
    end
    local own = #mine
    for _, s in ipairs(later) do mine[#mine + 1] = s end
    table.sort(summary, function(a, b)
        if a.steps ~= b.steps then return a.steps > b.steps end
        return tostring(a.zone) < tostring(b.zone)
    end)
    return mine, summary, left, own
end

-- A character's first zones: those the summary has steps in (Z-Flow's rows
-- are all quests in the log) and the zone it stands in. nil when none.
function ZF.FirstZones(summary, here)
    local out = {}
    if type(summary) == "table" then
        for _, z in ipairs(summary) do
            if type(z) == "table" and z.zone ~= nil and (tonumber(z.steps) or 0) > 0 then out[z.zone] = true end
        end
    end
    if here ~= nil then out[here] = true end
    if next(out) == nil then return nil end
    return out
end

function ZF.Declare(k, diag)
    local api = {}
    local ctx

    local function saved()
        if not ctx then return nil end
        local ok, v = pcall(ctx.store.get, ctx.store, "char", ZF.PATH)
        if not ok then return nil end
        return v
    end

    function api.Selected()
        local v = saved()
        if type(v) ~= "table" then return nil end
        local out = {}
        for zone, on in pairs(v) do if on == true then out[zone] = true end end
        if next(out) == nil then return nil end
        return out
    end

    local function keep(set)
        local ok, done = pcall(ctx.store.set, ctx.store, "char", ZF.PATH, set)
        return ok and done ~= false
    end

    -- A pick or the setting changed: the quest route is planned again (as
    -- Flow's zonesChanged asks a new collect) and the arrow lays out again
    -- at once.
    local function redraw()
        local trip = k.use and k.use("tripRoute")
        if type(trip) == "table" and type(trip.Replan) == "function" then pcall(trip.Replan) end
        local arrow = k.use and k.use("arrow")
        if type(arrow) == "table" and type(arrow.Redraw) == "function" then pcall(arrow.Redraw) end
    end

    function api.SetZoneOn(zone, on)
        if not ctx or zone == nil then return false end
        local copy = api.Selected() or {}
        if on then copy[zone] = true else copy[zone] = nil end
        local done = keep(copy)
        redraw()
        return done
    end

    -- The first zones, kept only while this character has none saved at
    -- all (an empty table is the player's own: never seeded over).
    function api.Seed(set)
        if not ctx or type(set) ~= "table" or next(set) == nil then return false end
        if saved() ~= nil then return false end
        local copy = {}
        for zone, on in pairs(set) do if on == true then copy[zone] = true end end
        return keep(copy)
    end

    function api.First()
        if not ctx then return false end
        local ok, v = pcall(ctx.settings.get, ctx.settings, ZF.SETTING)
        return ok and v == true
    end

    function api.Order(stops, zoneOf)
        return ZF.Order(stops, api.Selected(), api.First(), zoneOf)
    end

    local function say(text)
        local c = ctx and ctx.client
        if type(c) ~= "table" or type(c.print) ~= "function" then return end
        local idt = k.id or ns.id
        c.print(idt.title .. ": " .. tostring(text))
    end

    local function nameOf(zone)
        local c = ctx and ctx.client
        if type(c) == "table" and type(c.mapInfo) == "function" then
            local ok, info = pcall(c.mapInfo, zone)
            if ok and type(info) == "table" and type(info.name) == "string" then return info.name end
        end
        return tostring(zone)
    end

    -- A1-24 r3: the quest route's zones (Nav/TripRoute.lua View().zones),
    -- planned once if there is no route yet; {} when there is none.
    local function routeZones()
        local trip = k.use and k.use("tripRoute")
        if type(trip) ~= "table" or type(trip.View) ~= "function" then return {} end
        local okV, view = pcall(trip.View)
        if (not okV or type(view) ~= "table" or type(view.zones) ~= "table") and type(trip.Plan) == "function" then
            pcall(trip.Plan)
            okV, view = pcall(trip.View)
        end
        if okV and type(view) == "table" and type(view.zones) == "table" then return view.zones end
        return {}
    end

    local function hereZone()
        local c = ctx and ctx.client
        if type(c) ~= "table" or type(c.zone) ~= "function" then return nil end
        local ok, z = pcall(c.zone)
        if ok and type(z) == "table" then return z.zone end
        return nil
    end

    -- A1-24 r3: the zone named (any case), among the route's zones, the
    -- picked ones and the zone you are in; and its name as shown.
    local function zoneNamed(name)
        local found, shown = nil, nil
        local function try(zone, label)
            if found == nil and zone ~= nil and type(label) == "string" and label:lower() == name then
                found, shown = zone, label
            end
        end
        for _, z in ipairs(routeZones()) do
            if type(z) == "table" then try(z.map, z.name) end
        end
        for zone in pairs(api.Selected() or {}) do try(zone, nameOf(zone)) end
        local here = hereZone()
        if here ~= nil then try(here, nameOf(here)) end
        return found, shown
    end

    local function listRoute()
        local TR = N.TripRoute
        if type(TR) ~= "table" or type(TR.ZoneLine) ~= "function" then return end
        local c = ctx and ctx.client
        if type(c) ~= "table" or type(c.print) ~= "function" then return end
        local zones = routeZones()
        if #zones > 0 then say(ZF.ROUTE_HEAD) end
        for _, z in ipairs(zones) do
            local line = TR.ZoneLine(z)
            if line then c.print(line) end
        end
    end

    function api.Words(rest)
        if not ctx then return end
        local arg = tostring(rest or ""):lower():match("^%s*(.-)%s*$")
        if arg == "first on" or arg == "first off" then
            ctx.settings:set(ZF.SETTING, arg == "first on")
            redraw()
            if api.First() then return say(ZF.SAID_ON) end
            return say(ZF.SAID_OFF)
        end
        if arg == "" then
            -- A1-24 r4 (Lazy's CHANGES 2): the route's zones first, then
            -- A1-27's own picks line, last, as it was.
            listRoute()
            local sel = api.Selected()
            if sel == nil then return say(ZF.SAID_NONE) end
            local names = {}
            for zone in pairs(sel) do names[#names + 1] = nameOf(zone) end
            table.sort(names)
            return say(ZF.SAID_ZONES:format(table.concat(names, ", ")))
        end
        local here = hereZone()
        if arg == "all" then
            for zone in pairs(api.Selected() or {}) do api.SetZoneOn(zone, false) end
            return say(ZF.ZONES_ALL)
        end
        if arg == "here" then
            if here == nil then return say(ZF.ZONES_HOW) end
            api.SetZoneOn(here, true)
            for zone in pairs(api.Selected() or {}) do
                if zone ~= here then api.SetZoneOn(zone, false) end
            end
            return say(ZF.ZONES_HERE)
        end
        local name, onOff = arg:match("^(.-)%s+(%S+)$")
        if name == nil or name == "" or (onOff ~= "on" and onOff ~= "off") then return say(ZF.ZONES_HOW) end
        local zone, shown = zoneNamed(name)
        if zone == nil then
            local idt = k.id or ns.id
            return say(ZF.ZONE_UNKNOWN:format(name, tostring(idt.slash)))
        end
        if onOff == "on" then
            -- None picked is every zone: nothing to add.
            if api.Selected() ~= nil then api.SetZoneOn(zone, true) end
            return say(ZF.ZONE_ON:format(shown))
        end
        if zone == here then return say(ZF.ZONE_ALWAYS:format(shown)) end
        if api.Selected() == nil then
            -- Every zone was yours: pick the route's others and the one you
            -- are in, so this one is left out.
            if here ~= nil then api.SetZoneOn(here, true) end
            for _, z in ipairs(routeZones()) do
                if type(z) == "table" and z.map ~= nil and z.map ~= zone then api.SetZoneOn(z.map, true) end
            end
        else
            if here ~= nil then api.SetZoneOn(here, true) end
            api.SetZoneOn(zone, false)
        end
        return say(ZF.ZONE_OFF:format(shown))
    end

    k:Module({
        name = ZF.NAME,
        needs = { "client", "store", "settings" },
        provides = {
            Selected = function() return api.Selected() end,
            SetZoneOn = function(zone, on) return api.SetZoneOn(zone, on) end,
            First = function() return api.First() end,
            Order = function(stops, zoneOf) return api.Order(stops, zoneOf) end,
            Seed = function(set) return api.Seed(set) end,
        },
        start = function(c) ctx = c end,
        stop = function() ctx = nil end,
    })

    if diag and type(diag.commands) == "table" then
        local prior = diag.commands[ZF.WORD]
        diag.commands[ZF.WORD] = function(rest)
            local word, more = tostring(rest or ""):lower():match("^%s*(%S*)(.*)$")
            if word == ZF.SUBWORD then return api.Words(more) end
            if type(prior) == "function" then return prior(rest) end
        end
        if type(diag.help) == "table" then
            local before = diag.help[ZF.WORD]
            if type(before) == "string" then
                diag.help[ZF.WORD] = before .. " " .. ZF.HELP
            else
                diag.help[ZF.WORD] = ZF.HELP
            end
        end
    end
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.zoneFilter = ZF.Declare(ns, ns.diag)
