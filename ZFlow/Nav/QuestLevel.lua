local _, ns = ...
-- A quest's level beside its step name (FLOW-PARITY C-13; lead section 966
-- item 4), as legacy Flow's Modules/Quests/QuestLevels.lua (:49-67): " [16]"
-- after the name, in the quest's difficulty colour, while the game's own
-- Show quest levels setting is on.
--
-- Nothing is worked out here:
--   * the level is the player's Questie's (QuestieDB.QueryQuestSingle,
--     "questLevel"), kept for the session once Questie gives it;
--   * the colour is the game's own (client.questDifficultyColor(level):
--     GetQuestDifficultyColor, Core/Client.lua); when the game gives no
--     colour the tag is plain, never a colour of ours;
--   * shown or not is the game's setting SHOW_GAME_KEY (client.gameSetting):
--     hidden only when the game says "0"; not known: shown.
-- Words only: nothing is planned, marked or changed.
--
--   QuestLevel.Hex(colour) -> "rrggbb" | nil     colour = { r, g, b } 0..1
--   QuestLevel.Tag(level, colour, shown) -> " [16]" coloured, plain, or ""
--   QuestLevel.Shown(value) -> bool             value: the game setting
--   QuestLevel.TagRows(rows, tagOf) -> rows     tracker rows of a quest
--     (row.quest; not a merged turn-in row) get row.levelTag = tagOf(quest);
--     the tracker draws it after the row's name (RouteTracker labelOf)
--   QuestLevel.TagFor(k, quest) -> tag | ""     for any caller (the arrow)
--   QuestLevel.Declare(k) -> api, module "questLevel" providing Tag(quest)

ns.Nav = ns.Nav or {}
local Q = {}
ns.Nav.QuestLevel = Q

Q.NAME = "questLevel"
-- The game's own setting, not one of ours (so not named _SETTING: no row).
Q.SHOW_GAME_KEY = "showQuestLevel"

local function unit(v)
    return type(v) == "number" and v == v and v >= 0 and v <= 1
end

function Q.Hex(colour)
    if type(colour) ~= "table" then return nil end
    local r, g, b = colour.r, colour.g, colour.b
    if not (unit(r) and unit(g) and unit(b)) then return nil end
    return string.format("%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

function Q.Tag(level, colour, shown)
    if shown == false then return "" end
    if type(level) ~= "number" or level ~= level or level < 1 then return "" end
    local text = "[" .. string.format("%d", math.floor(level)) .. "]"
    local hex = Q.Hex(colour)
    if hex then return " |cff" .. hex .. text .. "|r" end
    return " " .. text
end

function Q.Shown(value)
    return value ~= "0"
end

function Q.TagRows(rows, tagOf)
    if type(rows) ~= "table" then return nil end
    if type(tagOf) ~= "function" then return rows end
    for _, row in ipairs(rows) do
        if type(row) == "table" and row.quest ~= nil
            and not (type(row.merged) == "number" and row.merged > 1) then
            local ok, tag = pcall(tagOf, row.quest)
            if ok and type(tag) == "string" and tag ~= "" then row.levelTag = tag end
        end
    end
    return rows
end

function Q.TagFor(k, quest)
    if type(k) ~= "table" or type(k.use) ~= "function" then return "" end
    local mod = k.use(Q.NAME)
    if type(mod) ~= "table" or type(mod.Tag) ~= "function" then return "" end
    local ok, tag = pcall(mod.Tag, quest)
    if ok and type(tag) == "string" then return tag end
    return ""
end

function Q.Declare(k)
    local api = {}
    local ctx
    local levels = {}   -- [quest id] = level Questie gave

    local function ask(client, name, ...)
        if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
        local ok, v = pcall(client[name], ...)
        if ok then return v end
        return nil
    end

    local function levelOf(client, quest)
        local kept = levels[quest]
        if kept ~= nil then return kept end
        local db = ask(client, "questieModule", "QuestieDB")
        if type(db) ~= "table" or type(db.QueryQuestSingle) ~= "function" then return nil end
        local ok, level = pcall(db.QueryQuestSingle, quest, "questLevel")
        if not ok then return nil end
        if type(level) == "number" and level == level and level >= 1 then
            levels[quest] = level
            return level
        end
        -- No level (or Questie still loading): asked again next time.
        return nil
    end

    function api.Tag(quest)
        if not ctx or type(quest) ~= "number" then return "" end
        local client = ctx.client
        if not Q.Shown(ask(client, "gameSetting", Q.SHOW_GAME_KEY)) then return "" end
        local level = levelOf(client, quest)
        if not level then return "" end
        return Q.Tag(level, ask(client, "questDifficultyColor", level), true)
    end

    k:Module({
        name = Q.NAME,
        needs = { "client" },
        provides = { Tag = api.Tag },
        start = function(c) ctx = c end,
        stop = function() ctx = nil levels = {} end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.questLevel = Q.Declare(ns)
