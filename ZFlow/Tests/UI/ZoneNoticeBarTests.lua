local _, ns = ...

-- FLOW-PARITY A2-24, the bar itself (lead sections 659, 1074, 1075; Flow
-- Modules/Nav/ZoneNotice.lua b657e6e5: the bar :63-74, Quest here
-- :176-184, No thanks :185-188). The data half (Nav/ZoneNotice.lua) has
-- been merged since ac46138d and the chat words (Nav/ZoneNoticeWords.lua)
-- say the notice once; what was never built is the bar: a small kit
-- window that shows the notice while it is up, with "Quest here" and
-- "No thanks" buttons on the data module's own QuestHere / NoThanks —
-- each puts the notice away itself, so the bar only follows the notice.
-- nav.zoneNotice stays OFF as made: off, no bar. Stand-ins for whereNext
-- and zoneLeft, as Tests/Nav/ZoneNoticeTests.lua. Made-up zones.
-- Fails before: no UI/ZoneNoticeBar.lua.

local tests = {}
local function Z() return ns.Nav.ZoneNotice end
local function ZW() return ns.Nav.ZoneNoticeWords end
local function ZB() return ns.ZoneNoticeBar end

local BARE, OTHER = 1500, 1501
local WOOD, FALL = 1429, 1436
local NAMES = { [BARE] = "Bare Hill", [OTHER] = "Far Shore", [WOOD] = "Near Wood", [FALL] = "West Fall" }

local function facts()
    return { level = 20, doneKnown = true, logKnown = true, raceKnown = true, classKnown = true, noZone = 0 }
end

