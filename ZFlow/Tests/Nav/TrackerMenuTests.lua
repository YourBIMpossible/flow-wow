local _, ns = ...

-- Tests for ZFlow/Nav/TrackerMenu.lua (FLOW-PARITY A2-19, the logic half):
-- what a click on a tracker row does, and its right-click entries, as data.
-- Pure. Made-up quests.

local tests = {}

local function TM() return ns.Nav.TrackerMenu end

local QUEST = { label = "Boars", quest = 401, objective = 1, place = { map = 1, x = 0.5, y = 0.5 } }
local TOWN = { label = "Bags full: sell", kind = "sell", place = { map = 1, x = 0.4, y = 0.5 } }

local function keys(items)
    local out = {}
    for _, it in ipairs(items) do
        if it.key then out[#out + 1] = it.key end
    end
    return table.concat(out, ",")
end

local function entry(items, key)
    for _, it in ipairs(items) do
        if it.key == key then return it end
    end
    return nil
end

tests["tracker menu: a left click on a quest row opens that quest in the log"] = function(t)
    t.eq(TM().Click(QUEST), { action = "selectQuest", quest = 401 })
end

tests["tracker menu: a held row says why; a row with no quest does nothing"] = function(t)
    t.eq(TM().Click({ label = "X", quest = 9, held = "not ready" }), { action = "blocked", why = "not ready" })
    t.eq(TM().Click(TOWN), { action = "none" })
    t.eq(TM().Click(nil), { action = "none" })
end

tests["tracker menu: the right-click entries, in order, with what each needs"] = function(t)
    local items = TM().Items(QUEST, { canHide = true, canNext = true, sort = "distance" })
    t.eq(items[1], { title = true, words = "Boars" })
    t.eq(keys(items), "open,point,next,hide,sort:distance,sort:xp")
    t.eq(entry(items, "questLog").action, "selectQuest")
    t.eq(entry(items, "questLog").enabled, true)
    t.eq(entry(items, "sort:distance").checked, true)
    t.eq(entry(items, "sort:xp").checked, false)
end

tests["tracker menu: an entry the row or the route cannot do is there, not enabled"] = function(t)
    local items = TM().Items(TOWN, {})
    t.eq(entry(items, "questLog").enabled, false, "no quest to pick")
    t.eq(entry(items, "point").enabled, true, "it has a place")
    t.eq(entry(items, "next").enabled, false, "the route cannot put a stop next yet")
    t.eq(entry(items, "hide").enabled, false, "the route cannot hide a stop yet")
    local held = TM().Items({ label = "X", quest = 9, held = "not ready", place = QUEST.place }, { canNext = true })
    t.eq(entry(held, "next").enabled, false, "a held stop is not put next")
    t.eq(TM().Items(nil, {}), {})
end

-- A2-19 wiring (Zen builder 1, lead section 973 item 5): the entries act
-- through what Z-Flow has now: hide (Nav/HiddenSteps.lua), go here next
-- (the custom route, Nav/Focus.lua Add), point (Nav/Waypoint.lua SetAt), the
-- order (TripRoute's saved sort), quest log (client.selectQuest: picks it
-- in the quest log; press L to see it; lead section 977: there is no
-- openQuest). Fails before: no TM.Do, TM.State or TM.LeftAction.
tests["tracker menu A2-19: what the route can do now, row by row"] = function(t)
    t.eq(type(TM().State), "function")
    if type(TM().State) ~= "function" then return end
    local focus = { Add = function() return true end }
    local st = TM().State({ focus = focus, client = {} }, QUEST)
    t.eq(st.canNext, true, "a custom route to add to")
    t.eq(st.canHide, ns.Nav.HiddenSteps ~= nil and ns.Nav.HiddenSteps.KeyOf(QUEST) ~= nil, "a quest step can be hidden")
    t.eq(st.canSelect, false, "no selectQuest on this client")
    t.eq(TM().State({ client = { selectQuest = function() return true end } }, QUEST).canSelect, true)
    t.eq(TM().State({}, TOWN).canHide, false, "a town stop is not a quest step")
    t.eq(TM().State({}, QUEST).canNext, false, "no custom route module")
end

tests["tracker menu A2-19: each entry acts through its own module"] = function(t)
    if type(TM().Do) ~= "function" then return t.ok(false, "no Do") end
    local added, opened
    local focus = { Add = function(id) added = id return true end }
    local client = { selectQuest = function(id) opened = id return true end }
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    local k = ns.Kernel({}, c)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    local store = k.store
    t.eq(TM().Do({ action = "next" }, QUEST, { focus = focus }), true)
    t.eq(added, 401)
    t.eq(TM().Do({ action = "selectQuest" }, QUEST, { client = client }), true)
    t.eq(opened, 401)
    t.eq(TM().Do({ action = "selectQuest" }, QUEST, { client = {} }), false, "no call: nothing done")
    t.eq(TM().Do({ action = "next" }, TOWN, { focus = focus }), false, "no quest: nothing added")
    t.eq(TM().Do({ action = "nope" }, QUEST, {}), false)
    if store then
        t.eq(TM().Do({ action = "sort", key = "sort:xp" }, QUEST, { store = store }), true)
        t.eq(store:get("account", ns.Nav.TripRoute.SORT_PATH), ns.Nav.TripRoute.SORT_LABELS.xp)
    end
end

tests["tracker menu A2-19: a left click opens the quest when the client can, else the step as before"] = function(t)
    if type(TM().LeftAction) ~= "function" then return t.ok(false, "no LeftAction") end
    t.eq(TM().LeftAction(QUEST, true), "selectQuest")
    t.eq(TM().LeftAction(QUEST, false), "step", "no selectQuest: the step card or the map, as before")
    t.eq(TM().LeftAction(TOWN, true), "step")
    t.eq(TM().LeftAction({ label = "x", quest = 1, held = "after Old Letters" }, true), "blocked")
end

return tests
