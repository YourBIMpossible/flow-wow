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
    t.eq(step and step.why, ns.Nav.RoutePickups.OFF_ROUTE)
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

return tests
