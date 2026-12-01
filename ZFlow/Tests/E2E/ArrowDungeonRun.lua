local _, ns = ...

-- FLOW-PARITY B-50, the lead's hook (UI/Arrow.lua, UI/ArrowMenu.lua; for
-- Flow b657e6e5 Modules/Nav/Dungeons.lua RefreshToggle and ModeItems):
-- while a dungeon run is prepared its line is under the quest arrow's
-- lines, and the arrow menu's Route level has a "Dungeon run" row whose
-- level holds the line and the run's choices. A choice changes only the
-- player's own route plan (Nav/DungeonRun.lua Act). Made-up quests and
-- places; the whole add-on on the fake client. Not tested in game.
-- Red before the code: no M.RunRow, no line under the arrow.

local tests = {}
local M = ns.ArrowMenu
local MAP = 1436

local ITEMS = {
    { title = true, text = "Test Mines" },
    { text = "- You're on 1 quest", disabled = true },
    { sep = true },
    { text = "Leave", action = "leave" },
    { text = "Get ready", action = "prep", checked = true },
    { text = "Cancel", action = "cancel" },
}

local function child(items, key)
    for _, r in ipairs(items or {}) do
        if r.key == key then return r end
    end
    return nil
end

tests["arrow dungeon run: pure, the row and its level are the line and the choices"] = function(t)
    if type(M.RunRow) ~= "function" then return t.ok(false, "no ArrowMenu.RunRow") end
    t.eq(M.RunRow(nil), nil)
    t.eq(M.RunRow({ items = ITEMS }), nil, "no line: no run")
    local row = M.RunRow({ line = "Dungeon route: Test Mines, 1 of 4", items = ITEMS })
    t.eq(row.key, M.RUN)
    t.eq(row.text, M.RUN_TEXT)
    local keys = {}
    for i, r in ipairs(row.children) do keys[i] = r.key end
    t.eq(keys, { "dungeonRun.line", "dungeonRun.leave", "dungeonRun.prep", "dungeonRun.cancel" })
    t.eq(row.children[1].text, "Dungeon route: Test Mines, 1 of 4")
    t.eq(row.children[1].disabled, true)
    t.eq(row.children[3].checked, true)
    t.eq(row.children[2].checked, nil)
end

tests["arrow dungeon run: pure, the row is in the Route level only with a run, and asks only what is offered"] = function(t)
    if type(M.RunRow) ~= "function" then return t.ok(false, "no ArrowMenu.RunRow") end
    local none = M.Items({ route = {} })
    t.eq(child(child(child(none, M.STEP).children, M.ROUTE).children, M.RUN), nil)
    t.eq(M.Action(M.RUN, { route = {} }), nil)
    t.eq(M.Action("dungeonRun.leave", { route = {} }), nil)
    local state = { route = { run = { line = "Test Mines prepared (your usual route)", items = ITEMS } } }
    local items = M.Items(state)
    local route = child(child(items, M.STEP).children, M.ROUTE)
    t.ok(child(route.children, M.RUN) ~= nil, "the row is in the Route level")
    t.ok(#M.Level(items, M.PathTo(items, M.RUN)) <= ns.Settings.Topics.MENU_MAX, "a short level")
    t.eq(M.Action(M.RUN, state), { open = M.RUN })
    t.eq(M.Action("dungeonRun.leave", state), { run = "leave" })
    t.eq(M.Action("dungeonRun.cancel", state), { run = "cancel" })
    t.eq(M.Action("dungeonRun.back", state), nil, "not offered")
    t.eq(M.Action("dungeonRun.line", state), nil, "the line chooses nothing")
end

local function questie()
    local quests = { [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } } }
    local npcs = { [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } } }
    local db = {}
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    return db, zones
end

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({ { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

local function under(c, text)
    local a = c.arrows[1]
    for _, l in ipairs(a and a.lines or {}) do
        if l == text then return true end
    end
    return false
end

tests["arrow dungeon run: the run's line is under the arrow while a run is prepared"] = function(t)
    local c, addon = boot()
    local run = addon.use("dungeonRun")
    t.eq(run.Line(), nil, "no run yet")
    local before = #(c.arrows[1].lines or {})
    t.ok(before > 0, "the arrow says its step")
    run.Prepared(7, "Test Mines", nil, 4)
    addon.use("arrow").Redraw()
    local line = run.Line()
    t.ok(type(line) == "string", "the run has a line")
    t.ok(under(c, line), "the line is under the arrow: " .. table.concat(c.arrows[1].lines or {}, " | "))
    t.eq(#c.arrows[1].lines, before + 1, "one more line, the others kept")
    run.Act("cancel")
    addon.use("arrow").Redraw()
    t.eq(#c.arrows[1].lines, before, "no run: no line")
end

tests["arrow dungeon run: the menu's choices act on the run and the line follows"] = function(t)
    local c, addon = boot()
    local run = addon.use("dungeonRun")
    run.Prepared(7, "Test Mines", nil, 4)
    addon.use("arrow").Redraw()
    t.eq(addon.use("arrow").OpenMenu(), true)
    local h
    for _, a in ipairs(c.arrows) do
        if a.menuItems ~= nil then h = a end
    end
    if not h then return t.ok(false, "no menu open") end
    h.choose(M.RUN)
    t.ok(child(h.menuItems, "dungeonRun.leave") ~= nil, "the run's level is open, with leave")
    t.eq(child(h.menuItems, "dungeonRun.line").text, run.Line())
    h.choose("dungeonRun.leave")
    t.eq(run.State().only, false, "the route is left; the run is kept")
    t.ok(under(c, run.Line()), "the new line is under the arrow")
    t.ok(child(h.menuItems, "dungeonRun.back") ~= nil, "the level stays open and now offers the way back")
    h.choose("dungeonRun.prep")
    t.eq(run.PrepOn(), false)
    h.choose("dungeonRun.cancel")
    t.eq(run.State(), nil, "the run is let go")
    t.eq(under(c, "Test Mines prepared (your usual route)"), false, "its line is gone")
end

return tests
