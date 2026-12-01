local _, ns = ...

-- FLOW-PARITY A2-24, the no-window part (lead sections 1074, 1075; Flow
-- Modules/Nav/ZoneNotice.lua b657e6e5: the bar :63-74, Quest here :176-184,
-- No thanks :185-188): the zone notice (Nav/ZoneNotice.lua, data only) is
-- said once in chat, and answered with "zone here" or "zone no". "zone"
-- alone stays Nav/ZoneLeft.lua's list. nav.zoneNotice stays OFF (lead
-- section 659): off, nothing is said. "zone here" keeps that you quest
-- there and it is not brought up again; the route does not read it yet, so
-- the words do not say it does. Stand-ins for whereNext and zoneLeft, as
-- Tests/Nav/ZoneNoticeTests.lua. Made-up zones.
-- Fails before: no Nav/ZoneNoticeWords.lua.

local tests = {}
local function Z() return ns.Nav.ZoneNotice end
local function ZW() return ns.Nav.ZoneNoticeWords end

local BARE, OTHER = 1500, 1501
local WOOD, FALL = 1429, 1436
local NAMES = { [BARE] = "Bare Hill", [OTHER] = "Far Shore", [WOOD] = "Near Wood", [FALL] = "West Fall" }

local function facts()
    return { level = 20, doneKnown = true, logKnown = true, raceKnown = true, classKnown = true, noZone = 0 }
end

-- opts.off: the setting left as made (OFF).
local function start(opts)
    opts = opts or {}
    local st = { leftSaid = 0 }
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setLevel(20)
    c.setZone(0, BARE)
    c.setPosition(BARE, 0.5, 0.5)
    for map, name in pairs(NAMES) do c.setMapName(map, name) end
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    k:Module({ name = ns.Nav.WhereNext.NAME, provides = { Zones = function()
        return { { map = WOOD, name = "Near Wood", count = 3 }, { map = FALL, name = "West Fall", count = 2 } },
            nil, facts()
    end } })
    k:Module({ name = "zoneLeft", provides = { Left = function() return {}, 0 end } })
    -- ZoneLeft's own word, stood in for: "zone" alone stays its list.
    d.commands.zone = function() st.leftSaid = st.leftSaid + 1 end
    Z().Declare(k)
    if type(ZW()) == "table" then ZW().Declare(k, d) end
    k:Boot()
    if not opts.off then k.settings:set(Z().SETTING, true) end
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, st
end

local function settle(c) c.advance(Z().SETTLE + 3 * Z().CHECK, Z().SETTLE + 3 * Z().CHECK) end

local function printed(c, from)
    local out = {}
    for i = from + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return out
end

local function said(c, rest)
    local before = #c.printed
    c.slashes[ns.id.slash](rest)
    return printed(c, before)
end

local function has(lines, text)
    for _, l in ipairs(lines) do
        if l:find(text, 1, true) then return true end
    end
    return false
end

-- ------------------------------------------------------------------ pure
tests["zone notice words A2-24: the note's lines, in our words"] = function(t)
    if type(ZW()) ~= "table" then return t.ok(false, "no Nav/ZoneNoticeWords.lua") end
    local n = { zone = { map = BARE, name = "Bare Hill" }, reason = Z().WHY_NONE, count = 0,
        better = { map = WOOD, name = "Near Wood", count = 3 }, unplaced = 2 }
    t.eq(ZW().Lines(n, "/zf"), {
        ZW().HEAD:format("Bare Hill", Z().WHY_NONE),
        ZW().BETTER:format("Near Wood", 3),
        Z().UNPLACED:format(2),
        ZW().HINT:format("/zf", "/zf"),
    })
    t.eq(ZW().BETTER:format("Near Wood", 3), "Near Wood has 3 quests for your level.")
    n.better, n.unplaced = nil, 1
    t.eq(ZW().Lines(n, "/zf"), { ZW().HEAD:format("Bare Hill", Z().WHY_NONE), Z().UNPLACED_ONE, ZW().HINT:format("/zf", "/zf") })
    n.zone.name, n.unplaced = nil, 0
    t.eq(ZW().Lines(n, "/zf")[1], ZW().HEAD:format(ZW().THIS_ZONE, Z().WHY_NONE), "no name: this zone")
    t.eq(ZW().Lines(nil, "/zf"), {})
    t.ok(not ZW().HERE_DONE:lower():find("route", 1, true), "zone here does not say the route takes it: " .. ZW().HERE_DONE)
end

-- ------------------------------------------------------------------- e2e
tests["zone notice words A2-24: said once in chat after settling, not again in the visit"] = function(t)
    if type(ZW()) ~= "table" then return t.ok(false, "no Nav/ZoneNoticeWords.lua") end
    local _, c = start()
    local before = #c.printed
    settle(c)
    local out = printed(c, before)
    t.ok(has(out, ZW().HEAD:format("Bare Hill", Z().WHY_NONE)), "the note: " .. table.concat(out, " | "))
    t.ok(has(out, ZW().BETTER:format("Near Wood", 3)), "and a zone with quests")
    local mid = #c.printed
    settle(c)
    t.eq(printed(c, mid), {}, "not said again")
end

tests["zone notice words A2-24: zone here and zone no answer it, typed in any case"] = function(t)
    if type(ZW()) ~= "table" then return t.ok(false, "no Nav/ZoneNoticeWords.lua") end
    local k, c = start()
    settle(c)
    local out = said(c, "Zone HERE")
    t.ok(has(out, ZW().HERE_DONE:format("Bare Hill")), table.concat(out, " | "))
    t.eq(k.use(Z().NAME).Answer(BARE), Z().SAID_YES, "kept")
    t.eq(k.use(Z().NAME).Notice(), nil, "put away")
    t.ok(has(said(c, "zone here"), ZW().NONE), "nothing to answer now")
    c.setZone(0, OTHER); c.setPosition(OTHER, 0.5, 0.5); c.fire("ZONE_CHANGED_NEW_AREA")
    settle(c)
    t.ok(has(said(c, "ZONE no"), ZW().NO_DONE:format("Far Shore")), "no thanks")
    t.eq(k.use(Z().NAME).Answer(OTHER), Z().SAID_NO)
end

tests["zone notice words A2-24: off as made, nothing is said, and the words say it is off"] = function(t)
    if type(ZW()) ~= "table" then return t.ok(false, "no Nav/ZoneNoticeWords.lua") end
    local k, c, st = start({ off = true })
    t.eq(k.settings:get(Z().SETTING), false, "OFF as made (lead section 659)")
    local before = #c.printed
    settle(c)
    t.eq(printed(c, before), {}, "nothing said")
    t.ok(has(said(c, "zone here"), ZW().OFF:format(k.settings:row(Z().SETTING).label)), "zone here says it is off")
    t.eq(ZW().OFF:format("Say when a zone has no quests in your level range"),
        "The zone note is off; switch on \"Say when a zone has no quests in your level range\" in the settings to have it.",
        "pinned; no player line names Flow")
    t.eq(k.use(Z().NAME).Answer(BARE), nil, "nothing kept")
    local was = st.leftSaid
    said(c, "zone")
    t.eq(st.leftSaid, was + 1, "zone alone is still the list of what is left here")
end

return tests
