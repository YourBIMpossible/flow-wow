-- FLOW-PARITY B-53: the arrow menu's Dungeons level on the whole add-on
-- loaded on a fake client (Flow lists the runs at your level in the arrow
-- menu, Modules/Nav/Dungeons.lua D:MenuItems :1779). Right-click the
-- arrow, Dungeon quests: the window row, then The Deadmines with what is
-- in your log; its level prepares the run, cancels it, turns longer
-- lead-ins on, and points at the entrance. A made-up Questie; no quest
-- data of any add-on. Not tested in game.
local _, ns = ...
local tests = {}

local MAP = 1436
local DM = 1581
local RUN = "dungeons.run." .. DM
local ID = "dungeons"

local function questie()
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [301] = { Id = 301, name = "Long Road 1", level = 15, requiredLevel = 10, zoneOrSort = 12,
            Starts = { NPC = { 501 } } },
        [305] = { Id = 305, name = "Long Road End", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } }, preQuestSingle = { 304 } },
    }
    for i = 2, 4 do
        quests[300 + i] = { Id = 300 + i, name = "Long Road " .. i, level = 15, requiredLevel = 10,
            zoneOrSort = 12, Starts = { NPC = { 501 } }, preQuestSingle = { 299 + i } }
    end
    local npcs = { [501] = { name = "Gryan", friendlyToFaction = "A", spawns = { [40] = { { 30, 40 } } } } }
    local db = { QuestPointers = {} }
    for id in pairs(quests) do db.QuestPointers[id] = true end
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    function db.QueryQuestSingle(id, field)
        local q = quests[id]
        if not q then return nil end
        if field == "questLevel" then return q.level end
        return q[field]
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    function zones:GetDungeons()
        return { [DM] = { "The Deadmines", {}, nil, { { 40, 42.5, 71.8 } } } }
    end
    return db, zones
end

local function boot(noQuestie)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    for _, id in ipairs({ 101, 301, 302, 303, 304, 305 }) do c.setQuestDone(id, false) end
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    if not noQuestie then
        local db, zones = questie()
        c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    end
    c.setQuestLog({})
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    c.slashes[ns.id.slash]("arrow demo")
    c.advance(0.1, 2)
    return c, addon, addon.problems:count()
end

local function row(q, key)
    for _, r in ipairs(q.menuItems or {}) do
        if type(r) == "table" and r.key == key then return r end
    end
    return nil
end

-- The menu open at its top, whatever it was before.
local function top(q)
    q.click("right")
    if q.menuItems == nil then q.click("right") end
    q.menuDepth = 0
end

-- The run's level, open: the first look starts the read, the next has it.
local function runLevel(c)
    local q = c.arrows[1]
    if not q then return nil end
    top(q)
    c.advance(3, 30)
    top(q)
    if not q.enter("dungeons") then return nil end
    if not q.enter(RUN) then return nil end
    return q
end

local function printedSince(c, from)
    local out = {}
    for i = from + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return table.concat(out, " | ")
end

tests["dungeon menu e2e: with no Questie the row opens the window as before"] = function(t)
    local c, addon, base = boot(true)
    local q = c.arrows[1]
    t.ok(q ~= nil, "an arrow to right-click")
    if not q then return end
    top(q)
    local r = row(q, "dungeons")
    t.ok(r ~= nil and r.more == nil, "a plain row, no level")
    t.eq(q.pickRow("dungeons"), true)
    t.eq(c.kitWindows()[ID] and c.kitWindows()[ID].shown, true, "the window is open")
    t.eq(addon.problems:count(), base, "nothing went wrong")
end

tests["dungeon menu e2e: the level lists the run with what is in your log"] = function(t)
    local c, addon, base = boot()
    local q = c.arrows[1]
    t.ok(q ~= nil, "an arrow to right-click")
    if not q then return end
    top(q)
    t.eq(q.enter("dungeons"), true, "Dungeon quests opens its level")
    t.ok(row(q, "dungeons.window") ~= nil, "the window row")
    t.ok(row(q, "dungeons.none") ~= nil, "reading first")
    c.advance(3, 30)
    top(q)
    t.eq(q.enter("dungeons"), true)
    local r = row(q, RUN)
    t.ok(r ~= nil, "The Deadmines is listed")
    if not r then return end
    t.ok(tostring(r.text):find("The Deadmines: 0 of 1 in your log", 1, true) ~= nil, tostring(r.text))
    t.eq(r.checked, nil, "not prepared")
    t.eq(q.pickRow("dungeons.window"), true)
    t.eq(c.kitWindows()[ID] and c.kitWindows()[ID].shown, true, "the window row opens the window")
    t.eq(addon.problems:count(), base, "nothing went wrong")
