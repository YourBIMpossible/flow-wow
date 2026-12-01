local _, ns = ...

-- Tests for A1-46: the custom route bar — the route tracker's bottom
-- row, shown only while a custom route is on (Nav/Focus.lua's Active /
-- Titles / Clear, Nav/TripRoute.lua's View().focusWaiting; White's
-- spec-need, 2026-12-01). Pure parts (RT.CustomBar, RT.Children) and
-- the Declare wiring against made-up modules. Not tested in game.

local tests = {}

local function RT() return ns.RouteTracker end

local HERE = { map = 1, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }

local function rows()
    return {
        { label = "Inn", detail = "Inna", dist = "100 yd" },
        { label = "Vendor", dist = "300 yd" },
    }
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

local FACTS = { titles = { "Wolves and Boars", "A Letter Home" }, waiting = false }

tests["custom bar: no facts, no bar; the parts are as today"] = function(t)
    t.eq(RT().CustomBar(nil), nil)
    t.eq(RT().CustomBar("x"), nil)
    local kids = RT().Children(rows())
    t.eq(byKey(kids, "custom"), nil, "no bar without the facts")
    t.eq(kids[#kids].key, "footer", "the footer is the bottom row, as today")
    local kids2 = RT().Children(rows(), nil, 0, nil, nil, nil, nil)
    t.eq(byKey(kids2, "custom"), nil, "no bar with nil facts")
    t.eq(kids2[#kids2].key, "footer")
end

tests["custom bar: the row names the picked lines in order, with a Clear button"] = function(t)
    local bar = RT().CustomBar(FACTS)
    t.eq(bar and bar.kind, "row")
    t.eq(bar and bar.key, "custom")
    t.eq(bar and bar.label, "Custom route: Wolves and Boars, A Letter Home")
    t.eq(bar and bar.onClick, nil, "a click on the text does nothing")
    local control = bar and bar.control
    t.eq(control and control.kind, "button")
    t.eq(control and control.key, "clear")
    t.eq(control and control.text, "Clear")
    t.eq(type(control and control.onClick), "function", "the button is a real button")
    t.ok(ns.Kit.Window({ id = RT().ID, title = "x", children = { bar } }) ~= nil, "the kit takes the bar")
end

tests["custom bar: waiting adds the waiting words; not waiting, none"] = function(t)
    local waiting = RT().CustomBar({ titles = { "Wolves and Boars" }, waiting = true })
    t.eq(waiting and waiting.label,
        "Custom route: Wolves and Boars - waiting: none of its quests can be done here")
    local notWaiting = RT().CustomBar({ titles = { "Wolves and Boars" }, waiting = false })
    t.eq(notWaiting and notWaiting.label, "Custom route: Wolves and Boars")
    local untrue = RT().CustomBar({ titles = { "Wolves and Boars" }, waiting = "yes" })
    t.eq(untrue and untrue.label, "Custom route: Wolves and Boars", "only the data's true waits")
end

tests["custom bar: the tooltip is the title, one line per line, then the two closing lines"] = function(t)
    local bar = RT().CustomBar(FACTS)
    t.eq(bar and bar.tooltip, table.concat({
        "Custom route",
        "Wolves and Boars",
        "A Letter Home",
        "Your route takes only these lines' quests, plus town stops.",
        "Clear empties the list; right-click a step to remove it or its line.",
    }, "\n"))
end

tests["custom bar: odd titles are left out; no titles still gives a row"] = function(t)
    local bar = RT().CustomBar({ titles = { "Alpha", 7, "", true } })
    t.eq(bar and bar.label, "Custom route: Alpha")
    t.eq(bar and bar.tooltip, table.concat({
        "Custom route",
        "Alpha",
        "Your route takes only these lines' quests, plus town stops.",
        "Clear empties the list; right-click a step to remove it or its line.",
    }, "\n"), "the tooltip lists the same titles the row names")
    local bare = RT().CustomBar({})
    t.eq(bare and bare.label, "Custom route")
    t.ok(ns.Kit.Window({ id = RT().ID, title = "x", children = { bare } }) ~= nil, "the kit takes the bare bar")
    local none = RT().CustomBar({ titles = "Wolves" })
    t.eq(none and none.label, "Custom route", "titles that are not a list name nothing")
end

tests["custom bar: in the tracker it is the bottom row, under the footer"] = function(t)
    local kids = RT().Children(rows(), nil, 0, nil, nil, nil, FACTS)
    t.eq(kids[#kids].key, "custom", "the bar is the last part")
    t.eq(kids[#kids - 1].key, "footer", "the skip footer stands above it")
    t.ok(byKey(kids, "current") ~= nil, "the steps are as today")
    t.ok(ns.Kit.Window({ id = RT().ID, title = "x", children = kids }) ~= nil, "the kit takes the parts")
end

tests["custom bar: with no steps the bar still stands"] = function(t)
    local kids = RT().Children(nil, nil, nil, nil, nil, nil, FACTS)
    t.ok(byKey(kids, "empty") ~= nil, "the empty state, as today")
    local bar = byKey(kids, "custom")
    t.eq(bar and bar.label, "Custom route: Wolves and Boars, A Letter Home",
        "a custom route that is on is named even with nothing to list")
    t.ok(ns.Kit.Window({ id = RT().ID, title = "x", children = kids }) ~= nil, "the kit takes the parts")
end

-- The Declare wiring: the facts are read from the focus module and the
-- route's View at each draw; Clear goes through the focus module's own
-- call, and the row is gone on the next draw.
local function bootWiring(focusProvides, viewExtra)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local view = { kind = "run", label = "Trip", stops = {
        { label = "Inn", detail = "Inna", place = { map = 1, x = 0.5, y = 0.6 } },
        { label = "Vendor", place = { map = 1, x = 0.8, y = 0.6 } },
    } }
    if viewExtra then for key, v in pairs(viewExtra) do view[key] = v end end
    local skipped = false
    k:Module({ name = "tripRoute", provides = {
        View = function() return view end,
        Current = function() return view end,
        Skip = function() skipped = true end,
    } })
    if focusProvides then k:Module({ name = "focus", provides = focusProvides }) end
    local api = RT().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return c, api, function() return skipped end
end

local function partOf(c, key)
    local w = c.kitWindows()[RT().ID]
    for _, p in ipairs(w and w.parts or {}) do
        if p.key == key then return p end
    end
    return nil
end

tests["custom bar wiring: shown while a custom route is on; Clear calls the focus module and the row goes"] = function(t)
    local state = { on = true, cleared = false }
    local c, api, skipped = bootWiring({
        Active = function() return state.on end,
        Titles = function() return { "Wolves and Boars", "A Letter Home" } end,
        Clear = function() state.cleared = true; state.on = false; return true end,
    }, { custom = true, focusWaiting = true })
    t.eq(api.Open(), true)
    local bar = partOf(c, "custom")
    t.ok(bar ~= nil, "the bar stands in the window")
    t.eq(bar and bar.kind, "row")
    t.eq(bar and bar.text,
        "Custom route: Wolves and Boars, A Letter Home - waiting: none of its quests can be done here",
        "the waiting words come from the View")
    t.ok(partOf(c, "footer") ~= nil, "the footer is there too")
    t.eq(c.kitClick(RT().ID, "skip"), true, "the skip button takes a click")
    t.eq(skipped(), true, "the skip button still skips with the bar standing")
    t.eq(c.kitClick(RT().ID, "clear"), true, "the Clear button takes a click")
    t.eq(state.cleared, true, "Clear went through the focus module's own call")
    t.eq(partOf(c, "custom"), nil, "the row is gone on the next draw")
end

tests["custom bar wiring: no custom route, no bar"] = function(t)
    local c, api = bootWiring({
        Active = function() return false end,
        Titles = function() return {} end,
        Clear = function() return false end,
    })
    t.eq(api.Open(), true)
    t.eq(partOf(c, "custom"), nil)
    t.ok(partOf(c, "footer") ~= nil, "the tracker is as today")
end

tests["custom bar wiring: no focus module, no bar and no harm"] = function(t)
    local c, api = bootWiring(nil)
    t.eq(api.Open(), true)
    t.eq(partOf(c, "custom"), nil)
    t.ok(partOf(c, "current") ~= nil, "the steps still list")
end

return tests
