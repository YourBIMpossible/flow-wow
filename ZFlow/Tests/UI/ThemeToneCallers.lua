-- F-23 (lead section 1121): each tooltip and mark that says good or bad by
-- colour asks the theme, so the colour-blind setting turns them blue and
-- orange. Pure; no game client.
local _, ns = ...

local function store(word)
    return { get = function(_, scope, path)
        if scope == "account" and path == "layout.arrowPalette" then return word end
        return nil
    end }
end
local BLUE, ORANGE = { 0.34, 0.71, 0.91 }, { 0.84, 0.37, 0 }
local function rgb(f, tone, s) local r, g, b = f(tone, s); return { r, g, b } end

return {
    ["theme callers: gear tooltip good and bad follow the colour-blind setting"] = function(t)
        local M = ns.GearTooltipModule
        t.eq(rgb(M.Colour, "good", store("colourBlind")), BLUE)
        t.eq(rgb(M.Colour, "bad", store("colourBlind")), ORANGE)
        t.eq(rgb(M.Colour, "same", store("colourBlind")), { 1, 1, 1 }, "same keeps its white")
        t.eq(rgb(M.Colour, "nonsense", nil), { 0.6, 0.6, 0.6 }, "unknown is none")
    end,
    ["theme callers: gear sets good and bad follow the colour-blind setting"] = function(t)
        local S = ns.GearSets
        t.eq(rgb(S.Colour, "good", store("colourBlind")), BLUE)
        t.eq(rgb(S.Colour, "bad", store("colourBlind")), ORANGE)
    end,
    ["theme callers: disposition tip good follows the colour-blind setting"] = function(t)
        t.eq(rgb(ns.DispositionTip.Colour, "good", store("colourBlind")), BLUE)
    end,
    ["theme callers: group tip has is good and missing is bad"] = function(t)
        local G = ns.GroupTip
        t.eq(rgb(G.Colour, "has", store("colourBlind")), BLUE)
        t.eq(rgb(G.Colour, "other", store("colourBlind")), BLUE)
        t.eq(rgb(G.Colour, "missing", store("colourBlind")), ORANGE)
        t.eq(rgb(G.Colour, "hidden", store("colourBlind")), { 0.7, 0.7, 0.7 })
    end,
    ["theme callers: trader vendor gain is good, as a chat colour too"] = function(t)
        local T = ns.Trader
        t.eq(rgb(T.Colour, "vendor", store("colourBlind")), BLUE)
        t.eq(rgb(T.Colour, "resell", store("colourBlind")), { 1, 0.82, 0 }, "resell keeps its gold")
        t.eq(T.Hex("vendor", store("colourBlind")), "|cff57b5e8")
    end,
    ["theme callers: rotation queue held mark is good"] = function(t)
        t.eq(rgb(ns.RotationQueue.Colour, "held", store("colourBlind")), BLUE)
        t.eq(rgb(ns.RotationQueue.Colour, "advised", store("colourBlind")), { 1, 0.82, 0 })
    end,
}
