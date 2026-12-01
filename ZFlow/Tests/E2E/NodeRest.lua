local _, ns = ...

-- End to end (lead section 481, parity row A1-21): of the nodes you
-- gathered, one you just looted rests and one you stood at with nothing on
-- it is skipped; Next() goes on to the next nearest. On the whole add-on
-- with a fake client; made-up nodes. Not tested in game.
-- Fails before: there is no nodeRest module, so nothing rests.

local tests = {}

local MAP = 1411
local NODES = {
    { x = 0.5, y = 0.5, id = 1618, name = "Peacebloom", prof = "Herbalism", n = 1, at = 1 },
    { x = 0.6, y = 0.5, id = 1617, name = "Silverleaf", prof = "Herbalism", n = 1, at = 1 },
}

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { learned = { nodes = { [MAP] = NODES } } })
    c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setLevel(20)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 500)
    c.setProfessions({ "Herbalism" })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1, 2)
    return c, addon
end

local function nextName(addon)
    local mod = addon.use("nodeRest")
    local r = mod and mod.Next()
    return r and r.node and r.node.name or nil
end

tests["node rest e2e: the nearest node first, a looted one rests"] = function(t)
    local c, addon = boot()
    t.eq(nextName(addon), "Peacebloom")
    c.fire("LOOT_OPENED")
    t.eq(nextName(addon), "Silverleaf", "the looted node rests")
    c.advance(ns.Nav.NodeRest.REST + 1, 10)
    t.eq(nextName(addon), "Peacebloom", "grown back")
end

tests["node rest e2e: standing at an empty node skips it"] = function(t)
    local c, addon = boot()
    c.advance(2, 2)
    t.eq(nextName(addon), "Peacebloom", "not long enough yet")
    c.advance(4, 4)
    t.eq(nextName(addon), "Silverleaf", "nothing there: on to the next")
end

-- Zen's review of 9f6d556e (lead section 606), as Flow's watchSpot (Modules/Nav/Nav.lua:4549-4565): no
-- watching in combat. Standing by a node in a fight says nothing about it.
-- Fails before: five seconds by the node in combat rests it.
tests["node rest e2e: standing at a node in combat does not rest it"] = function(t)
    local c, addon = boot()
    c.setCombat(true)
    c.advance(5, 5)
    t.eq(nextName(addon), "Peacebloom", "in combat: not watched, so not resting")
    c.setCombat(false)
    c.advance(2, 2)
    t.eq(nextName(addon), "Peacebloom", "combat over: the watch starts again from nothing")
    c.advance(4, 4)
    t.eq(nextName(addon), "Silverleaf", "then four seconds out of combat skip it, as before")
end

tests["node rest e2e: a node far away is never rested by standing"] = function(t)
    local c, addon = boot()
    c.setPosition(MAP, 0.3, 0.5)
    c.advance(10, 10)
    t.eq(nextName(addon), "Peacebloom")
end

tests["node rest e2e: the pure reads"] = function(t)
    local NR = ns.Nav.NodeRest
    t.eq(NR.Empty(14, 0, 4), true)
    t.eq(NR.Empty(16, 0, 10), false)
    t.eq(NR.Resting({ a = 100 }, "a", 100 + NR.REST), false)
    t.eq(NR.Resting({ a = 100 }, "a", 101), true)
end

-- Parity row A1-21 (a), any spot (Flow Modules/Nav/Nav.lua:4451-4565 at
-- b657e6e5): a spot is keyed by its map and its place rounded to a
-- hundredth (as Nav/ServiceSeen.lua keys mailboxes), no id needed, so the
-- same place from two sources is one key.
-- Fails before: the key is "x:y:id-or-name", with no map and no rounding.
tests["node rest e2e: a spot with no id has a key of map and place"] = function(t)
    local NR = ns.Nav.NodeRest
    t.eq(NR.Key({ map = 1411, x = 0.5049, y = 0.5 }), "1411:50:50")
    t.eq(NR.Key({ x = 0.5, y = 0.5 }, 1411), "1411:50:50", "a kept node takes the map it is kept on")
    t.eq(NR.Key({ map = 1411, x = 0.5 }), nil, "no place: no key")
end

tests["node rest e2e: the same place from two sources is one key"] = function(t)
    local NR = ns.Nav.NodeRest
    local kept = { x = 0.5, y = 0.5, id = 1618, name = "Peacebloom" }
    local questie = { map = 1411, x = 0.5001, y = 0.4999 }
    t.eq(NR.Key(kept, 1411), NR.Key(questie))
    local rests = { [NR.Key(questie)] = 100 }
    t.eq(NR.Resting(rests, NR.Key(kept, 1411), 101), true, "resting by the spot's key")
    t.eq(NR.Resting(rests, NR.Key({ map = 1411, x = 0.6, y = 0.5 }), 101), false)
