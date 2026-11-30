-- Parity row A1-17 (DISPATCH 966 item 2): at the quest step, when the
-- step's creature has a nameplate in view (Nav/PlateTarget.lua), the
-- arrow's here line says "There: <name>" in place of "you're here". Away
-- from the step the distance line stays. Over the fake client; made-up
-- step. Not seen in game.
-- Red before the code: GuideSource never reads step.there.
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

local function at(x, y, more)
    local step = { place = { cont = 1, map = 1411, x = x, y = y }, label = "Kill wolves" }
    for key, v in pairs(more or {}) do step[key] = v end
    return step
end

local function lines(c, guide) return A.GuideSource(c, {}, guide).lines end

return {
    ["arrow there: at the step with the creature in view, the here line names it"] = function(t)
        local c = start()
        t.eq(lines(c, { quest = at(0.5, 0.5, { there = "There: Grey Wolf" }) }).quest,
            { "Kill wolves", "There: Grey Wolf" })
    end,

    ["arrow there: no creature in view: you're here as before"] = function(t)
        local c = start()
        t.eq(lines(c, { quest = at(0.5, 0.5) }).quest, { "Kill wolves", A.HERE_TEXT })
    end,

    ["arrow there: away from the step the distance stays"] = function(t)
        local c = start()
        t.eq(lines(c, { quest = at(0.5, 0.3, { there = "There: Grey Wolf" }) }).quest,
            { "Kill wolves", "100 yd N" })
    end,

    ["arrow there: the corpse line is not replaced"] = function(t)
        local c = start()
        t.eq(lines(c, { quest = at(0.5, 0.5, { there = "There: Grey Wolf", corpse = true }) }).quest,
            { "Kill wolves", A.CORPSE_HERE })
    end,
}
