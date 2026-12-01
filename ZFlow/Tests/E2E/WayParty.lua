local _, ns = ...

-- FLOW-PARITY A1-41 (a)+(b) (lead section 1122; Zen-3's PLAN A1-41, from-zen
-- RESULTS ~:13648-13685; Flow Modules/Nav/Waypoint.lua b657e6e5:233-256
-- reads the player's own, other players' shared and Questie's places):
-- (a) while party.placesShare is on (off as made), the nearest place of a
-- kind also takes the places your party members sent (Nav/PartyPlaces.lua,
-- account learned.places.party), after your own; your own wins a place of
-- the same name on the same map; such a place is said as theirs ("Seen by
-- <member>, in your party.", label mark " (party)"); the errand route of
-- stops keeps this character's places only (lead section 626).
-- (b) with none known, the line says truly why: no Questie add-on, or none
-- near you from you, your party or Questie (N.NO_QUESTIE / N.NONE_NEAR).
-- Made-up places and names. Not tested in game.
-- Fails before: party places were kept but never read, and the none line
-- said "learned when you use it" even after Questie was asked.
local tests = {}
local N = ns.Nav

local MAP = 1411

local function party(name, x)
    return { id = 77, name = name, map = MAP, x = x, y = 0.5, kinds = { banker = true }, from = "Bob",
        source = "party", seen = 1 }
end

-- -------------------------------------------------------------- pure
tests["way party A1-41: party places join after your own; your own wins a clash"] = function(t)
    if type(N.WithParty) ~= "function" then return t.ok(false, "no N.WithParty") end
    local own = { o = { name = "Olaf", map = MAP, x = 0.4, y = 0.5, kinds = { banker = true } } }
    local shared = { ["id:1"] = party("Olaf", 0.45), ["id:2"] = party("Gruff Ironhand", 0.7) }
    local all = N.WithParty(own, shared)
    t.eq(all.o, own.o, "your own as it was")
    local names = {}
    for key, e in pairs(all) do if key ~= "o" then names[#names + 1] = e.name end end
    t.eq(names, { "Gruff Ironhand" }, "the same name on the same map: yours wins")
    t.eq(N.WithParty(own, nil), own, "no party places: your own")
    t.eq(own.o.from, nil, "nothing handed in is changed")
    local place = N.NearestOf("banker", { p = party("Gruff Ironhand", 0.6) }, { map = MAP, x = 0.5, y = 0.5 })
    t.eq({ place.party, place.from }, { true, "Bob" }, "the nearest says it is a party place, and whose")
end

tests["way party A1-41: the step says whose it is, and marks it"] = function(t)
    local E = ns.Errand
    if type(E.FROM_PARTY) ~= "string" then return t.ok(false, "no Errand.FROM_PARTY") end
    local step = E.Step({ kind = "banker", name = "Gruff Ironhand", map = MAP, x = 0.6, y = 0.5, party = true,
        from = "Bob" })
    t.eq(step.detail, E.FROM_PARTY:format("Bob"))
    t.eq(E.FROM_PARTY:format("Bob"), "Seen by Bob, in your party.")
    t.ok(step.label:find(E.PARTY_MARK, 1, true) ~= nil, "the label marks it: " .. tostring(step.label))
    t.eq(E.PARTY_MARK, " (party)")
end

-- --------------------------------------------------------------- e2e
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    local account = { layout = { arrowIntroSeen = true },
        learned = { places = { party = { ["id:77"] = party("Gruff Ironhand", 0.7) } } } }
    if opts.on ~= false then account.settings = { party = { placesShare = true } } end
    c.setSaved(ns.id.accountDB, account)
    c.setSaved(ns.id.charDB, {})
    c.setScreen(1024, 768)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 500); c.setMapCont(MAP, 1)
    c.setClass("WARRIOR"); c.setFaction("Horde"); c.setLevel(20)
    if opts.questie then c.setQuestieModule("QuestieDB", {}) end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function waypoint(addon)
    local W = N.Waypoint
    local slot = addon.store:get(W.SCOPE, W.PATH)
    if type(slot) ~= "table" or type(slot.waypoint) ~= "table" then return nil end
    return slot.waypoint
end

local function last(c) return tostring(c.printed[#c.printed]) end

tests["way party A1-41 e2e: way bank with only a party banker points there, said as theirs"] = function(t)
    if type(ns.Errand.FROM_PARTY) ~= "string" then return t.ok(false, "no Errand.FROM_PARTY") end
    local c, addon = boot()
    c.slashes[ns.id.slash]("way BANK")
    local wp = waypoint(addon)
    t.ok(wp ~= nil, "a waypoint")
    if wp then
        t.eq({ wp.map, wp.x }, { MAP, 0.7 })
        t.ok(tostring(wp.label):find(ns.Errand.PARTY_MARK, 1, true) ~= nil, "marked: " .. tostring(wp.label))
    end
    t.ok(last(c):find(ns.Errand.FROM_PARTY:format("Bob"), 1, true) ~= nil, last(c))
    -- The route of stops keeps this character's places only.
    local route = ns.Errand.Route(c, addon.store)
    t.eq(route, nil, "no place of yours: no route of stops")
end

tests["way party A1-41 e2e: the row off leaves party places out; the none line says why"] = function(t)
    if type(N.NO_QUESTIE) ~= "string" then return t.ok(false, "no N.NO_QUESTIE") end
    local WW = N.WayWords
    local c, addon = boot({ on = false })
    c.slashes[ns.id.slash]("way bank")
    t.eq(waypoint(addon), nil, "off: not used")
    t.ok(last(c):find(WW.NONE_NO_QUESTIE:format(WW.NAMES.bank), 1, true) ~= nil, "no Questie: " .. last(c))
    local c2, addon2 = boot({ on = false, questie = true })
    c2.slashes[ns.id.slash]("way bank")
    t.eq(waypoint(addon2), nil)
    t.ok(last(c2):find(WW.NONE_NEAR:format(WW.NAMES.bank), 1, true) ~= nil, "none near: " .. last(c2))
    for _, s in ipairs({ WW.NONE_NO_QUESTIE, WW.NONE_NEAR }) do
        t.ok(not s:find("learned when you use it", 1, true) and not s:find("Flow", 1, true), "true words: " .. s)
    end
end

-- Lazy's N1 (lead section 1125): the reason comes only to a caller that
-- hands in use (as /way does); the errand route of stops, and any caller
-- with none, gets nil and no reason.
tests["way party A1-41 r2: no use handed in: nil and no reason"] = function(t)
    if type(N.NO_QUESTIE) ~= "string" then return t.ok(false, "no N.NO_QUESTIE") end
    local c, addon = boot({ on = false })
    local n = select("#", N.Nearest("banker", c, addon.store))
    local place, why = N.Nearest("banker", c, addon.store)
    t.eq({ place, why }, { nil, nil })
    t.eq(n, 1, "one value only")
    local _, withUse = N.Nearest("banker", c, addon.store, addon.use)
    t.eq(withUse, N.NO_QUESTIE, "with use: the reason")
end

return tests
