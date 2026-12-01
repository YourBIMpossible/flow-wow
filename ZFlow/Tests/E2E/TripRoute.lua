local _, ns = ...

-- End to end (P-TRIP, S39/S43/S40): the whole add-on on a fake client. The
-- quest route from the quest log and a made-up Questie, listed by the slash
-- word and walked by the quest arrow; spots learned from the player's own
-- play when Questie is not there; the dungeon run planned from the Dungeon
-- Quests window. Made-up quests and places; not tested in game.

local tests = {}

local MAP = 1436

local function questie()
    local quests = {
        [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } },
        [402] = { ObjectiveData = { { Type = "monster", Id = 9102 } } },
        [403] = { ObjectiveData = {}, Finisher = { NPC = { 9103 } } },
    }
    local npcs = {
        [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } },
        [9102] = { name = "Herb Thing", spawns = { [40] = { { 20, 50 } } } },
        [9103] = { name = "Smith", spawns = { [40] = { { 55, 50 } } } },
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
    { id = 403, title = "Bandages", complete = true, objectives = { { text = "Linen: 4/4", done = true } } },
}

-- Saved data is kept by reference: a route kept by one test (section 564
-- R6, on zflow) must not reach the next test through a shared table.
local function copyOf(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for key, item in pairs(v) do out[key] = copyOf(item) end
    return out
end

local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, copyOf(opts.account) or {}); c.setSaved(ns.id.charDB, copyOf(opts.char) or {})
    if opts.bags then c.setBags(opts.bags) end
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(opts.level or 18)
    if opts.skills then c.setSkillRanks(opts.skills); c.setMoney(500000) end
    c.setZone(1, MAP); c.setPosition(MAP, opts.x or 0.5, opts.y or 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    if opts.questie ~= false then
        local db, zones = questie()
        c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    end
    c.setQuestLog(opts.log or LOG)
    if opts.before then opts.before(c) end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

local function said(c, text)
    for _, line in ipairs(c.printed or {}) do
        if tostring(line):find(text, 1, true) then return line end
    end
    return nil
end

local function first(c)
    local a = c.arrows[1]
    return a and a.lines and a.lines[1]
end

tests["trip route: the slash word lists the quest route in order and the arrow walks it"] = function(t)
    local c = boot()
    -- A1-24 (lead sections 697 and 739): before the word the arrow already
    -- walks the route planned by itself, in the quest arrow's own slot.
    t.eq(first(c), "Bandages", "before the word: the route planned by itself")
    c.slashes[ns.id.slash]("route")
    c.advance(1, 5)
    local one = said(c, "1. Bandages")
    t.ok(one ~= nil and one:find("Smith", 1, true) ~= nil and one:find("50 yd", 1, true) ~= nil, tostring(one))
    t.ok(said(c, "2. Boars") ~= nil, "Boars second")
    t.ok(said(c, "3. Herbs") ~= nil, "Herbs last")
    t.eq(first(c), "Bandages", "the arrow points at the route's first stop")
    c.slashes[ns.id.slash]("route skip")
    c.advance(1, 5)
    t.eq(first(c), "Boars", "skipped to the next stop")
    c.slashes[ns.id.slash]("route off")
    c.advance(1, 5)
    t.eq(first(c), "Boars", "the quest arrow's own pick again")
end

tests["trip route: a stop whose objective is done drops out by itself"] = function(t)
    local c = boot()
    c.slashes[ns.id.slash]("route")
    c.slashes[ns.id.slash]("route skip")
    c.advance(1, 5)
    t.eq(first(c), "Boars")
    c.setQuestLog({ { id = 401, title = "Boars", objectives = { { text = "Boars slain: 4/4", done = true } } },
                    LOG[2], LOG[3] })
    c.advance(5, 60)
    t.eq(first(c), "Herbs", "the done objective is no longer a stop")
end

tests["trip route: without Questie, a spot learned where the count went up is used"] = function(t)
    local log = { { id = 501, title = "Rats", objectives = { { text = "Rats slain: 0/5" } } } }
    local c, addon = boot({ questie = false, log = log, x = 0.3, y = 0.7 })
    c.setQuestLog({ { id = 501, title = "Rats", objectives = { { text = "Rats slain: 1/5" } } } })
    c.advance(3, 20)
    local book = addon.store:get("account", ns.Nav.QuestSpots.PATH)
    local spot = type(book) == "table" and book[501] and book[501][1] and book[501][1][1]
    t.eq(spot and { spot.map, spot.x, spot.y }, { MAP, 0.3, 0.7 }, "learned where the player stood")
    c.setPosition(MAP, 0.5, 0.5)
    c.advance(1, 5)
    c.slashes[ns.id.slash]("route")
    c.advance(1, 5)
    local line = said(c, "1. Rats")
    t.ok(line ~= nil and line:find("283 yd", 1, true) ~= nil, tostring(line))
    t.eq(first(c), "Rats")
end

tests["trip route: the setting rows are there"] = function(t)
    local _, addon = boot()
    local route = addon.settings:row(ns.Nav.TripRoute.SETTING)
    local learn = addon.settings:row(ns.Nav.QuestSpots.SETTING)
    t.eq(route and route.group, "travel.route")
    t.eq(learn and learn.group, "travel.route")
    t.eq(route and route.default, true)
    t.eq(learn and learn.default, true)
end

-- Lead section 372: Live checks a turn-in stop on the route again; one no
-- longer ready leaves the route as a held line and comes back when ready.
tests["trip route: a turn-in no longer ready is held with its reason and comes back"] = function(t)
    local c = boot()
    c.slashes[ns.id.slash]("route")
    c.advance(1, 5)
    t.eq(first(c), "Bandages")
    c.setQuestLog({ LOG[1], LOG[2], { id = 403, title = "Bandages", objectives = { { text = "Linen: 3/4" } } } })
    c.advance(5, 60)
    t.eq(first(c), "Boars", "the held turn-in is not walked")
    c.slashes[ns.id.slash]("route")
    c.advance(1, 5)
    local T = ns.Nav.TripRoute
    local held = said(c, T.HELD_LINE:format(T.HELD_NOT_COMPLETE))
    t.ok(held ~= nil and held:find("Bandages", 1, true) ~= nil, tostring(held))
    c.setQuestLog(LOG)
    c.advance(5, 60)
    t.eq(first(c), "Bandages", "ready again: back on the route")
end

-- S40: the dungeon run from the Dungeon Quests window.
local DM = 1581

local function dungeonQuestie()
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
    }
    local npcs = { [501] = { name = "Gryan", friendlyToFaction = "A", spawns = { [40] = { { 30, 40 } } } } }
    local db = { QuestPointers = { [101] = true } }
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    function db.QueryQuestSingle(id, field)
        local q = quests[id]
        if not q then return nil end
        if field == "questLevel" then return q.level end
        return q[field]
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    function zones:GetDungeons()
        return { [DM] = { "The Deadmines", {}, nil, { { 40, 42.5, 71.8 } } } }
    end
    return db, zones
