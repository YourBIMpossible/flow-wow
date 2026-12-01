-- Hearthstone advice (G46, lead DISPATCH section 391 item 2): the words that
-- say when hearthing saves the walk and when to set a new home inn.
-- N.HearthAdvice over hand-written tables. Made-up places, test only.
-- Not tested in game.
local _, ns = ...

local N = ns.Nav

-- Map 1411 is 3000 by 3000 yards. Walking is 7 yards a second.
local SIZE = { w = 3000, h = 3000 }
local TARGET = { map = 1411, x = 0.6, y = 0.5 }
-- The player is 1500 yards (about 214 s) from TARGET; the inn 150 (about 21 s).
local HERE = { map = 1411, x = 0.6, y = 1.0 }
local function bind(more)
    local b = { name = "Goldshire", map = 1411, x = 0.55, y = 0.5 }
    for key, v in pairs(more or {}) do b[key] = v end
    return b
end
local function ask(more)
    local o = { bind = bind(), cooldown = 0, here = HERE, target = TARGET, size = SIZE }
    for key, v in pairs(more or {}) do o[key] = v end
    return o
end

local T = {}

-- The runner has t.ok, t.eq and t.skip only (tools/offline/zflow-run.lua
-- :367-375): a number checked to within a small error, and a field read
-- from what may not be a table, in plain ifs.
local function near(t, got, want, msg)
    t.ok(type(got) == "number" and math.abs(got - want) < 0.001,
        tostring(msg or "near") .. ": got " .. tostring(got) .. ", want " .. tostring(want))
end
local function field(v, key)
    if type(v) == "table" then return v[key] end
    return nil
end

T["hearth advice: the threshold and the words agreed"] = function(t)
    local H = N.HearthAdvice
    t.eq(H.SAVES, 120)
    t.eq(H.CAST, 10)
    t.eq(H.NO_HOME, "Talk to an innkeeper to set your home: then your hearthstone can save you long walks.")
end

T["hearth advice: it saves enough: hearth to the bind place, in minutes"] = function(t)
    -- 214 s walked against 10 s cast and 21 s from the inn: 183 s, 3 minutes.
    local line, why = N.HearthAdvice.Hearth(ask())
    t.eq(why, "hearth")
    t.eq(line, "Hearth to Goldshire: it saves about 3 minutes of walking.")
end

T["hearth advice: it does not save enough: nothing said"] = function(t)
    -- 600 yards away: 86 s walked, 31 s by the stone: 55 s is below 2 minutes.
    local line, why = N.HearthAdvice.Hearth(ask({ here = { map = 1411, x = 0.6, y = 0.7 } }))
    t.eq(line, nil)
    t.eq(why, "near")
    -- far, but the inn is as far from the step as the player is
    line, why = N.HearthAdvice.Hearth(ask({ bind = bind({ x = 0.6, y = 0.0 }) }))
    t.eq(line, nil)
    t.eq(why, "no saving")
end

T["hearth advice: the player's own trip time is used when known"] = function(t)
    -- legs says the walk from the player takes 2100 yards' worth: 300 s.
    local legs = function(a, b, d)
        if a.y > 2000 or b.y > 2000 then return 2100, "exact" end
        return d, nil
    end
    local line = N.HearthAdvice.Hearth(ask({ legs = legs }))
    t.eq(line, "Hearth to Goldshire: it saves about 4 minutes of walking.")
end

T["hearth advice: on cooldown: ready in minutes, only when that changes the advice"] = function(t)
    local line, why = N.HearthAdvice.Hearth(ask({ cooldown = 100 }))
    t.eq(why, "on cooldown")
    t.eq(line, "Your hearthstone is ready in 2 minutes: then hearth to Goldshire to save the walk.")
    -- ready only after the walk is over: no line
    line, why = N.HearthAdvice.Hearth(ask({ cooldown = 1500 }))
    t.eq(line, nil)
    t.eq(why, "on cooldown")
    -- no stone carried (not known): no line, never taken as ready
    line, why = N.HearthAdvice.Hearth(ask({ cooldown = false }))
    t.eq(line, nil)
    t.eq(why, "no stone")
end

T["hearth advice: home not known: talk to an innkeeper"] = function(t)
    local line, why = N.HearthAdvice.Hearth(ask({ bind = {} }))
    t.eq(why, "no home")
    t.eq(line, N.HearthAdvice.NO_HOME)
    -- the name known but not where the inn is: nothing is claimed
    line, why = N.HearthAdvice.Hearth(ask({ bind = { name = "Goldshire" } }))
    t.eq(line, nil)
    t.eq(why, "bind place unknown")
    -- the step is near: no advice about homes at all
    line = N.HearthAdvice.Hearth(ask({ bind = {}, here = { map = 1411, x = 0.6, y = 0.55 } }))
    t.eq(line, nil)
end

local STOPS = { { map = 1411, x = 0.6, y = 0.5 }, { map = 1411, x = 0.62, y = 0.52 }, { map = 1411, x = 0.1, y = 0.1 } }
local INNS = { { name = "Farley", map = 1411, x = 0.6, y = 0.52 } }
local function sizes() return SIZE end

T["hearth advice: set a new home where most of the quests are"] = function(t)
    local H = N.HearthAdvice
    local line, why = H.Home({ bind = bind({ name = "Lakeshire", x = 0.05, y = 0.05 }), inns = INNS,
                               stops = STOPS, size = sizes })
    t.eq(why, "set home")
    t.eq(line, "Set your home at Farley's inn: most of your quests are near it.")
    -- with no home at all, the same advice
    line = H.Home({ bind = {}, inns = INNS, stops = STOPS, size = sizes })
    t.eq(line, "Set your home at Farley's inn: most of your quests are near it.")
