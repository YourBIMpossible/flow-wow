local _, ns = ...

-- A1-44 (lead sections 1058, 1059; Zen-3's PLAN, from-zen RESULTS "§1058
-- Zen" item 2; Flow Modules/Nav/Focus.lua b657e6e5:514-540 hooks N:Select,
-- so any "Go here next" also adds the step's quest line). tripRoute.First
-- is the one rule for every caller: a quest step also goes on your custom
-- route (Nav/Focus.lua Add, which says its ADDED line and plans again), and
-- stays first; a town stop only moves first; a quest already on a line gets
-- no second line. No setting, as Flow's. On the whole add-on with a fake
-- client; made-up quests and places (as Tests/E2E/TripRouteTownDone.lua).
-- Fails before: First only moved the step.
local tests = {}

local MAP = 1436
local SELL = "Bags full: sell at Bread Seller"

local function questie()
    local quests = {
        [401] = { name = "Boars", ObjectiveData = { { Type = "monster", Id = 9101 } } },
        [402] = { name = "Herbs", ObjectiveData = { { Type = "monster", Id = 9102 } } },
    }
    local npcs = {
        [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } },
        [9102] = { name = "Herb Thing", spawns = { [40] = { { 20, 50 } } } },
    }
    local db = {}
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    return db, zones
end

-- The log's lines name the mobs as Questie does ("Boar slain"), so the
-- objectives match the real data path.
local LOG = {
    { id = 401, title = "Boars", objectives = { { text = "Boar slain: 0/4" } } },
    { id = 402, title = "Herbs", objectives = { { text = "Herb Thing slain: 0/5" } } },
}
local VENDOR = { name = "Bread Seller", map = MAP, x = 0.52, y = 0.5, kinds = { vendor = true } }

-- opts.x: where the player stands on the map (a share).
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, { learned = { places = { services = { v = VENDOR } } } })
    c.setBags({ { bag = 0, free = 0, total = 16 } })
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, opts.x or 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog(LOG)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    c.slashes[ns.id.slash]("route")
    c.advance(1, 5)
    return c, addon
end

local function stops(addon)
    local v = addon.use("tripRoute").View()
    if type(v) == "table" and type(v.stops) == "table" then return v.stops end
    return {}
end

-- The place in the shown list of the first stop that passes want, or nil.
local function indexOf(addon, want)
    for i, s in ipairs(stops(addon)) do
        if want(s) then return i end
    end
    return nil
end

local function savedLines(addon)
    local v = addon.store:get("char", ns.Nav.Focus.PATH)
    if type(v) ~= "table" then return 0 end
    return #v
end

local function printedSince(c, from)
    local out = {}
    for i = from + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return table.concat(out, " | ")
end

tests["trip route first A1-44: a quest step goes first and on your custom route, said once"] = function(t)
    local c, addon = boot()
    local route, focus = addon.use("tripRoute"), addon.use("focus")
    local i = indexOf(addon, function(s) return s.quest == 402 end)
    t.ok(i ~= nil and i > 1, "Herbs is on the route, not first: " .. tostring(i))
    if i == nil or i < 2 then return end
    t.eq(focus.Active(), false, "no custom route yet")
    local before = #c.printed
    t.eq(route.First(i), true, "moved")
    t.eq(focus.Active(), true, "a custom route now")
    t.eq(focus.Quests()[402], true, "the line holds Herbs")
    t.eq(savedLines(addon), 1, "one line saved")
    t.eq(stops(addon)[1].quest, 402, "and Herbs is first")
    local said = printedSince(c, before)
    t.ok(said:find("Custom route:", 1, true) ~= nil, "Focus says it was added: " .. said)
end

tests["trip route first A1-44: a town stop only moves first; no custom route"] = function(t)
    -- Standing by the herbs: the sell stop is not first.
    local _, addon = boot({ x = 0.2 })
    local route, focus = addon.use("tripRoute"), addon.use("focus")
    local i = indexOf(addon, function(s) return s.label == SELL end)
    t.ok(i ~= nil and i > 1, "the sell stop is on the route, not first: " .. tostring(i))
    if i == nil or i < 2 then return end
    t.eq(route.First(i), true)
    t.eq(stops(addon)[1].label, SELL, "first now")
    t.eq(focus.Active(), false, "a town stop starts no custom route")
    t.eq(savedLines(addon), 0)
