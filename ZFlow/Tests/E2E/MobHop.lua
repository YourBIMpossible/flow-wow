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

-- A2-25 part (b), lead section 1009: a collect objective hops too; the open
-- objectives of other quests give groups too, named by their own words;
-- on a taxi, dead or a ghost the arrow goes the usual way.
local ITEM, DROPPER, Q2, MOB2 = 77, 4343, 7302, 4444

local function bootMany()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setPosition(MAP, 0, 0)
    c.setMapSize(MAP, 1000, 1000)
    local spawnsOf = {
        [DROPPER] = { [12] = { { 10, 10 }, { 12, 10 } } },
        [MOB2] = { [12] = { { 40, 40 } } },
    }
    c.setQuestieModule("QuestieDB", {
        QueryNPCSingle = function(id, key)
            if key == "spawns" then return spawnsOf[id] end
            return nil
        end,
        QueryItemSingle = function(id, key)
            if id == ITEM and key == "npcDrops" then return { DROPPER } end
            return nil
        end,
        GetQuest = function(id)
            if id == QUEST then return { ObjectiveData = { { Type = "item", Id = ITEM } } } end
            if id == Q2 then return { ObjectiveData = { { Type = "monster", Id = MOB2 } } } end
            return nil
        end,
    })
    c.setQuestieModule("ZoneDB", { GetUiMapIdByAreaId = function(_, area) return ({ [12] = MAP })[area] end })
    c.setQuestLog({
        { id = QUEST, title = "Tusks", objectives = { { text = "Tusk: 1/6" } } },
        { id = Q2, title = "Wolves", objectives = { { text = "Wolf slain: 0/5" } } },
    })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local TUSKS = { quest = QUEST, objective = 1, label = "Tusks", place = { map = MAP, x = 0.9, y = 0.9 } }

tests["mob hop step: a collect objective hops between the groups of the mobs that drop it"] = function(t)
    local c, addon = bootMany()
    local hop = addon.use("mobHopStep")
    c.setPosition(MAP, 0.11, 0.10)
    local out = hop.Refine(TUSKS)
    t.ok(out.hop ~= nil, "standing among the droppers: the hop is on")
    t.ok(out.hop ~= nil and math.abs(out.place.x - 0.11) < 1e-6, "pointed at the droppers' group")
    t.eq(out.hop and out.hop.title, nil, "the group is this step's own: no other name")
    local nxt = out.hop and out.hop.next
    t.ok(type(nxt) == "table", "the other quest's group is next")
    t.eq(type(nxt) == "table" and nxt.title or nil, "Wolf slain: 0/5", "named in that quest's words")
end

tests["mob hop step: the group of another open objective, named by it"] = function(t)
    local c, addon = bootMany()
    local hop = addon.use("mobHopStep")
    c.setPosition(MAP, 0.40, 0.40)
    local out = hop.Refine(TUSKS)
    t.ok(out.hop ~= nil, "standing in the wolves' group: the hop is on")
    t.ok(out.hop ~= nil and math.abs(out.place.x - 0.40) < 1e-6)
    t.eq(out.hop and out.hop.title, "Wolf slain: 0/5")
end

tests["mob hop step: on a taxi or dead the arrow goes the usual way"] = function(t)
    local c, addon = bootMany()
    local hop = addon.use("mobHopStep")
    c.setPosition(MAP, 0.11, 0.10)
    t.ok(hop.Refine(TUSKS).hop ~= nil)
    c.setOnTaxi(true)
    t.eq(hop.Refine(TUSKS), TUSKS, "on a taxi: no hop")
    c.setOnTaxi(false)
    c.setGhost(true)
    t.eq(hop.Refine(TUSKS), TUSKS, "a ghost: no hop")
    c.setGhost(false)
    c.setDead(true)
    t.eq(hop.Refine(TUSKS), TUSKS, "dead: no hop")
    c.advance(ns.Nav.MobHop.STAY + 5, 5)
    c.setDead(false)
    local back = hop.Refine(TUSKS)
    t.ok(back.hop ~= nil, "back on foot: the hop again")
    t.ok(back.hop ~= nil and math.abs(back.place.x - 0.11) < 1e-6, "time stopped does not count as standing idle")
end

-- A2-25 part (c), lead section 1009: the setting (on as made) and the
-- "hop on|off" word, in our own words (section 757).
tests["mob hop step: the setting is on as made, and off the arrow goes the usual way"] = function(t)
    local c, addon = bootMany()
    local HSm = ns.Nav.MobHopStep
    t.eq(addon.settings:get(HSm.SETTING), true, "on as made")
    local hop = addon.use("mobHopStep")
    c.setPosition(MAP, 0.11, 0.10)
    t.ok(hop.Refine(TUSKS).hop ~= nil)
    addon.settings:set(HSm.SETTING, false)
    t.eq(hop.Refine(TUSKS), TUSKS, "off: no hop")
end

tests["mob hop step: the hop word switches the setting and says it"] = function(t)
    local c, addon = bootMany()
    local HSm = ns.Nav.MobHopStep
    t.eq(HSm.WORD, "hop")
    local before = #c.printed
    c.slashes[ns.id.slash](HSm.WORD .. " off")
    t.eq(addon.settings:get(HSm.SETTING), false, "hop off")
    local said = table.concat(c.printed, "\n", before + 1)
    t.ok(said:find("off", 1, true) ~= nil, "says the state: " .. said)
    c.slashes[ns.id.slash](HSm.WORD .. " on")
    t.eq(addon.settings:get(HSm.SETTING), true, "hop on")
    c.slashes[ns.id.slash](HSm.WORD)
    t.eq(addon.settings:get(HSm.SETTING), true, "the word alone only says")
end

tests["mob hop step: the setting and word are in our own words"] = function(t)
    local HSm = ns.Nav.MobHopStep
    t.eq(HSm.LABEL, "Arrow walks you from group to group")
    t.eq(HSm.HELP, "the arrow walks you from group to group of a quest's mobs and things: hop on|off")
    t.ok(not HSm.LABEL:find("Lead me", 1, true), "not Flow's label")
end

return tests
