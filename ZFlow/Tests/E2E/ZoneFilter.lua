local _, ns = ...

-- Parity row A1-27 (lead section 488): the zone filter, selected zones
-- first. Pure order and words, and the zoneFilter module on the whole
-- add-on with a fake client (the picks kept per character; the settings
-- row held back, lead section 507). Made-up zones. Not tested in game.
-- Fails before: there is no Nav/ZoneFilter.lua on the tip, and nothing
-- reads the picks (the quest arrow, Nav/QuestRead.lua).

local tests = {}

local function stop(label, zone) return { label = label, zone = zone } end
local function zoneOf(s) return s.zone end
local function labels(list)
    local out = {}
    for i, s in ipairs(list) do out[i] = s.label end
    return table.concat(out, ",")
end
local STOPS = { stop("a", 1), stop("b", 2), stop("c", 1), stop("d", 3), stop("e", nil) }

tests["zone filter: nothing picked, every stop stays in its order"] = function(t)
    local ZF = ns.Nav.ZoneFilter
    local ordered, summary, left = ZF.Order(STOPS, nil, false, zoneOf)
    t.eq(labels(ordered), "a,b,c,d,e")
    t.eq(left, 0)
    t.eq(summary[1].zone, 1, "most steps first")
    t.eq(summary[1].steps, 2)
end

tests["zone filter: off, a zone not picked is left out; a stop with no zone stays"] = function(t)
    local ZF = ns.Nav.ZoneFilter
    local ordered, summary, left = ZF.Order(STOPS, { [1] = true }, false, zoneOf)
    t.eq(labels(ordered), "a,c,e")
    t.eq(left, 2)
    t.eq(summary[2].off, true, "zone 2 is left out")
end

tests["zone filter: on, the picked zones come first and the others after"] = function(t)
    local ZF = ns.Nav.ZoneFilter
    local ordered, summary, left = ZF.Order(STOPS, { [1] = true, [3] = true }, true, zoneOf)
    t.eq(labels(ordered), "a,c,d,e,b")
    t.eq(left, 0)
    local later
    for _, z in ipairs(summary) do if z.zone == 2 then later = z end end
    t.eq(later.later, true, "zone 2 comes after")
end

-- CH-2 (Zen review of A1-27 r1): no line maker with no caller.
tests["zone filter: no zone line maker is kept without a caller"] = function(t)
    t.eq(ns.Nav.ZoneFilter.Line, nil)
end

tests["zone filter: an empty pick table is not picked yet: every zone is yours"] = function(t)
    local ZF = ns.Nav.ZoneFilter
    local ordered, _, left = ZF.Order(STOPS, {}, false, zoneOf)
    t.eq(labels(ordered), "a,b,c,d,e", "as with nil")
    t.eq(left, 0)
end

-- The whole add-on on a fake client: zone A (map 1411, Questie area 12)
-- holds quest 101, zone B (map 1412, area 13) quest 102. The player
-- stands in B. Made-up zones, quests and names.
local A, B = 1411, 1412
local A_TEXT, B_TEXT = "Alpha Trouble", "Bravo Trouble"
local QA = { id = 101, title = A_TEXT, objectives = { { text = "Alpha boars slain: 0/8" } } }
local QB = { id = 102, title = B_TEXT, objectives = { { text = "Bravo wolves slain: 0/8" } } }

