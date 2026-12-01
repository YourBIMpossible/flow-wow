local _, ns = ...

-- Tests for ZFlow/Nav/PickupStep.lua (FLOW-PARITY A2-03; lead section 973
-- item 2): with no step of your own quests, the arrow is sent to accept a
-- new quest in your level window, as Flow's "pickups" goal
-- (Modules/Nav/Goals.lua:631-660). The quests are Questie's, read through
-- Nav/RoutePickups.lua Read (real data only), at most once every PS.EVERY
-- seconds out of combat. Fails before: there is no PickupStep.

local tests = {}

local function PS() return ns.Nav.PickupStep end

local MAP = 1429
local LIST = {
    { kind = "pickup", quest = 10, label = "Pick up: Far (Al)", place = { map = MAP, x = 0.9, y = 0.9 } },
    { kind = "pickup", quest = 11, label = "Pick up: Near (Bo)", place = { map = MAP, x = 0.52, y = 0.5 } },
    { kind = "pickup", quest = 12, label = "Pick up: Taken (Cy)", place = { map = MAP, x = 0.5, y = 0.5 } },
}

tests["pickup step A2-03: the nearest quest to accept that is not in your log"] = function(t)
    t.eq(type(PS()), "table")
    if type(PS()) ~= "table" then return end
    local here = { map = MAP, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }
    local step = PS().Pick(LIST, here, { [12] = true })
    t.eq(step and step.quest, 11)
    t.eq(step and step.label, "Pick up: Near (Bo)")
    -- Its own reason: no route need be planned for this step.
    t.eq(step and step.why, PS().WHY)
    t.ok(type(PS().WHY) == "string" and PS().WHY:find("route", 1, true) == nil, tostring(PS().WHY))
    t.eq(PS().Pick(LIST, here, { [10] = true, [11] = true, [12] = true }), nil, "all taken")
    t.eq(PS().Pick(nil, here, {}), nil)
    t.eq(PS().Pick(LIST, { map = 999 }, {}), nil, "none on this map")
end

tests["pickup step A2-03: the module reads Questie's pick-ups on its own tick and gives one"] = function(t)
    if type(PS()) ~= "table" then return t.ok(false, "no PickupStep") end
    local c = ns.make.fakeClient()
    c.setPosition(MAP, 0.5, 0.5)
    c.setQuestLog({ { id = 12, title = "Taken", objectives = {} } })
    local reads = 0
    local function reader() reads = reads + 1 return LIST end
    local k = ns.Kernel({}, c)
    local api = PS().Declare(k, reader)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    t.eq(api.Step(), nil, "nothing read yet")
    c.advance(PS().EVERY + 1, 3)
    t.ok(reads >= 1, "read on its tick")
    local step = api.Step()
    t.ok(type(step) == "table" and step.quest ~= 12, "a quest not in the log")
    local before = reads
    for _ = 1, 20 do api.Step() end
    t.eq(reads, before, "asking for the step reads nothing")
    k.settings:set(PS().SETTING, false)
    t.eq(api.Step(), nil, "pick-ups off: no step")
end

-- A2-03 CHANGES (Twin, lead section 980): as Flow's Goals.lua:634-642, the
-- read takes low-level quests when that setting is on (low), and there is no
-- step while the quest log has no free slot (client.questLogMax, a LEAD
-- NEED: a log size not known never holds the step back). Fails before: opts
-- was always {} and a full log still gave a step.
local function boot(opts)
    local c = ns.make.fakeClient()
    c.setPosition(MAP, 0.5, 0.5)
    c.setQuestLog(opts.log or {})
    if opts.max then function c.questLogMax() return opts.max end end
    local seen = {}
    local function reader(_, _, _, o) seen[#seen + 1] = o return LIST end
    local k = ns.Kernel({}, c)
    if ns.Nav.LowQuests and ns.Nav.LowQuests.Declare then ns.Nav.LowQuests.Declare(k) end
    local api = PS().Declare(k, reader)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    return c, k, api, seen
end

tests["pickup step A2-03: low-level quests on: the read takes them"] = function(t)
    if type(PS()) ~= "table" then return t.ok(false, "no PickupStep") end
    local c, k, _, seen = boot({})
    if ns.Nav.LowQuests then k.settings:set(ns.Nav.LowQuests.SETTING, true) end
    c.advance(PS().EVERY + 1, 3)
    local last = seen[#seen]
    t.ok(type(last) == "table", "read with options")
    if ns.Nav.LowQuests then t.eq(last and last.low, true, "low passed on") end
end

tests["pickup step A2-03: no step while the quest log is full"] = function(t)
    if type(PS()) ~= "table" then return t.ok(false, "no PickupStep") end
    local log = { { id = 1, title = "A", objectives = {} }, { id = 2, title = "B", objectives = {} } }
    local c, _, api = boot({ log = log, max = 2 })
    c.advance(PS().EVERY + 1, 3)
    t.eq(api.Step(), nil, "two of two: full")
    local c2, _, api2 = boot({ log = log, max = 3 })
    c2.advance(PS().EVERY + 1, 3)
    t.ok(type(api2.Step()) == "table", "a free slot: a step")
    local c3, _, api3 = boot({ log = log })
    c3.advance(PS().EVERY + 1, 3)
    t.ok(type(api3.Step()) == "table", "log size not known: not held back")
end

tests["pickup step A2-03: the setting's help says when no quest is pointed to"] = function(t)
    local help = tostring(PS().HELP)
    t.ok(help:find("quest log is full", 1, true) ~= nil, help)
    t.ok(help:find("new quests", 1, true) ~= nil, help)
end

return tests