end

T["hearth advice: no new home when it is already there, or the quests are spread"] = function(t)
    local H = N.HearthAdvice
    local line, why = H.Home({ bind = bind({ x = 0.601, y = 0.521 }), inns = INNS, stops = STOPS, size = sizes })
    t.eq(line, nil)
    t.eq(why, "home already")
    line, why = H.Home({ bind = bind({ x = 0.05, y = 0.05 }), inns = INNS, size = sizes,
                        stops = { STOPS[1], STOPS[3], { map = 1411, x = 0.9, y = 0.9 } } })
    t.eq(line, nil)
    t.eq(why, "spread")
    line, why = H.Home({ bind = { name = "Lakeshire" }, inns = INNS, stops = STOPS, size = sizes })
    t.eq(line, nil)
    t.eq(why, "bind place unknown")
end

T["hearth advice: the inns seen are the innkeepers among the services"] = function(t)
    local inns = N.HearthAdvice.Inns({
        ["b"] = { name = "Farley", map = 1411, x = 0.6, y = 0.5, kinds = { innkeeper = true } },
        ["a"] = { name = "Smith", map = 1411, x = 0.6, y = 0.5, kinds = { vendor = true } },
        ["c"] = { name = "Bad", map = 1411, x = "no", y = 0.5, kinds = { innkeeper = true } },
    })
    t.eq(inns, { { name = "Farley", map = 1411, x = 0.6, y = 0.5 } })
end

-- FLOW-PARITY B-35 (lead sections 1018, 1022): the one test of whether
-- the stone saves the walk, as seconds, for the chat line and the arrow
-- alike: H.Saving. As Flow's H.Compare (Modules/Hearth.lua:190-198) it must
-- save at least H.SAVES seconds AND at least H.SHARE of the walk. The
-- cooldown is the caller's (the arrow keeps "on cooldown: no step").
-- Fails before: there was no H.Saving and no share rule.
T["hearth advice B-35: H.Saving gives the seconds saved, or why not"] = function(t)
    local H = N.HearthAdvice
    if type(H.Saving) ~= "function" then return t.ok(false, "no H.Saving") end
    t.eq(H.SHARE, 0.25)
    local saves, why = H.Saving(ask())
    t.eq(why, nil)
    near(t, saves, 1500 / 7 - 10 - 150 / 7, "214 s walked, 10 cast, 21 from the inn")
    t.eq(select(2, H.Saving(ask({ here = { map = 1411, x = 0.6, y = 0.7 } }))), "near")
    t.eq(select(2, H.Saving(ask({ bind = bind({ x = 0.6, y = 0.0 }) }))), "no saving")
    t.eq(select(2, H.Saving(ask({ bind = { name = "Goldshire" } }))), "bind place unknown")
    t.eq(select(2, H.Saving({ size = SIZE, here = HERE, bind = bind() })), "no target")
    -- On a 10000-yard map: 9100 yd walked (1300 s), the inn 7000 yd from the
    -- step (1000 s): it saves 290 s, more than 120 s but under a quarter of
    -- the walk (325 s): no saving, as Flow's rule.
    local big = { w = 10000, h = 5000 }
    saves, why = H.Saving({ size = big, target = { map = 1, x = 0.95, y = 0.5 },
        here = { map = 1, x = 0.04, y = 0.5 }, bind = { name = "Far Inn", map = 1, x = 0.25, y = 0.5 } })
    t.eq(saves, nil)
    t.eq(why, "no saving")
    t.eq((H.Hearth({ size = big, cooldown = 0, target = { map = 1, x = 0.95, y = 0.5 },
        here = { map = 1, x = 0.04, y = 0.5 }, bind = { name = "Far Inn", map = 1, x = 0.25, y = 0.5 } })), nil,
        "the chat line follows the same rule")
end

-- B-35: across maps of one continent, through the maps' corners (world
-- yards), as Flow's H:Saves (Hearth.lua:261-275).
T["hearth advice B-35: H.Saving across two maps of one continent"] = function(t)
    local H = N.HearthAdvice
    if type(H.Saving) ~= "function" then return t.ok(false, "no H.Saving") end
    local corners = {
        [1] = { cont = 1, ox = 0, oy = 0, ex = 10000, ey = 0, sx = 0, sy = 5000 },
        [2] = { cont = 1, ox = 10000, oy = 0, ex = 20000, ey = 0, sx = 10000, sy = 5000 },
        [3] = { cont = 2, ox = 0, oy = 0, ex = 10000, ey = 0, sx = 0, sy = 5000 },
    }
    local o = { corners = function(map) return corners[map] end, size = { w = 10000, h = 5000 },
        here = { map = 2, x = 0.9, y = 0.5 }, target = { map = 1, x = 0.5, y = 0.5 },
        bind = { name = "Goldshire", map = 1, x = 0.55, y = 0.5 } }
    local saves = H.Saving(o)
    near(t, saves, 14000 / 7 - 10 - 500 / 7, "14000 yd walked, the inn 500 yd from the step")
    o.here = { map = 3, x = 0.9, y = 0.5 }
    t.eq(select(2, H.Saving(o)), "far unknown", "another continent: not known")
end

return T
