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
    local names = { "The Barrens", "Stonetalon Mountains", "Ashenvale" }
    local function nameOf(z) return names[z] end
    t.eq(ZF.Line(summary[1], nameOf), "The Barrens: 2 steps")
    t.eq(ZF.Line(summary[2], nameOf), "Stonetalon Mountains: 1 step - LEFT OUT")
end

tests["zone filter: on, the picked zones come first and the others after"] = function(t)
    local ZF = ns.Nav.ZoneFilter
    local ordered, summary, left = ZF.Order(STOPS, { [1] = true, [3] = true }, true, zoneOf)
    t.eq(labels(ordered), "a,c,d,e,b")
    t.eq(left, 0)
    local later
    for _, z in ipairs(summary) do if z.zone == 2 then later = z end end
    t.eq(ZF.Line(later, function() return "Ashenvale" end), "Ashenvale: 1 step - after your zones")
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

local function boot(log)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true, wayTips = 2 } })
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
    c.setQuestieModule("QuestieDB", db)
    c.setQuestieModule("ZoneDB", { GetUiMapIdByAreaId = function(_, area) return ({ [12] = A, [13] = B })[area] end })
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
end

tests["zone filter e2e: the route zones words set the setting and say so"] = function(t)
    local c, addon = boot({ QA, QB })
    t.eq(addon.settings:get("nav.zonesFirst"), false, "off by default, as Flow")
    slash(c, "route zones first on")
    t.eq(addon.settings:get("nav.zonesFirst"), true)
    t.ok(tostring(c.printed[#c.printed]):find("Finish the selected zones first: on.", 1, true) ~= nil)
    slash(c, "route zones first off")
    t.eq(addon.settings:get("nav.zonesFirst"), false)
    t.ok(tostring(c.printed[#c.printed]):find("Finish the selected zones first: off.", 1, true) ~= nil)
    slash(c, "route zones")
    t.ok(tostring(c.printed[#c.printed]):find("Your selected zones: Alpha Vale, Bravo Hills.", 1, true) ~= nil)
end

return tests
