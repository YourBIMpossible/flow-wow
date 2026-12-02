local _, ns = ...
-- Z-Flow travel icon (S33): what to show in the arrow's place when the
-- step is a cast away (Nav/TravelSpells.lua) or the hearthstone saves
-- travel (Nav/HearthStep.lua), and the per-step "walk there instead".
-- Ported from legacy Flow 0.35.377 (Modules/Nav/TravelIcon.lua): the
-- owner asked for the spell's icon in place of the arrow "making it clear
-- that is the action and the destination is next", and that it must not
-- look clickable.
--
-- The icon SHOWS ONLY. The action names no cast type, no item and
-- no macro. Drawing it in the arrow frame is UI/Arrow*.lua's (an ARROW
-- NEED in the delivery note). Pure. Not tested in game.
-- Legacy Flow's Flow-key cast IS ported now, on this action's shape:
-- Nav/Travel.lua keeps the current step's action and
-- Rotation/KeyActions.lua puts it on the rotation key under the
-- actions.travel setting (the parity sweep's travel:go item, owner's
-- corrected scope 2026-12-02; this supersedes §143's advisory-only hold
-- for the key). Legacy Flow's Tracker-row button is still not ported.
--
-- N.TravelAction(spellStep, hearthStep, skipped) -> action or nil
--   spellStep   from N.TravelSpellStep (a "learn" step is not an icon)
--   hearthStep  from N.HearthStep
--   skipped     true when the player chose to walk to this step
--   action = { kind = "spell", spell, text, id } or { kind = "hearth", text, saves }
--   id (B-28): the spell's id when the step has a number for it, for its
--   picture; nil otherwise. N.HEARTH_ITEM is the hearthstone's item id,
--   for the stone's picture (Flow b657e6e5 Modules/Nav/TravelIcon.lua).
--   The hearthstone shows only when its saving is a known number above 0
--   (legacy Flow's H:Saves check; review d46a60a): a "bind place unknown"
--   step, or one on another map with no saves, is no icon.
--   The spell comes first, then the hearthstone, as in legacy Flow.
--
-- N.TravelSkip(skips, key, on)  sets or clears skips[key] (this session)
ns.Nav = ns.Nav or {}
local N = ns.Nav

N.HEARTH_ITEM = 6948

function N.TravelAction(spellStep, hearthStep, skipped)
    if skipped then return nil end
    if type(spellStep) == "table" and type(spellStep.spell) == "string" and not spellStep.learn
        and type(spellStep.label) == "string" then
        local id = nil
        if type(spellStep.spellId) == "number" then id = spellStep.spellId end
        return { kind = "spell", spell = spellStep.spell, text = spellStep.label, id = id }
    end
    local saves = type(hearthStep) == "table" and hearthStep.saves or nil
    if type(hearthStep) == "table" and type(hearthStep.label) == "string"
        and type(saves) == "number" and saves == saves
        and saves > 0 and saves ~= math.huge then
        -- B-35: the step's cue (about how long it saves) goes with it.
        return { kind = "hearth", text = hearthStep.label, saves = saves, cue = hearthStep.cue }
    end
    return nil
end

function N.TravelSkip(skips, key, on)
    if type(skips) ~= "table" or key == nil then return end
    skips[key] = on and true or nil
end
