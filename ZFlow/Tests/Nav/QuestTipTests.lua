local _, ns = ...

-- Tests for ZFlow/Nav/QuestTip.lua (FLOW-PARITY A1-12): the quest lines on
-- the arrow's hover, as legacy Flow's N:FillTooltip (Modules/Nav/Nav.lua
-- b657e6e5:3199-3252): the title with its level tag, what the level says
-- (Modules/Quests/QuestLevels.lua :39-57, :144-149), the objectives, the
-- quest text cut at 260, the XP. Grey lines first (lead section 1071 Q1).
-- Fails before: there is no QuestTip.

local tests = {}

local function QT() return ns.Nav.QuestTip end

tests["quest tip A1-12: what the level says, by the bands 5, 3, -2, -5, -9"] = function(t)
    t.eq(type(QT()), "table")
    if type(QT()) ~= "table" then return end
    local say = QT().SAY
    t.eq(type(say), "table", "the says words are ours, in QT.SAY")
    if type(say) ~= "table" then return end
    t.eq(QT().Says(25, 20), say.TOO_HIGH, "5 above")
    t.eq(QT().Says(24, 20), say.HARD, "4 above")
    t.eq(QT().Says(23, 20), say.HARD, "3 above")
    t.eq(QT().Says(22, 20), say.EVEN, "2 above")
    t.eq(QT().Says(18, 20), say.EVEN, "2 below")
    t.eq(QT().Says(17, 20), say.EASY, "3 below")
    t.eq(QT().Says(15, 20), say.EASY, "5 below")
    t.eq(QT().Says(14, 20), say.FADING, "6 below")
    t.eq(QT().Says(11, 20), say.FADING, "9 below")
    t.eq(QT().Says(10, 20), say.LOWEST, "10 below")
    t.eq(QT().Says(nil, 20), nil, "no level")
    t.eq(QT().Says(10, nil), nil, "no player level")
end

-- Zen CHANGES-1 (section 1077): the six sentences and the line form are
-- Z-Flow's own, not legacy Flow's (QuestLevels.lua b657e6e5:39-44, Nav.lua :3207).
local FLOW_SAYS = {
    "5 or more levels above you: you can't do it yet",
    "3 or 4 levels above you: hard",
    "about your level: full XP",
    "a few levels below you: easy, still full XP",
    "well below you: the XP is dropping",
    "far below you: next to no XP",
}

