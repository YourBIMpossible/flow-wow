local _, ns = ...

-- DISPATCH 966 item 1 (Zen's option b, §963): the route follows the
-- custom route. With quest lines on the list (Nav/Focus.lua Quests()),
-- T.Plan plans only those lines' quests, plus the stops no quest claims
-- (town stops), as Flow Modules/Nav/Focus.lua F.Filter. An empty list
-- gives the usual route. When nothing of the lines can be done here, the
-- usual route stays and route.focusWaiting says so (Flow's F.idle;
-- route.waiting is A2-17's waiting pick-ups, §969). Both facts are kept
-- with the route (T.Keep, T.Restore).
-- T.FocusLines(k) reads the list through the focus module.
-- Made-up quests on a made-up map. Not tested in game.
-- Red before the hook: T.Plan takes no lines and there is no T.FocusLines.

local tests = {}

local function T() return ns.Nav.TripRoute end

local function row(id, title, text)
    return { id = id, title = title, complete = false, failed = false,
             objectives = { { text = text, done = false } } }
end

local HERE = { map = 1, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }
local ROWS = { row(1, "Boars", "Boars: 0/4"), row(2, "Wolves", "Wolves: 0/4") }
local PLACES = { [1] = { objectives = { [1] = { points = { { map = 1, x = 0.6, y = 0.5 } } } } },
                 [2] = { objectives = { [1] = { points = { { map = 1, x = 0.4, y = 0.5 } } } } } }
local EXTRAS = {
    { quest = 30, label = "New Errand", place = { map = 1, x = 0.5, y = 0.6 } },
    { kind = "pickup", quest = 31, label = "Another Errand", place = { map = 1, x = 0.5, y = 0.4 } },
    { kind = "vendor", label = "Vendor", place = { map = 1, x = 0.55, y = 0.55 } },
}

local function labels(route)
    local out = {}
    if type(route) ~= "table" then return out end
    for _, s in ipairs(route.stops or {}) do out[#out + 1] = tostring(s.label) end
    table.sort(out)
    return out
end

tests["route focus: no lines: the usual route"] = function(t)
    local r = T().Plan(ROWS, PLACES, HERE, nil, EXTRAS, nil, nil, nil, nil)
    t.eq(labels(r), { "Another Errand", "Boars", "New Errand", "Vendor", "Wolves" })
    t.eq(r.custom, nil)
    local e = T().Plan(ROWS, PLACES, HERE, nil, EXTRAS, nil, nil, nil, {})
    t.eq(labels(e), { "Another Errand", "Boars", "New Errand", "Vendor", "Wolves" }, "an empty list: the same")
end

tests["route focus: lines on: only their quests, and the town stops"] = function(t)
    local r = T().Plan(ROWS, PLACES, HERE, nil, EXTRAS, nil, nil, nil, { [1] = true, [30] = true })
    t.eq(labels(r), { "Boars", "New Errand", "Vendor" })
    t.eq(r.custom, true, "the route says it follows the custom route")
    t.eq(r.focusWaiting, nil)
end

tests["route focus: nothing of the lines here: the usual route, waiting"] = function(t)
    local r = T().Plan(ROWS, PLACES, HERE, nil, EXTRAS, nil, nil, nil, { [99] = true })
    t.eq(labels(r), { "Another Errand", "Boars", "New Errand", "Vendor", "Wolves" })
    t.eq(r.custom, nil)
    t.eq(r.focusWaiting, true)
    t.eq(r.waiting, nil, "route.waiting is A2-17's, not this flag")
end

tests["route focus: custom and focusWaiting are kept with the route"] = function(t)
    local r = T().Plan(ROWS, PLACES, HERE, nil, nil, nil, nil, nil, { [1] = true })
    local back = T().Restore(T().Keep(r, 1))
    t.eq(back and back.custom, true, "custom kept")
    local w = T().Plan(ROWS, PLACES, HERE, nil, nil, nil, nil, nil, { [99] = true })
    local wBack = T().Restore(T().Keep(w, 1))
    t.eq(wBack and wBack.focusWaiting, true, "focusWaiting kept")
    local plain = T().Restore(T().Keep(T().Plan(ROWS, PLACES, HERE), 1))
    t.eq(plain and plain.custom, nil)
    t.eq(plain and plain.focusWaiting, nil)
end

tests["route focus: the lines are read through the focus module"] = function(t)
    local on = { Active = function() return true end, Quests = function() return { [1] = true } end }
    local k = { use = function(name) if name == "focus" then return on end return nil end }
    t.eq(T().FocusLines(k), { [1] = true })
    on.Active = function() return false end
    t.eq(T().FocusLines(k), nil, "no custom route: no lines")
    t.eq(T().FocusLines({ use = function() return nil end }), nil, "no focus module: no lines")
    local broken = { Active = function() return true end, Quests = function() error("broke") end }
    t.eq(T().FocusLines({ use = function() return broken end }), nil, "a read that fails: no lines")
end

return tests
