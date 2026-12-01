local _, ns = ...

-- End to end (G48, P-TRIP): two fake clients, each running the whole
-- add-on, joined by the fake's add-on message link (a message sent on the
-- party channel reaches the linked client's CHAT_MSG_ADDON listeners). A
-- route planned and shared by one is offered to and taken by the other; a
-- refused send says "not shared" and changes nothing; a late joiner asks
-- and gets it; a malformed message is ignored with one problem line.
-- Made-up quests, places and names. The two-client game test stays an
-- owner item; not tested in game.

local tests = {}

local MAP = 1436

local function questie()
    local quests = {
        [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } },
        [402] = { ObjectiveData = { { Type = "monster", Id = 9102 } } },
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

local LOG = {
    { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } },
    { id = 402, title = "Herbs", objectives = { { text = "Herbs: 0/5" } } },
}

local function boot(name, log)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog(log or LOG)
    c.setGrouped(true)
    c.setAddonName(name)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    addon.settings:set(ns.Nav.PartyRoute.SETTING, true)
    return c, addon
end

local function count(c, text)
    local n = 0
    for _, line in ipairs(c.printed or {}) do
        if tostring(line):find(text, 1, true) then n = n + 1 end
    end
    return n
end

local function said(c, text) return count(c, text) > 0 end

local function first(c)
    local a = c.arrows[1]
    return a and a.lines and a.lines[1]
end

local function slash(c, text)
    c.slashes[ns.id.slash](text)
    c.advance(1, 5)
end

local function pair()
    local a = boot("Anna")
    local b = boot("Bert", {})
    a.linkAddon(b); b.linkAddon(a)
    return a, b
end