end

tests["dungeon menu e2e: prepare the run, then cancel it"] = function(t)
    local c, addon, base = boot()
    local q = runLevel(c)
    t.ok(q ~= nil, "the run's level opens")
    if not q then return end
    t.ok(row(q, RUN .. ".prepare") ~= nil, "Prepare this run is offered")
    local from = #c.printed
    t.eq(q.pickRow(RUN .. ".prepare"), true)
    local runs = addon.use("dungeonRun")
    local state = runs.State()
    t.eq(state and state.key, DM, "the run is prepared: " .. printedSince(c, from))
    t.ok(printedSince(c, from):find("The Deadmines", 1, true) ~= nil, "a line says what was planned")
    t.ok(type(q.menuItems) == "table", "the run's level stays open")
    t.ok(row(q, RUN .. ".cancel") ~= nil, "Cancel this run is offered now")
    t.ok(row(q, RUN .. ".prepare") == nil, "and Prepare is not")
    from = #c.printed
    t.eq(q.pickRow(RUN .. ".cancel"), true)
    t.eq(runs.State(), nil, "cancelled")
    t.ok(printedSince(c, from):find(ns.DungeonWindow.MENU_CANCELLED, 1, true) ~= nil, printedSince(c, from))
    t.ok(row(q, RUN .. ".prepare") ~= nil, "Prepare is offered again")
    t.eq(addon.problems:count(), base, "nothing went wrong")
end

tests["dungeon menu e2e: longer lead-ins from the menu, and the entrance"] = function(t)
    local c, addon, base = boot()
    local q = runLevel(c)
    t.ok(q ~= nil, "the run's level opens")
    if not q then return end
    t.eq(row(q, RUN .. ".long") and row(q, RUN .. ".long").checked, false)
    local from = #c.printed
    t.eq(q.pickRow(RUN .. ".long"), true)
    t.eq(addon.use("dungeonRun").LongOn(DM), true, "saved: " .. printedSince(c, from))
    t.ok(printedSince(c, from):find(ns.DungeonWindow.LONG_ON:format(2), 1, true) ~= nil, printedSince(c, from))
    t.eq(row(q, RUN .. ".long") and row(q, RUN .. ".long").checked, true, "ticked, the level still open")
    local info = row(q, RUN .. ".info2")
    t.eq(info and info.text, "- 2 to pick up outside", "the counts follow")
    from = #c.printed
    t.eq(q.pickRow(RUN .. ".entrance"), true)
    t.ok(printedSince(c, from):find("Waypoint set", 1, true) ~= nil, printedSince(c, from))
    t.eq(addon.problems:count(), base, "nothing went wrong")
end

tests["dungeon menu e2e: only this run turns its route off and back on"] = function(t)
    local c, addon, base = boot()
    local q = runLevel(c)
    t.ok(q ~= nil, "the run's level opens")
    if not q then return end
    t.eq(q.pickRow(RUN .. ".prepare"), true)
    local runs = addon.use("dungeonRun")
    local W = ns.DungeonWindow
    for _ = 1, 2 do
        local was = runs.State() and runs.State().only == true
        local want = W.MENU_BACK
        if was then want = W.MENU_LEFT end
        local from = #c.printed
        t.eq(q.pickRow(RUN .. ".only"), true)
        local state = runs.State()
        t.eq(state and state.key, DM, "still prepared")
        t.eq(state and state.only == true, not was, "the route flipped")
        t.ok(printedSince(c, from):find(want, 1, true) ~= nil, printedSince(c, from))
        t.eq(row(q, RUN .. ".only") and row(q, RUN .. ".only").checked, not was, "the tick follows")
    end
    t.eq(addon.problems:count(), base, "nothing went wrong")
end

tests["dungeon menu e2e: a row that no longer fits says so"] = function(t)
    local c, addon, base = boot()
    local q = runLevel(c)
    t.ok(q ~= nil, "the run's level opens")
    if not q then return end
    local W = ns.DungeonWindow
    local act = addon.use(W.NAME).MenuAct
    local line = act(DM, "cancel")
    t.ok(type(line) == "string" and line:find(W.MENU_NOT_PREPARED, 1, true) ~= nil, tostring(line))
    t.eq(addon.use("dungeonRun").State(), nil)
    local e = act(DM, "entrance")
    t.ok(type(e) == "string" and e:find("nil", 1, true) == nil, tostring(e))
    t.eq(addon.problems:count(), base, "nothing went wrong")
end

return tests
