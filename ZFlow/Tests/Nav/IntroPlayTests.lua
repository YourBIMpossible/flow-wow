local _, ns = ...

-- FLOW-PARITY F-21, the Zen slice (lead section 1122; Zen-3's PLAN F-21,
-- from-zen RESULTS ~:13582-13645; Flow Modules/Splash.lua b657e6e5:60-63
-- I.SpinAngle, :65-111, :149-156): the pure half of playing the login
-- intro on the arrow. N.IntroAt gives, at t seconds into the play, its
-- phase, the ring's spin (ease-out, ending on a whole turn) and the name's
-- alpha; the arrow styles turn the ring by m.spin and leave out the ball
-- with m.noBall; the intro's status line can be read again
-- (LoginIntro api.Status), from the route's View only. The drawing that
-- listens is UI/Arrow.lua, the lead's. Flow's numbers as first values.
-- Fails before: there is no Nav/IntroPlay.lua, no m.spin, no m.noBall, no
-- api.Status.
local tests = {}
local N = ns.Nav

local function near(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6 end
local TWO_PI = 2 * math.pi

tests["intro play F-21: the phases, the ease-out spin ending on whole turns, the name's alpha"] = function(t)
    if type(N.IntroAt) ~= "function" then return t.ok(false, "no N.IntroAt") end
    t.eq({ N.INTRO_SPINS, N.INTRO_SHOW, N.INTRO_TAIL }, { 6, 3.2, 1.4 }, "Flow's numbers, as first values")
    local a = N.IntroAt(0, 3.2, 1.4, 6)
    t.eq(a.phase, "spin")
    t.ok(near(a.spin, 0), "no turn at the start")
    t.ok(near(a.nameAlpha, 0), "the name fades in")
    local last = -1
    for i = 1, 31 do
        local at = N.IntroAt(i * 0.1, 3.2, 1.4, 6)
        t.ok(at.spin >= last, "the spin only goes on: " .. tostring(at.spin))
        last = at.spin
    end
    local s = N.IntroAt(3.2, 3.2, 1.4, 6)
    t.eq(s.phase, "settle")
    t.ok(near(s.spin, 6 * TWO_PI), "six whole turns at the end of the show")
    local mid = N.IntroAt(1.6, 3.2, 1.4, 6)
    t.ok(mid.spin > 3 * TWO_PI, "easing out: more than half the turns by half the time")
    t.ok(near(N.IntroAt(1.0, 3.2, 1.4, 6).nameAlpha, 1), "in after 0.6 s")
    t.ok(near(N.IntroAt(3.4, 3.2, 1.4, 6).nameAlpha, 0.5), "out over 0.4 s after the show")
    t.ok(near(N.IntroAt(3.7, 3.2, 1.4, 6).nameAlpha, 0), "gone")
    local done = N.IntroAt(4.6, 3.2, 1.4, 6)
    t.eq(done.phase, "done")
    t.ok(near(done.spin, 6 * TWO_PI))
end

tests["intro play F-21: the short one never spins; bad times are taken as none"] = function(t)
    if type(N.IntroAt) ~= "function" then return t.ok(false, "no N.IntroAt") end
    for _, at in ipairs({ 0, 0.5, 1.0, 1.3, 2 }) do
        t.ok(near(N.IntroAt(at, 1.0, 0.6, false).spin, 0), "still at " .. at)
    end
    t.eq(N.IntroAt(1.2, 1.0, 0.6, false).phase, "settle")
    t.eq(N.IntroAt(1.7, 1.0, 0.6, false).phase, "done")
    t.eq(N.IntroAt(-1, 3.2, 1.4, 6).phase, "spin", "before the start: the start")
    t.eq(N.IntroAt(0 / 0, 3.2, 1.4, 6).phase, "done", "no time read: done, nothing drawn for ever")
    t.eq(N.IntroAt(1, nil, nil, 6).phase, "done", "no show or tail: done")
end

-- ---------------------------------------------------------- arrow styles
local function motion(arrived)
    local m = N.ArrowMotion()
    N.ArrowAim(m, { snap = true, colour = { 0.2, 0.4, 0.8 }, arrived = arrived })
    return m
end

-- Twin's CHANGES on 1017ad7e: a line is { x1, y1, x2, y2, ... }
-- (Nav/ArrowStyles.lua line()), not l[1], l[2]; both ends are read.
local function linesOf(s)
    local out = {}
    for i = 1, s.nl do
        local l = s.lines[i]
        out[#out + 1] = { l.x1, l.y1, l.x2, l.y2 }
    end
    return out
end

-- The same lines within a tolerance, so -0 and 0 (and a whole turn's
-- rounding) count as the same place.
local function sameLines(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        for j = 1, 4 do
            if not near(a[i][j], b[i][j]) then return false end
        end
    end
    return true
end

tests["intro play F-21: the ring turns by m.spin, the same dots, turned"] = function(t)
    if type(N.IntroAt) ~= "function" then return t.ok(false, "no N.IntroAt") end
    local m0 = motion(true)
    local still = linesOf(N.ArrowShapes("3d", m0, nil, 0))
    local m1 = motion(true)
    m1.spin = TWO_PI / 32
    local turned = linesOf(N.ArrowShapes("3d", m1, nil, 0))
    t.eq(#turned, #still, "the same number of pillars")
    t.ok(#still > 0, "the ring has pillars")
    t.ok(not sameLines(turned, still), "turned")
    local m2 = motion(true)
    m2.spin = TWO_PI * 6
    t.ok(sameLines(linesOf(N.ArrowShapes("3d", m2, nil, 0)), still), "whole turns: where it started")
end

tests["intro play F-21: m.noBall leaves out the ball; the flat arrow turns by m.spin"] = function(t)
    if type(N.IntroAt) ~= "function" then return t.ok(false, "no N.IntroAt") end
    local with = N.ArrowShapes("3d", motion(true), nil, 0)
    local mb = motion(true)
    mb.noBall = true
    local without = N.ArrowShapes("3d", mb, nil, 0)
    t.ok(without.nd < with.nd, "fewer dots without the ball: " .. with.nd .. " -> " .. without.nd)
    t.eq(without.nl, with.nl, "the pillars stay")
    local f0 = linesOf(N.ArrowShapes("flat", motion(false), nil, 0))
    local mf = motion(false)
    mf.spin = math.pi / 2
    local f1 = linesOf(N.ArrowShapes("flat", mf, nil, 0))
    -- N1: the flat arrow has lines to turn, turns, and comes back after a
    -- whole turn, read by both ends within a tolerance.
    t.ok(#f0 > 0, "the flat arrow has lines")
    t.ok(not sameLines(f0, f1), "the flat arrow turns itself")
    local fw = motion(false)
    fw.spin = TWO_PI
    t.ok(sameLines(linesOf(N.ArrowShapes("flat", fw, nil, 0)), f0), "a whole turn: where it started")
end

-- ------------------------------------------------------------ the status
tests["intro play F-21: the status line read again, from the route's View only"] = function(t)
    local LI = ns.LoginIntro
    local c = ns.make.fakeClient()
    local k = ns.Kernel({}, c)
    local plans, steps = 0, 2
    k:Module({ name = "tripRoute", provides = {
        Plan = function() plans = plans + 1 return { {} } end,
        View = function()
            local stops = {}
            for i = 1, steps do stops[i] = {} end
            return { stops = stops }
        end,
    } })
    local api = LI.Declare(k, nil)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN")
    t.eq(type(api.Status), "function", "api.Status")
    if type(api.Status) ~= "function" then return end
    t.ok(api.Status():find("2 steps ahead", 1, true) ~= nil, api.Status())
    steps = 5
    t.ok(api.Status():find("5 steps ahead", 1, true) ~= nil, "a change shows on the next read: " .. api.Status())
    t.eq(plans, 0, "never plans a route")
end

return tests