end

local function bootDungeon()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    c.setQuestDone(101, false)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = dungeonQuestie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({})
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    c.slashes[ns.id.slash]("dungeons")
    c.advance(2, 20)
    return c, addon
end

tests["dungeon run: R.Run gives the givers to pick up from, then the entrance"] = function(t)
    local c = bootDungeon()
    local R = ns.DungeonRead
    local st = R.Start(c)
    while st.state == "building" do R.Step(st, c, R.SLICE) end
    local run, why = R.Run(st, c, DM)
    t.ok(run ~= nil, why and why[1])
    local steps = run and run.steps or {}
    t.eq(#steps, 2)
    t.eq(steps[1] and steps[1].kind, "giver")
    t.ok(steps[1] and steps[1].label:find("Red Silk", 1, true) ~= nil, steps[1] and steps[1].label)
    t.eq(steps[1] and steps[1].detail, "Gryan")
    t.eq(steps[1] and steps[1].place, { map = MAP, x = 0.3, y = 0.4 })
    t.eq(steps[2] and steps[2].kind, "entrance")
    t.eq(steps[2] and steps[2].place, { map = MAP, x = 0.425, y = 0.718 })
    local none, noWhy = R.Run(st, c, 99999)
    t.eq(none, nil)
    t.ok(type(noWhy) == "table" and type(noWhy[1]) == "string", "why lines")
end

tests["dungeon run: Plan the run hands the run to the arrow, which walks it"] = function(t)
    local c = bootDungeon()
    t.eq(c.kitSelect("dungeons", "dungeons", 1), true)
    t.eq(c.kitClick("dungeons", "planRun"), true, "the button is there and live")
    c.advance(1, 5)
    local line = first(c)
    t.ok(line ~= nil and line:find("Red Silk", 1, true) ~= nil, tostring(line))
    c.setPosition(MAP, 0.3, 0.4)
    c.advance(2, 20)
    t.eq(first(c), "The Deadmines", "at the giver: on to the entrance")
end

-- S43 (lead dispatch section 391 item 4): the route step says how many are still needed.
local function paws(text, done)
    return { { id = 401, title = "Paws", objectives = { { text = text, done = done } } } }
end

local function lineWith(c, text)
    local a = c.arrows[1]
    for _, l in ipairs(a and a.lines or {}) do
        if tostring(l):find(text, 1, true) then return l end
    end
    return nil
end

tests["trip route: the step says how many are still needed, live from the quest log"] = function(t)
    local c = boot({ log = paws("Gnoll Paw: 4/8") })
    c.slashes[ns.id.slash]("route")
    c.advance(1, 5)
    t.ok(said(c, "1. Paws - You still need 4 of Gnoll Paw.") ~= nil, "the route list")
    t.eq(first(c), "Paws")
    t.eq(lineWith(c, "You still need"), "You still need 4 of Gnoll Paw.", "under the arrow")
    c.setQuestLog(paws("Gnoll Paw: 7/8"))
    c.advance(3, 30)
    t.eq(lineWith(c, "You still need"), "You still need 1 Gnoll Paw.", "one left: singular, read again")
    c.setQuestLog(paws("Gnoll Paw: 8/8", true))
    c.advance(3, 30)
    t.eq(lineWith(c, "You still need"), nil, "done: no need line")
end

tests["trip route: an unreadable count says no number at all"] = function(t)
    local c = boot({ log = paws(nil) })
    c.slashes[ns.id.slash]("route")
    c.advance(1, 5)
    t.eq(first(c), "Paws")
    t.eq(lineWith(c, "need"), nil, "no need line when the count cannot be read")
    for _, line in ipairs(c.printed or {}) do
        t.ok(not tostring(line):find("still need", 1, true), tostring(line))
    end
end

-- FLOW-PARITY A2-11: town stops. Full bags put a sell stop at the vendor
-- this character has seen; a seen inn near most of the quests puts a
-- set-hearthstone stop. The arrow walks to them; the player sells and sets
-- the home. Nothing is sold or set for them. Made-up places.
local TOWN = { learned = { places = { services = {
    v = { name = "Bread Seller", map = MAP, x = 0.52, y = 0.5, kinds = { vendor = true } },
    i = { name = "Inn Keeper", map = MAP, x = 0.4, y = 0.5, kinds = { innkeeper = true } },
} } } }

tests["trip route: full bags and a seen inn add sell and hearthstone stops the player walks to"] = function(t)
    local c = boot({ char = TOWN, bags = { { bag = 0, free = 0, total = 16 } } })
    c.slashes[ns.id.slash]("route")
    c.advance(1, 5)
    t.ok(said(c, "Bags full: sell at Bread Seller") ~= nil, "the sell stop is in the route")
    t.ok(said(c, "Set hearthstone: Inn Keeper") ~= nil, "the hearthstone stop is in the route")
    t.eq(first(c), "Bags full: sell at Bread Seller", "the nearest stop: the vendor")
    -- Twin's plan note 1 (lead section 552): the stop stays until the bags have
    -- room (Tests/E2E/TripRouteTownDone.lua); selling is the player's.
    c.setPosition(MAP, 0.52, 0.5); c.advance(2, 5)
    t.eq(first(c), "Bags full: sell at Bread Seller", "at the vendor with full bags the stop stays")
    c.setBags({ { bag = 0, free = 10, total = 16 } }); c.advance(2, 5)
    t.ok(first(c) ~= "Bags full: sell at Bread Seller", "sold: the stop is done")
end

tests["trip route: room in the bags, or town stops off: no sell stop"] = function(t)
    local c = boot({ char = TOWN, bags = { { bag = 0, free = 10, total = 16 } } })
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    t.eq(said(c, "sell at"), nil, "bags not full: no sell stop")
    local addon
    c, addon = boot({ char = TOWN, bags = { { bag = 0, free = 0, total = 16 } } })
    addon.settings:set("quest.routeTown", false)
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    t.eq(said(c, "sell at"), nil, "setting off: no sell stop")
    t.eq(said(c, "Set hearthstone"), nil, "setting off: no hearthstone stop")
end

tests["trip route: town stops are pure and guess no place"] = function(t)
    local T = ns.Nav.TripRoute
    local v = { name = "Bread Seller", map = MAP, x = 0.5, y = 0.5 }
    t.eq(T.FreeSlots({ { free = 2 }, { free = 5, family = 8 }, { free = 1, family = 0 } }), 3, "special bags not counted")
    t.eq(T.FreeSlots(nil), nil)
    local full = T.Town({ map = MAP, free = 1, vendor = v })
    t.eq(full[1].label, "Bags full: sell at Bread Seller"); t.eq(full[1].must, true)
    local near = T.Town({ map = MAP, free = 3, vendor = v })
    t.eq(near[1].label, "Sell at Bread Seller (bags nearly full)"); t.eq(near[1].must, nil, "nearly full: only when on the way")
    t.eq(#T.Town({ map = MAP, free = 4, vendor = v }), 0)
    t.eq(#T.Town({ map = MAP, free = nil, vendor = v }), 0, "bags not read: no stop")
    t.eq(#T.Town({ map = MAP + 1, free = 0, vendor = v }), 0, "vendor on another map: no stop")
    t.eq(T.Town({ map = MAP, free = 0, vendor = { map = MAP, x = 0.5, y = 0.5 } })[1].label, "Bags full: sell at a vendor")
    t.eq(T.Town({ map = MAP, inn = { map = MAP, x = 0.4, y = 0.5, name = "50%s" } })[1].label, "Set hearthstone at this inn")
end

-- FLOW-PARITY A2-08: at level 40 without riding, the riding trainer is a
-- route stop when one was seen on this map. Not seen, its place stays
-- unknown: no stop, a line under the route says so. Nothing is trained.
local NO_RIDING = { Defense = { rank = 200, max = 200 } }

tests["trip route: a riding trainer not seen yet is said under the route, with no place made up"] = function(t)
    local c = boot({ level = 40, skills = NO_RIDING })
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    t.ok(said(c, "Riding trainer - place not seen yet: ask a city guard for the riding trainer") ~= nil,
        "the unknown place is said")
    t.eq(said(c, ". Riding trainer"), nil, "no numbered stop for it")
end

tests["trip route: a riding trainer seen on this map is a stop of the route"] = function(t)
    local c = boot({ level = 40, skills = NO_RIDING, x = 0.45 })
    c.setTrainer({ npc = "Test Rider", services = {
        { name = "Horse Riding", rank = "Apprentice", state = "available", cost = 200000, level = 40 } } })
    c.fire("TRAINER_SHOW"); c.setTrainer(nil); c.fire("TRAINER_CLOSED")
    c.setPosition(MAP, 0.5, 0.5); c.advance(2, 5)
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    t.ok(said(c, "Riding trainer: Test Rider - " .. ns.Nav.TripRoute.RIDING_DETAIL) ~= nil, "the trainer is a stop")
    local T = ns.Nav.TripRoute
    local _, aside = T.Town({ map = MAP, riding = { label = "Riding trainer", name = "Far Rider" } })
    t.eq(aside[1].why, "not on this map: Far Rider")
end

-- Twin, lead section 545: the town stops row gates the town stops (sell,
-- repair, riding trainer, set hearthstone); its label and help name them
-- all. Red on 3e9e8b77: the label names two. A2-07 (lead section 1000): the
-- weapon master is a town stop too, so the row names five. A2-09 (lead
-- section 1003): and the profession trainer, six.
tests["trip route: the town stops row names every stop it switches"] = function(t)
    local _, addon = boot()
    local row = addon.settings:row(ns.Nav.TripRoute.TOWN_SETTING)
    t.ok(row ~= nil, "a settings row")
    if not row then return end
    t.eq(row.label, "Add town stops: selling, repair, riding and profession trainers, weapon master, hearthstone")
    local help = tostring(row.help)
    for _, word in ipairs({ "bags fill", "repair vendor", "riding trainer", "weapon master", "hearthstone",
                            "trainer of a profession", "nothing is done for you" }) do
        t.ok(help:find(word, 1, true) ~= nil, "the help says: " .. word)
    end
    local has = {}
    for _, syn in ipairs(type(row.synonyms) == "table" and row.synonyms or {}) do has[syn] = true end
    t.eq(has.selling, true, "found by selling")
    t.eq(has.sell, nil, "sell belongs to the bags topic alone")
    t.eq(has.repair, nil, "repair is already a bags topic word")
end

-- Lead section 655 (Lazy's 06:35 review, section 243): the route words
-- mode, steps and sort through the whole add-on (T.Declare's word), with a
-- made-up QuestXP module standing in for the player's Questie.
local function xpModule(values)
    local mod = {}
    function mod.GetQuestLogRewardXP(self, id)
        if self ~= mod then error("called without self") end
        return values[id]
    end
    return mod
end

tests["trip route words: mode quests leaves out pick-ups and town stops, and is kept"] = function(t)
    local c, addon = boot({ char = TOWN, bags = { { bag = 0, free = 0, total = 16 } } })
    c.slashes[ns.id.slash]("route mode quests")
    c.advance(1, 5)
    t.ok(said(c, ns.Nav.TripRoute.MODE_SAID.quests) ~= nil, "the mode is said")
    t.eq(addon.store:get("account", ns.Nav.TripRoute.MODE_PATH), "My quests only", "and kept, in the words Settings shows")
    t.eq(said(c, "sell at"), nil, "no town stop on quests only")
    c.slashes[ns.id.slash]("route mode optimal")
    c.advance(1, 5)
    t.eq(addon.store:get("account", ns.Nav.TripRoute.MODE_PATH), "Today's route")
    t.ok(said(c, "Bags full: sell at Bread Seller") ~= nil, "optimal: the sell stop again")
end

tests["trip route words: a mode or sort that is not one says the choice and keeps nothing"] = function(t)
    local c, addon = boot()
    c.slashes[ns.id.slash]("route mode fly")
    t.ok(said(c, ns.Nav.TripRoute.MODE_HOW) ~= nil, "how to pick a mode")
    t.eq(addon.store:get("account", ns.Nav.TripRoute.MODE_PATH), nil, "nothing kept")
    c.slashes[ns.id.slash]("route sort gold")
    t.ok(said(c, ns.Nav.TripRoute.SORT_HOW) ~= nil, "how to pick a sort")
    t.eq(addon.store:get("account", ns.Nav.TripRoute.SORT_PATH), nil, "nothing kept")
end

tests["trip route words: steps cuts the list and says how many more; all clears it"] = function(t)
    local c, addon = boot()
    c.slashes[ns.id.slash]("route")
    c.slashes[ns.id.slash]("route steps 1")
    t.eq(addon.store:get("account", ns.Nav.TripRoute.SHOWN_PATH), "1")
    t.ok(said(c, "more stops.") ~= nil, "the rest are counted")
    c.printed = {}
    c.slashes[ns.id.slash]("route steps all")
    t.eq(addon.store:get("account", ns.Nav.TripRoute.SHOWN_PATH), nil, "all: nothing kept")
    t.eq(said(c, "more stops."), nil, "every stop listed")
end

-- A2-15 + A2-16 (lead sections 969, 981): the XP order is the planner's,
-- weighing each quest's XP against the walk (an XP weight of at most 3, our
-- rule). A quest worth far more no longer goes first however far it is;
-- with about the same walk, the one worth more does. Here, from x 0.4:
-- Herbs (900 XP) 200 yd west, Boars (100 XP) 200 yd east, Bandages (100 XP)
-- 150 yd east: Herbs first, though Bandages is nearest.
tests["trip route words: sort xp puts the quest worth more first when the walk is about the same"] = function(t)
    local c, addon = boot({ x = 0.4 })
    c.setQuestieModule("QuestXP", xpModule({ [401] = 100, [402] = 900, [403] = 100 }))
    c.slashes[ns.id.slash]("route sort xp")
    c.advance(1, 5)
    t.eq(addon.store:get("account", ns.Nav.TripRoute.SORT_PATH), "Most XP first")
    t.eq(first(c), "Herbs", "900 XP first, though Bandages is nearer")
    c.slashes[ns.id.slash]("route sort distance")
    c.advance(1, 5)
    t.ok(first(c) ~= "Herbs", "shortest first again: " .. tostring(first(c)))
end

tests["trip route words: sort xp with no XP from Questie says so and stays shortest first"] = function(t)
    local c = boot()
    c.slashes[ns.id.slash]("route sort xp")
    c.advance(1, 5)
    t.ok(said(c, ns.Nav.TripRoute.SORT_NO_XP) ~= nil, "no QuestXP module: said")
    t.ok(first(c) ~= "Herbs", "the order is the shortest walk: " .. tostring(first(c)))
end

-- A2-16: the route list says each quest stop's XP, from the game's reward
-- read where the client has it (client.questRewardXp, a CLIENT NEED; set
-- on the fake here), else from Questie; nothing when neither knows.
tests["trip route words: the route list says each quest's XP, the game's first"] = function(t)
    local c = boot()
    c.questRewardXp = function(id) return ({ [401] = 450 })[id] end
    c.setQuestieModule("QuestXP", xpModule({ [401] = 999, [402] = 900 }))
    c.slashes[ns.id.slash]("route")
    local boars, herbs, bandages
    for _, line in ipairs(c.printed) do
        local l = tostring(line)
        if l:find("Boars", 1, true) then boars = l end
        if l:find("Herbs", 1, true) then herbs = l end
        if l:find("Bandages", 1, true) then bandages = l end
    end
    t.ok(boars ~= nil and boars:find("450 XP", 1, true) ~= nil, "the game's answer: " .. tostring(boars))
    t.ok(herbs ~= nil and herbs:find("900 XP", 1, true) ~= nil, "Questie's: " .. tostring(herbs))
    t.ok(bandages ~= nil and bandages:find("XP", 1, true) == nil, "neither knows: no XP said: " .. tostring(bandages))
end

-- FLOW-PARITY A2-07 (lead section 1000; Flow Modules/Gear/WeaponSkills.lua
-- navGoal "weaponskill", route kind "training", Goals.lua:957-960): the
-- weapon master the weapon master step points at (Nav/WeaponMasterStep.lua:
-- a weapon you were shown and have not trained) is a town stop of the
-- planned route when its place is on this map. Elsewhere or not known, a
-- line under the route says so and no place is made up. It trains nothing
-- and carries no price (none is read). Fails before: TripRoute had no
-- weapon master stop.
local SWORD = "item:3001"

local function swordShown(c)
    c.setClass("WARRIOR")
    c.setWeaponSkills({ "Axes", "Defense" })
    c.setItem(SWORD, { kind = "INVTYPE_WEAPON", stats = { ITEM_MOD_STRENGTH_SHORT = 5 }, classID = 2,
                       subclassID = 7, minLevel = 1, unmet = { "Swords" } })
    c.setWorn(16, false); c.setWorn(17, false)
    c.setDualWield(false)
end

local MASTER = { learned = { places = { npcs = {
    ["Test Blade"] = { map = MAP, x = 0.52, y = 0.5, roles = { weaponMaster = true } } } } } }

tests["trip route A2-07: a weapon master seen on this map is a stop of the route"] = function(t)
    local T = ns.Nav.TripRoute
    t.eq(type(T.WEAPON_DETAIL), "string", "the stop's words")
    if type(T.WEAPON_DETAIL) ~= "string" then return end
    local c = boot({ account = MASTER, before = swordShown })
    c.showItemTooltip(SWORD)
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    t.ok(said(c, "Weapon master: Test Blade - " .. T.WEAPON_DETAIL:format("Swords")) ~= nil, "the master is a stop")
end

tests["trip route A2-07: a weapon master not known is said under the route, with no place made up"] = function(t)
    local T = ns.Nav.TripRoute
    if type(T.WEAPON_UNSEEN) ~= "string" then return t.ok(false, "no T.WEAPON_UNSEEN") end
    local c = boot({ before = swordShown })
    c.showItemTooltip(SWORD)
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    t.ok(said(c, "Weapon master - " .. T.WEAPON_UNSEEN) ~= nil, "the unknown place is said")
    t.eq(said(c, ". Weapon master"), nil, "no numbered stop for it")
end

tests["trip route A2-07: no weapon shown, no weapon master"] = function(t)
    local c = boot({ account = MASTER, before = swordShown })
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    t.eq(said(c, "Weapon master"), nil)
end

tests["trip route A2-07: the town stop by hand: here, elsewhere, not known; done when no longer due"] = function(t)
    local T = ns.Nav.TripRoute
    if type(T.WEAPON_DETAIL) ~= "string" then return t.ok(false, "no T.WEAPON_DETAIL") end
    local here = T.Town({ map = MAP, weaponMaster = { label = "Weapon master: Test Blade", name = "Test Blade",
        skill = "Swords", place = { map = MAP, x = 0.5, y = 0.4 } } })
    t.eq(here[1], { kind = "weaponMaster", label = "Weapon master: Test Blade",
        detail = T.WEAPON_DETAIL:format("Swords"), must = true, place = { map = MAP, x = 0.5, y = 0.4 } })
    local none, aside = T.Town({ map = MAP, weaponMaster = { label = "Weapon master", name = "Far Blade",
        skill = "Swords", place = { map = MAP + 1, x = 0.5, y = 0.4 } } })
    t.eq(#none, 0, "another map: no stop")
    t.eq(aside[1], { label = "Weapon master", why = T.WEAPON_OTHER:format("Far Blade") })
    local _, unseen = T.Town({ map = MAP, weaponMaster = { label = "Weapon master", skill = "Swords" } })
    t.eq(unseen[1], { label = "Weapon master", why = T.WEAPON_UNSEEN })
    local noSkill = T.Town({ map = MAP, weaponMaster = { label = "Weapon master", place = { map = MAP, x = 0.5, y = 0.4 } } })
    t.eq(noSkill[1].detail, T.WEAPON_DETAIL_PLAIN, "no skill named: the plain words")
    t.eq(T.TOWN_KINDS.weaponMaster, true)
    t.eq(T.TownDone({ kind = "weaponMaster" }, { weaponMaster = true }), false, "still due")
    t.eq(T.TownDone({ kind = "weaponMaster" }, { weaponMaster = false }), true, "trained, or no weapon wants it")
    t.eq(T.TownDone({ kind = "weaponMaster" }, {}), nil, "not known")
end

-- Plexy's CHANGES-1 (lead section 1003): a weapon master the player has not
-- visited (from Questie or Flow's list: WeaponMasterStep.Elsewhere sets
-- unvisited and its own caution as detail) is a stop that says that
-- caution, never "Learn <skill> from them"; the stop carries unvisited.
-- Fails before: T.Town always said "Learn <skill> from them".
tests["trip route A2-07: a weapon master not visited says the step's own caution"] = function(t)
    local T = ns.Nav.TripRoute
    local WM = ns.Nav.WeaponMasterStep
    if type(T.WEAPON_DETAIL) ~= "string" then return t.ok(false, "no T.WEAPON_DETAIL") end
    local caution = "You have not visited them: which weapons they teach is not known yet."
    if type(WM) == "table" and type(WM.NOT_KNOWN) == "string" then caution = WM.NOT_KNOWN end
    local stops = T.Town({ map = MAP, weaponMaster = { label = "Weapon master: Far Blade", name = "Far Blade",
        skill = "Swords", unvisited = true, detail = caution, place = { map = MAP, x = 0.5, y = 0.4 } } })
    t.eq(stops[1], { kind = "weaponMaster", label = "Weapon master: Far Blade", detail = caution, must = true,
        unvisited = true, place = { map = MAP, x = 0.5, y = 0.4 } })
    local bare = T.Town({ map = MAP, weaponMaster = { label = "Weapon master", skill = "Swords", unvisited = true,
        place = { map = MAP, x = 0.5, y = 0.4 } } })
    t.eq(type(T.WEAPON_UNVISITED), "string", "the stop's own words when the step has none")
    t.eq(bare[1].detail, T.WEAPON_UNVISITED)
    t.ok(not tostring(bare[1].detail):find("Learn", 1, true), "no promise of what they teach")
    local seen = T.Town({ map = MAP, weaponMaster = { label = "Weapon master", skill = "Swords",
        place = { map = MAP, x = 0.5, y = 0.4 } } })
    t.eq(seen[1].detail, T.WEAPON_DETAIL:format("Swords"), "seen: what they teach")
    t.eq(seen[1].unvisited, nil)
end

-- FLOW-PARITY A2-09 (lead section 1003; Flow Goals.lua:684 navGoal
-- "errands", route kind "professions"): the trainer of a profession at its
-- cap (or whose next rank the trainer showed is ready) is a town stop of
-- the planned route when it is on this map: Z-Flow's own trainer step
-- (Nav/ProfStep.lua N.ProfStepFrom: a trainer seen for that profession, of
-- your faction). On another map: a line under the route. Trainer steps
-- only: gathering, crafting and recipe steps stay on the profession arrow;
-- a profession you do not have is not added. No price: none is read.
-- Fails before: TripRoute had no profession trainer stop.
local MINER = { learned = { places = { npcs = {
    ["Test Miner"] = { trains = { Mining = true }, factions = { Alliance = true }, map = MAP, x = 0.52, y = 0.5 } } } } }
local CAPPED = { learned = { facts = { profSkill = { Mining = { skill = 75, max = 75 } } } } }

tests["trip route A2-09: the trainer of a profession at its cap, seen on this map, is a stop"] = function(t)
    local T = ns.Nav.TripRoute
    if type(T.PROF_DETAIL) ~= "string" then return t.ok(false, "no T.PROF_DETAIL") end
    local c = boot({ account = MINER, char = CAPPED })
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    t.ok(said(c, "Mining trainer - " .. T.PROF_DETAIL:format("Mining")) ~= nil, "the trainer is a stop")
end

tests["trip route A2-09: not at the cap, no profession trainer stop"] = function(t)
    local c = boot({ account = MINER, char = { learned = { facts = { profSkill = { Mining = { skill = 40, max = 75 } } } } } })
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    t.eq(said(c, "Mining trainer"), nil)
end

tests["trip route A2-09: the profession trainer by hand: here, elsewhere; done when no longer due"] = function(t)
    local T = ns.Nav.TripRoute
    if type(T.PROF_DETAIL) ~= "string" then return t.ok(false, "no T.PROF_DETAIL") end
    local here = T.Town({ map = MAP, profTrainer = { label = "Mining trainer", prof = "Mining",
        place = { map = MAP, x = 0.5, y = 0.4 } } })
    t.eq(here[1], { kind = "profTrainer", label = "Mining trainer", detail = T.PROF_DETAIL:format("Mining"),
        must = true, place = { map = MAP, x = 0.5, y = 0.4 } })
    local none, aside = T.Town({ map = MAP, profTrainer = { label = "Mining trainer", prof = "Mining",
        still = true, elsewhere = { map = MAP + 1, x = 0.5, y = 0.4 } } })
    t.eq(#none, 0, "another map: no stop")
    t.eq(aside[1], { label = "Mining trainer", why = T.PROF_OTHER })
    local plain = T.Town({ map = MAP, profTrainer = { place = { map = MAP, x = 0.5, y = 0.4 } } })
    t.eq(plain[1].label, "Profession trainer")
    t.eq(plain[1].detail, T.PROF_DETAIL_PLAIN)
    t.eq(T.TOWN_KINDS.profTrainer, true)
    t.eq(T.TownDone({ kind = "profTrainer" }, { profTrainer = true }), false, "still due")
    t.eq(T.TownDone({ kind = "profTrainer" }, { profTrainer = false }), true, "trained")
    t.eq(T.TownDone({ kind = "profTrainer" }, {}), nil, "not known")
end

-- Twin's CHANGES (lead section 1007): the profession trainer saved on
-- another map is said once as being elsewhere: "Mining trainer - on
-- another map", not with the step's own " - other map" mark as well.
-- Fails before: the line read "Mining trainer -- other map - on another map".
tests["trip route A2-09: a profession trainer on another map is said once, plainly"] = function(t)
    local T = ns.Nav.TripRoute
    if type(T.PROF_OTHER) ~= "string" then return t.ok(false, "no T.PROF_OTHER") end
    local far = { learned = { places = { npcs = {
        ["Test Miner"] = { trains = { Mining = true }, factions = { Alliance = true }, map = MAP + 1, x = 0.5, y = 0.5 } } } } }
    local c = boot({ account = far, char = CAPPED })
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    t.ok(said(c, "Mining trainer - " .. T.PROF_OTHER) ~= nil, "said once, plainly")
    t.eq(said(c, "other map - "), nil, "not the step's own mark as well")
    t.eq(said(c, ". Mining trainer"), nil, "no numbered stop for it")
end

-- Rank price (lead section 1011): the profession trainer stop says the
-- price read at the trainer, and carries it (goal.cost), only when one was
-- read for this cap. Fails before: no price on the stop.
tests["trip route rank price: the profession trainer stop says the price read for this cap"] = function(t)
    local T = ns.Nav.TripRoute
    if type(T.PROF_DETAIL_COST) ~= "string" then return t.ok(false, "no T.PROF_DETAIL_COST") end
    local char = { learned = { facts = { profSkill = { Mining = { skill = 75, max = 75 } },
        tierSeen = { Mining = { cap = 75, skill = 50, cost = 500 } } } } }
    local c = boot({ account = MINER, char = char })
    c.slashes[ns.id.slash]("route"); c.advance(1, 5)
    local price = ns.Prices.Coin(500)
    t.ok(said(c, "Mining trainer - " .. T.PROF_DETAIL_COST:format("Mining", price)) ~= nil, "the price is said")
    local stops = T.Town({ map = MAP, profTrainer = { prof = "Mining", cost = 500, place = { map = MAP, x = 0.5, y = 0.4 } } })
    t.eq(stops[1].cost, 500, "and carried")
    local plain = T.Town({ map = MAP, profTrainer = { prof = "Mining", place = { map = MAP, x = 0.5, y = 0.4 } } })
    t.eq(plain[1].cost, nil, "none read: none carried")
    t.eq(plain[1].detail, T.PROF_DETAIL:format("Mining"))
end

-- Lazy's nits (lead section 1015): the price read is exact, so the line
-- says it without "about"; a price of 0 is not said; with no profession
-- named the price is still said. Fails before: "about", "0c", and the
-- price dropped with no profession.
tests["trip route rank price: exact, never 0, and said with no profession named"] = function(t)
    local T = ns.Nav.TripRoute
    if type(T.PROF_DETAIL_PLAIN_COST) ~= "string" then return t.ok(false, "no T.PROF_DETAIL_PLAIN_COST") end
    local here = { map = MAP, x = 0.5, y = 0.4 }
    local price = ns.Prices.Coin(500)
    local named = T.Town({ map = MAP, profTrainer = { prof = "Mining", cost = 500, place = here } })
    t.eq(named[1].detail, T.PROF_DETAIL_COST:format("Mining", price))
    t.ok(not named[1].detail:find("about", 1, true), "exact: no about")
    local free = T.Town({ map = MAP, profTrainer = { prof = "Mining", cost = 0, place = here } })
    t.eq(free[1].detail, T.PROF_DETAIL:format("Mining"), "0: no price said")
    t.ok(not free[1].detail:find("0c", 1, true))
    local plain = T.Town({ map = MAP, profTrainer = { cost = 500, place = here } })
    t.eq(plain[1].detail, T.PROF_DETAIL_PLAIN_COST:format(price), "no profession named: the price still said")
end

return tests
