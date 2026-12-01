local _, ns = ...

-- Tests for ZFlow/Nav/QuestLevel.lua (FLOW-PARITY C-13; lead section 966
-- item 4): a quest's level "[16]" beside its step name in the tracker, in
-- the game's own difficulty colour, shown while the game's own Show quest
-- levels setting is on, as legacy Flow's Modules/Quests/QuestLevels.lua
-- (:49-67, the tag; it follows the game's map filter). The level is the
-- player's Questie's; the colour is the game's (client.questDifficultyColor,
-- Core/Client.lua; its twin in ClientFake); none is worked out here. Fails
-- before: there is no QuestLevel.

local tests = {}

local function Q() return ns.Nav.QuestLevel end

tests["quest level C-13: the tag, coloured by the game's colour, plain without one"] = function(t)
    t.eq(type(Q()), "table")
    if type(Q()) ~= "table" then return end
    t.eq(Q().Hex({ r = 1, g = 0.5, b = 0.25 }), "ff8040")
    t.eq(Q().Hex({ r = 2, g = 0, b = 0 }), nil, "out of range: no colour")
    t.eq(Q().Hex(nil), nil)
    t.eq(Q().Tag(16, { r = 1, g = 1, b = 0 }, true), " |cffffff00[16]|r")
    t.eq(Q().Tag(16, nil, true), " [16]", "no colour from the game: plain")
    t.eq(Q().Tag(16, { r = 1, g = 1, b = 0 }, false), "", "levels hidden")
    t.eq(Q().Tag(nil, nil, true), "", "no level known")
    t.eq(Q().Tag(0, nil, true), "", "no level 0")
end

tests["quest level C-13: shown unless the game's Show quest levels says off"] = function(t)
    if type(Q()) ~= "table" then return t.ok(false, "no QuestLevel") end
    t.eq(Q().Shown("0"), false)
    t.eq(Q().Shown("1"), true)
    t.eq(Q().Shown(nil), true, "not known: shown")
end

-- C-13 CHANGES-1 (Plexy, lead section 969 item 4): the tracker draws a row
-- by its label (RouteTracker labelOf), so the tag is kept as row.levelTag
-- and drawn after the name. Fails before: it went into row.text, which the
-- tracker never draws.
tests["quest level C-13: tracker rows of a quest get the tag; others and merged turn-ins do not"] = function(t)
    if type(Q()) ~= "table" then return t.ok(false, "no QuestLevel") end
    local rows = {
        { label = "Kill Boars", quest = 10 },
        { label = "Sell junk" },
        { label = "Hand in 3 quests", quest = 11, merged = 3 },
    }
    Q().TagRows(rows, function(id) if id == 10 then return " [7]" end return "" end)
    t.eq(rows[1].levelTag, " [7]")
    t.eq(rows[2].levelTag, nil)
    t.eq(rows[3].levelTag, nil)
    t.eq(Q().TagRows(nil, nil), nil)
end

tests["quest level C-13: the module reads Questie's level, the game's colour and setting"] = function(t)
    if type(Q()) ~= "table" then return t.ok(false, "no QuestLevel") end
    local c = ns.make.fakeClient()
    local db = {}
    function db.QueryQuestSingle(id, field)
        if field == "questLevel" and id == 10 then return 16 end
        return nil
    end
    c.setQuestieModule("QuestieDB", db)
    c.setQuestDifficultyColors({ [16] = { r = 1, g = 1, b = 0 } })
    local k = ns.Kernel({}, c)
    local api = Q().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    t.eq(api.Tag(10), " |cffffff00[16]|r")
    t.eq(api.Tag(99), "", "Questie gives no level")
    c.putGameSetting(Q().SHOW_GAME_KEY, "0")
    t.eq(api.Tag(10), "", "the game hides quest levels")
    t.eq(Q().TagFor(k, 10), "")
    t.eq(Q().TagFor(nil, 10), "", "no kernel: no tag, no error")
end

tests["quest level C-13: the tracker's rows carry the tag"] = function(t)
    if type(Q()) ~= "table" then return t.ok(false, "no QuestLevel") end
    local RT = ns.RouteTracker
    if type(RT) ~= "table" or type(RT.Rows) ~= "function" then return t.ok(false, "no RouteTracker") end
    local view = { stops = { { quest = 10, objective = 1, label = "Boars", detail = "Boars: 0/4" } }, left = {} }
    local rows = RT.Rows(view, nil, nil, nil, function(id) if id == 10 then return " [16]" end return "" end)
    t.ok(type(rows) == "table" and type(rows[1]) == "table", "a row")
    if type(rows) ~= "table" or type(rows[1]) ~= "table" then return end
    -- What the tracker draws: the lines RT.Children makes.
    local found = nil
    local function walk(parts)
        if type(parts) ~= "table" then return end
        for _, p in ipairs(parts) do
            if type(p) == "table" then
                if type(p.text) == "string" and p.text:find("Boars [16]", 1, true) then found = p.text end
                walk(p.children)
            end
        end
    end
    walk(RT.Children(rows))
    t.ok(found ~= nil, "a drawn line says the level after the name")
end

return tests
