local _, ns = ...

-- Owner addition (2026-12-01 21:24 PST): "Is there a way to have
-- checkboxes on items that may be saved or sold? I've been seeing
-- greens being sold that I may not want, or not being sold that I may
-- want." The per-item choice is upstream Flow's own machinery
-- (Modules/Items/Disposition.lua: D.Choice / D.SetChoice /
-- D.ChoiceVerdict): saved per character as sell.mine = "sell" | "keep",
-- decided by the yourChoice rule first. Z-Flow's import already lands
-- it at settings.sell.mine; these tests pin the verdicts in Z-Flow's
-- Disposition, with Z-Flow's fact guards: a sell choice never speaks
-- for a quest item or for what a merchant cannot buy (those rules say
-- why instead), and never for what the player's goals hold.
--
-- Fails before: choices.sell is not read at all — a sell-ticked green
-- decides "keep" (no rule matched), and Choices (UI/SellList.lua) does
-- not surface the saved mine map.

local D = ns.Disposition
local tests = {}

local function ctx(sell, keep, extra)
    local c = { choices = { sell = sell or {}, keep = keep or {}, never = {} } }
    if type(extra) == "table" then
        for k, v in pairs(extra) do c[k] = v end
    end
    return c
end

tests["choice: a keep tick keeps even junk, and the reason names the choice"] = function(t)
    local d = D.Decide({ key = 7, count = 3, quality = 0, sellPrice = 4 }, ctx(nil, { [7] = true }))
    t.eq(d.action, "keep", "ticked keep: kept")
    t.eq(d.rule, "yourChoice", "by the choice rule")
    t.ok(d.reason ~= nil and d.reason:find("you chose to keep it", 1, true) ~= nil,
        "the reason names the tick: " .. tostring(d.reason))
end

tests["choice: a sell tick sells a green no rule covers"] = function(t)
    local d = D.Decide({ key = 8, count = 1, quality = 2, sellPrice = 55 }, ctx({ [8] = true }))
    t.eq(d.action, "sell", "ticked sell: sold though no rule covers a plain green")
    t.eq(d.rule, "yourChoice", "by the choice rule")
    t.eq(d.reason, "you chose to sell it", "the reason names the tick")
end

tests["choice: a sell tick on a quest item does not sell it - the quest rule says why"] = function(t)
    local d = D.Decide({ key = 9, count = 1, quality = 0, sellPrice = 9, classID = 12 }, ctx({ [9] = true }))
    t.eq(d.action, "keep", "a quest item stays, tick or not")
    t.eq(d.rule, "quest", "the quest rule speaks")
    t.eq(d.reason, "quest item", "the why-line is the quest one, unchanged")
end

tests["choice: a sell tick on what a merchant cannot buy does not sell it"] = function(t)
    local d = D.Decide({ key = 10, count = 1, quality = 1, sellPrice = 0 }, ctx({ [10] = true }))
    t.eq(d.action, "keep", "price 0 and not a grey: not sold")
    t.eq(d.rule, "unsellable", "the unsellable rule speaks")
    t.eq(d.reason, "can't be sold to a merchant", "the why-line is unchanged")
end

tests["choice: a sell tick on a grey follows upstream's verdict (a grey can be sold)"] = function(t)
    local d = D.Decide({ key = 11, count = 1, quality = 0, sellPrice = 0 }, ctx({ [11] = true }))
    t.eq(d.action, "sell", "upstream ChoiceVerdict: quality 0 sells even at price 0")
    t.eq(d.rule, "yourChoice", "by the choice rule")
end

tests["choice: a sell tick does not sell what the goals hold"] = function(t)
    local grants = { Held = function(_, key) if key == 12 then return 2 end return 0 end }
    local d = D.Decide({ key = 12, count = 2, quality = 2, sellPrice = 30 },
        ctx({ [12] = true }, nil, { grants = grants }))
    t.eq(d.action, "keep", "fully held: kept")
    t.eq(d.rule, "held", "the held rule speaks, not the tick")
end

tests["choice: no tick, no choice - the rules decide as before"] = function(t)
    local d = D.Decide({ key = 13, count = 1, quality = 2, sellPrice = 55 }, ctx())
    t.eq(d.action, "keep", "an unticked green is kept (no rule matched)")
    t.eq(d.rule, nil, "no rule")
end

return tests
