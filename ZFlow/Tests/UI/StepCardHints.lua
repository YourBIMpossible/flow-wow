-- FLOW-PARITY A1-10 (b) (lead section 1144; Zen's RECHECK at f74a2fcc;
-- Flow b657e6e5 Modules/Nav/Nav.lua:3734-3745, :4101-4108): the details
-- drawer's travel hints, after the air lines: the travel spell or mount
-- line (Nav/TravelAdvice.lua T.Advice) and then the hearthstone line
-- (Nav/HearthAdvice.lua H.Hearth), each for the drawer's own step, through
-- the modules' LineFor(place). Nav/StepDetail.lua SD.Rows gives "hint" rows
-- from opts.hints. Flow's ride hint is not here: Z-Flow's rides list is
-- legacy's own table (Nav/Rides.lua N.RIDES) and the ride already becomes
-- the arrow's step itself (Nav/Travel.lua TravelVia). "Along the way" waits
-- on C-20. Whole add-on kernel on a fake client; made-up stops and lines.
-- Not tested in game.
-- Red before the code: SD.Rows gives no hint rows and the drawer asks
-- neither module.
local _, ns = ...
local tests = {}

local M = ns.StepCard
local ID = "stepCard"

local function step(over)
    local s = {
        label = "Red Silk Bandanas", title = "Scout Riell's bandanas",
        quest = 101, place = { map = 1436, x = 0.42, y = 0.71 }, kind = "trip",
    }
    for key, v in pairs(over or {}) do s[key] = v end
    return s
end

-- hints: { travel = line or nil, hearth = line or nil } for stand-in
-- travelAdvice and hearthAdvice modules (each provides LineFor(place)), or
-- nil for neither module.
local function boot(view, hints)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setScreen(1920, 1080)
    c.setQuestLog({})
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    k:Module({
        name = "tripRoute",
        provides = { First = function() end, View = function() return view end },
        start = function() end,
    })
    if hints then
        k:Module({ name = "travelAdvice", provides = { LineFor = function() return hints.travel end },
                   start = function() end })
        k:Module({ name = "hearthAdvice", provides = { LineFor = function() return hints.hearth end },
                   start = function() end })
    end
    local api = M.Declare(k, ns.diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return c, api
end

local function keepTree(c)
    local last
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        if id == ID then last = tree end
        local h = real(id, tree, extra)
        if id == ID and type(h) == "table" and type(h.update) == "function" then
            local update = h.update
            h.update = function(now)
                last = now
                return update(now)
            end
        end
        return h
    end
    return function() return last end
end

local function partOf(tree, key)
    local found
    ns.Kit.Each(tree, function(p) if p.key == key then found = p end end)
    return found
end


local TRAVEL = "Teleport: Stormwind would save about 6 minutes."
local HEARTH = "Your hearthstone would save about 4 minutes."

tests["drawer hints A1-10 (b): the step data gives hint rows after the air lines"] = function(t)
    local SD = ns.Nav.StepDetail
    local rows = SD.Rows({ stops = { step(), step({ label = "Next", quest = 102 }) } },
        { air = { from = "Stormwind", to = "Sentinel Hill" }, hints = { TRAVEL, HEARTH } })
    local kinds = {}
    for i, r in ipairs(rows) do kinds[i] = r.kind end
    t.eq({ kinds[1], kinds[2], kinds[3], kinds[4] }, { "title", "air", "hint", "hint" })
    t.eq({ rows[3].text, rows[4].text }, { TRAVEL, HEARTH }, "travel first, then the hearthstone (Flow's order)")
    local none = SD.Rows({ stops = { step() } }, { hints = {} })
    for _, r in ipairs(none) do t.ok(r.kind ~= "hint", "no hints: no rows") end
end

tests["drawer hints A1-10 (b): the drawer shows the travel and hearthstone lines"] = function(t)
    local cur = step()
    local view = { stops = { cur, step({ label = "Next", quest = 102 }) } }
    local c, api = boot(view, { travel = TRAVEL, hearth = HEARTH })
    local tree = keepTree(c)
    t.eq(api.Toggle(cur, { index = 1 }), true)
    local one, two = partOf(tree(), "dhint1"), partOf(tree(), "dhint2")
    t.eq(one and one.text, TRAVEL)
    t.eq(two and two.text, HEARTH)
end

tests["drawer hints A1-10 (b): no line from either, or no modules: no hint rows"] = function(t)
    local cur = step()
    local view = { stops = { cur, step({ label = "Next", quest = 102 }) } }
    local c, api = boot(view, { hearth = HEARTH })
    local tree = keepTree(c)
    api.Toggle(cur, { index = 1 })
    t.eq(partOf(tree(), "dhint1") and partOf(tree(), "dhint1").text, HEARTH, "only the hearthstone line")
    t.eq(partOf(tree(), "dhint2"), nil)
    local c2, api2 = boot(view, nil)
    local tree2 = keepTree(c2)
    api2.Toggle(cur, { index = 1 })
    t.eq(partOf(tree2(), "dhint1"), nil, "no modules: no hint")
    t.ok(partOf(tree2(), "then") ~= nil, "the rest of the drawer is still there")
end

tests["drawer hints A1-10 (b): the advice modules answer for a place, nil when it has none"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1, 5)
    for _, name in ipairs({ "travelAdvice", "hearthAdvice" }) do
        local m = addon.use(name)
        t.ok(type(m) == "table" and type(m.LineFor) == "function", name .. " provides LineFor")
        if type(m) == "table" and type(m.LineFor) == "function" then
            t.eq(m.LineFor(nil), nil, name .. ": no place, no line")
        end
    end
end

return tests
