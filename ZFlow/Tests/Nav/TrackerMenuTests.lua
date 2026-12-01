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

-- Lead section 980: the left click stays as it was, the step card, else the
-- map, for any row with a place; picking the quest in the log is only a
-- right-click entry (lead section 985).
tests["tracker menu: a left click opens the step, never the quest log"] = function(t)
    t.eq(TM().Click(QUEST), { action = "step" })
    t.eq(TM().Click(TOWN), { action = "step" }, "a town stop with a place")
end

tests["tracker menu: a held row says why; a row with nothing to open does nothing"] = function(t)
    t.eq(TM().Click({ label = "X", quest = 9, held = "not ready" }), { action = "blocked", why = "not ready" })
    t.eq(TM().Click({ label = "No place" }), { action = "none" })
    t.eq(TM().Click(nil), { action = "none" })
end

tests["tracker menu: the right-click entries, in order, with what each needs"] = function(t)
    local items = TM().Items(QUEST, { canHide = true, canNext = true, sort = "distance" })
    t.eq(items[1], { title = true, words = "Boars" })
    t.eq(keys(items), "questLog,point,next,hide,sort:distance,sort:xp")
    t.eq(entry(items, "questLog").action, "selectQuest")
    t.eq(entry(items, "questLog").enabled, true)
    t.eq(entry(items, "sort:distance").checked, true)
    t.eq(entry(items, "sort:xp").checked, false)
end

tests["tracker menu: an entry the row or the route cannot do is there, not enabled"] = function(t)
    local items = TM().Items(TOWN, {})
    t.eq(entry(items, "questLog").enabled, false, "no quest to pick")
    t.eq(entry(items, "point").enabled, true, "it has a place")
    t.eq(entry(items, "next").enabled, false, "no custom route to add to")
    t.eq(entry(items, "hide").enabled, false, "not a quest step HiddenSteps can key")
    local held = TM().Items({ label = "X", quest = 9, held = "not ready", place = QUEST.place }, { canNext = true })
    t.eq(entry(held, "next").enabled, false, "a held stop is not put next")
    t.eq(TM().Items(nil, {}), {})
end

-- A2-19 wiring (Zen builder 1, lead section 973 item 5): the entries act
-- through what Z-Flow has now: hide (Nav/HiddenSteps.lua), go here next
-- (the custom route, Nav/Focus.lua Add), point (Nav/Waypoint.lua SetAt), the
-- order (TripRoute's saved sort), quest log (client.selectQuest: picks it
-- in the quest log; open the log to see it; lead section 977: there is no
-- openQuest). Fails before: no TM.Do or TM.State.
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
    t.ok(type(store) == "table", "a store to save the order in")
    do
        t.eq(TM().Do({ action = "sort", key = "sort:xp" }, QUEST, { store = store }), true)
        t.eq(store:get("account", ns.Nav.TripRoute.SORT_PATH), ns.Nav.TripRoute.SORT_LABELS.xp)
    end
end

-- Lead section 985 (Twin, Plexy): through the real tracker row, a left click
-- never picks the quest in the log: client.selectQuest is not called. Pins
-- section 980's call (8a70029d took the call out of openRow).
tests["tracker menu A2-19: a left click on the tracker's row never calls selectQuest"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setZone(1, 1436); c.setPosition(1436, 0.5, 0.5); c.setMapSize(1436, 1000, 1000)
    local picked = 0
    function c.selectQuest() picked = picked + 1 return true end
    local view = { stops = { { quest = 401, objective = 1, label = "Boars", place = { map = 1436, x = 0.6, y = 0.5 } } },
                   left = {} }
    local k = ns.Kernel({}, c)
    k:Module({ name = "tripRoute", provides = {
        View = function() return view end,
        Current = function() return view end,
    } })
    ns.RouteTracker.Declare(k, nil)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN")
    c.advance(ns.RouteTracker.EVERY + 1, 5)
    t.eq(c.kitClick(ns.RouteTracker.ID, "current"), true, "the row takes the click")
    c.advance(1, 2)
    t.eq(picked, 0, "selectQuest was not called")
end

return tests
