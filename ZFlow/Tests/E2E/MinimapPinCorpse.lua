local _, ns = ...

-- FLOW-PARITY A1-14, the corpse pin (lead sections 1068, 1071; Flow
-- Modules/Nav/Nav.lua b657e6e5:4547-4575 N:ShowCorpse, the pin at
-- :4568-4570): while you run back as a ghost, the one minimap pin sits on
-- your corpse, in the arrow's corpse red, its words "Your corpse". Before
-- release, with the corpse on another map, or alive, the pin is as before.
-- MyBuddy's c91de094 (a second pin frame) is not carried; the pin itself
-- moves. On the whole add-on with a fake client: map 1411 is 1000 x 1000
-- yards, the player at (0.5, 0.5), north up. Made-up places.
-- Fails before: the pin stayed on your waypoint.

local tests = {}
local Pin = ns.MinimapPin

local MAP = 1411
local EPS = 1e-6
local ROUND = { size = 140, radius = 100, rotates = false }

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, {})
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setClass("WARRIOR"); c.setFaction("Horde"); c.setLevel(20)
    c.setMinimap(ROUND)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function look(c) c.advance(1, 10) end

local function pin(c)
    local name = tostring(ns.id.addon) .. "MinimapPin"
    for _, h in ipairs(c.minimapPins or {}) do
        if type(h.spec) == "table" and h.spec.name == name then return h end
    end
    return nil
end

local function near(a, b) return type(a) == "number" and math.abs(a - b) < EPS end

-- ------------------------------------------------------------------ pure
tests["minimap pin A1-14: the corpse comes before your waypoint and the arrow's step"] = function(t)
    if type(Pin.CORPSE) ~= "string" then return t.ok(false, "no Pin.CORPSE") end
    local corpse = { map = MAP, x = 0.4, y = 0.4 }
    local way = { map = MAP, x = 0.6, y = 0.6 }
    local step = { map = MAP, x = 0.7, y = 0.7 }
    local at, source = Pin.Target(way, step, false, corpse)
    t.eq({ at, source }, { corpse, Pin.CORPSE })
    at, source = Pin.Target(way, step, false, nil)
    t.eq({ at, source }, { way, "waypoint" }, "no corpse: as before")
    at, source = Pin.Target(nil, step, false, { map = MAP })
    t.eq({ at, source }, { step, "step" }, "a corpse with no spot is no corpse")
end

tests["minimap pin A1-14: the corpse is the arrow's corpse red"] = function(t)
    if type(Pin.CORPSE) ~= "string" then return t.ok(false, "no Pin.CORPSE") end
    local r, g, b = Pin.Colour(Pin.CORPSE, 300)
    local er, eg, eb = ns.RouteColor.Of({ state = "corpse" }, 300)
    t.eq({ r, g, b }, { er, eg, eb })
    t.ok(r ~= nil, "a colour")
end

tests["minimap pin A1-14: the corpse spot is read only as a ghost with a spot on this map"] = function(t)
    if type(Pin.CorpseOf) ~= "function" then return t.ok(false, "no Pin.CorpseOf") end
    local c = ns.make.fakeClient()
    c.setZone(1, MAP)
    c.setDead(true); c.setGhost(false); c.setCorpse(MAP, 0.4, 0.5)
    t.eq(Pin.CorpseOf(c), nil, "not released: the body is where you stand")
    c.setGhost(true)
    t.eq(Pin.CorpseOf(c), { cont = 1, map = MAP, x = 0.4, y = 0.5 })
    c.setCorpse(false)
    t.eq(Pin.CorpseOf(c), nil, "on another map")
    t.eq(Pin.CorpseOf(nil), nil)
end

-- ------------------------------------------------------------------- e2e
tests["minimap pin A1-14: a ghost's pin moves to the corpse, red, said as Your corpse"] = function(t)
    if type(Pin.CORPSE) ~= "string" then return t.ok(false, "no Pin.CORPSE") end
    local c, addon = boot()
    c.slashes[ns.id.slash]("way 52 47")
    look(c)
    local h = pin(c)
    if not h then return t.ok(false, "a pin for the waypoint") end
    local said = {}
    function h.info(kind, label) said[#said + 1] = { kind, label } end
    t.ok(near(h.x, 14) and near(h.y, 21), "on the waypoint first")
    local pins = #c.minimapPins
    -- Dead, not released: as before.
    c.setDead(true); c.setGhost(false); c.setCorpse(MAP, 0.48, 0.53)
    look(c)
    t.ok(near(h.x, 14) and near(h.y, 21), "not released: still the waypoint")
    -- A ghost: 20 yards west, 30 yards south.
    c.setGhost(true)
    look(c)
    t.ok(near(h.x, -14) and near(h.y, -21), "on the corpse: " .. tostring(h.x) .. ", " .. tostring(h.y))
    local last = addon.use(Pin.NAME).Last()
    local source, lr, lg, lb
    if type(last) == "table" then source, lr, lg, lb = last.source, last.r, last.g, last.b end
    t.eq(source, Pin.CORPSE)
    local er, eg, eb = ns.RouteColor.Of({ state = "corpse" }, 36)
    t.eq({ lr, lg, lb }, { er, eg, eb }, "the corpse red")
    t.eq(said[#said], { Pin.CORPSE, ns.Arrow.CORPSE_LABEL }, "its words")
    t.eq(ns.Arrow.CORPSE_LABEL, "Your corpse")
    -- The corpse on another map: the waypoint again.
    c.setCorpse(false)
    look(c)
    t.ok(near(h.x, 14) and near(h.y, 21), "no corpse spot: the waypoint")
    -- Alive again.
    c.setCorpse(MAP, 0.48, 0.53); c.setDead(false); c.setGhost(false)
    look(c)
    t.ok(near(h.x, 14) and near(h.y, 21), "alive: the waypoint")
    t.eq(#c.minimapPins, pins, "no second pin made")
end

return tests
