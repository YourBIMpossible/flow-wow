local _, ns = ...

-- End to end (G43, P-TRIP): the route tracker window and the world-map pin
-- of the current step on the whole add-on with a fake client. A trip of
-- three seen places is planned; the window lists it, the current stop
-- marked; the pin moves on when the route does; the window empties when the
-- route clears and hides when its setting is off. Made-up places; not
-- tested in game.

local tests = {}

local MAP = 1436

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    c.setWorldMap(MAP)
    c.setQuestLog({})
    local extras = {}
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        extras[id] = extra
        return real(id, tree, extra)
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    addon.store:set("char", ns.Nav.SERVICES, {
        ["svc:1"] = { name = "Bob", map = MAP, x = 0.8, y = 0.5, kinds = { vendor = true } },
        ["svc:2"] = { name = "Inna", map = MAP, x = 0.5, y = 0.6, kinds = { innkeeper = true } },
    })
    return c, addon, extras
end

local function slash(c, text)
    c.slashes[ns.id.slash](text)
    c.advance(2, 10)
end

local function window(c)
    return c.kitWindows()[ns.RouteTracker.ID]
end

local function part(c, key)
    local w = window(c)
    for _, p in ipairs(w and w.parts or {}) do
        if p.key == key then return p end
    end
    return nil
end

-- The route's pin: a pin of the route's role on any pin set drawn now.
local function pin(c)
    for i = #c.mapPinSets, 1, -1 do
        for _, p in ipairs(c.mapPinSets[i].pins) do
            if p.role == ns.RouteTracker.PIN_ROLE then return p end
        end
    end
    return nil
end

local function plan(c)
    slash(c, "trip add vendor")
    slash(c, "trip add inn")
    slash(c, "trip go")
end

tests["route tracker e2e: a planned trip shows the window, the current stop marked"] = function(t)
    local c, _, extras = boot()
    t.ok(not (window(c) and window(c).shown), "no window before a route")
    plan(c)
    t.eq(window(c) and window(c).shown, true)
    t.eq(part(c, "current") and part(c, "current").text, "Inn: Inna")
    t.eq(part(c, "next1") and part(c, "next1").text, "Vendor: Bob")
    local extra = extras[ns.RouteTracker.ID]
    t.eq(extra and extra.name, ns.id.framePrefix .. "Tracker", "named, so Escape closes it")
    t.eq(type(extra and extra.onMoved), "function")
end

tests["route tracker e2e: its place is saved when moved"] = function(t)
    local c, addon = boot()
    plan(c)
    t.ok(c.kitDrag(ns.RouteTracker.ID, { "TOPLEFT", "TOPLEFT", 40, -60 }, 300, 240), "dragged")
    local v = addon.store:get("account", ns.RouteTracker.PATH)
    t.eq(v and v.point, { "TOPLEFT", "TOPLEFT", 40, -60 })
end

tests["route tracker e2e: the map pin is the current stop and moves on with the route"] = function(t)
    local c = boot()
    plan(c)
    local p = pin(c)
    t.eq(p and p.name, "Inn: Inna")
    t.eq(p and { p.x, p.y }, { 0.5, 0.6 })
    c.setPosition(MAP, 0.5, 0.6)
    c.advance(2, 20)
    p = pin(c)
    t.eq(p and p.name, "Vendor: Bob", "at the inn: the pin moves to the vendor")
    t.eq(part(c, "current") and part(c, "current").text, "Vendor: Bob")
end

tests["route tracker e2e: the route cleared empties the window"] = function(t)
    local c = boot()
    plan(c)
    slash(c, "route off")
    local e = part(c, "empty")
    t.eq(e and e.text, ns.RouteTracker.EMPTY[1])
    t.eq(part(c, "current"), nil)
end

tests["route tracker e2e: the setting off hides it; the word opens it again"] = function(t)
    local c, addon = boot()
    plan(c)
    t.eq(addon.settings:get(ns.RouteTracker.SETTING), true, "on at first")
    local row = addon.settings:row(ns.RouteTracker.SETTING)
    t.eq(row and row.group, "travel.route")
    addon.settings:set(ns.RouteTracker.SETTING, false)
    c.advance(2, 10)
    t.eq(window(c).shown, false)
    addon.settings:set(ns.RouteTracker.SETTING, true)
    c.advance(2, 10)
    c.kitClose(ns.RouteTracker.ID)
    t.eq(window(c).shown, false, "closed by the player")
    slash(c, "tracker")
    t.eq(window(c).shown, true, "the word opens it again")
end