end

local SPOTS = { { map = MAP, x = 0.505, y = 0.5 }, { map = MAP, x = 0.6, y = 0.5 } }
local HERB = { kind = "gather_skill", gather = "Herbalism", text = "Pick any herb you find" }

local function bootBare()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setLevel(20)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 500)
    c.setProfessions({ "Herbalism" })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1, 2)
    return c, addon
end

-- The step's place from Questie's spawn spots (Nav/ProfStep.lua PP.From).
local function questieX(c, addon)
    local PP = addon.Nav.ProfPlace
    local reader = { ids = function() return { 1617 } end, spots = function() return SPOTS end }
    local to = PP.Of(HERB, "Herbalism", PP.From(c, addon.store, addon.use, "node", { questie = reader }))
    return to and to.x or nil
end

tests["node rest e2e: a Questie spot looted rests, the step goes on"] = function(t)
    local c, addon = bootBare()
    t.eq(questieX(c, addon), 0.505)
    c.fire("LOOT_OPENED")
    t.eq(questieX(c, addon), 0.6, "the looted spot rests")
    c.advance(ns.Nav.NodeRest.REST + 1, 10)
    t.eq(questieX(c, addon), 0.505, "grown back")
end

tests["node rest e2e: a Questie spot stood at with nothing on it rests"] = function(t)
    local c, addon = bootBare()
    t.eq(questieX(c, addon), 0.505)
    c.advance(2, 2)
    t.eq(questieX(c, addon), 0.505, "not long enough yet")
    c.advance(4, 4)
    t.eq(questieX(c, addon), 0.6, "nothing there: on to the next")
end

tests["node rest e2e: a Questie spot in combat is not rested by standing"] = function(t)
    local c, addon = bootBare()
    t.eq(questieX(c, addon), 0.505)
    c.setCombat(true)
    c.advance(6, 6)
    t.eq(questieX(c, addon), 0.505, "in combat: not watched")
end

-- GatherMate2's nodes (Nav/ProfStep.lua N.ProfNextFrom's nodeSource).
local function gmX(c, addon)
    local source = {
        State = function() return "ready" end,
        Nodes = function()
            return {
                { map = MAP, x = 0.505, y = 0.5, kind = "Herb Gathering", node = "Peacebloom" },
                { map = MAP, x = 0.6, y = 0.5, kind = "Herb Gathering", node = "Silverleaf" },
            }
        end,
    }
    local step = addon.Nav.ProfNextFrom(c, addon.store, source, addon.use("nodeRest"))
    return step and step.place and step.place.x or nil
end

tests["node rest e2e: a GatherMate2 node looted or found empty rests"] = function(t)
    local c, addon = bootBare()
    t.eq(gmX(c, addon), 0.505)
    c.fire("LOOT_OPENED")
    t.eq(gmX(c, addon), 0.6, "the looted node rests")
    c.advance(ns.Nav.NodeRest.REST + 1, 10)
    t.eq(gmX(c, addon), 0.505, "grown back")
    c.advance(2, 2)
    c.advance(4, 4)
    t.eq(gmX(c, addon), 0.6, "stood at with nothing on it: on to the next")
end

-- Parity row A1-21 (b), Flow Nav.lua:4454-4477: on LOOT_OPENED the quest
-- step's nearest area point within 12 yd rests and the quest pick
-- (Nav/QuestSource.lua) passes a resting point over.
tests["node rest e2e: a quest area point looted rests, the pick aims at the next"] = function(t)
    local c, addon = bootBare()
    local Q = addon.Nav.QuestSource
    local rest = addon.use("nodeRest")
    local rows = { { id = 7, title = "Boars", objectives = { { text = "Boar slain: 0/4", done = false } } } }
    local places = { [7] = { objectives = { [1] = { points = SPOTS } } } }
    local here = { map = MAP, x = 0.5, y = 0.5, size = { w = 1000, h = 500 } }
    local opts = { resting = rest.Resting }
    local step = Q.Pick(rows, places, here, nil, opts)
    t.eq(step and step.place.x, 0.505)
    rest.Watch("quest", SPOTS)
    c.fire("LOOT_OPENED")
    step = Q.Pick(rows, places, here, nil, opts)
    t.eq(step and step.place.x, 0.6, "the looted point rests: on to the second")
    c.advance(ns.Nav.NodeRest.REST + 1, 10)
    step = Q.Pick(rows, places, here, nil, opts)
    t.eq(step and step.place.x, 0.505, "after the rest the first comes back")
end

return tests
