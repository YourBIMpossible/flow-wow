local _, ns = ...
-- Nav/MobHop.lua through its real entry, on the whole add-on loaded on a
-- fake client: the "mobHop" module reads a kill target's spawns from the
-- player's Questie, groups them on the player's map and orders the groups
-- nearest first. Made-up npc, map and spots. Not tested in game.
local tests = {}

local MAP, NPC, QUEST = 9001, 4242, 7301

local function boot(questie, spawns)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setPosition(MAP, 0, 0)
    c.setMapSize(MAP, 1000, 1000)
    if questie then
        c.setQuestieModule("QuestieDB", {
            QueryNPCSingle = function(id, key)
                if id == NPC and key == "spawns" then
                    return spawns or { [12] = { { 50, 50 }, { 10, 10 }, { 12, 10 } } }
                end
                return nil
            end,
            GetQuest = function(id)
                if id == QUEST then return { ObjectiveData = { { Type = "monster", Id = NPC } } } end
                return nil
            end,
        })
        c.setQuestieModule("ZoneDB", { GetUiMapIdByAreaId = function(_, area) return ({ [12] = MAP })[area] end })
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

tests["mob hop: a kill target's groups on the player's map, nearest first"] = function(t)
    local _, addon = boot(true)
    local out = addon.use("mobHop").Plan(NPC)
    t.eq(type(out), "table")
    t.eq(#out, 2)
    t.eq(out[1].n, 2)
    t.ok(math.abs(out[1].x - 0.11) < 1e-6, "the near group first")
    t.ok(math.abs(out[1].leg - 148.66) < 0.01, "yards to it")
end

tests["mob hop: no Questie gives no plan and says why"] = function(t)
    local _, addon = boot(false)
    local out, why = addon.use("mobHop").Plan(NPC)
    t.eq(out, nil)
    t.eq(why, "no questie")
end

-- A2-25 data side, through the module the arrow calls ("mobHopStep",
-- Refine): the next group and its yards, a worked group resting, and the
-- range limit (Flow AreaHop.lua H.Next :108-119, H.Resting :101-104).
-- Groups: A near (11,10), B (50,50), C (95,95) beyond
-- the range from everywhere the player stands.
tests["mob hop step: next group and yards, resting, range (via Refine)"] = function(t)
    local c, addon = boot(true, { [12] = { { 10, 10 }, { 12, 10 }, { 50, 50 }, { 99, 99 } } })
    local hop = addon.use("mobHopStep")
    local step = { quest = QUEST, objective = 1, label = "Boars", place = { map = MAP, x = 0.9, y = 0.9 } }
    c.setPosition(MAP, 0.11, 0.10)
    local inA = hop.Refine(step)
    t.ok(inA.hop ~= nil, "standing in group A: the hop is on")
    t.ok(math.abs(inA.place.x - 0.11) < 1e-6, "pointed at A")
    t.ok(type(inA.hop.next) == "table", "the next group is named")
    local nextYards
    if type(inA.hop.next) == "table" then nextYards = inA.hop.next.yards end
    t.ok(type(nextYards) == "number" and math.abs(nextYards - 558.6) < 1, "next group: B, about 559 yd from the player")
    c.setPosition(MAP, 0.30, 0.30)
    local toB = hop.Refine(step)
    t.ok(toB.hop ~= nil, "left A: the hop goes on")
    t.ok(math.abs(toB.place.x - 0.5) < 1e-6, "left A: on to B, not C (out of range)")
    t.eq(toB.hop.next, nil, "A rests and C is out of range: no next group")
    c.setPosition(MAP, 0.50, 0.50)
    hop.Refine(step)
    c.setPosition(MAP, 0.30, 0.30)
    t.eq(hop.Refine(step), step, "A and B worked, C out of range: the usual arrow")
    c.advance(ns.Nav.MobHop.REST + 1, 1)
    local back = hop.Refine(step)
    t.ok(back.hop ~= nil, "after the rest the worked groups count again")
end

return tests
