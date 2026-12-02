-- Owner fault 2, SECOND reopening (2026-12-01 21:42 PST, batch-21
-- install): under the arrows the profession errand stack is STILL drawn —
-- "Buy 12 Bronze Bar at the auction house / Cooking: train the next rank /
-- Buy 1 Bruiseweed at the auction house / Fishing: gather / Mining: gather /
-- 4474 yd E, about 11 min". That is the profession step's label, one line
-- for each OTHER profession's next step, and the shared distance: the
-- shape UI/Arrow.lua's GuideSource draws from a step's `also` list (lead
-- section 416 item 2). The fault2-r2 fix removed the producers it found,
-- but the draw path itself still renders any `also` lines a step carries,
-- stacked under the arrow. The settled design is one purple chevron for
-- the nearest profession step; the other professions' errands belong in
-- the Professions window and the step card, never stacked on screen.
-- These tests pin the draw path shut: whatever a profession step carries
-- in `also`, none of it is drawn; the step's own lines (its label, its own
-- "what to look for" line, how far it is) still draw, and the echo still
-- stands. The main step's own text block is agreed design and untouched.
local _, ns = ...

local A = ns.Arrow

local function start()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setScreen(1024, 768)
    c.setZone(1, 1411)
    c.setFacing(0)
    c.setPosition(1411, 0.5, 0.5)
    c.setMapSize(1411, 1000, 500)
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    A.Start(k, d)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return c
end

local ERRANDS = { "Cooking: train the next rank", "Buy 1 Bruiseweed at the auction house",
                  "Fishing: gather", "Mining: gather" }

local function profStep()
    return { label = "Buy 12 Bronze Bar at the auction house", on = true,
             place = { cont = 1, map = 1411, x = 0.8, y = 0.5 },
             look = "Look for an auctioneer, in a city.",
             also = { "Cooking: train the next rank", "Buy 1 Bruiseweed at the auction house",
                      "Fishing: gather", "Mining: gather" } }
end

return {
    ["prof wall fault: no other profession's errand line is drawn under the arrow"] = function(t)
        local c = start()
        local out = A.GuideSource(c, {}, { prof = profStep() })
        t.eq(out.lines.prof, { "Buy 12 Bronze Bar at the auction house",
                               "Look for an auctioneer, in a city.", "300 yd E" },
            "the step's own label, its own look line, and how far — nothing else")
        for _, line in ipairs(ERRANDS) do
            local drawn = false
            for _, got in ipairs(out.lines.prof or {}) do if got == line then drawn = true end end
            t.eq(drawn, false, "not drawn: " .. line)
        end
        t.ok(out.view.prof ~= nil, "the echo still stands")
    end,

    ["prof wall fault: the same for a quest step carrying errand lines"] = function(t)
        local c = start()
        local step = profStep()
        step.label = "Turn in: Maggran Earthbinder"
        local out = A.GuideSource(c, {}, { quest = step })
        for _, line in ipairs(ERRANDS) do
            local drawn = false
            for _, got in ipairs(out.lines.quest or {}) do if got == line then drawn = true end end
            t.eq(drawn, false, "not drawn: " .. line)
        end
    end,

    ["prof wall fault: a profession step with no errand lines keeps its own words"] = function(t)
        local c = start()
        local step = profStep()
        step.also = nil
        local out = A.GuideSource(c, {}, { prof = step })
        t.eq(out.lines.prof, { "Buy 12 Bronze Bar at the auction house",
                               "Look for an auctioneer, in a city.", "300 yd E" })
    end,
}
