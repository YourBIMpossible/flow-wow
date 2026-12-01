local _, ns = ...

-- A1-33 part (1): "<slash> map on|off" switches the route on the world map
-- (Nav/MapToggles.lua SetRoute, the setting UI/MapRouteLines.lua reads), as
-- Flow's "map" word (Flow d78839f7 Modules/Nav/MapOverlay.lua:1649). on and off set it and
-- say the new state; the bare word says the state. The words are ours.
-- Fails before: MapToggles has no word. Fake client; not tested in game.

local tests = {}

local function MT() return ns.MapToggles end

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    ns.MapFlights.Declare(k)
    ns.MapRouteLines.Declare(k)
    ns.RouteList.Declare(k)
    local api = MT().Declare(k, diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.printed = {}
    return c, k, diag, api
end

local function word(diag) return diag.commands[MT().WORD] end

tests["map word: off hides the route on the world map and says so"] = function(t)
    local c, k, diag, api = boot()
    t.eq(type(word(diag)), "function", "the map word is there")
    if type(word(diag)) ~= "function" then return end
    word(diag)("off")
    t.eq(api.RouteShown(), false)
    t.eq(k.settings:get(ns.MapRouteLines.TRAIL_SETTING), false)
    t.ok(c.printed[1] ~= nil and c.printed[1]:find(": off", 1, true) ~= nil, tostring(c.printed[1]))
end

tests["map word: on shows it again and says so"] = function(t)
    local c, _, diag, api = boot()
    if type(word(diag)) ~= "function" then t.ok(false, "no map word"); return end
    word(diag)("off"); c.printed = {}
    word(diag)("ON")
    t.eq(api.RouteShown(), true)
    t.ok(c.printed[1] ~= nil and c.printed[1]:find(": on", 1, true) ~= nil, tostring(c.printed[1]))
end

tests["map word: bare says the state and changes nothing"] = function(t)
    local c, _, diag, api = boot()
    if type(word(diag)) ~= "function" then t.ok(false, "no map word"); return end
    word(diag)("off"); c.printed = {}
    word(diag)("")
    t.eq(api.RouteShown(), false, "still off")
    t.ok(c.printed[1] ~= nil and c.printed[1]:find(": off", 1, true) ~= nil, tostring(c.printed[1]))
    t.ok(c.printed[1]:find("map on|off", 1, true) ~= nil, "names the word")
end

tests["map word: a help line"] = function(t)
    local _, _, diag = boot()
    t.eq(type(MT().HELP), "string")
    t.eq(diag.help[MT().WORD], MT().HELP)
    t.ok(type(MT().HELP) == "string" and MT().HELP:find("map on|off", 1, true) ~= nil, tostring(MT().HELP))
end

tests["map word: the words are ours, not Flow's"] = function(t)
    local c, _, diag = boot()
    if type(word(diag)) ~= "function" then t.ok(false, "no map word"); return end
    word(diag)("on"); word(diag)("")
    local all = table.concat(c.printed, "\n") .. "\n" .. tostring(MT().HELP)
    t.eq(all:find("route on the world map", 1, true), nil, all)
    t.eq(all:find("Hover a checkpoint", 1, true), nil, all)
end

-- Zen's nit (a): before start the word says a line, as C-10's NOT_READY.
tests["map word: before start it says it is not ready, and sets nothing"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    MT().Declare(k, diag)
    c.printed = {}
    t.eq(type(MT().NOT_READY), "string", "a not-ready line")
    word(diag)("off")
    t.eq(c.printed, { ns.id.title .. ": " .. tostring(MT().NOT_READY) })
end

return tests
