-- Fault 10 restoration, slice 4: the click-slots row stands down.
-- The separately placed, off-by-default row of secure buttons retires;
-- its plan feeds the deck's overlays on the Flow button instead
-- (client work, named in the slice's CLIENT NEEDS). What stays in
-- Rotation/ClickSlots.lua is the plan machinery other modules read —
-- S.Plan (the tracked set reads it), S.Button / S.Rows / S.Signature
-- (the Flow button's key frame adapter) — and the auto-attack badge
-- reading (S.SwingSpec). The module's two settings rows and its diag word
-- retire with the row. In a kernel of the module's own. Not tested
-- in game.
local _, ns = ...

local tests = {}
local S = ns.ClickSlots
local D = ns.RotationDriver

local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setClass("PRIEST"); c.setLevel(20); c.setDead(false); c.setCombat(false)
    c.setScreen(1000, 768)
    c.setSpellId("Smite", 585)
    c.setSpell(585, { known = true, usable = true })
    c.setSpellCooldown(585, false)
    local badges = {}
    if opts.badge then
        c.swingBadge = function(spec) badges[#badges + 1] = spec end
    end
    if opts.before then opts.before(c) end
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    k:Module({ name = D.NAME, settings = {
        { key = D.SETTING, scope = "account", type = "bool", default = false, label = "Rotation", group = "combat" },
    } })
    local diag = { commands = {}, help = {} }
    S.Declare(k, diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    k.settings:set(D.SETTING, true)
    c.advance(2, 20)
    return c, k, diag, badges
end

local function planView()
    return { pack = true, snapshot = { attacking = true, inCombat = true, hostile = true },
        attrs = { ok = true, button = {
            { attr = "type", value = "spell" }, { attr = "spell", value = "Smite" },
        } } }
end

tests["click slots retired: a plan view makes no row of buttons"] = function(t)
    local c, k = boot()
    k.bus:emit(D.EVENT, planView())
    c.advance(2, 20)
    t.eq(#c.clickRows, 0, "no click row is made: the row stands down")
    t.eq(k:ModuleState(S.NAME), "started")
    t.eq(k.problems:count(), 0)
end

tests["click slots retired: its settings rows and its diag word are gone"] = function(t)
    local _, k, diag = boot()
    -- The retired keys and word, named literally: the module's
    -- constants for them retire with the row.
    t.eq(k.settings:row("rotation.clickSlots"), nil, "rotation.clickSlots is not declared")
    t.eq(k.settings:row("clickSlots.layout"), nil, "clickSlots.layout is not declared")
    t.eq(diag.commands.slots, nil, "the slots diag word is retired with the row")
end

tests["click slots retired: the plan machinery other modules read stays"] = function(t)
    local plan = S.Plan({
        { attr = "type", value = "spell" }, { attr = "spell", value = "Smite" },
        { attr = "*type-ctrl", value = "spell" }, { attr = "*spell-ctrl", value = "Renew" },
    }, nil)
    t.eq(plan.key, { spell = "Smite" })
    t.eq(plan.ctrl, { spell = "Renew" })
    local rows = S.Rows(plan)
    t.ok(#rows > 0, "rows still build for the key frame")
    t.eq(type(S.Signature(plan)), "string")
    t.eq(type(S.Button), "function", "the button adapter the Flow button's key frame uses")
end

tests["click slots retired: the swing badge reading stays, as a reading"] = function(t)
    -- The hand-off to the client moved to UI/ButtonMarks.lua in
    -- slice 5 (it owns the marks now; its tests pin the hand-off).
    -- What stays here is the reading it computes from.
    local c = boot()
    local spec = S.SwingSpec(c, { shown = true, swinging = true, inCombat = true, hostile = true })
    t.ok(type(spec) == "table", "a spec from the reading")
    if type(spec) == "table" then
        t.eq(spec.state, "on", "swinging: the badge is on")
    end
    t.eq(S.SwingSpec(c, { shown = false, swinging = true, inCombat = true, hostile = true }), nil,
        "not shown: no spec")
end

return tests
