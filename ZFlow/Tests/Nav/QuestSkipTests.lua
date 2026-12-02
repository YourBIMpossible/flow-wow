local _, ns = ...

-- Tests for owner fault F8 (b1) (lead sections 1162, 1163; Zen-3's
-- findings §0 (A), (C) and §3 (b)): "Skip this step" for the quest arrow.
-- A quest step the player hid (Nav/HiddenSteps.lua) is passed over by the
-- quest arrow (Nav/QuestRead.lua N.QuestWatch), and a step with no quest (a
-- dungeon entrance) is keyed by its place, so a new plan does not bring it
-- straight back. "hidden show" brings either back. Every quest and place
-- here is made up.

local tests = {}

local function HS() return ns.Nav.HiddenSteps end

local LOG = {
    { id = 101, title = "Test Wolves", objectives = { { text = "Wolf slain: 0/8", done = false } } },
    { id = 102, title = "Test Letter", objectives = { { text = "Read it", done = false } } },
}

local function questOf(step)
    if type(step) ~= "table" then return nil end
    return step.quest
end

local function start()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setQuestLog(LOG)
    local k = ns.Kernel({}, c)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    local watch = ns.Nav.QuestWatch(c, { store = function() return k.store end,
        pick = function() return nil end })
    return { c = c, k = k, watch = watch }
end

-- ------------------------------------------------------------ keys
tests["skip: a step with no quest is keyed by its place"] = function(t)
    local entrance = { kind = "entrance", label = "Test Keep", place = { map = 33, x = 0.51234, y = 0.3 } }
    t.eq(HS().KeyOf(entrance), "p:entrance:33:0.512:0.300")
    t.eq(HS().KeyOf({ kind = "entrance", label = "Test Keep" }), nil, "no place: no key")
    t.eq(HS().KeyOf({ quest = 7, objective = 2 }), "q:7:2", "a quest step as before")
    t.eq(HS().KeyOf({ kind = "dungeon", label = "Test Keep", place = { map = 33, x = 0.5, y = 0.3 } }),
        "p:dungeon:33:0.500:0.300", "the route's own dungeon step")
    t.eq(HS().KeyOf({ kind = "sell", label = "Sell", place = { map = 1, x = 0.4, y = 0.5 } }), nil,
        "a town errand is never kept hidden")
end

tests["skip: a hidden entrance stays off the next plan"] = function(t)
    local w = start()
    local entrance = { kind = "entrance", label = "Test Keep", place = { map = 33, x = 0.5, y = 0.3 } }
    t.eq(HS().Hide(w.k.store, HS().KeyOf(entrance), entrance.label), true)
    local planned = { { kind = "entrance", label = "Test Keep", place = { map = 33, x = 0.5, y = 0.3 } },
        { quest = 101, objective = 1, place = { map = 1, x = 0.1, y = 0.1 } } }
    local kept = HS().Filter(planned, w.k.store)
    t.eq(#kept, 1)
    t.eq(kept[1].quest, 101)
    t.eq(HS().List(w.k.store), { { key = "p:entrance:33:0.500:0.300", label = "Test Keep" } }, "listed by its name")
end

-- ------------------------------------------------------------ rows
tests["skip: HiddenRows passes over a hidden objective and a hidden turn-in"] = function(t)
    local rows = {
        { id = 1, title = "A", objectives = { { done = false }, { done = false } } },
        { id = 2, title = "B", complete = true, objectives = { { done = true } } },
    }
    local hidden = { ["q:1:1"] = true, ["q:2:in"] = true }
    local out = ns.Nav.HiddenRows(rows, function(key) return hidden[key] == true end)
    t.eq(#out, 1, "the hidden turn-in's quest is left out")
    t.eq(out[1].id, 1)
    t.eq(out[1].objectives[1].done, true, "the hidden objective counts as done")
    t.eq(out[1].objectives[2].done, false)
    t.eq(rows[1].objectives[1].done, false, "the log rows handed in are not changed")
    t.eq(ns.Nav.HiddenRows(rows, nil), rows, "no hidden list: the same rows")
end

tests["skip: every objective hidden leaves the quest out"] = function(t)
    local rows = { { id = 1, title = "A", objectives = { { done = false } } } }
    local out = ns.Nav.HiddenRows(rows, function(key) return key == "q:1:1" end)
    t.eq(#out, 0)
end

-- ------------------------------------------------------------ the arrow
tests["skip: the quest arrow passes over a hidden step, and hidden show brings it back"] = function(t)
    local w = start()
    local first = w.watch.step()
    t.eq(questOf(first), 101)
    t.eq(HS().Hide(w.k.store, HS().KeyOf(first), first.label), true)
    local after = w.watch.step()
    t.eq(questOf(after), 102, "Skip this step: the next quest")
    t.eq(HS().UnhideAll(w.k.store), 1)
    t.eq(questOf(w.watch.step()), 101, "back")
end

tests["skip: every quest hidden gives no quest step"] = function(t)
    local w = start()
    for _ = 1, 2 do
        local s = w.watch.step()
        HS().Hide(w.k.store, HS().KeyOf(s), "x")
    end
    t.eq(w.watch.step(), nil)
end

return tests
