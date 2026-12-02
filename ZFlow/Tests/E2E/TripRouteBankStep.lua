local _, ns = ...
-- E-21 whole: with stacks to put away and a banker you have used on this
-- map, the planned quest route stops at the bank. The step is
-- Items/BankPutAway.lua's; Nav/TripRoute.lua reads it with the other town
-- steps. Whole add-on on a fake client; made-up quests, items and places.
-- Look only: nothing is banked, sold or moved.
-- Red on bb7004ea: the route never read the bank step, so no bank stop
-- was planned however much there was to put away.
local tests = {}

local MAP = 1436
local LINEN = 2589

local function questie()
    local quests = {
        [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } },
    }
    local npcs = {
        [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } },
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
}

local BANKER = { name = "Made Up Banker", map = MAP, x = 0.48, y = 0.5, kinds = { banker = true } }

-- opts: stacks (linen stacks in the bags)
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, { learned = { places = { services = { b = BANKER } } } })
    c.setItemInfo({ [LINEN] = { name = "Linen Cloth", quality = 1, sellPrice = 13, classID = 7 } })
    local bags = {}
    for _ = 1, opts.stacks or 0 do bags[#bags + 1] = { item = LINEN, count = 20 } end
    c.setBagItems(bags)
    c.setBags({ { bag = 0, free = 10, total = 16 } })
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog(LOG)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    c.slashes[ns.id.slash]("route")
    c.advance(1, 5)
    return c, addon, addon.problems:count()
end

local function bankStop(addon)
    local trip = addon.use(ns.Nav.TripRoute.NAME)
    local view = type(trip) == "table" and trip.View() or nil
    for _, s in ipairs(type(view) == "table" and view.stops or {}) do
        if s.kind == "bank" then return s end
    end
    return nil
end

tests["bank step E-21: the planned route stops at the bank"] = function(t)
    local _, addon, base = boot({ stacks = 4 })
    local stop = bankStop(addon)
    t.ok(stop ~= nil, "a bank stop is on the route")
    if stop then
        t.eq(stop.place, { map = MAP, x = 0.48, y = 0.5 }, "at the banker you used")
        t.ok(type(stop.label) == "string" and stop.label:find("Bank", 1, true) ~= nil,
            "the stop says it is the bank: " .. tostring(stop.label))
    end
    t.eq(addon.problems:count(), base, "no new problem recorded")
end

tests["bank step E-21: too little to put away, no bank stop"] = function(t)
    local _, addon = boot({ stacks = 1 })
    t.eq(bankStop(addon), nil, "one stack is not worth the stop")
end

return tests