-- opts.questie false: Questie not loaded yet; opts.learned: the account's
-- learned quest spots (Nav/QuestSpots.lua QS.PATH).
local function boot(log, opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    local account = { layout = { arrowIntroSeen = true, wayTips = 2 } }
    if opts.learned then account.learned = { places = { questSpots = opts.learned } } end
    c.setSaved(ns.id.accountDB, account)
    c.setSaved(ns.id.charDB, {})
    c.setScreen(1024, 768)
    c.setZone(1, B); c.setFacing(0); c.setFaction("Horde")
    c.setPosition(B, 0.5, 0.5); c.setMapSize(B, 1000, 500); c.setMapSize(A, 1000, 500)
    c.setMapInfo(A, { name = "Alpha Vale" }); c.setMapInfo(B, { name = "Bravo Hills" })
    c.setQuestLog(log)
    local db = {}
    local quests = { [101] = 9001, [102] = 9002 }
    function db.GetQuest(id)
        if quests[id] then return { ObjectiveData = { { Type = "monster", Id = quests[id] } } } end
        return nil
    end
    function db:GetNPC(id)
        if id == 9001 then return { name = "Alpha Boar", spawns = { [12] = { { 40, 50 } } } } end
        if id == 9002 then return { name = "Bravo Wolf", spawns = { [13] = { { 60, 50 } } } } end
        return nil
    end
    if opts.questie ~= false then
        c.setQuestieModule("QuestieDB", db)
        c.setQuestieModule("ZoneDB", { GetUiMapIdByAreaId = function(_, area) return ({ [12] = A, [13] = B })[area] end })
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function shows(c, text)
    for _, line in ipairs(c.arrows[1].lines or {}) do
        if tostring(line):find(text, 1, true) then return true end
    end
    return false
end

local function slash(c, text) c.slashes[ns.id.slash](text) end

-- Picks zone A only, with the setting as given, and lets the arrow step.
local function pickA(c, addon, first)
    local mod = addon.use("zoneFilter")
    mod.SetZoneOn(B, false); mod.SetZoneOn(A, true)
    if first then slash(c, "route zones first on") else slash(c, "route zones first off") end
    c.advance(5, 20)
    return mod
end

tests["zone filter e2e: first on, every zone-A step comes before any zone-B step"] = function(t)
    local c, addon = boot({ QA, QB })
    local mod = pickA(c, addon, true)
    t.eq(mod.Selected(), { [A] = true })
    t.ok(shows(c, A_TEXT), "zone A's step, though B's is nearer")
    t.ok(not shows(c, B_TEXT), "no B step while A has one")
    c.setQuestLog({ QB }); c.fire("QUEST_LOG_UPDATE")
    c.advance(5, 20)
    t.ok(shows(c, B_TEXT), "A done: zone B's step comes after")
end

tests["zone filter e2e: first off, zone B's steps are left out"] = function(t)
    local c, addon = boot({ QA, QB })
    pickA(c, addon, false)
    t.ok(shows(c, A_TEXT), "zone A's step")
    t.ok(not shows(c, B_TEXT))
    c.setQuestLog({ QB }); c.fire("QUEST_LOG_UPDATE")
    c.advance(5, 20)
    t.ok(not shows(c, B_TEXT), "B stays left out (still in the log)")
end

tests["zone filter e2e: nothing picked seeds the player's zone and the log's zones"] = function(t)
    local c, addon = boot({ QA })
    t.eq(addon.use("zoneFilter").Selected(), { [A] = true, [B] = true }, "B: here; A: quest 101")
    t.ok(shows(c, A_TEXT))
end

tests["zone filter e2e: an empty pick is every zone, and is not seeded again"] = function(t)
    local c, addon = boot({ QA, QB })
    local mod = addon.use("zoneFilter")
    t.ok(mod.SetZoneOn(A, false)); t.ok(mod.SetZoneOn(B, false))
    c.advance(5, 40)
    t.eq(mod.Selected(), nil, "empty: not picked")
    t.ok(shows(c, B_TEXT), "every zone is yours: B, the nearer, shows")
    t.eq(mod.Selected(), nil, "an empty pick is the player's: no new seed")
end

-- The row the words below read and write: account, off by default,
-- in the route group (Settings/Rows.lua).
tests["zone filter: the zones-first row is an account switch, off by default"] = function(t)
    local want = { key = "nav.zonesFirst", scope = "account", type = "bool", default = false, group = "travel.route" }
    local found
    for _, row in ipairs(ns.Settings.Rows.ROWS) do
        if row.key == want.key then found = row end
    end
    t.ok(found ~= nil, "the row is listed")
    if found == nil then return end
    t.eq(found.scope, want.scope)
    t.eq(found.type, want.type)
    t.eq(found.default, want.default)
    t.eq(found.group, want.group)
    t.eq(found.label, "Picked zones lead the quest arrow", "our own words (lead section 757)")
    t.ok(tostring(found.help):find("Flow", 1, true) == nil, "no Flow in the help")
end

tests["zone filter e2e: the route zones words set the setting and say so"] = function(t)
    local c, addon = boot({ QA, QB })
    t.eq(addon.settings:get("nav.zonesFirst"), false, "off by default, as Flow")
    slash(c, "route zones first on")
    t.eq(addon.settings:get("nav.zonesFirst"), true)
    t.ok(tostring(c.printed[#c.printed]):find("Picked zones lead: on.", 1, true) ~= nil)
    slash(c, "route zones first off")
    t.eq(addon.settings:get("nav.zonesFirst"), false)
    t.ok(tostring(c.printed[#c.printed]):find("Picked zones lead: off.", 1, true) ~= nil)
    slash(c, "route zones")
    t.ok(tostring(c.printed[#c.printed]):find("Your selected zones: Alpha Vale, Bravo Hills.", 1, true) ~= nil)
end

-- CH-4 (d): the words in mixed case.
tests["zone filter e2e: the route zones words in mixed case"] = function(t)
    local c, addon = boot({ QA, QB })
    slash(c, "Route Zones First ON")
    t.eq(addon.settings:get("nav.zonesFirst"), true)
    slash(c, "ROUTE zones FIRST Off")
    t.eq(addon.settings:get("nav.zonesFirst"), false)
end

-- CH-3: the first zones are seeded only from Questie's own places. With
-- Questie not loaded yet and a learned spot for quest 101 in zone A, the
-- places are the learned ones alone: no seed (else zone B's quest 102,
-- known to Questie only, would be left out for good).
tests["zone filter e2e: no seed while Questie is not ready, only learned spots"] = function(t)
    local learned = { [101] = { [1] = { { map = A, x = 0.4, y = 0.5, n = 1 } } } }
    local _, early = boot({ QA, QB }, { questie = false, learned = learned })
    t.eq(early.use("zoneFilter").Selected(), nil, "not seeded from the learned spots alone")
    local _, ready = boot({ QA, QB }, { learned = learned })
    t.eq(ready.use("zoneFilter").Selected(), { [A] = true, [B] = true }, "Questie ready: A and B (here)")
end

-- CH-4 (a): the planned quest route (Nav/TripRoute.lua api.Plan) reads
-- the picks. Every quest named in a plan, on it or left off it.
local function planned(addon)
    local r = addon.use("tripRoute").Plan()
    local out = {}
    if type(r) ~= "table" then return out end
    for _, s in ipairs(type(r.stops) == "table" and r.stops or {}) do
        if s.quest ~= nil then out[s.quest] = true end
    end
    for _, l in ipairs(type(r.left) == "table" and r.left or {}) do
        if l.quest ~= nil then out[l.quest] = true end
    end
    return out
end

tests["zone filter e2e: the route plan leaves a zone not picked out, first off"] = function(t)
    local c, addon = boot({ QA, QB })
    t.ok(planned(addon)[102] == true, "nothing picked by hand: B's quest is planned")
    pickA(c, addon, false)
    t.ok(planned(addon)[102] == nil, "A picked, first off: B's quest is not planned")
    c.setQuestLog({ QB }); c.fire("QUEST_LOG_UPDATE"); c.advance(5, 20)
    t.ok(planned(addon)[102] == nil, "A done: B stays out")
end

tests["zone filter e2e: the route plan takes zone B once zone A has none left, first on"] = function(t)
    local c, addon = boot({ QA, QB })
    pickA(c, addon, true)
    t.ok(planned(addon)[102] == nil, "A has a quest: B waits")
    c.setQuestLog({ QB }); c.fire("QUEST_LOG_UPDATE"); c.advance(5, 20)
    t.ok(planned(addon)[102] == true, "A done: B is planned")
end

-- CH-4 (b) and (c): a pick plans the route again at once; a route planned
-- by itself with nothing left to plan goes.
tests["zone filter e2e: a pick drops the route planned by itself when nothing is left to plan"] = function(t)
    local _, addon = boot({ QA, QB })
    local trip = addon.use("tripRoute")
    t.ok(trip.View() ~= nil, "a route planned by itself, B's quest on it")
    local mod = addon.use("zoneFilter")
    mod.SetZoneOn(B, false); mod.SetZoneOn(A, false); mod.SetZoneOn(1999, true)
    t.eq(trip.View(), nil, "no picked zone has a quest: the route goes, with no tick between")
end

tests["zone filter e2e: a pick and the first word redraw the arrow at once"] = function(t)
    local c, addon = boot({ QA, QB })
    t.ok(shows(c, B_TEXT), "every zone: B, the nearer")
    local mod = addon.use("zoneFilter")
    mod.SetZoneOn(B, false); mod.SetZoneOn(A, true)
    t.ok(shows(c, A_TEXT) and not shows(c, B_TEXT), "A picked: redrawn with no tick")
    mod.SetZoneOn(A, false); mod.SetZoneOn(1999, true)
    slash(c, "route zones first on")
    t.ok(shows(c, B_TEXT), "first on: the others come after, redrawn with no tick")
end

return tests
