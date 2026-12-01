local _, ns = ...

-- FLOW-PARITY C-32 (c) (lead sections 1130, 1132; Muse's agreed look,
-- from-muse/MUSE-TO-CLAUDE-C32-C37-LOOKS.md; Flow Modules/Gear/KeepSets.lua
-- b657e6e5 :182-266): the mechanics of the "Keep gear for:" strip under the
-- bags. The strip is shown while the bag window is (the combined frame, else
-- the backpack: one strip), under its bottom edge; one tick per role of the
-- class, named from the class pack; read-only in combat; greyed while the
-- one switch is off; hidden for a one-role class and with its setting off.
-- A click writes the tick as the Flow Seller's does. The drawing is Muse's.
-- Red before: there is no Gear/KeepDock.lua.
local tests = {}

local function D() return ns.GearKeepDock or {} end

local BAG = { l = 100, r = 400, b = 200, t = 600 }
local COMBINED = { l = 50, r = 450, b = 150, t = 650 }

local function boot(char, account)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, account or {})
    c.setSaved(ns.id.charDB, char or {})
    c.setClass("WARRIOR")
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    ns.Reservations.Declare(k)
    ns.SellList.Declare(k)
    local api = D().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1, 5)
    return k, c, api
end

local function names(state)
    local out = {}
    for i, row in ipairs(state.rows or {}) do out[i] = row.name end
    return out
end

tests["keep dock C-32 (c): the strip's state, pure"] = function(t)
    if type(D().State) ~= "function" then return t.ok(false, "no GearKeepDock.State") end
    local roles, labels = { "dps", "tank" }, { dps = "Arms / Fury", tank = "Protection" }
    local base = { on = true, bag = BAG, frame = "ContainerFrame1", roles = roles, names = labels,
                   choices = { tank = true }, switch = true, combat = false }
    local s = D().State(base)
    t.eq(s.shown, true)
    t.eq(s.label, D().LABEL)
    t.eq(s.place, { l = 100, r = 400, t = 200, b = 200 - D().HEIGHT, under = "ContainerFrame1" }, "under the bag")
    t.eq(names(s), { "Arms / Fury", "Protection" }, "one tick per role, named from the pack")
    t.eq({ s.rows[1].checked, s.rows[2].checked }, { false, true })
    t.eq({ s.greyed, s.readOnly, s.rows[1].enabled }, { false, false, true })
    local function with(k, v)
        local o = {}
        for key, val in pairs(base) do o[key] = val end
        o[k] = v
        return D().State(o)
    end
    t.eq(with("bag", nil).shown, false, "no bag window: hidden")
    t.eq(with("on", false).shown, false, "the setting off: hidden")
    t.eq(with("roles", { "dps" }).shown, false, "one role: nothing to choose")
    local grey = with("switch", false)
    t.eq({ grey.shown, grey.greyed, grey.readOnly, grey.rows[2].enabled }, { true, true, true, false },
        "the switch off: shown, greyed")
    local fight = with("combat", true)
    t.eq({ fight.shown, fight.greyed, fight.readOnly, fight.rows[1].enabled }, { true, false, true, false },
        "in combat: shown, read only")
end

tests["keep dock C-32 (c): it follows the bag window, combined first, one strip"] = function(t)
    if type(D().Declare) ~= "function" then return t.ok(false, "no GearKeepDock.Declare") end
    local _, c, api = boot()
    t.eq(api.State().shown, false, "no bag window open")
    c.setFrameRect("ContainerFrame1", BAG)
    c.advance(1, 5)
    local s = api.State()
    t.eq(s.shown, true, "the backpack open")
    t.eq(s.place and s.place.under, "ContainerFrame1")
    t.eq(s.place and s.place.t, BAG.b, "hard against its bottom edge")
    c.setFrameRect("ContainerFrameCombinedBags", COMBINED)
    c.advance(1, 5)
    t.eq(api.State().place.under, "ContainerFrameCombinedBags", "the combined frame first")
    c.setFrameRect("ContainerFrameCombinedBags", nil)
    c.setFrameRect("ContainerFrame1", nil)
    c.advance(1, 5)
    t.eq(api.State().shown, false, "hidden with the bags")
end

tests["keep dock C-32 (c): a click writes the Seller's tick; not in combat or greyed"] = function(t)
    if type(D().Declare) ~= "function" then return t.ok(false, "no GearKeepDock.Declare") end
    local k, c, api = boot()
    c.setFrameRect("ContainerFrame1", BAG)
    c.advance(1, 5)
    local O = ns.GearOffSpec
    local ok = pcall(api.Click, "tank", true)
    t.ok(ok, "a click as the box does")
    t.eq(k.store:get("char", O.KEEP_FOR_PATH), { tank = true }, "the tick saved")
    local block = ns.SellList.KeepFor(k.store, { roleNames = { dps = "Arms / Fury", tank = "Protection" } })
    t.eq(block and block.choices, { tank = true }, "the Seller shows the same")
    t.eq(api.State().rows[2].checked, true, "and the strip")
    c.setCombat(true)
    t.eq(api.Click("dps", true), false, "in combat: nothing")
    t.eq(k.store:get("char", O.KEEP_FOR_PATH), { tank = true }, "nothing written in combat")
    c.setCombat(false)
    k.store:set("account", O.PATH, false)
    t.eq(api.Click("dps", true), false, "the switch off: greyed, nothing")
    t.eq(k.store:get("char", O.KEEP_FOR_PATH), { tank = true })
    k.store:set("account", O.PATH, true)
    t.eq(api.Click("heal", true), false, "a role the class does not have")
    t.eq(api.Click("dps", true), true)
    t.eq(k.store:get("char", O.KEEP_FOR_PATH), { tank = true, dps = true })
end

tests["keep dock C-32 (c): its setting sits with the keep rows; off hides it; no rect read, no strip"] = function(t)
    if type(D().Declare) ~= "function" then return t.ok(false, "no GearKeepDock.Declare") end
    local k, c, api = boot()
    local row = k.settings:row(D().SETTING)
    t.eq(row and row.group, k.settings:row(ns.GearOffSpec.SETTING).group, "beside the keep-gear switch")
    t.eq(row and row.default, true)
    c.setFrameRect("ContainerFrame1", BAG)
    k.settings:set(D().SETTING, false)
    c.advance(1, 5)
    t.eq(api.State().shown, false, "the setting off")
    t.eq(api.Click("tank", true), false)
    k.settings:set(D().SETTING, true)
    c.frameRect = nil
    c.advance(1, 5)
    t.eq(api.State().shown, false, "no rect read: no strip, no error")
end

return tests
