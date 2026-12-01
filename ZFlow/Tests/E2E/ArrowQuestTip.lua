local _, ns = ...
-- A1-12 (lead sections 1079 to 1082): hovering the quest arrow shows the
-- step's quest under the step's lines (Nav/QuestTip.lua For, wired in
-- UI/Arrow.lua tip and UI/ArrowMenu.lua Tip). Flow does this in its arrow
-- hover (b657e6e5, Modules/Nav/Nav.lua). Whole add-on loaded the way the
-- game loads it (ns.offline.addon) on a fake client; made-up places,
-- quests and names. Not tested in game.
-- Fails before: the hover held the step's lines and the hint only.
local tests = {}

local MAP = 1411
local TEXT = "Thin the made-up boars by the river."

local function start()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true, wayTips = 2 } })
    c.setScreen(1024, 768)
    c.setZone(1, MAP); c.setFacing(0); c.setFaction("Horde")
    c.setPosition(MAP, 0.5, 0.5); c.setMapSize(MAP, 1000, 500)
    c.setQuestLog({ { id = 101, title = "Boar Trouble", objectives = { { text = "Young Boar slain: 2/8" } } } })
    local db = {}
    function db.GetQuest(id)
        if id == 101 then return { ObjectiveData = { { Type = "monster", Id = 9001 } } } end
        return nil
    end
    function db:GetNPC(id)
        if id == 9001 then return { name = "Young Boar", spawns = { [12] = { { 90, 50 } } } } end
        return nil
    end
    function db.QueryQuestSingle(id, field)
        if id == 101 and field == "objectivesText" then return { TEXT } end
        return nil
    end
    c.setQuestieModule("QuestieDB", db)
    c.setQuestieModule("ZoneDB", { GetUiMapIdByAreaId = function(_, area) return ({ [12] = MAP })[area] end })
    ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c
end

local function at(lines, text)
    for i, line in ipairs(lines or {}) do
        if tostring(line):find(text, 1, true) then return i end
    end
    return nil
end

tests["arrow quest tip: hovering the quest arrow shows the step's quest text"] = function(t)
    local c = start()
    c.arrows[1].hover(true)
    local lines = c.arrows[1].tipLines
    t.ok(at(lines, TEXT) ~= nil, "the quest's text is on the hover")
    local hint = at(lines, "Right-click: menu")
    t.ok(hint ~= nil and at(lines, TEXT) < hint, "above the how-to-use line")
    t.eq(hint, #lines, "the hint stays last")
end

return tests
