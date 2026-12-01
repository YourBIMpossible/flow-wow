local _, ns = ...

-- Parity row E-60 (lead sections 1046, 1048): a blocked skill-plan step says
-- why. Capped at a rank whose next one the trainer said needs a higher
-- level (char learned.facts.tierSeen, Nav/ProfSeen.lua, from the trainer
-- window the player opened), the profession line says that level, as Flow's
-- SkillPlan.lua :1525-1529 does ("<next tier> needs level <n>"), in our own
-- words. Before, it told the player to open a trainer once more - which
-- they had. Whole add-on on a fake client; made-up places. Not tested in
-- game.
-- Red before the code: there is no N.PROF_WHY_LEVEL, and the line is
-- PROF_WHY_TRAINER.

local tests = {}
local N = ns.Nav

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, { learned = { facts = { profSkill = opts.skill, tierSeen = opts.tierSeen } } })
    c.setScreen(1024, 768)
    c.setZone(1, 1411)
    c.setFacing(0)
    c.setFaction("Horde")
    c.setLevel(opts.level or 8)
    c.setPosition(1411, 0.5, 0.5)
    c.setMapSize(1411, 1000, 500)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function fmt(pattern, ...)
    if type(pattern) ~= "string" then return nil end
    return pattern:format(...)
end

local function lines(c)
    local p = c.arrows[2]
    if type(p) ~= "table" or not p.shown or type(p.lines) ~= "table" then return nil end
    return p.lines
end

local CAPPED = { Mining = { skill = 75, max = 75 } }

tests["prof why E-60: capped, and the next rank needs a level you are not yet: that level is said"] = function(t)
    t.eq(N.PROF_WHY_LEVEL, "%s capped at %d: the next rank needs level %d", "our own words")
    local c = start({ skill = CAPPED, tierSeen = { Mining = { cap = 75, level = 10 } }, level = 8 })
    t.eq(lines(c), { fmt(N.PROF_WHY_LEVEL, "Mining", 75, 10) }, "needs level 10, you are 8")
end

tests["prof why E-60: at that level or past it, or with no trainer word, the trainer line as before"] = function(t)
    local c = start({ skill = CAPPED, tierSeen = { Mining = { cap = 75, level = 10 } }, level = 10 })
    t.eq(lines(c), { fmt(N.PROF_WHY_TRAINER, "Mining", 75, "Mining") }, "level 10: not held by the level")
    local c2 = start({ skill = CAPPED, level = 8 })
    t.eq(lines(c2), { fmt(N.PROF_WHY_TRAINER, "Mining", 75, "Mining") }, "nothing seen at a trainer")
    local c3 = start({ skill = CAPPED, tierSeen = { Mining = { cap = 50, level = 10 } }, level = 8 })
    t.eq(lines(c3), { fmt(N.PROF_WHY_TRAINER, "Mining", 75, "Mining") }, "a word for another cap does not count")
end

return tests
