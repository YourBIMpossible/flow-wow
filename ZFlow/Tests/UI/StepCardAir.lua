-- Parity row A1-10, the missing part (DISPATCH 967 item 2): the details
-- drawer's air route line, after Flow's showPanel (Modules/Nav/Nav.lua:
-- 4184-4185), in our own words (SD.AIR, Zen CHANGES-2 §757), under the
-- title, only when the flights module's way to the step is a flight AND
-- that flight's time is the player's own (Pick's measured, Zen CHANGES-2:
-- an estimated time makes no claim). Nav/StepDetail.lua SD.Rows says it
-- from opts.air; UI/StepCard.lua's drawer reads the flights module.
-- Whole add-on kernel on a fake client; made-up stops and flight points.
-- Not tested in game.
-- Red before the code: SD.Rows has no air row and the drawer passes none.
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

-- flights: the fake flights module's answers: way (what Way gives) and
-- last (what Last gives), or nil for no flights module.
local function boot(view, flights)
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
    if flights then
        k:Module({
            name = "flights",
            provides = {
                Way = function() return flights.way end,
                Last = function() return flights.last end,
                Nodes = function() return nil end,
            },
            start = function() end,
        })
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

local FLIGHT = { kind = "flight", label = "Fly to Sentinel Hill", place = { cont = 0, map = 1436, x = 0.5, y = 0.5 } }

tests["drawer air: the step data says the air route line from opts.air"] = function(t)
    local SD = ns.Nav.StepDetail
    local rows = SD.Rows({ stops = { step(), step({ label = "Next", quest = 102 }) } },
        { air = { from = "Stormwind", to = "Sentinel Hill" } })
    local air = nil
    for _, r in ipairs(rows) do
        if r.kind == "air" then air = r end
    end
    t.eq(air and air.text, ns.Nav.StepDetail.AIR:format("Stormwind", "Sentinel Hill"))
    t.eq(rows[1].kind, "title")
    t.eq(rows[2].kind, "air", "under the title, before the rest (Flow's order)")
    local none = SD.Rows({ stops = { step() } }, { air = { from = "Stormwind" } })
    for _, r in ipairs(none) do t.ok(r.kind ~= "air", "no to: no air line") end
end

tests["drawer air: the drawer shows it when the way to the step is a flight"] = function(t)
    local cur = step()
    local view = { stops = { cur, step({ label = "Next", quest = 102 }) } }
    local c, api = boot(view, { way = FLIGHT, last = { from = "Stormwind", to = "Sentinel Hill", measured = true } })
    local tree = keepTree(c)
    t.eq(api.Toggle(cur, { index = 1 }), true)
    local air = partOf(tree(), "dair")
    t.eq(air and air.text, ns.Nav.StepDetail.AIR:format("Stormwind", "Sentinel Hill"))
end

tests["drawer air: no flight, or no flights module: no air line"] = function(t)
    local cur = step()
    local view = { stops = { cur, step({ label = "Next", quest = 102 }) } }
    local c, api = boot(view, { way = nil, last = { from = "Stormwind", to = "Sentinel Hill", measured = true } })
    local tree = keepTree(c)
    api.Toggle(cur, { index = 1 })
    t.eq(partOf(tree(), "dair"), nil, "walking is quicker: no line, even with an old Last")
    local c2, api2 = boot(view, nil)
    local tree2 = keepTree(c2)
    api2.Toggle(cur, { index = 1 })
    t.eq(partOf(tree2(), "dair"), nil, "no flights module")
    t.ok(partOf(tree2(), "then") ~= nil, "the rest of the drawer is still there")
end

-- Zen CHANGES-2 (§970): our own words, and no claim on an estimated time.
tests["drawer air: the words are our own, not Flow's"] = function(t)
    local AIR = ns.Nav.StepDetail.AIR
    t.eq(AIR, "By air is faster, by your own flight time: %s to %s.")
    t.eq(AIR:find("Quicker by air", 1, true), nil)
end

tests["drawer air: a flight whose time is estimated says nothing"] = function(t)
    local cur = step()
    local view = { stops = { cur, step({ label = "Next", quest = 102 }) } }
    local c, api = boot(view, { way = FLIGHT, last = { from = "Stormwind", to = "Sentinel Hill" } })
    local tree = keepTree(c)
    api.Toggle(cur, { index = 1 })
    t.eq(partOf(tree(), "dair"), nil, "no measured time: no air line")
end

tests["drawer air: Pick says when the flight time was the player's own"] = function(t)
    local F = ns.Nav.Flights
    local nodes = { A = { cont = 0, wx = 0, wy = 0 }, B = { cont = 0, wx = 5000, wy = 0 } }
    local home = { cont = 0, ox = -100, oy = -100, ex = 100, ey = -100, sx = -100, sy = 100 }
    local me, there = { cont = 0, wx = 10, wy = 0 }, { cont = 0, wx = 5000, wy = 10 }
    local own = F.Pick(nodes, me, there, home, function() return 60 end)
    t.ok(type(own) == "table", "a flight is picked")
    if type(own) == "table" then t.eq(own.measured, true, "your own time") end
    local guess = F.Pick(nodes, me, there, home, function() return nil end)
    t.ok(type(guess) == "table", "a flight is picked on an estimate too")
    if type(guess) == "table" then t.eq(guess.measured, nil, "an estimate is not measured") end
end

-- A1-19: the drawer says the flights module's "Flying is quicker" line
-- (Flights.Compare, measured times only) under the air line.
tests["drawer air: the quicker-by-air line follows the air line"] = function(t)
    local cur = step()
    local view = { stops = { cur, step({ label = "Next", quest = 102 }) } }
    local line = "Flying is quicker here: Stormwind to Sentinel Hill takes about 3 min, against about 12 min on foot."
    local c, api = boot(view, { way = FLIGHT,
        last = { from = "Stormwind", to = "Sentinel Hill", measured = true, quicker = line } })
    local tree = keepTree(c)
    api.Toggle(cur, { index = 1 })
    local q = partOf(tree(), "dquicker")
    t.eq(q and q.text, line)
    local c2, api2 = boot(view, { way = FLIGHT, last = { from = "Stormwind", to = "Sentinel Hill", measured = true } })
    local tree2 = keepTree(c2)
    api2.Toggle(cur, { index = 1 })
    t.eq(partOf(tree2(), "dquicker"), nil, "no comparison: no line")
end

return tests
