local _, ns = ...
-- FLOW-PARITY B-53: the arrow menu's Dungeons level (Nav/DungeonMenu.lua's
-- rows, listed by UI/ArrowMenu.lua). With no dungeon state the row opens
-- the Dungeon quests window as before; with one it opens a level: the
-- window row, then the runs with quests at your level, each a level of its
-- own. Plain tables only; the click reaches UI/DungeonWindow.lua's MenuAct
-- through UI/Arrow.lua. Not tested in game.
local tests = {}
local M = ns.ArrowMenu
local DM = ns.DungeonMenu
local T = ns.Settings.Topics

local function find(rows, key)
    for _, r in ipairs(rows) do if r.key == key then return r end end
    return nil
end

local function run(key, name, on, missing, extra)
    local r = { key = key, name = name, counts = { on = on, missing = missing, inside = 0, total = on + missing } }
    for f, v in pairs(extra or {}) do r[f] = v end
    return r
end

local function state(dungeons)
    return { step = { name = "Rats" }, dungeons = dungeons }
end

tests["arrow menu dungeons: with no dungeon state the row opens the window"] = function(t)
    local row = find(M.Items(state(nil)), M.DUNGEONS)
    t.eq(row, { key = M.DUNGEONS, text = T.MENU.dungeons })
    t.eq(M.Action(M.DUNGEONS, state(nil)), { window = "dungeonWindow" })
    t.eq(M.Action("dungeons.window", state(nil)), nil, "no level, no window row")
    t.eq(M.Action("dungeons.run.1581", state(nil)), nil)
end

tests["arrow menu dungeons: while Questie is read the level says so"] = function(t)
    local row = find(M.Items(state({ reading = true })), M.DUNGEONS)
    t.eq(row.children, {
        { key = "dungeons.window", text = M.DUNGEONS_WINDOW_TEXT },
        { key = "dungeons.none", text = DM.READING, disabled = true },
    })
    t.eq(M.Action(M.DUNGEONS, state({ reading = true })), { open = M.DUNGEONS })
    t.eq(M.Action("dungeons.window", state({ reading = true })), { window = "dungeonWindow" })
    t.eq(M.Action("dungeons.none", state({ reading = true })), nil)
end

tests["arrow menu dungeons: no run at your level says so"] = function(t)
    local row = find(M.Items(state({ list = {} })), M.DUNGEONS)
    t.eq(row.children and row.children[2], { key = "dungeons.none", text = DM.NONE, disabled = true })
end

tests["arrow menu dungeons: each run is a level, the prepared one ticked"] = function(t)
    local d = { prepared = 1581, list = {
        run(1581, "The Deadmines", 2, 1, { prepared = true, only = true, entrance = true, long = false }),
        run(718, "Wailing Caverns", 0, 3, { entrance = false, long = true, rate = "Last run: 10k XP an hour" }),
    } }
    local row = find(M.Items(state(d)), M.DUNGEONS)
    if type(row.children) ~= "table" then return t.ok(false, "no level") end
    t.eq(#row.children, 3)
    local dm = row.children[2]
    t.eq(dm.key, "dungeons.run.1581")
    t.eq(dm.text, "The Deadmines: 2 of 3 in your log")
    t.eq(dm.checked, true)
    t.eq(dm.children, {
        { key = "dungeons.run.1581.info1", text = "- 2 in your log", disabled = true },
        { key = "dungeons.run.1581.info2", text = "- 1 to pick up outside", disabled = true },
        { key = "dungeons.run.1581.only", text = DM.ONLY, checked = true },
        { key = "dungeons.run.1581.cancel", text = DM.CANCEL },
        { key = "dungeons.run.1581.entrance", text = DM.ENTRANCE },
        { key = "dungeons.run.1581.long", text = DM.LONG, checked = false },
    })
    local wc = row.children[3]
    t.eq(wc.checked, nil, "a run not prepared has no tick")
    t.eq(wc.children, {
        { key = "dungeons.run.718.info1", text = "- 0 in your log", disabled = true },
        { key = "dungeons.run.718.info2", text = "- 3 to pick up outside", disabled = true },
        { key = "dungeons.run.718.info3", text = "Last run: 10k XP an hour", disabled = true },
        { key = "dungeons.run.718.only", text = DM.ONLY, checked = false },
        { key = "dungeons.run.718.prepare", text = DM.PREPARE },
        { key = "dungeons.run.718.entrance", text = DM.ENTRANCE, disabled = true },
        { key = "dungeons.run.718.long", text = DM.LONG, checked = true },
    })
end

tests["arrow menu dungeons: what the rows ask for"] = function(t)
    local d = { prepared = 1581, list = {
        run(1581, "The Deadmines", 2, 1, { prepared = true, only = true, entrance = true }),
        run(718, "Wailing Caverns", 0, 3, { entrance = false }),
    } }
    local s = state(d)
    t.eq(M.Action("dungeons.run.1581", s), { open = "dungeons.run.1581" })
    t.eq(M.Action("dungeons.run.1581.only", s), { dungeon = 1581, act = "only" })
    t.eq(M.Action("dungeons.run.1581.cancel", s), { dungeon = 1581, act = "cancel" })
    t.eq(M.Action("dungeons.run.1581.prepare", s), nil, "prepared: no prepare row")
    t.eq(M.Action("dungeons.run.1581.entrance", s), { dungeon = 1581, act = "entrance" })
    t.eq(M.Action("dungeons.run.1581.long", s), { dungeon = 1581, act = "long" })
    t.eq(M.Action("dungeons.run.1581.info1", s), nil, "a count row chooses nothing")
    t.eq(M.Action("dungeons.run.718.prepare", s), { dungeon = 718, act = "prepare" })
    t.eq(M.Action("dungeons.run.718.entrance", s), nil, "no entrance known: not offered")
    t.eq(M.Action("dungeons.run.9", s), nil, "a run not listed")
    t.eq(M.PathTo(M.Items(s), "dungeons.run.718"), { M.DUNGEONS, "dungeons.run.718" })
end

tests["arrow menu dungeons: every level stays within the menu's most rows"] = function(t)
    local list = {}
    for i = 1, 9 do
        list[i] = run(i, "Run " .. i, 1, 1, { entrance = true, rate = "rate" })
        list[i].counts.inside, list[i].counts.total = 1, 3
    end
    local items = M.Items(state({ list = list }))
    local row = find(items, M.DUNGEONS)
    if type(row.children) ~= "table" then return t.ok(false, "no level") end
    t.eq(#row.children, 1 + DM.MAX_RUNS, "the window row and six runs at most")
    for _, c in ipairs(M.Counts(items)) do
        t.ok(c.rows <= T.MENU_MAX, tostring(c.path) .. " has " .. tostring(c.rows) .. " rows")
    end
end

tests["dungeon menu pick: the prepared run first, then most in your log, then most to pick up"] = function(t)
    if type(DM.Pick) ~= "function" then return t.ok(false, "no DM.Pick") end
    local list = { run("a", "A", 0, 1), run("b", "B", 2, 0), run("c", "C", 2, 3), run("d", "D", 0, 1),
        run("e", "E", 1, 0), run("f", "F", 0, 0), run("g", "G", 0, 2), run("h", "H", 1, 1) }
    local keys = {}
    for i, r in ipairs(DM.Pick(list, "d")) do keys[i] = r.key end
    t.eq(keys, { "d", "c", "b", "h", "e", "g" }, "six at most; a run with no quest for you is left out")
    t.eq(#list, 8, "the list handed in is not changed")
    t.eq(DM.Pick(nil), {})
end

return tests
