local _, ns = ...

-- End to end (Zen's review CHANGES-1 on lead-focus-menu, DISPATCH 966.1;
-- parity rows A1-44 and A1-45): the arrow menu's Custom route rows,
-- clicked on the whole add-on. A quest step is on the quest arrow; the
-- player right-clicks it, opens the step level and Custom route, and
-- picks Add; then Remove this step and what follows; then Add again and
-- Remove its whole quest line. Each click must reach Nav/Focus.lua with
-- the step's own quest, and the saved list must follow. Made-up quest,
-- made-up Questie. Not tested in game.

local tests = {}

local MAP = 1411
local QUEST = 303

local function questie()
    local db = { QuestPointers = {} }
    function db.GetQuest(id)
        if id == QUEST then
            return { Id = QUEST, name = "Wolves", ObjectiveData = { { Type = "monster", Id = 9002 } } }
        end
    end
    function db.GetNPC(id)
        if id == 9002 then return { name = "Near Wolf", spawns = { [12] = { { 60, 60 } } } } end
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [12] = MAP })[area] end
    return db, zones
end

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, {})
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 500); c.setMapCont(MAP, 1)
    c.setClass("WARRIOR"); c.setFaction("Horde"); c.setLevel(20)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({ { id = QUEST, title = "Wolves", objectives = { { text = "Wolves slain: 0/4" } } } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

-- Right-click the quest arrow and walk to the Custom route level.
local function openFocus(t, c, what)
    local M = ns.ArrowMenu
    local q = c.arrows[1]
    t.ok(q ~= nil and q.shown == true, what .. ": the quest arrow is up")
    if not q then return nil end
    q.click("right")
    t.eq(q.enter(M.STEP), true, what .. ": the step level")
    t.eq(q.enter(M.FOCUS), true, what .. ": the Custom route level")
    return q
end

local function savedLines(c)
    local char = c.saved(ns.id.charDB)
    local nav = char and char.state and char.state.nav
    if type(nav) == "table" and type(nav.focus) == "table" then
        return nav.focus
    end
    return {}
end

tests["focus menu click e2e: Add puts the step's quest line on the custom route"] = function(t)
    local M = ns.ArrowMenu
    local c, addon = boot()
    local focus = addon.use(ns.Nav.Focus.NAME)
    t.ok(type(focus) == "table", "the focus module is there")
    if type(focus) ~= "table" then return end
    t.eq(focus.Active(), false, "nothing on the custom route at first")
    local q = openFocus(t, c, "add")
    if not q then return end
    t.eq(q.pickRow(M.FOCUS_FROM), false, "no Remove row before the quest is on a line")
    t.eq(q.pickRow(M.FOCUS_ADD), true, "the Add row is live")
    t.eq(focus.Active(), true, "the click reached Focus Add")
    t.ok(focus.TitleOf(QUEST) ~= nil, "the step's own quest is on a line")
    local lines = savedLines(c)
    t.eq(#lines, 1, "one saved line")
    t.eq(lines[1] and lines[1].quest, QUEST, "saved with the step's quest")
end

tests["focus menu click e2e: Remove this step and what follows takes the quest off"] = function(t)
    local M = ns.ArrowMenu
    local c, addon = boot()
    local focus = addon.use(ns.Nav.Focus.NAME)
    if type(focus) ~= "table" then t.ok(false, "the focus module is there"); return end
    local q = openFocus(t, c, "add")
    if not q then return end
    t.eq(q.pickRow(M.FOCUS_ADD), true, "added")
    c.advance(0.1, 2)
    q = openFocus(t, c, "remove from")
    if not q then return end
    t.eq(q.pickRow(M.FOCUS_ADD), false, "no Add row once the quest is on a line")
    t.eq(q.pickRow(M.FOCUS_FROM), true, "the Remove this step row is live")
    t.eq(focus.TitleOf(QUEST), nil, "the click reached Focus RemoveFrom with the step's quest")
    t.eq(focus.Active(), false, "the custom route is empty again")
    t.eq(#savedLines(c), 0, "no saved line")
end

tests["focus menu click e2e: Remove its whole quest line empties the list"] = function(t)
    local M = ns.ArrowMenu
    local c, addon = boot()
    local focus = addon.use(ns.Nav.Focus.NAME)
    if type(focus) ~= "table" then t.ok(false, "the focus module is there"); return end
    local q = openFocus(t, c, "add")
    if not q then return end
    t.eq(q.pickRow(M.FOCUS_ADD), true, "added")
    c.advance(0.1, 2)
    q = openFocus(t, c, "remove line")
    if not q then return end
    t.eq(q.pickRow(M.FOCUS_LINE), true, "the Remove its whole quest line row is live")
    t.eq(focus.Active(), false, "the click reached Focus RemoveLine")
    t.eq(#savedLines(c), 0, "no saved line")
end

return tests
