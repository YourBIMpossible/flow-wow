local _, ns = ...

-- FLOW-PARITY B-04 (lead section 1101; Zen-3's PLAN B-04, from-zen RESULTS
-- ~:13149-13156; Flow Modules/Nav/Gates.lua b657e6e5:173-197 keeps a gate
-- as one world point { cont, wx, wy, a, b }): the gates a player imports
-- from Flow (Import/FromFlow.lua :214, nav.gates -> learned.places.gates)
-- are world points, and N.GateStep reads only map shares (ax, ay, bx, by),
-- so every imported gate was skipped. N.GateFromWorld turns one into
-- shares through client.mapCorners of maps a and b, once, at load, with a
-- converted mark; with no corners the entry is left as it is, unused, and
-- nothing is guessed. Made-up corners and gate.
-- Fails before: there is no N.GateFromWorld and nothing converts.

local N = ns.Nav
local T = {}

-- Mulgore (1412): 1000 x 1000 world yards at 0,0. Thunder Bluff (1456):
-- 200 x 200 at 400,200. One gate at world 450,250 on continent 1.
local MULGORE, BLUFF = 1412, 1456
local CM = { cont = 1, ox = 0, oy = 0, ex = 1000, ey = 0, sx = 0, sy = 1000 }
local CB = { cont = 1, ox = 400, oy = 200, ex = 600, ey = 200, sx = 400, sy = 400 }
local function gate() return { cont = 1, wx = 450, wy = 250, a = MULGORE, b = BLUFF } end

local function near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end

-- ------------------------------------------------------------------ pure
T["gate from world B-04: a world gate becomes shares on both maps, marked"] = function(t)
    if type(N.GateFromWorld) ~= "function" then return t.ok(false, "no N.GateFromWorld") end
    local g = gate()
    local out, why = N.GateFromWorld(g, CM, CB)
    t.ok(type(out) == "table", "converted: " .. tostring(why))
    if type(out) ~= "table" then return end
    t.ok(near(out.ax, 0.45) and near(out.ay, 0.25), "Mulgore's side: " .. tostring(out.ax) .. ", " .. tostring(out.ay))
    t.ok(near(out.bx, 0.25) and near(out.by, 0.25), "Thunder Bluff's side: " .. tostring(out.bx) .. ", " .. tostring(out.by))
    t.eq({ out.a, out.b, out.cont, out.wx, out.wy, out.converted }, { MULGORE, BLUFF, 1, 450, 250, true })
    t.eq(g, gate(), "the entry handed in is not changed")
    -- Once is enough: a converted entry comes back as it is.
    local again, why2 = N.GateFromWorld(out, CM, CB)
    t.eq(again, out, "idempotent")
    t.eq(why2, "already")
end

T["gate from world B-04: no corners, another continent or off the map: nothing guessed"] = function(t)
    if type(N.GateFromWorld) ~= "function" then return t.ok(false, "no N.GateFromWorld") end
    local out, why = N.GateFromWorld(gate(), nil, CB)
    t.eq({ out, why }, { nil, "no corners" })
    out, why = N.GateFromWorld(gate(), CM, nil)
    t.eq({ out, why }, { nil, "no corners" })
    local far = { cont = 0, ox = 0, oy = 0, ex = 1000, ey = 0, sx = 0, sy = 1000 }
    out, why = N.GateFromWorld(gate(), CM, far)
    t.eq({ out, why }, { nil, "another continent" })
    local g = gate()
    g.wx = 2000   -- outside Thunder Bluff
    out, why = N.GateFromWorld(g, CM, CB)
    t.eq({ out, why }, { nil, "off the map" })
    out, why = N.GateFromWorld({ a = MULGORE, b = BLUFF }, CM, CB)
    t.eq({ out, why }, { nil, "not a world gate" })
end

-- ------------------------------------------------------------------- e2e
local function boot(account, corners)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, account)
    c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setLevel(10)
    c.setZone(1, MULGORE); c.setPosition(MULGORE, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MULGORE, 1000, 1000); c.setMapSize(BLUFF, 200, 200)
    if corners ~= false then
        c.setMapCorners(MULGORE, CM); c.setMapCorners(BLUFF, CB)
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1, 4)
    return c, addon
end

