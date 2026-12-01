local _, ns = ...

-- FLOW-PARITY A1-17 (lead sections 1050 to 1052), after legacy Flow's
-- Modules/Nav/Nav.lua (the fork's main d78839f7) :2376-2384: arrived at a
-- quest step, when a creature of it has its nameplate on screen, the arrow
-- says that creature's name.
-- Forever keeps plate positions from add-ons, so the arrow does not turn
-- toward it (Flow's own pointing stops itself there at the first try,
-- N:VisibleTarget :2233-2256); the name is all that carries over. Z-Flow's
-- arrow names it only once you have arrived, as Flow's.
--
-- The name comes from UI/PlateQuests.lua's There (the plates in view, your
-- quest log and your own Questie). This file hands the arrow its step with
-- the name on it; the arrow's hook and its line (Arrow.THERE_TEXT) are the
-- lead's (UI/Arrow.lua, after the questItems and mobHopStep hooks).
--
--   PT.Declare(k, diag) -> api
--   api.With(step) -> a copy of step with there = the creature's name, or
--     the step itself when none is in view, it is a turn-in, it has no
--     quest, or the plate read is not there. Never changes the step handed
--     in. Read only: nothing is targeted, clicked or cast.
-- Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local PT = {}
N.PlateThere = PT

PT.NAME = "plateThere"
PT.PLATES = "plateQuests"

function PT.Declare(k)
    local api = {}

    local function plates()
        if type(k.use) ~= "function" then return nil end
        local ok, pq = pcall(k.use, PT.PLATES)
        if ok and type(pq) == "table" and type(pq.There) == "function" then return pq end
        return nil
    end

    function api.With(step)
        if type(step) ~= "table" or step.turnIn == true or type(step.quest) ~= "number" then return step end
        local pq = plates()
        if pq == nil then return step end
        local ok, name = pcall(pq.There, step)
        if not ok or type(name) ~= "string" or name == "" then return step end
        local out = {}
        for key, v in pairs(step) do out[key] = v end
        out.there = name
        return out
    end

    k:Module({
        name = PT.NAME,
        needs = {},
        provides = { With = function(step) return api.With(step) end },
    })
    return api
end

ns.plateThere = PT.Declare(ns, ns.diag)