end

tests["trip route first A1-44: a quest already on a line gets no second line, and still goes first"] = function(t)
    local _, addon = boot()
    local route, focus = addon.use("tripRoute"), addon.use("focus")
    focus.Add(402)
    focus.Add(401)
    t.eq(savedLines(addon), 2, "two lines")
    local i = indexOf(addon, function(s) return s.quest == 402 end)
    if i == nil then return t.ok(false, "Herbs is on the route") end
    if i == 1 then
        local j = indexOf(addon, function(s) return s.quest == 401 end)
        if j == nil then return t.ok(false, "Boars is on the route") end
        t.eq(route.First(j), true, "Boars first")
        i = indexOf(addon, function(s) return s.quest == 402 end)
    end
    t.eq(route.First(i), true, "Herbs first")
    t.eq(stops(addon)[1].quest, 402)
    t.eq(savedLines(addon), 2, "no second Herbs line")
end

tests["trip route first A1-44: click: Do this next on the step card adds the step's line"] = function(t)
    local c, addon = boot()
    local focus = addon.use("focus")
    local card = addon.use("stepCard")
    local i = indexOf(addon, function(s) return s.quest == 402 end)
    if i == nil or i < 2 or type(card) ~= "table" then return t.ok(false, "Herbs not first, and a step card") end
    local s = stops(addon)[i]
    local ok = pcall(card.Toggle, { quest = s.quest, objective = s.objective, label = s.label }, { index = i })
    t.eq(ok, true, "the card opens")
    local clicked = c.kitClick("stepCard", "act.first")
    t.eq(clicked, true, "Do this next is clickable")
    t.eq(focus.Quests()[402], true, "the step's line is on your custom route")
    t.eq(stops(addon)[1].quest, 402, "and it is first")
end

-- Twin's N1 (lead section 1068; Flow Modules/Nav/Focus.lua b657e6e5:524-527,
-- the early return on ns.party:Following(), Modules/Nav/Party.lua
-- b657e6e5:206): while you follow a party member's shared route, "Do this
-- next" moves the step but adds no custom line. Z-Flow's read of that is
-- Nav/PartyRoute.lua's Following (B-40's followed route). Here the add-on's
-- own partyRoute read is stood in for; no game function is.
-- Fails before: the line was added while following.
tests["trip route first A1-44 N1: following a party route, the step moves but no line is added"] = function(t)
    local P = ns.Nav.PartyRoute
    if type(P.Following) ~= "function" then return t.ok(false, "no PartyRoute.Following") end
    local _, addon = boot()
    local route, focus = addon.use("tripRoute"), addon.use("focus")
    local party = addon.use("partyRoute")
    t.eq(type(party.Following), "function", "partyRoute provides Following")
    if type(party.Following) ~= "function" then return end
    t.eq(party.Following(), false, "not following at boot")
    party.Following = function() return true end
    local i = indexOf(addon, function(s) return s.quest == 402 end)
    if i == nil or i < 2 then return t.ok(false, "Herbs on the route, not first") end
    t.eq(route.First(i), true, "moved")
    t.eq(stops(addon)[1].quest, 402, "first")
    t.eq(focus.Active(), false, "no custom route while following")
    t.eq(savedLines(addon), 0)
end

tests["trip route first A1-44 N1: PartyRoute.Following, pure: a sender and a route still on"] = function(t)
    local P = ns.Nav.PartyRoute
    if type(P.Following) ~= "function" then return t.ok(false, "no PartyRoute.Following") end
    t.eq(P.Following("Quillaby", { step = 1 }), true)
    t.eq(P.Following("Quillaby", nil), false, "the followed route ended")
    t.eq(P.Following(nil, { step = 1 }), false, "following no one")
    t.eq(P.Following("", { step = 1 }), false)
end

return tests
