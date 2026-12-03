-- Fault 10 restoration, slice 4: the deck stands on the Flow button.
-- Until now the modifier queue placed its four icons from the
-- rotation icon's saved place; the icon is retired (slice 1), and the
-- original's deck chains off the one button. These cases pin the
-- deck at the Flow button's own place and size (following both when
-- they change), and the cooldown sweep and seconds on a deck icon —
-- the cooldowns the retired row used to carry (slice 3). The harness
-- is Tests/UI/RotationQueue.lua's, with the Flow button's two rows
-- stood in for by a stub module of its name. Not tested in game.
local _, ns = ...

local U = ns.RotationQueue
local Q = ns.Queue
local D = ns.RotationDriver
local FB = ns.FlowButton
local tests = {}

local CLASS = "TESTCLASS"
local IDS = { Wrath = 5176, Moonfire = 8921, Starfire = 2912, Rejuvenation = 774,
    ["Entangling Roots"] = 339, Maul = 6807, Pounce = 9005 }
local function tex(name) return IDS[name] + 100000 end

local function pack()
    return {
        spells = { Wrath = { evidence = "test" } },
        lists = { default = { { spell = "Wrath", target = true, reason = "Wrath" } } },
        keys = { none = { key = "Wrath" } },
    }
end

local function row()
    return { key = "Wrath", shift = "Moonfire", ctrl = "Starfire", alt = "Rejuvenation", more = "Entangling Roots" }
end
local function plan()
    return { states = { [0] = row(), [1] = { key = "Maul", shift = "Wrath" },
        [ns.Rotation.STEALTH_STATE] = { key = "Pounce", ctrl = "Moonfire" } } }
end

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    for name, id in pairs(IDS) do
        c.setSpellId(name, id)
        c.setSpellTexture(id, tex(name))
    end
    c.setSaved(ns.id.accountDB, opts.saved or {})
    c.setSaved(ns.id.charDB, {})
    c.setDead(false)
    c.setClass(CLASS)
    c.setScreen(1024, 768)
    c.setForm(0)
    if opts.before then opts.before(c) end
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    D.Declare(k, { [CLASS] = pack() })
    ns.RotationIcon.Declare(k)
    -- The Flow button's rows, stood in for: the deck reads the place
    -- and the size from them, as it reads the real module's in game.
    k:Module({ name = FB.NAME, settings = {
        { key = FB.LAYOUT, scope = "account", type = "table", path = FB.PATH, label = "Flow button position" },
        { key = FB.SCALE, scope = "account", type = "number", default = 1, label = "Flow button size" },
    } })
    local api = U.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    k.settings:set(D.SETTING, true)
    return k, c, api
end

local function view(spell)
    local v = {
        snapshot = { form = 0, inCombat = false, hostile = true },
        keys = { plan = plan(), stealthForm = 3 },
    }
    if spell then v.suggestion = { spell = spell } end
    return v
end
local function give(k, v) k.bus:emit(D.EVENT, v) end

-- The points the deck should stand at for a button at `point` of
-- `size`, by the queue's own geometry.
local function want(point, size)
    local side = Q.FitSide(point, size, Q.Side(point, size, 1024), 1024)
    return Q.Clamp(Q.Place(point, size, side), 1024, 768)
end

tests["deck on the button: at the Flow button's default place and size"] = function(t)
    local k, c = start()
    give(k, view(nil))
    local points = want(FB.DEFAULT_POINT, FB.SIZE)
    for i = 1, 4 do t.eq(c.slotIcons[i].point, points[i], "slot " .. i .. " stands off the button") end
end

tests["deck on the button: it follows the button's saved place"] = function(t)
    local k, c = start()
    local point = { "CENTER", "CENTER", 200, 0 }
    k.settings:set(FB.LAYOUT, point)
    give(k, view(nil))
    local points = want(point, FB.SIZE)
    for i = 1, 4 do t.eq(c.slotIcons[i].point, points[i], "slot " .. i .. " moved with the button") end
end

tests["deck on the button: it follows the button's size"] = function(t)
    local k, c = start()
    local point = { "CENTER", "CENTER", 200, 0 }
    k.settings:set(FB.LAYOUT, point)
    give(k, view(nil))
    k.settings:set(FB.SCALE, 1.5)
    give(k, view(nil))
    local points = want(point, 78)
    for i = 1, 4 do t.eq(c.slotIcons[i].point, points[i], "slot " .. i .. " re-placed at the bigger size") end
end

tests["deck on the button: a deck spell on cooldown gets its sweep and its seconds"] = function(t)
    local k, c = start()
    c.setSpellCooldown(IDS.Moonfire, true)
    c.setSpellCooldownLeft(IDS.Moonfire, 30)
    give(k, view(nil))
    local shift = c.slotIcons[1]
    t.eq(shift.sweep, { kind = "spell", id = IDS.Moonfire }, "the sweep on the Shift icon")
    t.eq(shift.secondsText, "30", "its seconds in the middle")
    local ctrl = c.slotIcons[2]
    t.eq(ctrl.sweep, nil, "Starfire is ready: no sweep")
    t.eq(ctrl.secondsText, nil, "and no seconds")
    c.setSpellCooldown(IDS.Moonfire, false)
    c.setSpellCooldownLeft(IDS.Moonfire, 0)
    give(k, view(nil))
    t.eq(shift.sweep, nil, "ready again: the sweep is gone")
    t.eq(shift.secondsText, nil, "and the seconds with it")
end

return tests
