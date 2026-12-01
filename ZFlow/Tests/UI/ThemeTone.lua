-- F-23 (lead section 1121): good and bad come from the theme, and the
-- colour-blind setting (layout.arrowPalette) turns them blue and orange.
-- Pure; no game client.
local _, ns = ...

local Theme = ns.KitTheme

local function store(word)
    return { get = function(_, scope, path)
        if scope == "account" and path == "layout.arrowPalette" then return word end
        return nil
    end }
end

local function rgb(word, s)
    local r, g, b = Theme.Tone(word, s)
    return { r, g, b }
end

return {
    ["theme tone: standard good and bad are the theme's green and red"] = function(t)
        t.eq(rgb("good", store("standard")), { Theme.color.good[1], Theme.color.good[2], Theme.color.good[3] })
        t.eq(rgb("bad", store(nil)), { Theme.color.bad[1], Theme.color.bad[2], Theme.color.bad[3] })
        t.eq(rgb("good", nil), { Theme.color.good[1], Theme.color.good[2], Theme.color.good[3] }, "no store: standard")
    end,

    ["theme tone: colour-blind good is blue and bad is orange"] = function(t)
        t.eq(rgb("good", store("colourBlind")), { 0.34, 0.71, 0.91 })
        t.eq(rgb("bad", store("colourBlind")), { 0.84, 0.37, 0 })
    end,

    ["theme tone: any other word has no tone colour"] = function(t)
        t.eq(Theme.Tone("same", store("colourBlind")), nil)
        t.eq(Theme.Tone(nil, nil), nil)
    end,

    ["theme tone: one source with the arrow, a word the arrow does not take is standard"] = function(t)
        -- Twin's CH2 (F-23 r2): the arrow takes only ns.Nav.ArrowPaletteKey's
        -- words, so the tooltips do the same.
        for _, word in ipairs({ "colorblind", "colourblind", "COLOURBLIND", "nonsense" }) do
            t.eq(Theme.ColourBlind(store(word)), false, word)
            t.eq(ns.Nav.ArrowPaletteKey(word), "standard", word .. " at the arrow")
        end
        t.eq(Theme.ColourBlind(store("colourBlind")), true)
        t.eq(ns.Nav.ArrowPaletteKey("colourBlind"), "colourBlind")
    end,

    ["theme tone: a store that throws reads as standard"] = function(t)
        local bad = { get = function() error("no") end }
        t.eq(Theme.ColourBlind(bad), false)
    end,
}