-- A2-20 follow-up (Twin, lead section 978): the tracker drawn with here mode
-- on (nav.trackerHere): only the steps around you (the next step, and any
-- within 150 yd of you or of it), and the window title counts them.
tests["route tracker e2e: here mode lists the steps around you and counts them in the title"] = function(t)
    local c, addon = boot()
    addon.settings:set(ns.RouteTracker.HERE_SETTING, true)
    plan(c)
    t.eq(window(c) and window(c).shown, true)
    t.eq(part(c, "current") and part(c, "current").text, "Inn: Inna", "the next step is here")
    t.eq(part(c, "next1"), nil, "the vendor 300 yd off is not listed")
    t.eq(window(c) and window(c).title,
        ns.RouteTracker.Title(ns.id.title, 1, 2, true), "the title counts: 1 around you of 2 steps")
end

-- A2-20 (lead section 1007; Flow RouteTracker.lua :626-627 the word,
-- :500-504 up to ROWS in here mode): "tracker here" and "tracker next"
-- switch the mode and say so in one line (our own words, under the
-- add-on's own title); here mode lists up to RT.HERE_ROWS steps whatever
-- the steps-shown setting says. A refused save says so and changes
-- nothing. Fails before: the word only opened the window, and here mode
-- was cut to the steps-shown count.
local function said(c, text)
    for _, line in ipairs(c.printed or {}) do
        if tostring(line):find(text, 1, true) then return line end
    end
    return nil
end

tests["route tracker A2-20: the pure parts, the word and the cap"] = function(t)
    local RT = ns.RouteTracker
    if type(RT.HereWord) ~= "function" or type(RT.Cap) ~= "function" then
        return t.ok(false, "no RT.HereWord or RT.Cap")
    end
    t.eq(RT.HereWord("here"), true)
    t.eq(RT.HereWord("  NEXT "), false)
    t.eq(RT.HereWord(""), nil)
    t.eq(RT.HereWord(nil), nil)
    t.eq(RT.HereWord("open"), nil)
    t.eq(RT.HERE_ROWS, 10)
    t.eq(RT.Cap(true, "2"), 10, "here: up to ten, whatever is chosen")
    t.eq(RT.Cap(false, "2"), ns.Nav.TrackerList.MaxShown("2"), "next: as chosen")
end

tests["route tracker A2-20 e2e: tracker here and tracker next switch the mode and say so"] = function(t)
    local RT = ns.RouteTracker
    if type(RT.HERE_ON) ~= "string" then return t.ok(false, "no RT.HERE_ON") end
    local c, addon = boot()
    addon.store:set("char", ns.Nav.SERVICES, {
        ["svc:1"] = { name = "Cora", map = MAP, x = 0.52, y = 0.5, kinds = { vendor = true } },
        ["svc:2"] = { name = "Inna", map = MAP, x = 0.5, y = 0.6, kinds = { innkeeper = true } },
    })
    -- Steps shown takes "5" and up, so two stops can't show a cap here;
    -- the cap is pinned by RT.Cap above. This checks the mode, the said
    -- lines and the title.
    plan(c)
    t.ok(part(c, "next1") ~= nil, "next mode: both steps")
    c.printed = {}
    slash(c, "tracker here")
    t.eq(addon.settings:get(RT.HERE_SETTING), true)
    t.ok(said(c, ns.id.title .. ": " .. RT.HERE_ON) ~= nil, "said under our own title")
    t.eq(said(c, "Flow Tracker"), nil, "never Flow's name")
    t.ok(part(c, "next1") ~= nil, "here: both near steps, whatever steps-shown says")
    t.eq(window(c) and window(c).title, RT.Title(ns.id.title, 2, 2, true))
    c.printed = {}
    slash(c, "tracker next")
    t.eq(addon.settings:get(RT.HERE_SETTING), false)
    t.ok(said(c, ns.id.title .. ": " .. RT.HERE_OFF) ~= nil)
    t.ok(part(c, "next1") ~= nil, "next mode again: both steps")
    t.eq(window(c) and window(c).title, RT.Title(ns.id.title, nil, nil, false), "the count leaves the title")
end

tests["route tracker A2-20 e2e: a refused save says so and keeps the mode"] = function(t)
    local RT = ns.RouteTracker
    if type(RT.HERE_NOT_SAVED) ~= "string" then return t.ok(false, "no RT.HERE_NOT_SAVED") end
    local c, addon = boot()
    local real = addon.settings.set
    addon.settings.set = function(self, key, value)
        if key == RT.HERE_SETTING then return false, "made-up refusal" end
        return real(self, key, value)
    end
    c.printed = {}
    slash(c, "tracker here")
    addon.settings.set = real
    t.ok(said(c, ns.id.title .. ": " .. RT.HERE_NOT_SAVED) ~= nil, "said")
    t.eq(said(c, RT.HERE_ON), nil, "not that it switched")
    t.eq(addon.settings:get(RT.HERE_SETTING), false, "unchanged")
end

-- Plexy's CHANGES-1 (lead section 1012): the setting's help says what here
-- mode lists now: up to RT.HERE_ROWS steps of the route within RH.YARDS
-- yards. Fails before: the help did not say "up to ten".
tests["route tracker A2-20: the here setting's help says up to ten steps within 150 yards"] = function(t)
    local _, addon = boot()
    local row = addon.settings:row(ns.RouteTracker.HERE_SETTING)
    t.ok(row ~= nil, "the row")
    if not row then return end
    local help = tostring(row.help)
    t.ok(help:find("up to ten steps", 1, true) ~= nil, "up to ten: " .. help)
    t.ok(help:find("within 150 yards", 1, true) ~= nil, "within 150 yards: " .. help)
    t.eq(ns.RouteTracker.HERE_ROWS, 10, "the words match the cap")
    t.eq(ns.Nav.RouteHere.YARDS, 150, "and the distance")
end

-- A2-20 (lead sections 1015, 1017): the cap through the whole add-on, with
-- more stops than the steps-shown choice. Seven spots of the route, all
-- within RouteHere's 150 yards: in next mode at "5" (the smallest of the
-- setting's real choices, T.SHOWN_CHOICES) the tracker lists five; in here
-- mode it lists all seven, past the steps-shown choice, up to RT.HERE_ROWS.
-- A guard: RT.Cap is merged, so this pins it from outside; it would fail
-- if here mode were cut to the steps-shown count again.
local function stopRows(c)
    local n = 0
    local w = window(c)
    local parts = {}
    if type(w) == "table" and type(w.parts) == "table" then parts = w.parts end
    for _, p in ipairs(parts) do
        if p.key == "current" or (type(p.key) == "string" and p.key:match("^next%d+$")) then n = n + 1 end
    end
    return n
end

tests["route tracker A2-20 e2e: next mode at 5 lists five; here mode lists past it"] = function(t)
    local RT = ns.RouteTracker
    -- The choices grew in fault 9's second slice (1, 3 and Area joined
    -- them), so this looks for 5 among them rather than in first place.
    local choices = ns.Nav.TripRoute.SHOWN_CHOICES
    local has5 = false
    if type(choices) == "table" then
        for _, c in ipairs(choices) do
            if c == "5" then has5 = true end
        end
    end
    t.eq(has5, true, "5 is a real choice of the setting")
    local c, addon = boot()
    -- 30 to 90 yards from where the player stands after: past the route's
    -- reach (T.ARRIVE_YARDS, 10), so no stop is done by standing there,
    -- and within RouteHere's 150 yards. (White, lead section 1020: at 5 yd
    -- apart the first spot was reached at once and dropped, so 6, not 7.)
    for i = 1, 7 do
        c.setPosition(MAP, 0.52 + i * 0.01, 0.5)
        slash(c, "trip add here Spot " .. i)
    end
    c.setPosition(MAP, 0.5, 0.5)
    slash(c, "trip go")
    addon.settings:set("nav.routeShown", "5")
    addon.settings:set(RT.HERE_SETTING, false)
    c.advance(2, 10)
    t.eq(stopRows(c), 5, "next mode: as many as chosen")
    addon.settings:set(RT.HERE_SETTING, true)
    c.advance(2, 10)
    t.eq(stopRows(c), 7, "here mode: every step around you, past the choice")
    t.ok(7 <= RT.HERE_ROWS, "within the here cap")
end

-- Fault 9, second slice: the Steps choice "Area" (nav.routeShown) lists
-- the steps around you in the tracker, like A2-20's own switch: the
-- next step, and any within 150 yd of you or of it, counted in the
-- title. Fails before: the choice is not among nav.routeShown's, and
-- the tracker reads only its own switch.
tests["route tracker e2e: the Area steps choice lists the steps around you"] = function(t)
    local c, addon = boot()
    addon.settings:set("nav.routeShown", "Area")
    plan(c)
    t.eq(window(c) and window(c).shown, true)
    t.eq(part(c, "current") and part(c, "current").text, "Inn: Inna", "the next step is here")
    t.eq(part(c, "next1"), nil, "the vendor 300 yd off is not listed")
    t.eq(window(c) and window(c).title,
        ns.RouteTracker.Title(ns.id.title, 1, 2, true), "the title counts: 1 around you of 2 steps")
end

return tests
