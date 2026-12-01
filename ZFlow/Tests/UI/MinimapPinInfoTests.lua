local _, ns = ...

-- Tests for the minimap pin's step words (FLOW-PARITY A2-23, data side;
-- lead section 975 item 4): the pin is told the arrow's step kind and label
-- (the arrow's StepKind provide, a LEAD NEED in UI/Arrow.lua, returning
-- family, stepName) through handle.info(kind, label), the hover's words
-- (the drawing is Muse's). Only when both are known and changed; nothing
-- happens without them, or without handle.info. Fails before: no Pin.Info.

local tests = {}

local function Pin() return ns.MinimapPin end

local function handle()
    local h = { said = {} }
    function h.info(kind, label) h.said[#h.said + 1] = { kind, label } end
    return h
end

tests["minimap pin A2-23: the step's kind and label go to the pin once, when known"] = function(t)
    t.eq(type(Pin().Info), "function")
    if type(Pin().Info) ~= "function" then return end
    local h, state = handle(), {}
    t.eq(Pin().Info(h, state, "quest", "Kill Boars"), true)
    t.eq(h.said, { { "quest", "Kill Boars" } })
    t.eq(Pin().Info(h, state, "quest", "Kill Boars"), false, "the same again: not told twice")
    t.eq(Pin().Info(h, state, "vendor", "Sell junk"), true, "a new step: told")
    t.eq(#h.said, 2)
end

tests["minimap pin A2-23: nothing without a kind, a label or handle.info"] = function(t)
    if type(Pin().Info) ~= "function" then return t.ok(false, "no Info") end
    local h, state = handle(), {}
    t.eq(Pin().Info(h, state, nil, "Kill Boars"), false)
    t.eq(Pin().Info(h, state, "quest", nil), false)
    t.eq(Pin().Info(h, state, "", "x"), false)
    t.eq(#h.said, 0)
    t.eq(Pin().Info({}, state, "quest", "Kill Boars"), false, "a pin with no info call")
    t.eq(Pin().Info(nil, state, "quest", "Kill Boars"), false)
    local bad = { info = function() error("boom") end }
    t.eq(Pin().Info(bad, {}, "quest", "Kill Boars"), false, "an info that raises is guarded")
end

tests["minimap pin A2-23: the arrow's StepKind is read guarded"] = function(t)
    if type(Pin().StepOf) ~= "function" then return t.ok(false, "no StepOf") end
    t.eq(Pin().StepOf({ StepKind = function() return "quest", "Kill Boars" end }), { kind = "quest", label = "Kill Boars" })
    t.eq(Pin().StepOf({}), nil, "no StepKind yet")
    t.eq(Pin().StepOf(nil), nil)
    t.eq(Pin().StepOf({ StepKind = function() error("x") end }), nil)
    t.eq(Pin().StepOf({ StepKind = function() return nil, "x" end }), nil, "no kind")
    -- The lead's StepKind (lead-arrow-975 5e18510d, UI/Arrow.lua api.stepKind):
    -- family, stepName, or nil, nil with no step: nothing to say.
    t.eq(Pin().StepOf({ StepKind = function() return nil, nil end }), nil, "no step: nil, nil")
    local h, state = handle(), {}
    local step = Pin().StepOf({ StepKind = function() return nil, nil end })
    if step then Pin().Info(h, state, step.kind, step.label) end
    t.eq(#h.said, 0, "the pin is told nothing")
end

-- Twin N2 on a114: the words go when they no longer fit. Unsay tells the
-- pin nil once, and only when it had words; the next words are told again.
-- Fails before: no Pin.Unsay.
tests["minimap pin A1-14 N2: Unsay clears the words once"] = function(t)
    if type(Pin().Unsay) ~= "function" then return t.ok(false, "no Unsay") end
    local h, state = handle(), {}
    t.eq(Pin().Unsay(h, state), false, "no words: nothing told")
    t.eq(#h.said, 0)
    Pin().Info(h, state, "quest", "Kill Boars")
    t.eq(Pin().Unsay(h, state), true)
    t.eq(h.said[2], {}, "told nil")
    t.eq(Pin().Unsay(h, state), false, "not twice")
    t.eq(Pin().Info(h, state, "quest", "Kill Boars"), true, "the same words again are told")
    local bad = { info = function() error("boom") end }
    local s2 = { info = "x" }
    t.eq(Pin().Unsay(bad, s2), false, "a throwing pin")
    t.eq(s2.info, nil)
end

-- Through the module on the fake's real-shaped handle (h.infoSet):
-- step words, then your waypoint clears them; step words, then hidden
-- clears them. Fails before: the step's words stay on both.
local MAP = 1436
local function boot(arrow, slot)
    local c = ns.make.fakeClient()
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setMinimap({ size = 140, radius = 100, rotates = false })
    local k = { uses = { arrow = arrow } }
    function k.Setting() end
    function k.Module(_, m) k.module = m end
    function k.use(name) return k.uses[name] end
    local api = Pin().Declare(k)
    k.module.start({ client = c, store = { get = function() return slot.v end },
        settings = { get = function() return nil end }, sched = { every = function() end } })
    return api, c, k
end

tests["minimap pin A1-14 N2: your waypoint and a hidden pin keep no step words"] = function(t)
    local on = true
    local arrow = {
        Heading = function()
            if on then return { map = MAP, x = 0.52, y = 0.5 } end
            return nil
        end,
        StepKind = function() return "quest", "Kill Boars" end,
    }
    local slot = {}
    local api, c = boot(arrow, slot)
    api.update()
    local h = c.minimapPins[1]
    t.eq(type(h), "table", "a pin was made")
    if type(h) ~= "table" then return end
    t.eq(h.infoSet, { kind = "quest", label = "Kill Boars" }, "the step's words")
    slot.v = { waypoint = { map = MAP, x = 0.51, y = 0.5 } }
    local r = api.update()
    t.eq(r.source, "waypoint")
    t.eq(h.infoSet, nil, "your waypoint: no step words")
    slot.v = nil
    r = api.update()
    t.eq(r.source, "step")
    t.eq(h.infoSet, { kind = "quest", label = "Kill Boars" }, "back on the step: told again")
    on = false
    r = api.update()
    t.eq(r.shown, false)
    t.eq(h.infoSet, nil, "hidden: no words")
end

return tests
