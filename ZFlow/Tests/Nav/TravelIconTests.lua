-- Travel icon (S33): N.TravelAction and the per-step "walk there instead".
-- Ported from legacy Flow 0.35.377 Modules/Nav/TravelIcon.lua. Shows only:
-- nothing here casts or uses an item. Not tested in game.
local _, ns = ...

local N = ns.Nav

local SPELL = { label = "Cast Teleport: Moonglade", text = true, spell = "Teleport: Moonglade" }
local LEARN = { label = "Learn Teleport: Moonglade", text = true, spell = "Teleport: Moonglade", learn = true }
local HEARTH = { label = "Hearth to Goldshire", text = true, saves = 400 }

local T = {}

T["action: a known travel spell comes first"] = function(t)
    t.eq(N.TravelAction(SPELL, HEARTH, false), { kind = "spell", spell = "Teleport: Moonglade", text = "Cast Teleport: Moonglade" })
end

T["action: the hearthstone when no spell is a cast away"] = function(t)
    t.eq(N.TravelAction(nil, HEARTH, false), { kind = "hearth", text = "Hearth to Goldshire", saves = 400 })
    t.eq(N.TravelAction(LEARN, HEARTH, false).kind, "hearth", "a spell to learn is not an icon")
end

T["action: nothing to show, or the player chose to walk"] = function(t)
    t.eq(N.TravelAction(nil, nil, false), nil)
    t.eq(N.TravelAction(LEARN, nil, false), nil)
    t.eq(N.TravelAction(SPELL, HEARTH, true), nil)
end

T["skip: per step, set and cleared"] = function(t)
    local skips = {}
    N.TravelSkip(skips, "step:7", true)
    t.eq(skips, { ["step:7"] = true })
    t.eq(N.TravelAction(SPELL, nil, skips["step:7"] == true), nil)
    N.TravelSkip(skips, "step:7", false)
    t.eq(skips, {})
    N.TravelSkip(skips, nil, true)
    t.eq(skips, {}, "no key: nothing")
end

T["advisory: the action names no cast and no item to use"] = function(t)
    local a = N.TravelAction(SPELL, nil, false)
    t.eq(a.type, nil); t.eq(a.item, nil); t.eq(a.macrotext, nil)
end

T["hearth: shown only when the saving is a known number (review d46a60a)"] = function(t)
    t.eq(N.TravelAction(nil, { label = "Use your hearthstone", text = true }, false), nil, "bind place unknown: no saving known")
    t.eq(N.TravelAction(nil, { label = "Hearth to Goldshire", text = true, lands = { map = 1, x = 0.1, y = 0.1 } }, false), nil,
        "other map: how much is not known")
    t.eq(N.TravelAction(nil, { label = "Hearth to Goldshire", text = true, saves = 0 }, false), nil, "saves nothing")
    t.eq(N.TravelAction(nil, { label = "Hearth to Goldshire", text = true, saves = 400 }, false),
        { kind = "hearth", text = "Hearth to Goldshire", saves = 400 })
end

-- B-35 (lead section 1022): the hearth step's cue goes with the action, and
-- TravelVia gives it to the arrow as the step's hint (UI/Arrow.lua draws
-- step.hint). Fails before: no cue on the action, no hint.
T["travel icon B-35: the hearth cue goes with the action and becomes the arrow's hint"] = function(t)
    local hearth = { label = "Hearth to Goldshire", text = true, saves = 300, cue = "about 5 min quicker than walking" }
    local action = N.TravelAction(nil, hearth, false)
    t.eq(action and action.cue, "about 5 min quicker than walking")
    local via = N.TravelVia({ label = "Wolves", place = { map = 1, x = 0.5, y = 0.5 } }, { hearth = hearth }, false)
    t.eq(via and via.hint, "about 5 min quicker than walking")
    t.eq(via and via.label, "Hearth to Goldshire")
end

return T
