-- Fault 10 restoration, slice 5: the marks on the Flow button. A new
-- module (UI/ButtonMarks.lua) owns the four marks' logic — which
-- show, when, with what picture: the crossed-swords combat mark in a
-- fight, the queued next-swing spell's mini-picture, the auto-attack
-- badge (its reading is Rotation/ClickSlots.lua's S.SwingSpec; the
-- hand-off moves here from that module with this slice), and the
-- advice corner, which reports the fight lock once the client's
-- lock piece lands (the view's lock field; absent until then, so the
-- corner stays dark). Every client call is guarded: a client
-- without the mark surfaces is left alone. In a kernel of the
-- module's own. Not tested in game.
local _, ns = ...

local tests = {}
local M = ns.ButtonMarks
local D = ns.RotationDriver

local IDS = { Wrath = 5176, Moonfire = 8921, Maul = 6807 }
local function tex(name) return IDS[name] + 100000 end

local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setClass("DRUID"); c.setLevel(20); c.setDead(false); c.setCombat(false)
    c.setScreen(1000, 768)
    for name, id in pairs(IDS) do
        c.setSpellId(name, id)
        c.setSpellTexture(id, tex(name))
    end
    c.setSpellId("Attack", 6603)
    local badges = {}
    if opts.badge then
        c.swingBadge = function(spec) badges[#badges + 1] = { value = spec } end
    end
    if opts.noMarks then
        c.combatMark, c.queuedMark, c.adviceMark = nil, nil, nil
    end
    if opts.before then opts.before(c) end
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    k:Module({ name = D.NAME, settings = {
        { key = D.SETTING, scope = "account", type = "bool", default = false, label = "Rotation", group = "combat" },
    } })
    local api = M.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    k.settings:set(D.SETTING, true)
    return c, k, api, badges
end

local function last(list) return list[#list] end

tests["button marks: the combat mark follows the fight"] = function(t)
    local c, k = boot()
    k.bus:emit(D.EVENT, { snapshot = { inCombat = true, hostile = true } })
    t.eq(last(c.markCalls.combat).value, true, "in a fight: the crossed swords show")
    k.bus:emit(D.EVENT, { snapshot = { inCombat = false, hostile = false } })
    t.eq(last(c.markCalls.combat).value, false, "out of a fight: they go")
end

tests["button marks: the swing badge is handed over here now"] = function(t)
    local _, k, _, badges = boot({ badge = true })
    k.bus:emit(D.EVENT, { snapshot = { attacking = true, inCombat = true, hostile = true } })
    t.eq(#badges, 1, "one hand-off for the view")
    local spec = badges[1].value
    t.ok(type(spec) == "table", "a spec, not nothing")
    if type(spec) == "table" then t.eq(spec.state, "on", "swinging: the badge is on") end
    k.bus:emit(D.EVENT, { snapshot = { attacking = false, inCombat = false, hostile = false } })
    t.eq(badges[2].value, nil, "nothing to fight: the badge is cleared")
end

tests["button marks: the queued next-swing spell gets its mini-picture"] = function(t)
    local c, k = boot()
    local view = { snapshot = { inCombat = true, hostile = true, current = { Maul = true, Attack = true } },
        suggestion = { spell = "Wrath" } }
    k.bus:emit(D.EVENT, view)
    local spec = last(c.markCalls.queued).value
    t.ok(type(spec) == "table", "a spec for the queued Maul")
    if type(spec) == "table" then
        t.eq(spec.spell, "Maul", "the queued spell (Attack is the badge's, not the mini's)")
        t.eq(spec.texture, tex("Maul"), "its picture")
    end
    view.snapshot.current = { Wrath = true }
    k.bus:emit(D.EVENT, view)
    t.eq(last(c.markCalls.queued).value, nil, "the queued spell is the face itself: no mini")
    view.snapshot.current = nil
    k.bus:emit(D.EVENT, view)
    t.eq(last(c.markCalls.queued).value, nil, "nothing queued: no mini")
end

tests["button marks: the advice corner waits for the fight lock"] = function(t)
    local c, k = boot()
    local view = { snapshot = { inCombat = true, hostile = true }, suggestion = { spell = "Moonfire" } }
    k.bus:emit(D.EVENT, view)
    t.eq(last(c.markCalls.advice).value, nil, "no lock in the view: the corner stays dark")
    view.lock = { held = "Wrath", advised = "Moonfire", how = "shift" }
    k.bus:emit(D.EVENT, view)
    local spec = last(c.markCalls.advice).value
    t.ok(type(spec) == "table", "locked to Wrath while Moonfire is advised: the corner speaks")
    if type(spec) == "table" then
        t.eq(spec.spell, "Moonfire", "the advised spell")
        t.eq(spec.texture, tex("Moonfire"), "its picture")
        t.eq(spec.label, "Shift+", "and how to cast it instead")
    end
    view.lock = { held = "Moonfire", advised = "Moonfire", how = "shift" }
    k.bus:emit(D.EVENT, view)
    t.eq(last(c.markCalls.advice).value, nil, "the advice is what the key holds: nothing to report")
    view.lock = { held = "Wrath", advised = "Moonfire", how = "shift" }
    view.snapshot.inCombat = false
    k.bus:emit(D.EVENT, view)
    t.eq(last(c.markCalls.advice).value, nil, "out of a fight there is no lock to report")
end

tests["button marks: a client without the mark surfaces is left alone"] = function(t)
    local c, k = boot({ noMarks = true })
    k.bus:emit(D.EVENT, { snapshot = { inCombat = true, hostile = true, current = { Maul = true } },
        suggestion = { spell = "Wrath" } })
    t.eq(#c.markCalls.combat, 0, "no calls were made")
    t.eq(k.problems:count(), 0, "and no problem raised: the marks wait for the client piece")
    t.eq(k:ModuleState(M.NAME), "started")
end

tests["button marks: the readings, pure"] = function(t)
    t.eq(M.NAME, "buttonMarks")
    local view = { snapshot = { current = { Maul = true, Attack = true } }, suggestion = { spell = "Wrath" } }
    t.eq(M.QueuedSpell(view), "Maul")
    t.eq(M.QueuedSpell({ snapshot = { current = { Wrath = true } }, suggestion = { spell = "Wrath" } }), nil)
    t.eq(M.QueuedSpell({ snapshot = {} }), nil)
    t.eq(M.QueuedSpell(nil), nil)
end

return tests