T["gate from world B-04 e2e: an imported gate leads Mulgore -> Thunder Bluff from the first minute"] = function(t)
    if type(N.GateFromWorld) ~= "function" then return t.ok(false, "no N.GateFromWorld") end
    local c, addon = boot({ learned = { places = { gates = { gate() } } } })
    local step = addon.use("gates").Step({ map = BLUFF })
    t.ok(type(step) == "table" and type(step.place) == "table", "a gate step with a place")
    if type(step) == "table" and type(step.place) == "table" then
        t.eq(step.kind, "gate")
        t.eq(step.place.map, MULGORE)
        t.ok(near(step.place.x, 0.45) and near(step.place.y, 0.25), "at the gate on Mulgore")
    end
    local kept = c.saved(ns.id.accountDB).learned.places.gates
    t.eq(kept[1].converted, true, "saved converted")
    -- A second login converts nothing: the list comes back as it was saved.
    local c2, addon2 = boot(c.saved(ns.id.accountDB))
    local again = c2.saved(ns.id.accountDB).learned.places.gates
    t.eq(again, kept, "nothing converted twice")
    t.eq(addon2.use("gates").Count(), 1)
end

T["gate from world B-04 e2e: no corners: no error, the gate left as it was"] = function(t)
    if type(N.GateFromWorld) ~= "function" then return t.ok(false, "no N.GateFromWorld") end
    local c, addon = boot({ learned = { places = { gates = { gate() } } } }, false)
    local mine = 0
    for _, pr in ipairs(addon.problems:list()) do
        if pr.owner == N.Gates.NAME then mine = mine + 1 end
    end
    t.eq(mine, 0, "no error from the gates")
    local kept = c.saved(ns.id.accountDB).learned.places.gates
    t.eq(kept[1], gate(), "unchanged, unused")
    local step = addon.use("gates").Step({ map = BLUFF })
    t.ok(type(step) ~= "table" or step.text == true, "no gate step from a guess")
end

-- Twin's N1 (lead section 1105): corners not read yet at the first sample
-- (a map not loaded) do not end the session's try; once they come back,
-- the gate converts. Fails before: the once-a-session mark was set before
-- any corners were read, so the gate stayed unused all session.
T["gate from world B-04 e2e: corners that come back later still convert the gate"] = function(t)
    if type(N.GateFromWorld) ~= "function" then return t.ok(false, "no N.GateFromWorld") end
    local c, addon = boot({ learned = { places = { gates = { gate() } } } }, false)
    t.eq(c.saved(ns.id.accountDB).learned.places.gates[1], gate(), "no corners yet: unchanged")
    c.setMapCorners(MULGORE, CM); c.setMapCorners(BLUFF, CB)
    c.advance(1, 4)
    local kept = c.saved(ns.id.accountDB).learned.places.gates[1]
    t.eq(kept.converted, true, "converted once the corners came")
    local step = addon.use("gates").Step({ map = BLUFF })
    t.ok(type(step) == "table" and type(step.place) == "table", "a gate step with a place")
end

-- Twin's CHANGES on 9240a906 (lead section 1110): a gate whose maps never
-- give corners is not asked about for ever: after Gates.WAIT_CAP waiting
-- passes the session stops trying. The gates module alone on a kernel, so
-- every mapCorners call counted is its own.
-- Fails before: each sample asked again, all session long.
T["gate from world B-04 r3: maps that never give corners stop being asked after the cap"] = function(t)
    if type(N.Gates.WAIT_CAP) ~= "number" then return t.ok(false, "no Gates.WAIT_CAP") end
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { learned = { places = { gates = { gate() } } } })
    c.setSaved(ns.id.charDB, {})
    c.setZone(1, MULGORE); c.setPosition(MULGORE, 0.5, 0.5)
    local asked = 0
    c.mapCorners = function() asked = asked + 1; return nil end
    local k = ns.Kernel({}, c)
    N.Gates.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    local passes = N.Gates.WAIT_CAP + 5
    c.advance(N.Gates.EVERY * passes, passes * 2)
    local first = asked
    t.ok(first > 0, "asked while waiting")
    t.ok(first <= 2 * N.Gates.WAIT_CAP, "at most two asks a pass up to the cap: " .. first)
    c.advance(N.Gates.EVERY * passes, passes * 2)
    t.eq(asked, first, "no more asks after the cap")
    t.eq(N.Gates.WAIT_CAP, 20)
end

return T
