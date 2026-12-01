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

return tests
