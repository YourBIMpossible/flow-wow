local _, ns = ...

-- End to end, FLOW-PARITY A1-26 (Flow b657e6e5 Modules/Menu.lua
-- RouteItems, the includes): the Route level's Trainers, Professions and
-- Town stops rows, clicked on the whole add-on. A click saves that kind
-- off in the account's route kinds (the same place the "route include"
-- word writes), the row comes back unticked, and a second click turns it
-- on again. Only the player's own route plan changes. Not tested in game.

local tests = {}

local MAP = 1411

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, {})
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 500); c.setMapCont(MAP, 1)
    c.setClass("WARRIOR"); c.setFaction("Horde"); c.setLevel(20)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

local function kinds(c)
    local acct = c.saved(ns.id.accountDB)
    local nav = acct and acct.settings and acct.settings.nav
    if type(nav) == "table" and type(nav.kinds) == "table" then return nav.kinds end
    return {}
end

local function shownRow(q, key)
    for _, r in ipairs(q.menuItems or {}) do
        if r.key == key then return r end
    end
    return nil
end

tests["route include menu e2e: a click turns the kind off, the next one on"] = function(t)
    local M = ns.ArrowMenu
    local c = boot()
    local q = c.arrows[1]
    if not q then return t.ok(false, "no quest arrow") end
    q.click("right")
    t.eq(q.enter(M.STEP), true, "the step level")
    t.eq(q.enter(M.ROUTE), true, "the Route level")
    t.eq(kinds(c).town, nil, "nothing saved at first")
    t.eq(q.pickRow("route.include.town"), true, "the Town stops row is live")
    t.eq(kinds(c).town, false, "saved off")
    local row = shownRow(q, "route.include.town")
    t.ok(row ~= nil, "the Route level is still open")
    t.eq(row and row.checked, false, "and the row is unticked")
    t.eq(q.pickRow("route.include.town"), true)
    t.eq(kinds(c).town, true, "saved on again")
    t.eq(kinds(c).training, nil, "the other kinds are not touched")
end

-- Twin's review of bc0ad3a6, F2: the click goes through the route word, so
-- the word's own summary is said and the route is planned again (its
-- lines, or "Route done.", follow the summary).
tests["route include menu e2e: the click says what the route takes and plans again"] = function(t)
    local M = ns.ArrowMenu
    local TR, RK = ns.Nav.TripRoute, ns.Nav.RouteKinds
    local c = boot()
    local q = c.arrows[1]
    if not q then return t.ok(false, "no quest arrow") end
    q.click("right")
    q.enter(M.STEP); q.enter(M.ROUTE)
    c.printed = {}
    t.eq(q.pickRow("route.include.town"), true)
    local want = TR.KINDS_SAID:format(RK.Summary(kinds(c)))
    local at = nil
    for i, line in ipairs(c.printed) do
        if not at and tostring(line):find(want, 1, true) then at = i end
    end
    t.ok(at ~= nil, "the summary is said: " .. table.concat(c.printed, " | "))
    t.ok(at ~= nil and #c.printed > at, "and the new plan's lines follow it")
end

-- F3: with no route word to call, the click says so, saves nothing and
-- the Route level is still open with the row as it was.
tests["route include menu e2e: no route word says not ready and changes nothing"] = function(t)
    local M = ns.ArrowMenu
    local c, addon = boot()
    local q = c.arrows[1]
    if not q then return t.ok(false, "no quest arrow") end
    local route = addon.use("tripRoute")
    if type(route) ~= "table" then return t.ok(false, "no tripRoute") end
    route.Word = nil
    q.click("right")
    q.enter(M.STEP); q.enter(M.ROUTE)
    c.printed = {}
    q.pickRow("route.include.town")
    local all = table.concat(c.printed, " | ")
    t.ok(all:find("the route is not ready.", 1, true) ~= nil, "said: " .. all)
    t.eq(kinds(c).town, nil, "nothing saved")
    local row = shownRow(q, "route.include.town")
    t.ok(row ~= nil, "the Route level is still open")
    t.eq(row and row.checked, true, "and the row is as it was")
end

return tests