tests["quest tip A1-12: none of Flow's six level sentences is used"] = function(t)
    if type(QT()) ~= "table" then return t.ok(false, "no QuestTip") end
    local said = {}
    for d = -30, 30 do
        local words = QT().Says(40 + d, 40)
        if type(words) == "string" then said[#said + 1] = words end
    end
    t.eq(#said, 61, "every gap says something")
    for _, words in ipairs(said) do
        for _, flow in ipairs(FLOW_SAYS) do
            t.ok(words ~= flow, "not Flow's: " .. flow)
        end
    end
    t.ok(QT().LINE ~= nil and QT().LINE ~= "Level %d: %s", "our own line form")
end

tests["quest tip A1-12: the text is cut at 260 with ..."] = function(t)
    if type(QT()) ~= "table" then return t.ok(false, "no QuestTip") end
    local long = string.rep("a", 300)
    local cut = QT().Cut(long, 260)
    t.eq(#cut, 260)
    t.eq(cut:sub(-3), "...")
    t.eq(QT().Cut("short", 260), "short")
    t.eq(QT().Cut(string.rep("b", 260), 260), string.rep("b", 260), "exactly 260: kept")
    t.eq(QT().Cut(nil, 260), nil)
    t.eq(QT().Cut("", 260), nil, "empty: no text")
end

tests["quest tip A1-12: XP with thousands commas"] = function(t)
    if type(QT()) ~= "table" then return t.ok(false, "no QuestTip") end
    t.eq(QT().Xp(1234), "XP: 1,234")
    t.eq(QT().Xp(950), "XP: 950")
    t.eq(QT().Xp(1234567), "XP: 1,234,567")
    t.eq(QT().Xp(0), nil)
    t.eq(QT().Xp(nil), nil)
end

tests["quest tip A1-12: the lines in Flow's order, parts left out when not known"] = function(t)
    if type(QT()) ~= "table" then return t.ok(false, "no QuestTip") end
    local out = QT().Lines({
        title = "Kill Boars", tag = " [16]", level = 16, says = "fits",
        objectives = { { text = "Boar slain: 4/4", done = true }, { text = "Tusk: 1/5", done = false } },
        text = "Go kill boars.", xp = 1234,
    })
    t.eq(out, {
        "Kill Boars [16]",
        string.format(QT().LINE or "", 16, "fits"),
        " ",
        "  Boar slain: 4/4 (done)",
        "  Tusk: 1/5",
        " ",
        "Go kill boars.",
        " ",
        "XP: 1,234",
    })
    t.eq(QT().Lines({ text = "Only text." }), { " ", "Only text." })
    t.eq(QT().Lines({}), nil, "nothing known: no lines")
    t.eq(QT().Lines(nil), nil)
    t.eq(QT().Lines({ title = "Q", objectives = { { done = true } } }), { "Q" }, "an objective with no text is left out")
end

local function boot(c)
    local k = ns.Kernel({}, c)
    local api = QT().Declare(k)
    ns.Nav.QuestLevel.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    return k, api
end

tests["quest tip A1-12: the module reads the log, Questie's level and text, the XP"] = function(t)
    if type(QT()) ~= "table" then return t.ok(false, "no QuestTip") end
    local c = ns.make.fakeClient()
    local db = {}
    function db.QueryQuestSingle(id, field)
        if id == 10 and field == "questLevel" then return 16 end
        if id == 10 and field == "objectivesText" then return { "Kill 4 boars", "for me." } end
        if id == 11 and field == "questLevel" then return 5 end
        return nil
    end
    c.setQuestieModule("QuestieDB", db)
    c.setLevel(17)
    c.setQuestLog({ { id = 10, title = "Kill Boars", objectives = {
        { text = "Boar slain: 4/4", done = true }, { text = "Tusk: 1/5", done = false } } } })
    c.setQuestRewardXp({ [10] = 1234 })
    local _, api = boot(c)
    t.eq(api.For(10), {
        "Kill Boars [16]",
        string.format(QT().LINE or "", 16, QT().SAY.EVEN),
        " ",
        "  Boar slain: 4/4 (done)",
        "  Tusk: 1/5",
        " ",
        "Kill 4 boars for me.",
        " ",
        "XP: 1,234",
    })
    -- Not in the log: no title, no objectives, no XP; the level still says.
    t.eq(api.For(11), { string.format(QT().LINE or "", 5, QT().SAY.LOWEST) })
    t.eq(api.For(nil), nil, "not a quest step: no lines")
    t.eq(api.For(99), nil, "nothing known: no lines")
    -- Q5: the game's Show quest levels off hides the tag and the says line.
    c.putGameSetting(ns.Nav.QuestLevel.SHOW_GAME_KEY, "0")
    local hidden = api.For(10)
    t.eq(hidden[1], "Kill Boars")
    t.ok(hidden[2] ~= string.format(QT().LINE or "", 16, QT().SAY.EVEN), "no says line")
end

tests["quest tip A1-12: no Questie, no error, the log still read"] = function(t)
    if type(QT()) ~= "table" then return t.ok(false, "no QuestTip") end
    local c = ns.make.fakeClient()
    c.setQuestLog({ { id = 10, title = "Kill Boars", objectives = {} } })
    local k, api = boot(c)
    t.eq(api.For(10), { "Kill Boars" })
    t.eq(QT().For(k, 10), { "Kill Boars" }, "the caller's helper")
    t.eq(QT().For(nil, 10), nil, "no kernel: nil, no error")
end

return tests