-- opts.off: the setting left as made (OFF). opts.left: how many of the
-- player's quests have a step here (zoneLeft's answer; may be a function).
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setLevel(20)
    c.setZone(0, BARE)
    c.setPosition(BARE, 0.5, 0.5)
    for map, name in pairs(NAMES) do c.setMapName(map, name) end
    local k = ns.Kernel({}, c)
    k:Module({ name = ns.Nav.WhereNext.NAME, provides = { Zones = function()
        return { { map = WOOD, name = "Near Wood", count = 3 }, { map = FALL, name = "West Fall", count = 2 } },
            nil, facts()
    end } })
    k:Module({ name = "zoneLeft", provides = { Left = function()
        local left = opts.left
        if type(left) == "function" then left = left() end
        local out = {}
        for _ = 1, (left or 0) do out[#out + 1] = {} end
        return out, #out
    end } })
    Z().Declare(k)
    if type(ZB()) == "table" then ZB().Declare(k) end
    k:Boot()
    if not opts.off then k.settings:set(Z().SETTING, true) end
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c
end

local function settle(c) c.advance(Z().SETTLE + 3 * Z().CHECK, Z().SETTLE + 3 * Z().CHECK) end

local function win(c)
    if type(ZB()) ~= "table" then return nil end
    return c.kitWindows()[ZB().ID]
end

local function shown(c)
    local w = win(c)
    return w ~= nil and w.shown == true
end

-- The text of the part with that key, or nil.
local function text(c, key)
    local w = win(c)
    if not w then return nil end
    for _, p in ipairs(w.parts or {}) do
        if p.key == key then return p.text end
    end
    return nil
end

local function hasPart(c, textWanted)
    local w = win(c)
    if not w then return false end
    for _, p in ipairs(w.parts or {}) do
        if p.text == textWanted then return true end
    end
    return false
end

-- ------------------------------------------------------------------ pure
tests["zone notice bar A2-24: the bar's lines are the note's, without the typed-words hint"] = function(t)
    if type(ZB()) ~= "table" then return t.ok(false, "no UI/ZoneNoticeBar.lua") end
    local n = { zone = { map = BARE, name = "Bare Hill" }, reason = Z().WHY_NONE, count = 0,
        better = { map = WOOD, name = "Near Wood", count = 3 }, unplaced = 2 }
    t.eq(ZB().Lines(n), {
        ZW().HEAD:format("Bare Hill", Z().WHY_NONE),
        ZW().BETTER:format("Near Wood", 3),
        Z().UNPLACED:format(2),
    })
    n.better, n.unplaced = nil, 1
    t.eq(ZB().Lines(n), { ZW().HEAD:format("Bare Hill", Z().WHY_NONE), Z().UNPLACED_ONE })
    n.zone.name, n.unplaced = nil, 0
    t.eq(ZB().Lines(n), { ZW().HEAD:format(ZW().THIS_ZONE, Z().WHY_NONE) }, "no name: this zone")
    t.eq(ZB().Lines(nil), {})
end

-- ------------------------------------------------------------------- e2e
tests["zone notice bar A2-24: the bar stands while the notice is up, with its words and two buttons"] = function(t)
    if type(ZB()) ~= "table" then return t.ok(false, "no UI/ZoneNoticeBar.lua") end
    local _, c = start()
    t.ok(not shown(c), "nothing before the notice")
    settle(c)
    t.ok(shown(c), "the bar is shown")
    t.ok(hasPart(c, ZW().HEAD:format("Bare Hill", Z().WHY_NONE)), "the head line")
    t.ok(hasPart(c, ZW().BETTER:format("Near Wood", 3)), "the zone with quests")
    t.eq(text(c, "questHere"), "Quest here")
    t.eq(text(c, "noThanks"), "No thanks")
end

tests["zone notice bar A2-24: No thanks answers through the data module and the bar goes"] = function(t)
    if type(ZB()) ~= "table" then return t.ok(false, "no UI/ZoneNoticeBar.lua") end
    local k, c = start()
    settle(c)
    t.eq(c.kitClick(ZB().ID, "noThanks"), true, "No thanks is clickable")
    t.eq(k.use(Z().NAME).Answer(BARE), Z().SAID_NO, "kept as no")
    t.eq(k.use(Z().NAME).Notice(), nil, "the notice is put away")
    t.ok(not shown(c), "the bar is gone")
    settle(c)
    t.ok(not shown(c), "and it stays gone in this zone")
end

tests["zone notice bar A2-24: Quest here answers through the data module and the bar goes"] = function(t)
    if type(ZB()) ~= "table" then return t.ok(false, "no UI/ZoneNoticeBar.lua") end
    local k, c = start()
    settle(c)
    t.eq(c.kitClick(ZB().ID, "questHere"), true, "Quest here is clickable")
    t.eq(k.use(Z().NAME).Answer(BARE), Z().SAID_YES, "kept as questing here")
    t.eq(k.use(Z().NAME).Notice(), nil, "the notice is put away")
    t.ok(not shown(c), "the bar is gone")
end

tests["zone notice bar A2-24: off as made, no bar; a new zone's notice brings the bar for that zone"] = function(t)
    if type(ZB()) ~= "table" then return t.ok(false, "no UI/ZoneNoticeBar.lua") end
    local _, cOff = start({ off = true })
    settle(cOff)
    t.ok(not shown(cOff), "off: no bar")
    local k, c = start()
    settle(c)
    t.eq(c.kitClick(ZB().ID, "noThanks"), true)
    c.setZone(0, OTHER); c.setPosition(OTHER, 0.5, 0.5); c.fire("ZONE_CHANGED_NEW_AREA")
    settle(c)
    t.ok(shown(c), "the bar stands for the new zone")
    t.ok(hasPart(c, ZW().HEAD:format("Far Shore", Z().WHY_NONE)), "the new zone's head line")
    t.eq(k.use(Z().NAME).Notice().zone.map, OTHER)
end

tests["zone notice bar A2-24: when the notice is put away without an answer, the bar goes too"] = function(t)
    if type(ZB()) ~= "table" then return t.ok(false, "no UI/ZoneNoticeBar.lua") end
    local left = 0
    local _, c = start({ left = function() return left end })
    settle(c)
    t.ok(shown(c), "the bar is shown")
    left = 1
    c.fire("QUEST_LOG_UPDATE")
    settle(c)
    t.ok(not shown(c), "a quest of yours has a step here now: the bar is gone")
end

tests["zone notice bar A2-24: no kit window on this client, no bar and no harm"] = function(t)
    if type(ZB()) ~= "table" then return t.ok(false, "no UI/ZoneNoticeBar.lua") end
    local _, c = start()
    c.setFrames(false)
    settle(c)
    t.ok(not shown(c), "nothing shown")
    t.eq(c.kitWindows()[ZB().ID], nil, "no window recorded")
end

return tests
