local _, ns = ...
-- Intro play (FLOW-PARITY F-21, the Zen slice; lead section 1122; Zen-3's
-- PLAN F-21; Flow Modules/Splash.lua b657e6e5:60-63 I.SpinAngle, :65-111,
-- :149-156): where the login intro stands, t seconds into its play, for
-- whoever draws it on the arrow (UI/Arrow.lua listens to UI/LoginIntro.lua's
-- LI.EVENT: the lead's). Pure: no frame, no clock read.
--
--   N.IntroAt(t, show, tail, spins) -> { phase, spin, nameAlpha }
--     t       seconds since the play began (before 0: 0; not a number: done)
--     show    the spinning (or still) part, seconds; tail: the settle after
--     spins   whole turns of the ring over `show` (LI.EVENT's spins), or
--             false / 0 for the short, still one
--     phase   "spin" while t < show, "settle" until show + tail, then "done"
--     spin    the ring's angle in radians: Flow's ease-out, 1 - (1 - u)^3
--             of the turns, u = t / show; spins whole turns from the end of
--             the show on, so the ring stops where it began. 0 when still.
--     nameAlpha  0 to 1 over N.INTRO_FADE_IN, then 1, then down to 0 over
--             N.INTRO_FADE_OUT once the show is over
-- Flow's numbers are first values (N.INTRO_SPINS, N.INTRO_SHOW,
-- N.INTRO_TAIL; UI/LoginIntro.lua LI.Times gives the ones used); the look
-- is Muse's to change. Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav

N.INTRO_SPINS = 6
N.INTRO_SHOW = 3.2
N.INTRO_TAIL = 1.4
N.INTRO_FADE_IN = 0.6
N.INTRO_FADE_OUT = 0.4

local TWO_PI = 2 * math.pi

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function clamp(v)
    if v < 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

function N.IntroAt(t, show, tail, spins)
    if not finite(t) or not finite(show) or not finite(tail) or show < 0 or tail < 0 then
        return { phase = "done", spin = 0, nameAlpha = 0 }
    end
    if t < 0 then t = 0 end
    local turns = 0
    if finite(spins) and spins > 0 then turns = spins end
    local phase = "done"
    if t < show then
        phase = "spin"
    elseif t < show + tail then
        phase = "settle"
    end
    local spin = 0
    if turns > 0 then
        local u = 1
        if show > 0 then u = clamp(t / show) end
        spin = turns * TWO_PI * (1 - (1 - u) ^ 3)
        if u >= 1 then spin = turns * TWO_PI end
    end
    local alpha
    if t < show then
        alpha = clamp(t / N.INTRO_FADE_IN)
    else
        alpha = clamp(1 - (t - show) / N.INTRO_FADE_OUT)
    end
    return { phase = phase, spin = spin, nameAlpha = alpha }
end
