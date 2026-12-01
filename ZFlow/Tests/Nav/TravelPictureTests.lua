-- FLOW-PARITY B-28: the travel spell's or the hearthstone's picture in the
-- arrow's place (Flow b657e6e5 Modules/Nav/TravelIcon.lua :1-60). The Nav
-- side: the action and the step the arrow is given say which picture.
-- Shows only: nothing casts or uses an item. Red before the code.
local _, ns = ...
local N = ns.Nav

local SPELL = { label = "Cast Teleport: Moonglade", text = true, spell = "Teleport: Moonglade", spellId = 18960 }
local NO_ID = { label = "Cast Teleport: Moonglade", text = true, spell = "Teleport: Moonglade" }
local HEARTH = { label = "Hearth to Goldshire", text = true, saves = 400 }

local T = {}

T["travel picture: the action carries the spell's id when the step has one"] = function(t)
    t.eq(N.TravelAction(SPELL, nil, false).id, 18960)
    t.eq(N.TravelAction(NO_ID, nil, false).id, nil)
    t.eq(N.TravelAction({ label = "Cast X", spell = "X", spellId = "7" }, nil, false).id, nil, "an odd id is none")
end

T["travel picture: the arrow's step names the spell's picture"] = function(t)
    local via = N.TravelVia({ label = "Wolves" }, { spell = SPELL })
    t.eq(via.via, "spell")
    t.eq(via.picture, { spell = 18960 })
end

T["travel picture: the hearthstone's picture is the stone's own item"] = function(t)
    t.eq(N.HEARTH_ITEM, 6948)
    local via = N.TravelVia({ label = "Wolves" }, { hearth = HEARTH })
    t.eq(via.via, "hearth")
    t.eq(via.picture, { item = 6948 })
end

T["travel picture: no id, a walk, or another way is no picture"] = function(t)
    t.eq(N.TravelVia({ label = "Wolves" }, { spell = NO_ID }).picture, nil)
    local step = { label = "Wolves" }
    t.eq(N.TravelVia(step, { spell = SPELL }, true), step, "walking: the step itself")
    t.eq(N.TravelVia(step, { ride = { label = "Ride the tram" } }).picture, nil)
end

return T
