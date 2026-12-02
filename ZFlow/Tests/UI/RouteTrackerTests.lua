local _, ns = ...

-- Tests for G43 (P-TRIP): the route tracker window's parts (UI/RouteTracker.lua
-- RT.Children) and the rows it is given (Nav/Trip.lua P.TrackRows). Pure
-- parts only; made-up places.

local tests = {}

local function RT() return ns.RouteTracker end
local function P() return ns.Nav.Trip end

local HERE = { map = 1, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }

local function current()
    return { kind = "run", label = "Trip", stops = {
        { label = "Inn", detail = "Inna", place = { map = 1, x = 0.5, y = 0.6 } },
        { label = "Vendor", place = { map = 1, x = 0.8, y = 0.6 } },
        { label = "Mail", place = { map = 2, x = 0.5, y = 0.5 } },
    } }
end

local function byKey(children, key)
    for _, part in ipairs(children) do
        if part.key == key then return part end
        for _, kid in ipairs(part.children or {}) do
            if kid.key == key then return kid end
        end
    end
    return nil
end

tests["track rows: each stop with its distance from the one before"] = function(t)
    local rows = P().TrackRows(current(), HERE)
    t.eq(#rows, 3)
    t.eq(rows[1], { label = "Inn", detail = "Inna", dist = "100 yd" })
    t.eq(rows[2], { label = "Vendor", dist = "then 300 yd" })
    t.eq(rows[3], { label = "Mail", dist = P().OTHER_MAP })
    t.eq(P().TrackRows(nil, HERE), nil)
end

-- F1b (lead section 1163): a stop at the same spot as the one above read
-- "0 yd", taken for "at the player". It says it is with the stop above.
tests["track rows: a stop where the one above is says so, not 0 yd"] = function(t)
    local rows = P().TrackRows({ stops = {
        { label = "Hand in", place = { map = 1, x = 0.5, y = 0.6 } },
        { label = "Pick up", place = { map = 1, x = 0.5, y = 0.6 } },
        { label = "Kill", place = { map = 1, x = 0.5, y = 0.9 } },
    } }, HERE)
    t.eq(rows[1].dist, "100 yd", "the first is from you")
    t.eq(rows[2].dist, P().SAME_SPOT)
    t.eq(rows[3].dist, "then 300 yd", "the rest are from the stop above")
end

tests["track rows: the first stop where you stand is here"] = function(t)
    local rows = P().TrackRows({ stops = {
        { label = "Inn", place = { map = 1, x = 0.5, y = 0.5 } },
    } }, HERE)
    t.eq(rows[1].dist, P().HERE_SPOT)
end

tests["tracker parts: the current stop is marked, the rest follow with distances"] = function(t)
    local kids = RT().Children(P().TrackRows(current(), HERE))
    t.eq(kids[1].kind, "header")
    local now = byKey(kids, "current")
    t.eq(now and now.text, "Inn")
    t.eq(now and now.tone, RT().TONE_NOW)
    t.eq(now and now.right, "100 yd")
    t.eq(now and now.sub, "Inna")
    local nextOne = byKey(kids, "next1")
    t.eq(nextOne and nextOne.text, "Vendor")
    t.eq(nextOne and nextOne.tone, nil)
    t.ok(byKey(kids, "footer") ~= nil, "a footer with the skip button")
    t.ok(ns.Kit.Window({ id = RT().ID, title = "x", children = kids }) ~= nil, "the kit takes the parts")
end

tests["tracker parts: no route is the empty state"] = function(t)
    local kids = RT().Children(nil)
    local e = byKey(kids, "empty")
    t.eq(e and e.kind, "empty")
    t.eq(e and e.text, RT().EMPTY[1])
    t.eq(e and e.how, RT().EMPTY[2])
    t.eq(byKey(kids, "current"), nil)
    t.ok(ns.Kit.Window({ id = RT().ID, title = "x", children = kids }) ~= nil, "the kit takes the parts")
end

tests["tracker parts: the parts list the rows they are given; the cap is the builder's"] = function(t)
    local rows = {}
    for i = 1, 11 do rows[i] = { label = "S" .. i, dist = "1 yd" } end
    local kids = RT().Children(rows, nil, 3)
    t.ok(byKey(kids, "next10") ~= nil, "every row given is listed (slice 5: no cap of its own)")
    t.eq(byKey(kids, "more").text, RT().MORE:format(3), "the more line is the builder's count")
end

-- S42: the quest's own item under the current step.
tests["tracker parts: the quest's item is one item line right under the current step"] = function(t)
    local rows = P().TrackRows(current(), HERE)
    local kids = RT().Children(rows, { id = 7001, name = "Test Whistle", count = 3, quality = 2, icon = 134400 })
    t.eq(kids[2].key, "current")
    local item = kids[3]
    t.eq(item.key, "questItem")
    t.eq(item.kind, "itemLine")
    t.eq(item.name, "Test Whistle")
    t.eq(item.count, 3)
    t.eq(item.quality, 2)
    t.eq(item.icon, 134400)
    t.eq(item.item, 7001)
    t.eq(item.note, RT().ITEM_NOTE)
    t.eq(item.onClick, nil, "no button: it uses nothing")
    t.eq(kids[4].key, "next1", "the stops after it follow")
    t.ok(ns.Kit.Window({ id = RT().ID, title = "x", children = kids }) ~= nil, "the kit takes the parts")
end

tests["tracker parts: no item, no line; no route, no line"] = function(t)
    local rows = P().TrackRows(current(), HERE)
    t.eq(byKey(RT().Children(rows), "questItem"), nil)
    t.eq(byKey(RT().Children(rows, "x"), "questItem"), nil)
    t.eq(byKey(RT().Children(rows, {}), "questItem"), nil)
    t.eq(byKey(RT().Children(nil, { id = 7001, name = "Test Whistle" }), "questItem"), nil)
end

tests["tracker parts: an item with odd facts still gives a line the kit takes"] = function(t)
    local rows = P().TrackRows(current(), HERE)
    local kids = RT().Children(rows, { id = 7001, name = "a|cffb", count = -1, quality = 9, icon = "" })
    local item = byKey(kids, "questItem")
    t.eq(item and item.name, RT().ITEM_PLAIN, "a name that cannot be shown is not shown")
    t.eq(item and item.count, nil)
    t.eq(item and item.quality, nil)
    t.eq(item and item.icon, nil)
    t.ok(ns.Kit.Window({ id = RT().ID, title = "x", children = kids }) ~= nil, "the kit takes the parts")
    local named = RT().ItemLine({ name = "Test Whistle" })
    t.eq(named and named.name, "Test Whistle", "a name alone is enough")
    t.eq(named and named.item, nil)
end

-- The wiring to Nav/TrackerList.lua (A2-18): the tracker lists the route's
-- View (held steps too, with their reason), the current step is the first
-- not held, and the "more" line counts what TL.Rows left out.
local function viewHeld()
    return { kind = "quest", label = "Quests", stops = {
        { label = "Hand in Wolves", turnIn = true, quest = 7, held = "the item is not looted yet",
          place = { map = 1, x = 0.5, y = 0.6 } },
        { label = "Boars", quest = 8, detail = "Boars slain: 2/8", place = { map = 1, x = 0.8, y = 0.6 } },
    } }
end

tests["tracker wiring: the view's held step is listed with its reason, the next is current"] = function(t)
    local rows, more = RT().Rows(viewHeld(), nil, HERE)
    t.eq(#rows, 2)
    t.eq(more, 0)
    local kids = RT().Children(rows, nil, more)
    t.eq(rows[1].current, true, "the route's step first (lead section 770)")
    t.eq(byKey(kids, "waitingHead").text, "Waiting", "the held step sits under its heading (slice 5)")
    local held = byKey(kids, "held1")
    t.eq(held and held.text, "Hand in Wolves")
    t.eq(held and held.sub, "the item is not looted yet", "the reason in plain words, as in the list")
    t.eq(held and held.tone, nil, "a held step is not the current one")
    local now = byKey(kids, "current")
    t.eq(now and now.text, "Boars 2/8", "the count beside the label (A2-18)")
    t.eq(now and now.sub, "Boars slain: 2/8")
    t.eq(now and now.icon, ns.Kit.look.icon[rows[1].icon or ""], "the row's kind mark shows (A2-18)")
    t.eq(held and held.icon, ns.Kit.look.icon.questNotForYou, "a held step shows the not-for-you mark")
    t.eq(now and now.tone, RT().TONE_NOW)
    t.ok(ns.Kit.Window({ id = RT().ID, title = "x", children = kids }) ~= nil, "the kit takes the parts")
end

tests["tracker wiring: no view falls back to the walked route; more counts what is left out"] = function(t)
    local rows = RT().Rows(nil, current(), HERE)
    t.eq(rows and #rows, 3)
    t.eq(rows and rows[1].current, true)
    t.eq(RT().Rows(nil, nil, HERE), nil)
    local long = { stops = {} }
    for i = 1, RT().MAX + 2 do long.stops[i] = { label = "S" .. i, place = { map = 1, x = 0.5, y = 0.5 } } end
    local r2, more = RT().Rows(long, nil, HERE)
    t.eq(#r2, RT().MAX)
    t.eq(more, 2)
    local m = byKey(RT().Children(r2, nil, more), "more")
    t.eq(m and m.text, RT().MORE:format(2))
end

-- Lead section 762: the view is used whenever it has stops or steps that
-- can't be placed (left); the walked route (Current) only when it has
-- neither, as Flow's tracker listed its blocked goals with an empty plan
-- (Modules/Nav/RouteTracker.lua:504-519). Fails before: an empty view fell
-- back to Current, which carries no left list.
tests["tracker wiring: an empty route with steps that can't be placed lists them"] = function(t)
    local view = { stops = {}, left = { { label = "Kill Hogger", quest = 9, why = "no place known" } } }
    local rows = RT().Rows(view, current(), HERE)
    t.eq(rows and #rows, 1)
    t.eq(rows and rows[1] and { rows[1].label, rows[1].left }, { "Kill Hogger", "no place known" })
    t.eq(rows and rows[1] and rows[1].current, nil, "never the current step")
    local r2 = RT().Rows({ stops = {}, left = {} }, current(), HERE)
    t.eq(r2 and #r2, 3, "neither: the walked route, as before")
end

-- Lazy's CHANGES-1 (lead section 773): a route with only steps that can't
-- be placed has no current step: no "current" line, no TONE_NOW, and no
-- item line. Fails before: currentIndex fell back to the first row.
tests["tracker parts: only steps that can't be placed: none is current, no item line"] = function(t)
    local view = { stops = {}, left = { { label = "Kill Hogger", quest = 9, why = "no place known" },
                                       { label = "Find Bob", why = "no place known" } } }
    local rows = RT().Rows(view, nil, HERE)
    local item = { id = 7001, name = "Test Whistle", count = 1 }
    local kids = RT().Children(rows, item, 0)
    t.eq(byKey(kids, "current"), nil, "no current line")
    t.eq(byKey(kids, "questItem"), nil, "no item line")
    for _, k in ipairs(kids) do
        t.ok(k.tone ~= RT().TONE_NOW, "nothing in the now tone: " .. tostring(k.key))
    end
end

tests["tracker parts: a click hands over the row's stop and place; a left-behind row is clickable (slice 7)"] = function(t)
    local stops = {
        { label = "Boars", quest = 1, objective = 1, detail = "Boars slain: 2/8", place = { map = 1, x = 0.6, y = 0.5 } },
        { label = "Wolves", quest = 2, kind = "pickup", detail = "Pick up from Guard Thom", place = { map = 1, x = 0.7, y = 0.5 } },
    }
    local v = { kind = "quests", label = "Quest route", stops = stops,
        left = { { quest = 3, label = "Far Away", why = "not on this map" } } }
    local rows = RT().Rows(v, nil, HERE)
    local got
    local kids = RT().Children(rows, nil, 0, nil, function(r) got = r end)
    local leftPart = byKey(kids, "left1")
    t.ok(leftPart and type(leftPart.onClick) == "function", "a left-behind row can be clicked (it opens the card)")
    local now = byKey(kids, "current")
    now.onClick()
    t.eq(got and got.index, 1, "the click hands over the row's place: 1, the next step")
    t.eq(got and got.stop, stops[1], "and the row's stop")
end

tests["slice 7: a card that cannot open, or raises, leaves the tracker row's click on the map"] = function(t)
    for _, toggle in ipairs({ function() return false end, function() error("boom") end }) do
        local c = ns.make.fakeClient()
        c.setSaved(ns.id.accountDB, {})
        local k = ns.Kernel({}, c)
        ns.Diag.Start(k)
        local v = current()
        v.left = {}
        k:Module({ name = "tripRoute", provides = { View = function() return v end, Current = function() return v end } })
        k:Module({ name = "stepCard", provides = { Toggle = toggle } })
        local api = RT().Declare(k)
        k:Boot()
        c.fire("ADDON_LOADED", ns.id.addon)
        c.fire("PLAYER_LOGIN")
        c.fire("PLAYER_ENTERING_WORLD")
        api.Open()
        c.kitClick(RT().ID, "current")
        t.ok(c.mapsShown ~= nil and #c.mapsShown > 0, "the map opens, as in slice 5")
    end
end

tests["tracker parts: a mark by kind, and the count beside the label (A2-18)"] = function(t)
    local v = { kind = "quests", label = "Quest route", stops = {
        { label = "Boars", quest = 1, objective = 1, detail = "Boars slain: 2/8", place = { map = 1, x = 0.6, y = 0.5 } },
        { label = "A Letter Home", quest = 2, turnIn = true, detail = "Turn in: Marshal Dunn", place = { map = 1, x = 0.8, y = 0.6 } },
        { label = "Sell Junk", kind = "sell", detail = "Sell", place = { map = 1, x = 0.9, y = 0.6 } },
    }, left = {} }
    local rows = RT().Rows(v, nil, HERE)
    local kids = RT().Children(rows, nil, 0)
    local now = byKey(kids, "current")
    t.eq(now and now.text, "Boars 2/8", "an objective's count sits beside its label")
    t.eq(now and now.icon, ns.Kit.look.icon.questLater, "an objective's mark")
    local nxt = byKey(kids, "next1")
    t.eq(nxt and nxt.text, "A Letter Home", "no count: the label alone")
    t.eq(nxt and nxt.icon, ns.Kit.look.icon.questInLog, "a turn-in's mark")
    local third = byKey(kids, "next2")
    t.eq(third and third.text, "Sell Junk", "a row with neither reads as before")
    t.eq(third and third.icon, nil, "and shows no mark")
end

-- FLOW-PARITY A2-18 (lead section 1144, Zen's RECHECK NIT at f74a2fcc;
-- lead ruling A2-18 l3): a quest's item line shows once per quest, under
-- its first row; the current row's line is that one line for the current
-- quest. UI/RouteTracker.lua RT.Children shown[quest] :292-330.
tests["tracker parts A2-18: a quest's item line once per quest"] = function(t)
    local lantern = { name = "Test Lantern" }
    local rows = {
        { label = "A", quest = 1, dist = "1 yd" },
        { label = "B", quest = 7, item = lantern, dist = "2 yd" },
        { label = "C", quest = 7, item = lantern, dist = "3 yd" },
        { label = "D", quest = 1, item = { name = "Test Whistle" }, dist = "4 yd" },
    }
    local kids = RT().Children(rows, { name = "Test Whistle" })
    local items = {}
    for _, part in ipairs(kids) do
        if part.kind == "itemLine" then items[#items + 1] = part.key .. "=" .. tostring(part.name) end
    end
    t.eq(items, { "questItem=Test Whistle", "questItem2=Test Lantern" },
        "the current quest's line under the current row; quest 7's under its first row; no repeats")
end

return tests
