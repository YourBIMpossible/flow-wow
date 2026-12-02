local _, ns = ...
-- The profession pointer at its own step (owner report 2026-12-01 19:45
-- PST, against the settled echo design, lead section 476 /
-- from-muse/SECONDARY-ARROW-ECHO.md): the second arrow is the echo -- the
-- same glossy chevron, purple and see-through -- and it stays the echo at
-- its own step. What the shipped code did instead: inside the step's
-- radius, or within N.AT_POINT of its point, N.ProfArrowMode answered
-- "ring" and the pointer's body faded out to the arrival ring alone
-- (UI/Arrow.lua's ArrowAim arrived = mode == "ring"), so near an anvil or
-- a trainer the player saw a faint hollow purple ring floating at the
-- echo's place and no purple chevron anywhere. The arrival ring is the
-- quest arrow's form; the echo has none. These tests pin the contract:
-- at its step the echo is still drawn, as the echo, at the echo's
-- strength; with no bearing to point by, it is off and its lines stand
-- bare, as for any step that cannot point.
local N = ns.Nav

local W, H = 1000, 800
local DEG = math.pi / 180

local function state(spread, profOver)
    local s = {
        gate = "open", screenW = W, screenH = H, facingKnown = true, spread = spread,
        player = { cont = 1, zone = 10 },
        quest = { hasStep = true, target = { cont = 1, zone = 10 }, distance = 300, textHeight = 24 },
        prof = { hasStep = true, target = { cont = 1, zone = 10 }, distance = 200,
                 bearingKnown = true, textHeight = 12 },
    }
    for k, v in pairs(profOver or {}) do s.prof[k] = v end
    return s
end

-- Zone 1411 is 1000 yards wide and 500 tall; the player stands at its
-- middle, (500, 250).
local function link()
    return { [1411] = { x = 0, y = 0, w = 1000, h = 500 }, [1412] = { x = 1000, y = 0, w = 400, h = 400 } }
end

local function standing(facing)
    local c = ns.make.fakeClient()
    c.setZone(1, 1411)
    c.setPosition(1411, 0.5, 0.5)
    c.setFacing(facing)
    return { position = c.position(), zone = c.zone(), facing = c.facing(), link = link() }
end

local function step(zone, x, y, label, radius)
    return { place = { cont = 1, zone = zone, x = x, y = y }, label = label, radius = radius }
end

local T = {}

T["mode: at its own step, able to point, the profession pointer stays the echo"] = function(t)
    t.eq(N.ProfArrowMode(false, true, true), "arrow", "here, can point: arrow, not ring")
    t.eq(N.ProfArrowMode(false, false, true), "arrow", "not here, can point: arrow")
    t.eq(N.ProfArrowMode(false, true, false), "off", "here, cannot point: off")
    t.eq(N.ProfArrowMode(false, false, false), "off", "cannot point: off")
    t.eq(N.ProfArrowMode(true, true, true), "off", "the main step's point still switches it off when asked")
end

T["view, stacked: inside the step's area the echo is drawn as the echo"] = function(t)
    local v = N.ArrowView(state(10 * DEG, { here = true }))
    t.eq(v.prof.shown, true, "shown")
    t.eq(v.prof.mode, "arrow", "mode is arrow, not ring")
    t.eq(v.prof.look, "echo", "still the echo")
    t.eq(v.prof.alpha, N.ECHO_ALPHA, "the echo's strength, not the faint ring's")
    local th = N.ECHO_PALETTE
    t.eq(v.prof.colour[1], th.here[1], "brightest purple r")
    t.eq(v.prof.colour[2], th.here[2], "brightest purple g")
    t.eq(v.prof.colour[3], th.here[3], "brightest purple b")
end

T["view, stacked: on the step's point (under N.AT_POINT) the echo is drawn as the echo"] = function(t)
    local v = N.ArrowView(state(10 * DEG, { distance = 5 }))
    t.eq(v.prof.shown, true, "shown")
    t.eq(v.prof.mode, "arrow", "mode is arrow, not ring")
    t.eq(v.prof.alpha, N.ECHO_ALPHA, "the echo's strength")
end

T["view, separated: at its own step the echo is drawn as the echo"] = function(t)
    local s = state(nil, { here = true })
    s.layout = { arrows = { mode = "separate", points = { prof = { "BOTTOM", "BOTTOM", 0, 300 } } } }
    local v = N.ArrowView(s)
    t.eq(v.prof.shown, true, "shown")
    t.eq(v.prof.mode, "arrow", "mode is arrow, not ring")
    t.eq(v.prof.look, "echo", "still the echo")
    t.eq(v.prof.alpha, N.ECHO_ALPHA, "the echo's strength")
end

T["guide: a profession step five yards away gives the echo, not the ring"] = function(t)
    local i = standing(0)
    i.prof = step(1411, 505, 250)
    local s = N.Guide(i)
    t.eq(s.prof.mode, "arrow", "5 yd: arrow")
    t.eq(s.prof.bearingKnown, true, "it can point")
end

T["guide: a profession step on the very spot cannot point and is off"] = function(t)
    local i = standing(0)
    i.prof = step(1411, 500, 250)
    local s = N.Guide(i)
    t.eq(s.prof.bearingKnown, false, "no bearing on the spot")
    t.eq(s.prof.mode, "off", "off: its lines stand bare")
end

return T