tests["party route: a route shared by one client is offered to and taken by the other"] = function(t)
    local a, b = pair()
    slash(a, "route")
    slash(a, "route share")
    t.ok(said(a, "shared with your party"), "the sharer is told")
    t.ok(#a.addonSent >= 1, "sent")
    for _, m in ipairs(a.addonSent) do
        t.eq(m.channel, "PARTY", "party channel only")
        t.eq(m.prefix, ns.id.commPrefix)
        t.ok(#m.text <= 255, "fits")
    end
    t.ok(said(b, "Anna") and said(b, "route take"), "a one-line offer on the other client")
    t.eq(count(b, "route take"), 1, "one offer line")
    t.eq(count(a, "route take"), 0, "the sharer is not offered its own route")
    slash(b, "route take")
    t.eq(first(b), "Anna: Boars", "the taken route's first stop is on the other client's arrow")
end

-- FLOW-PARITY B-36: the offer has two links; the player clicks one.
tests["party route: the offer's two links follow the route or keep your own"] = function(t)
    local a, b = pair()
    slash(a, "route"); slash(a, "route share")
    local kind = ns.Nav.PartyRoute.Kind(ns.id.addon)
    local P = ns.Nav.PartyRoute
    t.ok(said(b, "[" .. P.FOLLOW .. "]") and said(b, "[" .. P.KEEP .. "]"), "two choices on the offer line")
    t.eq(first(b), ns.Arrow.NO_QUEST, "nothing is taken before a click")
    t.eq(b.clickLink(kind .. ":keep"), 1)
    t.ok(said(b, "Keeping your own route; the route from Anna is not taken."))
    t.eq(first(b), ns.Arrow.NO_QUEST, "keep leaves the route as it was")
    t.eq(b.clickLink(kind .. ":take"), 1)
    t.ok(said(b, "No party route to take."), "a kept offer is gone")
    local c, d = pair()
    slash(c, "route"); slash(c, "route share")
    local sent = #d.addonSent
    t.eq(d.clickLink(kind .. ":take"), 1)
    t.ok(said(d, "Following the route from Anna"))
    t.eq(first(d), "Anna: Boars", "follow puts the shared route on the arrow")
    t.eq(#d.addonSent, sent, "a click sends nothing")
end

-- FLOW-PARITY B-38: share, take and keep by the slash word alone.
tests["party route: route keep by word keeps your own route; route take after it has nothing"] = function(t)
    local a, b = pair()
    slash(a, "route"); slash(a, "route share")
    local sent = #b.addonSent
    slash(b, "route keep")
    t.ok(said(b, "Keeping your own route; the route from Anna is not taken."))
    t.eq(first(b), ns.Arrow.NO_QUEST, "the arrow is as it was")
    slash(b, "route take")
    t.ok(said(b, "No party route to take."), "the kept offer is gone")
    t.eq(#b.addonSent, sent, "keep sends nothing")
    slash(b, "route keep")
    t.eq(count(b, "No party route to take."), 2, "keep with no offer says so")
end

-- FLOW-PARITY B-43: whose step it is, and "(done for you)" from the own log.
tests["party route: taken steps name the member and say done for you"] = function(t)
    local a = boot("Anna")
    local b = boot("Bert", { { id = 401, title = "Boars", complete = true,
        objectives = { { text = "Boars slain: 4/4", done = true } } } })
    a.linkAddon(b); b.linkAddon(a)
    slash(a, "route"); slash(a, "route share")
    local sent = #b.addonSent
    slash(b, "route take")
    t.eq(first(b), "Anna: Boars (done for you)", "own log has it complete")
    t.eq(#b.addonSent, sent, "labelling sends nothing")
    local P = ns.Nav.PartyRoute
    t.eq(P.Label("Anna-Elsewhere", { label = "Herbs" }, {}).label, "Anna: Herbs", "the part after the dash is left off")
    local long = string.rep("x", 39)
    local got = P.Label("Anna", { label = long }, { { title = long, complete = true } })
    t.eq(got.label, long, "never cut")
    t.eq(got.detail, "Anna's step, done for you")
end

tests["party route: a refused send says not shared and nothing else changes"] = function(t)
    local a, b = pair()
    slash(a, "route")
    a.setAddonRefuse("throttled")
    slash(a, "route share")
    t.ok(said(a, "not shared"), "not shared")
    t.eq(said(a, "shared with your party"), false)
    t.eq(said(b, "route take"), false, "nothing reached the other")
    slash(b, "route take")
    t.ok(said(b, "No party route"), "nothing to take")
    t.ok(first(a) ~= nil, "the sharer's own route still walks")
end

tests["party route: outside a party nothing is sent"] = function(t)
    local a = boot("Anna")
    a.setGrouped(false)
    slash(a, "route")
    slash(a, "route share")
    t.ok(said(a, "not shared"))
    t.eq(#a.addonSent, 0)
end

tests["party route: the share setting off sends nothing"] = function(t)
    local a, addon = boot("Anna")
    addon.settings:set(ns.Nav.PartyRoute.SETTING, false)
    slash(a, "route")
    slash(a, "route share")
    t.ok(said(a, "not shared"))
    t.eq(#a.addonSent, 0)
end

tests["party route: a late joiner asks and the sharer answers once"] = function(t)
    local a = boot("Anna")
    slash(a, "route")
    slash(a, "route share")
    local b = boot("Bert", {})
    a.linkAddon(b); b.linkAddon(a)
    t.eq(said(b, "route take"), false, "joined after the share")
    local before = #a.addonSent
    slash(b, "route ask")
    t.ok(#a.addonSent > before, "the sharer answered")
    t.eq(count(b, "route take"), 1, "offered once")
    local again = #a.addonSent
    slash(b, "route ask")
    t.eq(#a.addonSent, again, "a second ask at once is not answered")
    slash(b, "route take")
    t.eq(first(b), "Anna: Boars")
end

tests["party route: a lost chunk says the route is incomplete"] = function(t)
    local b = boot("Bert", {})
    local P = ns.Nav.PartyRoute
    local stops = {}
    for i = 1, P.MAX_STOPS do
        stops[i] = { label = "A long made-up quest name " .. i, detail = "Things done: 0/10",
                     place = { map = MAP, x = i / 100, y = 0.5 } }
    end
    local msgs = P.Chunks("zz", P.Encode({ kind = "quests", label = "x", stops = stops }), ns.id.commVersion)
    t.ok(type(msgs) == "table" and #msgs >= 2, "chunked")
    b.fire("CHAT_MSG_ADDON", ns.id.commPrefix, msgs and msgs[2], "PARTY", "Anna")
    b.advance(1, 5)
    t.ok(said(b, "incomplete"), "route incomplete; ask again")
    t.eq(said(b, "route take"), false)
end

tests["party route: a malformed message is ignored with one problem line"] = function(t)
    local b, addon = boot("Bert", {})
    local NAME = ns.Nav.PartyRoute.NAME
    local before = #addon.problems:list(NAME)
    b.fire("CHAT_MSG_ADDON", ns.id.commPrefix, "nonsense|||", "PARTY", "Anna")
    b.fire("CHAT_MSG_ADDON", ns.id.commPrefix, "nonsense|||", "PARTY", "Anna")
    b.advance(1, 5)
    t.eq(#addon.problems:list(NAME) - before, 1, "one problem line")
    b.fire("CHAT_MSG_ADDON", ns.id.commPrefix, "9|Q|x", "PARTY", "Anna")
    t.eq(#addon.problems:list(NAME) - before, 2, "an unknown version: one more line")
    t.eq(said(b, "route take"), false, "nothing offered")
    b.fire("CHAT_MSG_ADDON", "OtherAddon", "nonsense", "PARTY", "Anna")
    t.eq(#addon.problems:list(NAME) - before, 2, "another add-on's prefix is not looked at")
end

tests["party route: the setting row is off by default"] = function(t)
    local _, addon = boot("Anna")
    local row = addon.settings:row(ns.Nav.PartyRoute.SETTING)
    t.eq(row and row.default, false)
    t.eq(row and row.group, "travel.route")
end


-- FLOW-PARITY B-40: one line under the arrow says which route it walks and
-- how to switch. It sends nothing.
local function has(c, text)
    local a = c.arrows[1]
    for _, l in ipairs(a and a.lines or {}) do
        if l == text then return true end
    end
    return false
end

tests["party route: a line under the arrow offers the route, then says it is followed and how to drop it"] = function(t)
    local P = ns.Nav.PartyRoute
    local a, b = pair()
    slash(a, "route"); slash(a, "route share")
    local sent = #b.addonSent
    t.ok(has(b, P.LINE_OFFER:format("Anna", ns.id.slash)), "the offer line is under the arrow")
    slash(b, "route take")
    t.eq(first(b), "Anna: Boars")
    t.ok(has(b, P.LINE_FOLLOW:format("Anna", ns.id.slash)), "the follow line replaces it")
    t.eq(has(b, P.LINE_OFFER:format("Anna", ns.id.slash)), false)
    slash(b, "route keep")
    t.ok(said(b, P.DROPPED:format("Anna")))
    t.eq(first(b), ns.Arrow.NO_QUEST, "the party route is dropped")
    t.eq(has(b, P.LINE_FOLLOW:format("Anna", ns.id.slash)), false, "no line once dropped")
    t.eq(#b.addonSent, sent, "the line and the switch send nothing")
    t.eq(has(a, P.LINE_OFFER:format("Anna", ns.id.slash)), false, "the sharer gets no line")
end

tests["party route: the line words, pure"] = function(t)
    local P = ns.Nav.PartyRoute
    t.eq(P.Line(nil, nil, "/zf"), nil)
    t.eq(P.Line("Anna", nil, "/zf"), "Party route from Anna: /zf route take to follow it.")
    t.eq(P.Line("Anna", "Bert", "/zf"), "Following Bert's route: /zf route keep for your own.")
end

-- FLOW-PARITY B-36 (a), lead section 1101, section 757: the two choices are
-- in our own words, not Flow's buttons (Modules/Nav/Party.lua b657e6e5:390
-- "Follow party route", :393 "Keep my route").
-- Fails before: P.FOLLOW and P.KEEP were Flow's words.
tests["party route B-36: the two choices are our own words, not Flow's"] = function(t)
    local P = ns.Nav.PartyRoute
    t.ok(type(P.FOLLOW) == "string" and P.FOLLOW ~= "" and type(P.KEEP) == "string" and P.KEEP ~= "", "two labels")
    t.ok(P.FOLLOW:lower() ~= "follow party route", "not Flow's follow button: " .. tostring(P.FOLLOW))
    t.ok(P.KEEP:lower() ~= "keep my route", "not Flow's keep button: " .. tostring(P.KEEP))
    t.ok(not P.FOLLOW:find("Flow", 1, true) and not P.KEEP:find("Flow", 1, true), "neither names Flow")
end

return tests
