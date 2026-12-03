-- Fault 10 restoration, slice 3: the cooldown row stands down. The
-- standalone group of faces (Separate) and the one big face (Combined)
-- retire, and cooldowns.place with them: the cooldown sweep and the
-- seconds live on the Flow button's face (slice 1) and on the deck
-- (slice 4) instead. What stays in Rotation/Cooldowns.lua is the
-- readings the face and the deck use: CD.Text (the bare seconds),
-- CD.Tracked (the tracked set), CD.Order (soonest first). Over the
-- fake client in a kernel of the module's own, the driver stood in
-- for. Not tested in game.
local _, ns = ...

local tests = {}

local CD = ns.Cooldowns
local D = ns.RotationDriver

local SMITE, RENEW = 585, 139
local IDS = { ["Smite"] = SMITE, ["Renew"] = RENEW, ["Power Word: Fortitude"] = 1243 }

local function view()
    return { pack = true, snapshot = nil, attrs = { ok = true, button = {
        { attr = "type", value = "spell" }, { attr = "spell", value = "Smite" },
        { attr = "*type-ctrl", value = "spell" }, { attr = "*spell-ctrl", value = "Renew" },
    } } }
end

local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {})
    c.setSaved(ns.id.charDB, {})
    c.setClass("PRIEST"); c.setLevel(20); c.setDead(false); c.setCombat(false)
    c.setScreen(1000, 768)
    for name, id in pairs(IDS) do
        c.setSpellId(name, id)
        c.setSpell(id, { known = true, usable = true })
        c.setSpellCooldown(id, false)
        c.setSpellTexture(id, "tex:" .. name)
    end
    if opts.before then opts.before(c) end
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    k:Module({ name = D.NAME, settings = {
        { key = D.SETTING, scope = "account", type = "bool", default = false, label = "Rotation", group = "combat" },
        { key = "flowButton.layout", scope = "account", type = "choice", choices = { "separate", "combined" },
          default = "separate", label = "Button layout", group = "combat" },
    } })
    CD.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    k.settings:set(D.SETTING, true)
    if opts.mode then k.settings:set("flowButton.layout", opts.mode) end
    c.advance(2, 20)
    return c, k
end

local function offer(c, k)
    k.bus:emit(D.EVENT, view())
    c.advance(2, 20)
end

tests["cooldowns retired: a spell on cooldown makes no face, in either layout"] = function(t)
    local c, k = boot()
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    c.setSpellCooldown(RENEW, true); c.setSpellCooldownLeft(RENEW, 5)
    offer(c, k)
    t.eq(#c.cooldownFaces, 0, "separate: the group stands down — no face is made")
    local c2, k2 = boot({ mode = "combined" })
    c2.setSpellCooldown(SMITE, true); c2.setSpellCooldownLeft(SMITE, 30)
    offer(c2, k2)
    t.eq(#c2.cooldownFaces, 0, "combined: no big face either")
    t.eq(k.problems:count(), 0)
    t.eq(k:ModuleState(CD.NAME), "started")
end

tests["cooldowns retired: the place row is gone"] = function(t)
    local _, k = boot()
    t.eq(k.settings:row("cooldowns.place"), nil, "cooldowns.place is not declared any more")
end

tests["cooldowns retired: the readings the face and the deck use stay"] = function(t)
    t.eq(CD.Text(30), "30")
    t.eq(CD.Text(4.3), "4.3")
    t.eq(CD.Text(1.5), nil)
    local rows = CD.Order({
        { kind = "spell", id = 1, left = 30 },
        { kind = "spell", id = 2, left = 5 },
    })
    t.eq({ rows[1].id, rows[2].id }, { 2, 1 }, "soonest first")
    local stub = {
        spellId = function(name) return IDS[name] end,
        class = function() return "PRIEST" end,
    }
    local tracked = CD.Tracked(stub, view())
    t.eq(#tracked, 2, "the tracked set still reads the plan")
    t.eq(tracked[1], { kind = "spell", id = SMITE, first = true })
end

return tests
