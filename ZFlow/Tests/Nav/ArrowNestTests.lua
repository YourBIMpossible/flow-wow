local _, ns = ...
-- The profession echo has ONE place (owner correction, 2026-12-01 21:10
-- PST): tucked 12 px under the quest arrow at all times, whatever the
-- angle between the two steps' bearings, turning to its own bearing from
-- that spot -- a second hand under the first. There is no second place a
-- full arrow and a gap below, and nothing switches between places: the
-- slide-out of lead section 476 is removed on the owner's word ("The
-- agreement you and I came to wasn't for them to be so separate. That is
-- a very large difference."). At the quest step's arrival the echo stays
-- tucked and keeps its own bearing: the ring is the quest arrow's, the
-- echo under it still points at its own step.
local N = ns.Nav
local A = ns.Arrow

local W, H = 1000, 800
local DEG = math.pi / 180

local function state(spread, over, questOver, profOver)
    local s = {
        gate = "open", screenW = W, screenH = H, facingKnown = true, spread = spread,
        player = { cont = 1, zone = 10 },
        quest = { hasStep = true, target = { cont = 1, zone = 10 }, distance = 300, textHeight = 24 },
        prof = { hasStep = true, target = { cont = 1, zone = 10 }, distance = 200,
                 bearingKnown = true, textHeight = 12 },
    }
    for k, v in pairs(over or {}) do s[k] = v end
    for k, v in pairs(questOver or {}) do s.quest[k] = v end
    for k, v in pairs(profOver or {}) do s.prof[k] = v end
    return s
end

local function near(t, got, want, msg)
    t.ok(type(got) == "number" and math.abs(got - want) < 1e-6,
        msg .. " (got " .. tostring(got) .. ")")
end

local T = {}

T["nest: one place at every angle between the bearings"] = function(t)
    local qPoint
    for _, deg in ipairs({ 0, 5, 12, 25, 30, 35, 45, 60, 90, 135, 180 }) do
        local v = N.ArrowView(state(deg * DEG))
        local q, p = v.quest, v.prof
        t.eq(p.shown, true, deg .. ": the echo is shown")
        t.eq(p.look, "echo", deg .. ": the same arrow, as an echo")
        t.eq(p.slid, false, deg .. ": never slid out")
        t.eq(p.behind, true, deg .. ": behind the quest arrow, one unit")
        t.eq(p.point[3], q.point[3], deg .. ": same column")
        t.eq(q.point[4] - p.point[4], N.ECHO_NEST, deg .. ": tucked 12 px under, always")
        if qPoint then
            t.eq(q.point[3], qPoint[3], deg .. ": the quest arrow does not move (x)")
            t.eq(q.point[4], qPoint[4], deg .. ": the quest arrow does not move (y)")
        else
            qPoint = q.point
        end
    end
    -- The angle unknown (a bearing missing for a read): still the one place.
    local v = N.ArrowView(state(nil))
    t.eq(v.prof.slid, false, "no spread: never slid out")
    t.eq(v.prof.behind, true, "no spread: behind the quest arrow")
    t.eq(v.quest.point[4] - v.prof.point[4], N.ECHO_NEST, "no spread: tucked 12 px under")
end

T["nest: walking with the angle swaying across the old edge changes nothing"] = function(t)
    -- Two updates a second for 30 seconds of walking; the angle between
    -- the bearings sways 23 to 37 degrees and back every 6 seconds, the
    -- way it does when both targets are off to one side. The state is
    -- threaded the way N.ViewState threads it today (the last answer
    -- handed back in), which is how the switch flipped in game.
    local was, flips, drops = nil, 0, {}
    for i = 0, 60 do
        local deg = 30 + 7 * math.sin(i * 0.5 * 2 * math.pi / 6)
        local v = N.ArrowView(state(deg * DEG, { echoSlid = was }))
        local drop = v.quest.point[4] - v.prof.point[4]
        drops[drop] = true
        if was ~= nil and v.prof.slid ~= was then flips = flips + 1 end
        was = v.prof.slid
    end
    t.eq(flips, 0, "no nested/slid switch in 30 s of swaying (flips counted)")
    t.eq(drops[N.ECHO_NEST], true, "the echo was tucked under")
    local places = 0
    for _ in pairs(drops) do places = places + 1 end
    t.eq(places, 1, "one drop only: the echo never stood anywhere else")
end

T["nest: arrived at the quest step, the echo stays tucked under the ring"] = function(t)
    local v = N.ArrowView(state(90 * DEG, nil, { distance = 5, here = true }))
    t.eq(v.quest.mode, "ring", "the quest arrow is the arrival ring")
    t.eq(v.prof.mode, "arrow", "the echo is still an arrow")
    t.eq(v.prof.shown, true, "the echo is still shown")
    t.eq(v.prof.slid, false, "arrived: never slid out")
    t.eq(v.prof.behind, true, "arrived: behind the quest arrow, one unit")
    t.eq(v.quest.point[4] - v.prof.point[4], N.ECHO_NEST, "arrived: tucked 12 px under")
end

-- The whole path, on the fake client: the player stands on the quest
-- step's place (the turn-in), facing north; the profession step is due
-- east. The echo's turn must be the east turn -- its own bearing -- not
-- the quest arrow's, and the same as when the quest step is far off.
local function boot()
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

T["nest: at the turn-in the echo keeps its own bearing (the full path)"] = function(t)
    local c = boot()
    local prof = { place = { cont = 1, map = 1411, x = 0.8, y = 0.5 }, label = "Mining trainer", on = true }
    local atQuest = { place = { cont = 1, map = 1411, x = 0.5, y = 0.5 }, label = "Turn in" }
    local farQuest = { place = { cont = 1, map = 1411, x = 0.5, y = 0.3 }, label = "Turn in" }

    local src = A.GuideSource(c, {}, { quest = atQuest, prof = prof })
    near(t, src.turns.prof, -math.pi / 2, "arrived: the echo's turn is the east turn, its own bearing")
    t.ok(src.turns.prof ~= 0, "arrived: the echo is not parked on the quest arrow's bearing")
    local v = N.ArrowView(src.view)
    t.eq(v.quest.mode, "ring", "arrived: the quest arrow is the ring")
    t.eq(v.prof.slid, false, "arrived: the echo is not slid out")
    t.eq(v.quest.point[4] - v.prof.point[4], N.ECHO_NEST, "arrived: the echo tucked 12 px under the ring")

    local away = A.GuideSource(c, {}, { quest = farQuest, prof = prof })
    near(t, away.turns.prof, src.turns.prof, "the same east turn with the quest step far off")
end

return T
