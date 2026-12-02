local _, ns = ...
-- The targetStep module (Nav/MobHopStep.lua) through its real entry, on the whole add-on loaded
-- on a fake client: the "targetStep" module is told the arrow's quest
-- step (Watch, the call the arrow hook makes), works out whether the
-- step is a single named kill, and drives the client's secure button
-- row with a macro for it. Made-up quest and mobs. The fake's clickRow
-- has no h.anchor and its buttonFace no h.word yet (the CLIENT NEED in
-- this slice's READY), so the docking and the button's words are not
-- what is pinned here: the macro the button holds and when it stands
-- are. Not tested in game.
local tests = {}

local MAP, QUEST, RIPPER, HARPY = 9001, 7301, 4242, 4343
local NAMES = { [RIPPER] = "Bloodfury Ripper", [HARPY] = "Bloodfury Harpy" }

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setPosition(MAP, 0, 0)
    c.setMapSize(MAP, 1000, 1000)
    c.setQuestieModule("QuestieDB", {
        GetQuest = function(id)
            if id == QUEST then
                return { ObjectiveData = {
                    { Type = "monster", Id = RIPPER },
                    { Type = "monster", Id = HARPY },
                } }
            end
            return nil
        end,
        GetNPC = function(id)
            local name = NAMES[id]
            if name == nil then return nil end
            return { name = name }
        end,
    })
    c.setQuestieModule("ZoneDB", { GetUiMapIdByAreaId = function(_, area) return ({ [12] = MAP })[area] end })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function row(c)
    for _, r in ipairs(c.clickRows) do
        if r.spec.name == ns.id.framePrefix .. "TargetButton" then return r end
    end
    return nil
end

local RIPPER_STEP = { quest = QUEST, objective = 1, turnIn = false, label = "Bloodfury Bloodline",
                      detail = "Bloodfury Ripper slain: 0/1" }
local HARPY_STEP = { quest = QUEST, objective = 2, turnIn = false, label = "Bloodfury Bloodline",
                     detail = "Bloodfury Harpy slain: 0/10" }

tests["target button: a named kill step stands the button with its macro"] = function(t)
    local c, addon = boot()
    local ts = addon.use("targetStep")
    t.eq(type(ts), "table", "the targetStep module answers")
    ts.Watch(RIPPER_STEP)
    c.advance(3, 10)
    local r = row(c)
    t.ok(r ~= nil, "a button row was made")
    if r == nil then return end
    t.eq(r.slots[1].attrs["type"], "macro", "the button is a macro button")
    t.eq(r.slots[1].attrs.macrotext, "/targetexact Bloodfury Ripper", "aimed at the named mob")
    t.eq(r.isShown(1), true, "the button stands")
    t.eq(r.isShown(0), true, "its row stands")
end

tests["target button: a count step stands no button"] = function(t)
    local c, addon = boot()
    addon.use("targetStep").Watch(HARPY_STEP)
    c.advance(3, 10)
    t.eq(row(c), nil, "kill-so-many: no row is even made")
end

tests["target button: the button follows the step, and goes with no step"] = function(t)
    local c, addon = boot()
    local ts = addon.use("targetStep")
    ts.Watch(RIPPER_STEP)
    c.advance(3, 10)
    ts.Watch(HARPY_STEP)
    c.advance(3, 10)
    local r = row(c)
    t.ok(r ~= nil, "the row from the kill step is still the one row")
    if r == nil then return end
    t.eq(r.isShown(1), false, "on to a count step: the button is hidden, not re-aimed")
    ts.Watch(RIPPER_STEP)
    c.advance(3, 10)
    t.eq(r.isShown(1), true, "back on the kill step: it stands again")
    t.eq(r.slots[1].attrs.macrotext, "/targetexact Bloodfury Ripper")
    ts.Watch(nil)
    c.advance(3, 10)
    t.eq(r.isShown(1), false, "no quest step: hidden")
end

tests["target button: in a fight the last aim stands; out of it, the new one"] = function(t)
    local c, addon = boot()
    local ts = addon.use("targetStep")
    ts.Watch(RIPPER_STEP)
    c.advance(3, 10)
    local r = row(c)
    t.ok(r ~= nil, "a button row was made")
    if r == nil then return end
    c.setCombat(true)
    ts.Watch(HARPY_STEP)
    c.advance(3, 10)
    t.eq(r.slots[1].attrs.macrotext, "/targetexact Bloodfury Ripper",
        "mid-fight the button keeps the aim it had: a secure button cannot be re-set in combat")
    t.eq(r.isShown(1), true, "and it stays standing through the fight")
    c.setCombat(false)
    c.fire("PLAYER_REGEN_ENABLED")
    c.advance(3, 10)
    t.eq(r.isShown(1), false, "out of the fight the count step's turn comes: hidden")
end

tests["target button: its setting off, no button stands"] = function(t)
    local c, addon = boot()
    addon.settings:set(ns.Nav.TargetStep.SETTING, false)
    addon.use("targetStep").Watch(RIPPER_STEP)
    c.advance(3, 10)
    t.eq(row(c), nil, "the row is never made while the setting is off")
end

return tests
