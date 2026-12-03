local _, ns = ...

-- Tests for ZFlow/Nav/TripRoute.lua (S39/S43/S40): the quest route and the
-- dungeon run as ordered stops. Pure parts only; made-up places.

local tests = {}

local function T() return ns.Nav.TripRoute end

local function row(id, title, texts, complete)
    local r = { id = id, title = title, complete = complete == true, failed = false, objectives = {} }
    for i, text in ipairs(texts or {}) do r.objectives[i] = { text = text, done = false } end
    return r
end

local function pts(...)
    local out = {}
    for i, p in ipairs({ ... }) do out[i] = { map = 1, x = p[1], y = p[2] } end
    return { points = out }
end

local HERE = { map = 1, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }

tests["trip route: stops are open objectives and turn-ins with a place on this map"] = function(t)
    local rows = { row(1, "Boars", { "Boars: 0/4" }), row(2, "Bandages", { "Linen: 4/4" }, true),
                   row(3, "Far", { "Far: 0/1" }) }
    local places = { [1] = { objectives = { [1] = pts({ 0.6, 0.5 }, { 0.9, 0.9 }) } },
                     [2] = { turnIn = { points = { { map = 1, x = 0.55, y = 0.5 } }, name = "Smith" } },
                     [3] = { objectives = { [1] = { points = {}, elsewhere = true } } } }
    local stops, left = T().Stops(rows, places, HERE)
    t.eq(#stops, 2)
    t.eq(stops[1].quest, 1)
    t.eq(stops[1].place, { map = 1, x = 0.6, y = 0.5 }, "the objective's point nearest the player")
    t.eq(stops[2].turnIn, true)
    t.eq(stops[2].detail, ns.Nav.QuestSource.TurnInLine("Smith"))
    t.eq(#left, 1, "the quest with no place here is said, not routed")
    t.eq(left[1].label, "Far")
end

tests["trip route: order is nearest next from where the player stands, with yards"] = function(t)
    local rows = { row(1, "Boars", { "Boars: 0/4" }), row(2, "Bandages", { "Linen: 4/4" }, true),
                   row(3, "Herbs", { "Herbs: 0/5" }) }
    local places = { [1] = { objectives = { [1] = pts({ 0.6, 0.5 }) } },
                     [2] = { turnIn = { points = { { map = 1, x = 0.55, y = 0.5 } } } },
                     [3] = { objectives = { [1] = pts({ 0.2, 0.5 }) } } }
    local route, why = T().Plan(rows, places, HERE)
    t.ok(route ~= nil, tostring(why))
    local order, legs = {}, {}
    for i, s in ipairs(route and route.stops or {}) do
        order[i], legs[i] = s.label, s.leg and math.floor(s.leg + 0.5)
    end
    t.eq(order, { "Bandages", "Boars", "Herbs" })
    t.eq(legs, { 50, 50, 400 })
    t.eq(route and route.yards, true)
end

tests["trip route: no stops and no map say why"] = function(t)
    local route, why = T().Plan({}, {}, HERE)
    t.eq(route, nil)
    t.ok(type(why) == "string" and why ~= "", "why")
    route, why = T().Plan({ row(1, "Boars", { "Boars: 0/4" }) }, {}, {})
    t.eq(route, nil)
    t.ok(type(why) == "string", "why")
end

tests["trip route: a stop is live while its objective is open or its quest is in the log"] = function(t)
    local rows = { row(1, "Boars", { "Boars: 0/4" }), row(2, "Bandages", { "x" }, true) }
    t.eq(T().Live({ quest = 1, objective = 1 }, rows), true)
    rows[1].objectives[1].done = true
    t.eq(T().Live({ quest = 1, objective = 1 }, rows), false, "objective done")
    t.eq(T().Live({ quest = 2, turnIn = true }, rows), true)
    t.eq(T().Live({ quest = 9, turnIn = true }, rows), false, "handed in")
    t.eq(T().Live({ kind = "giver", place = {} }, rows), true, "a run stop is not the log's")
end

tests["trip route: the lines list every stop in order with distances and the current one marked"] = function(t)
    local route = { yards = true, label = ns.Nav.ROUTE_STRAIGHT, stops = {
        { label = "Bandages", detail = "Turn in", leg = 50 },
        { label = "Boars", detail = "Boars: 0/4", leg = 50.4 },
    } }
    local lines = T().Lines(route, 2)
    t.ok(lines[1]:find("2 stops", 1, true) ~= nil, lines[1])
    t.ok(lines[2]:find("1. Bandages", 1, true) ~= nil and lines[2]:find("50 yd", 1, true) ~= nil, lines[2])
    t.ok(lines[3]:find("> 2. Boars", 1, true) ~= nil, lines[3])
end

-- Lead section 372: a turn-in stop already on the route is checked again
-- each re-read; one no longer ready is held with its reason.
tests["trip route: a turn-in stop no longer complete is held, and is ready again once complete"] = function(t)
    local rows = { row(2, "Bandages", { "x" }, true) }
    t.eq(T().Held({ quest = 2, turnIn = true }, rows), nil, "complete: ready")
    rows[1].complete = false
    t.eq(T().Held({ quest = 2, turnIn = true }, rows), T().HELD_NOT_COMPLETE)
    t.eq(T().Held({ quest = 2, objective = 1 }, rows), nil, "an objective stop is never held")
    t.eq(T().Held({ quest = 9, turnIn = true }, rows), nil, "not in the log: Live drops it")
    t.eq(T().Held({ kind = "trip", turnIn = true }, rows), nil, "a run stop is not the log's")
end

-- S43 (lead dispatch section 391 item 4): the step says how many are still needed.
tests["trip route: need says how many of the thing are still needed"] = function(t)
    t.eq(T().Need("Gnoll Paw: 4/8"), "You still need 4 of Gnoll Paw.")
    t.eq(T().Need("  Gnoll Paw : 0 / 10 "), "You still need 10 of Gnoll Paw.", "spaces")
    t.eq(T().Need("4/8 Gnoll Paw"), "You still need 4 of Gnoll Paw.", "count first")
end

tests["trip route: need says one in the singular"] = function(t)
    t.eq(T().Need("Gnoll Paw: 7/8"), "You still need 1 Gnoll Paw.")
end

tests["trip route: need says nothing when the objective is done or the count unreadable"] = function(t)
    t.eq(T().Need("Gnoll Paw: 8/8"), nil, "done by count")
    t.eq(T().Need("Gnoll Paw: 9/8"), nil, "over")
    t.eq(T().Need("Gnoll Paw: 2/8", true), nil, "done by the log's flag")
    t.eq(T().Need(nil), nil, "no text")
    t.eq(T().Need(""), nil, "empty")
    t.eq(T().Need("Speak to the Smith"), nil, "no count")
    t.eq(T().Need("Gnoll Paw: x/8"), nil, "garbled count")
    t.eq(T().Need("Gnoll Paw: 0/0"), nil, "nothing to get")
    t.eq(T().Need({}), nil, "not text")
end

tests["trip route: an objective stop carries the need line; a turn-in does not"] = function(t)
    local rows = { row(1, "Paws", { "Gnoll Paw: 4/8" }), row(2, "Bandages", { "Linen: 4/4" }, true),
                   row(3, "Talk", { "Speak to the Smith" }) }
    local places = { [1] = { objectives = { [1] = pts({ 0.6, 0.5 }) } },
                     [2] = { turnIn = { points = { { map = 1, x = 0.55, y = 0.5 } }, name = "Smith" } },
                     [3] = { objectives = { [1] = pts({ 0.4, 0.5 }) } } }
    local stops = T().Stops(rows, places, HERE)
    local by = {}
    for _, s in ipairs(stops) do by[s.quest] = s end
    t.eq(by[1].need, "You still need 4 of Gnoll Paw.")
    t.eq(by[2].need, nil, "turn-in")
    t.eq(by[3].need, nil, "no count: no line, no made-up number")
    t.eq(by[3].detail, "Speak to the Smith", "the objective's own words stay")
end

tests["trip route: the route list says the need line in place of the raw count"] = function(t)
    local route = { stops = { { label = "Paws", detail = "Gnoll Paw: 4/8", need = "You still need 4 of Gnoll Paw.",
                                leg = 50 } }, yards = true, label = "straight" }
    local lines = T().Lines(route, 1)
    t.eq(lines[2], "> 1. Paws - You still need 4 of Gnoll Paw. - 50 yd - under a minute")
end

-- B-42 (lead section 843.2): the quest route goes through the party
-- route's Filter, as Flow's PartyHelp.lua H.Keep (:381-399) is applied to
-- the route. T.PartyKeep(k) is that filter, or nil when there is no party
-- route; a filter that errors keeps every step. Fails before: no PartyKeep.
tests["trip route B-42: the route's steps go through the party route's filter"] = function(t)
    t.eq(type(T().PartyKeep), "function")
    if type(T().PartyKeep) ~= "function" then return end
    local rows = { row(1, "Boars", { "Boars: 0/4" }), row(2, "Wolves", { "Wolves: 0/4" }) }
    local places = { [1] = { objectives = { [1] = pts({ 0.6, 0.5 }) } },
                     [2] = { objectives = { [1] = pts({ 0.4, 0.5 }) } } }
    local onlyOne = { use = function(name)
        if name ~= "partyRoute" then return nil end
        return { Filter = function(steps)
            local out = {}
            for _, st in ipairs(steps) do if st.quest == 1 then out[#out + 1] = st end end
            return out
        end }
    end }
    local route = T().Plan(rows, places, HERE, nil, nil, nil, nil, T().PartyKeep(onlyOne))
    t.ok(type(route) == "table", "planned")
    local quests = {}
    if type(route) == "table" then
        for _, s in ipairs(route.stops) do quests[#quests + 1] = s.quest end
    end
    t.eq(quests, { 1 }, "only the covered quest's step")
    t.eq(T().PartyKeep({ use = function() return nil end }), nil, "no party route: no filter")
    t.eq(T().PartyKeep(nil), nil)
    local broken = T().PartyKeep({ use = function() return { Filter = function() error("x") end } end })
    local all = T().Plan(rows, places, HERE, nil, nil, nil, nil, broken)
    t.ok(type(all) == "table", "planned with a broken filter")
    if type(all) == "table" then t.eq(#all.stops, 2, "a filter that errors keeps every step") end
end

-- E-21: the bank put-away step as a town stop. The step is BankPutAway's
-- (Items/BankPutAway.lua); the route takes it as an errand at a banker on
-- this map, never a must (Flow's navGoal was optional, weight 1). Red
-- before: T.Town never looked at a bank step.
tests["trip route: the town stops include the bank step on this map"] = function(t)
    local bank = { label = "Bank", text = "Bank: put 4 stacks away", place = { map = 1, x = 0.52, y = 0.5 } }
    local stops = T().Town({ map = 1, bank = bank })
    t.eq(#stops, 1)
    t.eq(stops[1].kind, "bank")
    t.eq(stops[1].label, "Bank")
    t.eq(stops[1].detail, "Bank: put 4 stacks away")
    t.eq(stops[1].must, nil, "an errand, not a must")
    t.eq(stops[1].place, { map = 1, x = 0.52, y = 0.5 })
    t.eq(#T().Town({ map = 2, bank = bank }), 0, "the banker is on another map: no stop")
    t.eq(#T().Town({ map = 1, bank = { label = "Bank", text = "Bank: put 4 stacks away" } }), 0,
        "no place read: no stop")
    t.eq(#T().Town({ map = 1 }), 0, "no bank step: no stop")
end

tests["trip route: the bank stop's label is the step's own words when it carries them"] = function(t)
    local bank = { label = "Bank: put 4 stacks away", text = "Bank: put 4 stacks away",
                   place = { map = 1, x = 0.52, y = 0.5 } }
    local stops = T().Town({ map = 1, bank = bank })
    t.eq(#stops, 1)
    t.eq(stops[1].label, "Bank: put 4 stacks away")
    t.eq(stops[1].detail, nil, "the label already says it")
end

tests["trip route: the bank stop is done when nothing is left to put away"] = function(t)
    t.eq(T().TownDone({ kind = "bank" }, { bank = true }), false, "still due")
    t.eq(T().TownDone({ kind = "bank" }, { bank = false }), true, "put away, or nothing to take out")
    t.eq(T().TownDone({ kind = "bank" }, {}), nil, "not known")
end

-- Fault 9, second slice (the path options the first slice named and
-- left): the Steps choices 1, 3 and Area, and "Finish the area you're
-- in first" (nav.areaFirst: upstream Modules/Nav/Nav.lua's setting and
-- Modules/Nav/Planner.lua's area rule). Fails before: the choices are
-- 5/10/15/20/All only, and there is no T.AreaNear/AreaAfter/AreaKeepsFree.
tests["steps shown: 1 and 3 and Area are among the choices"] = function(t)
    local has = {}
    for _, c in ipairs(T().SHOWN_CHOICES) do has[c] = true end
    t.ok(has["1"] == true, "1 (next only) is a choice")
    t.ok(has["3"] == true, "3 is a choice")
    t.ok(has["5"] == true and has["10"] == true and has["All"] == true, "the choices as made stay")
    t.eq(T().SHOWN_AREA, "Area")
    t.ok(has[T().SHOWN_AREA] == true, "Area is a choice")
    local route = { stops = { {}, {}, {}, {}, {} } }
    local one = T().Shown(route, 1)
    t.eq(#one.stops, 1, "1 shows the next stop only")
    t.eq(one.more, 4)
    local three = T().Shown(route, 3)
    t.eq(#three.stops, 3)
    t.eq(three.more, 2)
end

tests["area first: the saved place is under settings."] = function(t)
    t.eq(T().AREA_KEY, "nav.areaFirst")
    t.eq(T().AREA_PATH, "settings." .. T().AREA_KEY)
end

tests["area first: what is in the area, and the after web"] = function(t)
    -- a map 2000 yards square, the player at its middle
    local here = { map = 1, x = 0.5, y = 0.5 }
    local function stop(x, y, kind)
        local s = { place = { map = 1, x = x, y = y } }
        if kind then s.kind = kind end
        return s
    end
    t.eq(T().AreaNear(stop(0.64, 0.5), here, 2000, 2000), true, "280 yards: in the area")
    t.eq(T().AreaNear(stop(0.66, 0.5), here, 2000, 2000), false, "320 yards: not")
    t.eq(T().AreaNear(stop(0.7, 0.5, "pickup"), here, 2000, 2000), true, "a pick-up 400 yards off counts (600)")
    t.eq(T().AreaNear(stop(0.85, 0.5, "pickup"), here, 2000, 2000), false, "a pick-up 700 yards off does not")
    t.eq(T().AreaNear({ place = { map = 2, x = 0.5, y = 0.5 } }, here, 2000, 2000), false, "another map is not in the area")
    t.eq(T().AreaNear(nil, here, 2000, 2000), false)
    t.eq(T().AreaNear(stop(0.64, 0.5), { map = 1 }, 2000, 2000), false, "no player place known: nothing is in the area")
    -- the after web: every stop outside the area comes after every one in it
    local after = T().AreaAfter({ [1] = true, [3] = true }, 4)
    t.eq(after[2], { 1, 3 })
    t.eq(after[4], { 1, 3 })
    t.eq(after[1], nil)
    t.eq(after[3], nil)
    t.eq(T().AreaAfter({ [1] = true, [2] = true }, 2), nil, "all in the area: no web")
    t.eq(T().AreaAfter({}, 2), nil, "none in the area: no web")
    t.eq(T().AreaAfter(nil, 2), nil)
end

tests["area first: the free trip is kept only when it saves a lot"] = function(t)
    -- upstream P.AreaKeepsFree: free < kept - max(400, a quarter of kept)
    t.eq(T().AreaKeepsFree(100, 1000), true, "a much shorter free trip is kept")
    t.eq(T().AreaKeepsFree(700, 1000), false, "a small saving is not enough")
    t.eq(T().AreaKeepsFree(100, 300), false, "on a short trip the 400 yards rule it")
    t.eq(T().AreaKeepsFree(2000, 4000), true, "a quarter of a long trip is the bigger bar")
    t.eq(T().AreaKeepsFree(3100, 4000), false)
end

-- The plan itself: three quests east of the player on a 2000-yard map.
-- Two are in the area (280 and about 297 yards), one just outside it
-- (320), glued to the first (40 yards past it). Nearest-next leaves the
-- area for the outside one and comes back; with the setting on the area
-- is finished first, because keeping the free order saves little.
tests["area first: the plan finishes the area first while the setting is on"] = function(t)
    local here = { map = 1, x = 0.5, y = 0.5, size = { w = 2000, h = 2000 } }
    local rows = { row(1, "Near East", { "Near East: 0/1" }), row(2, "Far East", { "Far East: 0/1" }),
                   row(3, "Near North", { "Near North: 0/1" }) }
    local places = { [1] = { objectives = { [1] = pts({ 0.64, 0.5 }) } },
                     [2] = { objectives = { [1] = pts({ 0.66, 0.5 }) } },
                     [3] = { objectives = { [1] = pts({ 0.64, 0.55 }) } } }
    local function store(on)
        local s = {}
        function s:get(scope, path)
            if scope == "account" and path == "settings.nav.areaFirst" then return on end
            return nil
        end
        return s
    end
    local function order(route)
        local out = {}
        for i, s in ipairs(route and route.stops or {}) do out[i] = s.label end
        return out
    end
    local free = T().Plan(rows, places, here, nil, nil, nil, store(nil))
    t.eq(order(free), { "Near East", "Far East", "Near North" }, "off: nearest next leaves the area and comes back")
    local kept = T().Plan(rows, places, here, nil, nil, nil, store(true))
    t.ok(kept ~= nil, "on: a route is planned")
    t.eq(#order(kept), 3)
    t.eq(order(kept)[3], "Far East", "on: the stop outside the area comes last")
end

-- Fault 9, third slice: group visits (nav.groupVisits; upstream
-- Modules/Nav/Planner.lua's group visits, 0.35.329: a kill or collect
-- step whose spots lie in several groups becomes a visit to each of its
-- nearest groups, up to three, and the step is still one line on the
-- route). Fails before: a step is one stop at its nearest point, its
-- spots are kept only as up to T.AREA_MAX display points, and there is
-- no T.Groups / T.VisitsFor / T.ExpandVisits / T.VisitAfter.
tests["group visits: the saved place is under settings."] = function(t)
    t.eq(T().GROUP_KEY, "nav.groupVisits")
    t.eq(T().GROUP_PATH, "settings." .. T().GROUP_KEY)
end

tests["group visits: on unless the saved choice is off"] = function(t)
    local function store(v)
        local s = {}
        function s:get(scope, path)
            if scope == "account" and path == "settings.nav.groupVisits" then return v end
            return nil
        end
        return s
    end
    t.eq(T().GroupsOn(nil), true, "no store: on, as in Flow")
    t.eq(T().GroupsOn(store(nil)), true, "nothing saved: on")
    t.eq(T().GroupsOn(store(true)), true)
    t.eq(T().GroupsOn(store(false)), false, "saved off: off")
end

tests["group visits: spots are gathered into groups around their middle"] = function(t)
    local function pt(x, y) return { map = 1, x = x, y = y } end
    -- two close pairs and a loner, on a 1000-yard map
    local groups = T().Groups({ pt(0.10, 0.10), pt(0.13, 0.10), pt(0.80, 0.80), pt(0.83, 0.82), pt(0.10, 0.85) }, 1000, 1000)
    t.eq(#groups, 3)
    t.eq(#groups[1].points, 2, "the first pair is one group")
    t.eq(#groups[2].points, 2)
    t.eq(#groups[3].points, 1, "the loner is its own group")
    t.eq(groups[1].points[1], pt(0.10, 0.10), "the groups come out in the order given")
    -- the middle moves as spots join: a third spot 75 yards past the
    -- middle of the first two starts its own group (upstream's rule)
    local chained = T().Groups({ pt(0.10, 0.10), pt(0.15, 0.10), pt(0.20, 0.10) }, 1000, 1000)
    t.eq(#chained, 2)
    t.eq(#chained[1].points, 2)
    t.eq(#chained[2].points, 1)
    -- 70 yards from a lone spot is another group; 50 is the same one
    t.eq(#T().Groups({ pt(0.10, 0.10), pt(0.17, 0.10) }, 1000, 1000), 2)
    t.eq(#T().Groups({ pt(0.10, 0.10), pt(0.15, 0.10) }, 1000, 1000), 1)
    t.eq(T().Groups(nil, 1000, 1000), {})
    t.eq(T().Groups({}, 1000, 1000), {})
end

tests["group visits: how many visits a step gets"] = function(t)
    -- upstream P.VisitsFor: one group is one visit; a group is taken to
    -- yield T.GROUP_PER; at most T.GROUP_MAX_VISITS; the count not
    -- known counts as two visits' worth
    t.eq(T().VisitsFor(nil, 0), 1)
    t.eq(T().VisitsFor(nil, 1), 1)
    t.eq(T().VisitsFor(8, 1), 1, "one group: one visit, however many are needed")
    t.eq(T().VisitsFor(4, 3), 1, "one group is taken to yield four")
    t.eq(T().VisitsFor(5, 3), 2)
    t.eq(T().VisitsFor(8, 3), 2)
    t.eq(T().VisitsFor(9, 3), 3)
    t.eq(T().VisitsFor(20, 5), 3, "at most three visits")
    t.eq(T().VisitsFor(20, 2), 2, "and no more than the groups there are")
    t.eq(T().VisitsFor(nil, 3), 2, "the count not known: two")
end

tests["group visits: stops carry the step's spots and how many are still needed"] = function(t)
    local rows = { row(1, "Boars", { "Boars: 2/8" }), row(2, "One", { "One: 0/1" }) }
    local places = { [1] = { objectives = { [1] = pts({ 0.9, 0.9 }, { 0.55, 0.5 }, { 0.58, 0.52 }) } },
                     [2] = { objectives = { [1] = pts({ 0.6, 0.5 }) } } }
    local stops = T().Stops(rows, places, HERE)
    t.eq(#stops, 2)
    t.eq(stops[1].toGet, 6, "8 wanted, 2 got: 6 still needed")
    t.eq(#stops[1].spots, 3, "the step's spots on this map ride on the stop")
    t.eq(stops[1].spots[1], { map = 1, x = 0.55, y = 0.5 }, "nearest first")
    t.eq(stops[1].spots[3], { map = 1, x = 0.9, y = 0.9 })
    t.eq(stops[2].spots, nil, "one spot: nothing to group")
    t.eq(stops[2].toGet, 1)
end

tests["group visits: a step is split into one stop a group"] = function(t)
    local function spot(x, y) return { map = 1, x = x, y = y } end
    local stop = { quest = 1, objective = 1, label = "Boars", detail = "Boars: 0/8", toGet = 8,
                   place = spot(0.55, 0.5),
                   spots = { spot(0.55, 0.5), spot(0.58, 0.53), spot(0.9, 0.9), spot(0.92, 0.88) } }
    local out = T().ExpandVisits({ stop }, HERE, 8)
    t.eq(#out, 2, "two groups, two visits")
    t.eq(out[1].visit, 1)
    t.eq(out[1].place, spot(0.55, 0.5), "the first visit is the nearest group's nearest spot")
    t.eq(#out[1].area, 2, "the visit's area is its group's spots")
    t.eq(out[2].visit, 2)
    t.eq(out[2].place, spot(0.9, 0.9))
    t.eq(out[1].label, "Boars", "the visit is the step, at another group")
    t.eq(out[1].toGet, 8)
    t.eq(out[1].spots, nil, "the groups are spent once split")
    t.eq(stop.visit, nil, "the stop handed in is not changed")
    t.eq(#stop.spots, 4)
    -- the plan's budget of extra visits caps the split
    local capped = T().ExpandVisits({ { quest = 1, objective = 1, label = "Boars", toGet = 12,
        place = spot(0.55, 0.5), spots = { spot(0.55, 0.5), spot(0.9, 0.9), spot(0.2, 0.9) } } }, HERE, 1)
    t.eq(#capped, 2, "a budget of one extra visit: two visits of the three wanted")
    local none = T().ExpandVisits({ stop }, HERE, 0)
    t.eq(#none, 1, "no budget: the step stays one stop")
    t.eq(none[1].visit, nil)
    -- a step in one group, and a stop that is not a quest step, stay as they are
    local one = { quest = 1, objective = 1, label = "Boars", toGet = 8, place = spot(0.55, 0.5),
                  spots = { spot(0.55, 0.5), spot(0.58, 0.53) } }
    local pickup = { kind = "pickup", quest = 2, label = "Pick up", place = spot(0.6, 0.5),
                     spots = { spot(0.6, 0.5), spot(0.9, 0.9) } }
    local kept = T().ExpandVisits({ one, pickup }, HERE, 8)
    t.eq(#kept, 2)
    t.eq(kept[1].visit, nil, "one group: no visits")
    t.eq(kept[2].visit, nil, "a pick-up is not split")
end

tests["group visits: the plan threads through a step's groups"] = function(t)
    local rows = { row(1, "Boars", { "Boars: 0/8" }) }
    local places = { [1] = { objectives = { [1] = pts({ 0.55, 0.5 }, { 0.58, 0.53 }, { 0.9, 0.9 }, { 0.92, 0.88 }) } } }
    local route, why = T().Plan(rows, places, HERE)
    t.ok(route ~= nil, tostring(why))
    t.eq(#route.stops, 2, "one step, two visits")
    t.eq(route.stops[1].quest, 1)
    t.eq(route.stops[1].objective, 1)
    t.eq(route.stops[1].visit, 1)
    t.eq(route.stops[1].place, { map = 1, x = 0.55, y = 0.5 }, "the nearest group first")
    t.eq(route.stops[2].visit, 2)
    t.eq(route.stops[2].place, { map = 1, x = 0.9, y = 0.9 })
    -- the step is one line on the route's lists
    local TL = ns.Nav.TrackerList
    local rows2 = TL.Rows({ stops = route.stops, left = {} }, HERE)
    t.eq(#rows2, 1, "one line for the step")
    t.eq(#rows2[1].visits, 2, "both visits ride on the line")
    t.eq(rows2[1].visits[2], { map = 1, x = 0.9, y = 0.9 })
end

tests["group visits: off, the step is one stop as before; one group is too"] = function(t)
    local rows = { row(1, "Boars", { "Boars: 0/8" }) }
    local places = { [1] = { objectives = { [1] = pts({ 0.55, 0.5 }, { 0.58, 0.53 }, { 0.9, 0.9 }, { 0.92, 0.88 }) } } }
    local function store(v)
        local s = {}
        function s:get(scope, path)
            if scope == "account" and path == "settings.nav.groupVisits" then return v end
            return nil
        end
        return s
    end
    local off = T().Plan(rows, places, HERE, nil, nil, nil, store(false))
    t.eq(#off.stops, 1, "off: one stop at the nearest spot, as before")
    t.eq(off.stops[1].visit, nil)
    t.eq(off.stops[1].place, { map = 1, x = 0.55, y = 0.5 })
    local oneGroup = { [1] = { objectives = { [1] = pts({ 0.55, 0.5 }, { 0.58, 0.53 }) } } }
    local one = T().Plan(rows, oneGroup, HERE)
    t.eq(#one.stops, 1, "spots in one group: one stop")
    t.eq(one.stops[1].visit, nil)
    local few = { row(1, "Boars", { "Boars: 6/8" }) }
    local two = T().Plan(few, places, HERE)
    t.eq(#two.stops, 1, "two still needed: one group is taken to yield them")
end

tests["group visits: the turn-in waits for the step's last visit"] = function(t)
    -- the after web for the planner: a quest's turn-in stop comes after
    -- every visit stop of that quest in the same plan
    local v1 = { quest = 1, objective = 1, visit = 1 }
    local v2 = { quest = 1, objective = 1, visit = 2 }
    local ti = { quest = 1, turnIn = true }
    local other = { quest = 2, objective = 1 }
    local stops = { ti, v1, v2, other }
    local same = { 1, 2, 3, 4 }
    local after = T().VisitAfter(stops, same, 4)
    t.eq(after[1], { 2, 3 }, "the turn-in (place 1) comes after both visits")
    t.eq(after[2], nil)
    t.eq(after[4], nil, "another quest's stop is not held back")
    t.eq(T().VisitAfter({ v1, v2 }, { 1, 2 }, 2), nil, "no turn-in: no web")
    t.eq(T().VisitAfter({ ti, other }, { 1, 2 }, 2), nil, "no visits: no web")
    -- and the planner honours it: the turn-in's place is the nearest of
    -- the three, yet it is planned last
    local places = { { map = 1, x = 0.52, y = 0.5 }, { map = 1, x = 0.8, y = 0.5 }, { map = 1, x = 0.86, y = 0.5 } }
    local route = ns.Nav.RoutePlan(places, 1, { w = 1000, h = 1000 }, { map = 1, x = 0.5, y = 0.5 }, nil, { [1] = { 2, 3 } })
    t.ok(route ~= nil, "a route is planned")
    local order = {}
    for i, s in ipairs(route.stops) do order[i] = s.index end
    t.eq(order[3], 1, "the turn-in is last")
    t.ok(order[1] ~= 1 and order[2] ~= 1, "the visits come first")
end

tests["group visits: a turn-in and another quest's visits do not interfere"] = function(t)
    local rows = { row(1, "Boars", { "Boars: 0/8" }), row(2, "Bandages", { "Linen: 4/4" }, true) }
    local places = { [1] = { objectives = { [1] = pts({ 0.55, 0.5 }, { 0.58, 0.53 }, { 0.9, 0.9 }, { 0.92, 0.88 }) } },
                     [2] = { turnIn = { points = { { map = 1, x = 0.52, y = 0.5 } } } } }
    local route, why = T().Plan(rows, places, HERE)
    t.ok(route ~= nil, tostring(why))
    t.eq(#route.stops, 3, "two visits and the turn-in")
    local visits, turnIns = 0, 0
    for _, s in ipairs(route.stops) do
        if s.visit then visits = visits + 1 end
        if s.turnIn then turnIns = turnIns + 1 end
    end
    t.eq(visits, 2)
    t.eq(turnIns, 1)
end

tests["group visits: the visits survive the route being kept and restored"] = function(t)
    local route = { kind = "quests", stops = {
        { quest = 1, objective = 1, visit = 1, label = "Boars", place = { map = 1, x = 0.55, y = 0.5 } },
        { quest = 1, objective = 1, visit = 2, label = "Boars", place = { map = 1, x = 0.9, y = 0.9 } },
    } }
    local kept = T().Keep(route, 1)
    t.eq(kept.stops[1].visit, 1)
    t.eq(kept.stops[2].visit, 2)
    local back = T().Restore(kept)
    t.eq(back.stops[1].visit, 1)
    t.eq(back.stops[2].visit, 2)
end

return tests
