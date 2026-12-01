-- Tests for lead DISPATCH section 1010 M4 (ZFlow/UI/MinimapPin.lua): the
-- step pointed at in a list (Nav/RouteHover.lua) in the pin's report as
-- hoverStep; it beats the current step, and leaving it restores the
-- current step. Through the module's own look, with a small kernel and the
-- real RouteHover. Made-up places. Not tested in game.
local _, ns = ...

local Pin = ns.MinimapPin
local H = ns.Nav.RouteHover
local tests = {}

local MAP = 1436

local function client()
    local c = ns.make.fakeClient()
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setMinimap({ size = 140, radius = 100, rotates = false })
    return c
end

local function kernel()
    local k = { uses = {} }
    function k.Setting() end
    function k.Module(_, m) k.module = m end
    function k.use(name) return k.uses[name] end
    k.uses.arrow = { Heading = function() return { map = MAP, x = 0.52, y = 0.5 } end }
    -- The real RouteHover on its own small kernel.
    local hk = {}
    function hk.Module(_, m) hk.module = m end
    local hover = H.Declare(hk)
    hk.module.start({ bus = { emit = function() end } })
    k.uses[H.NAME] = { Hover = hover.Hover, Pointed = hover.Pointed }
    local api = Pin.Declare(k)
    local s = { get = function() return nil end }
    k.module.start({ client = client(), store = { get = function() return nil end }, settings = s,
        sched = { every = function() end } })
    return api, hover
end

tests["minimap pin hover: a step pointed at beats the current step"] = function(t)
    local api, hover = kernel()
    local before = api.update()
    t.ok(math.abs(before.x - 14) < 0.01, "the current step, 20 yd east")
    t.eq(before.hoverStep, nil, "nothing pointed at")
    hover.Hover({ map = MAP, x = 0.5, y = 0.47 })
    local r = api.update()
    t.eq(type(r.hoverStep), "table", "the report has hoverStep")
    if type(r.hoverStep) ~= "table" then return end
    t.ok(math.abs(r.hoverStep.x) < 0.01 and math.abs(r.hoverStep.y - 21) < 0.01, "30 yd north")
    t.eq(r.source, "hover", "the pin stands for the step pointed at")
    t.ok(math.abs(r.pin.x) < 0.01 and math.abs(r.pin.y - 21) < 0.01, "and sits there")
end

tests["minimap pin hover: leaving the row restores the current step"] = function(t)
    local api, hover = kernel()
    hover.Hover({ map = MAP, x = 0.5, y = 0.47 })
    api.update()
    hover.Hover(nil)
    local r = api.update()
    t.eq(r.hoverStep, nil, "no hoverStep")
    t.eq(r.source, "step")
    t.ok(math.abs(r.x - 14) < 0.01 and math.abs(r.y) < 0.01, "back on the current step")
end

return tests
