local _, ns = ...
-- The quest lines on the arrow's hover (FLOW-PARITY A1-12), as legacy
-- Flow's N:FillTooltip (Modules/Nav/Nav.lua b657e6e5:3199-3252):
--   the quest's title with its level tag (:3203),
--   what the level says (:3205-3208; the bands are Flow's
--     Modules/Quests/QuestLevels.lua :50-58; the sentences and the line
--     form are Z-Flow's own, Zen CHANGES-1, section 1077),
--   the objectives, done ones marked (:3223-3232),
--   the quest text, cut at 260 (:3233-3238; Questie's text, :3164-3169),
--   the XP (:3244).
-- Grey lines first (lead section 1071 Q1): a done objective says "(done)"
-- where Flow made it green. The kind icon (Q3) and "Inside" (Q2) are not
-- here. The tag and the says line obey the game's Show quest levels
-- setting (Q5), as Nav/QuestLevel.lua does.
-- Words only: nothing is planned, marked or changed.
--
--   QuestTip.Says(level, mine) -> words | nil
--   QuestTip.Cut(text, most) -> text (cut with "...") | nil
--   QuestTip.Xp(n) -> "XP: 1,234" | nil
--   QuestTip.Lines({ title, tag, level, says, objectives, text, xp }) -> lines | nil
--   QuestTip.For(k, quest) -> lines | nil        for any caller (the arrow)
--   QuestTip.Declare(k) -> api, module "questTip" providing For(quest)

ns.Nav = ns.Nav or {}
local QT = {}
ns.Nav.QuestTip = QT

QT.NAME = "questTip"
QT.TEXT_MOST = 260

-- The bands (level - mine) are Flow QuestLevels.lua :50-58; the words are ours.
QT.SAY = {
    TOO_HIGH = "too far above you to take on yet",
    HARD = "a stretch, expect a tough fight",
    EVEN = "right at your level, full experience",
    EASY = "under your level, quick work, experience still whole",
    FADING = "low for you, the experience is falling off",
    LOWEST = "long outgrown, little experience left",
}
QT.LINE = "Quest level %d, %s"

local BANDS = {
    { least = 5, says = QT.SAY.TOO_HIGH },
    { least = 3, says = QT.SAY.HARD },
    { least = -2, says = QT.SAY.EVEN },
    { least = -5, says = QT.SAY.EASY },
    { least = -9, says = QT.SAY.FADING },
}

local function number(v)
    return type(v) == "number" and v == v
end

function QT.Says(level, mine)
    if not number(level) or not number(mine) then return nil end
    local d = level - mine
    for _, band in ipairs(BANDS) do
        if d >= band.least then return band.says end
    end
    return QT.SAY.LOWEST
end

function QT.Cut(text, most)
    if type(text) ~= "string" or text == "" then return nil end
    if not number(most) or most < 4 or #text <= most then return text end
    return text:sub(1, most - 3) .. "..."
end

function QT.Xp(n)
    if not number(n) or n <= 0 then return nil end
    local digits = string.format("%d", math.floor(n))
    local grouped = digits:reverse():gsub("(%d%d%d)", "%1,")
    grouped = grouped:reverse()
    if grouped:sub(1, 1) == "," then grouped = grouped:sub(2) end
    return "XP: " .. grouped
end

function QT.Lines(p)
    if type(p) ~= "table" then return nil end
    local out = {}
    if type(p.title) == "string" and p.title ~= "" then
        local tag = ""
        if type(p.tag) == "string" then tag = p.tag end
        out[#out + 1] = p.title .. tag
    end
    if number(p.level) and type(p.says) == "string" then
        out[#out + 1] = string.format(QT.LINE, math.floor(p.level), p.says)
    end
    if type(p.objectives) == "table" then
        local first = true
        for _, o in ipairs(p.objectives) do
            if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then
                if first then
                    out[#out + 1] = " "
                    first = false
                end
                local line = "  " .. o.text
                if o.done == true then line = line .. " (done)" end
                out[#out + 1] = line
            end
        end
    end
    local text = QT.Cut(p.text, QT.TEXT_MOST)
    if text then
        out[#out + 1] = " "
        out[#out + 1] = text
    end
    local xp = QT.Xp(p.xp)
    if xp then
        out[#out + 1] = " "
        out[#out + 1] = xp
    end
    if #out == 0 then return nil end
    return out
end

function QT.For(k, quest)
    if type(k) ~= "table" or type(k.use) ~= "function" then return nil end
    local mod = k.use(QT.NAME)
    if type(mod) ~= "table" or type(mod.For) ~= "function" then return nil end
    local ok, lines = pcall(mod.For, quest)
    if ok and type(lines) == "table" then return lines end
    return nil
end

function QT.Declare(k)
    local api = {}
    local ctx

    local function ask(client, name, ...)
        if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
        local ok, v = pcall(client[name], ...)
        if ok then return v end
        return nil
    end

    -- Questie's field for the quest, read as Nav/QuestLevel.lua reads it.
    local function questie(client, quest, field)
        local db = ask(client, "questieModule", "QuestieDB")
        if type(db) ~= "table" or type(db.QueryQuestSingle) ~= "function" then return nil end
        local ok, v = pcall(db.QueryQuestSingle, quest, field)
        if ok then return v end
        return nil
    end

    local function textOf(client, quest)
        local v = questie(client, quest, "objectivesText")
        if type(v) == "table" then
            local parts = {}
            for _, s in ipairs(v) do
                if type(s) == "string" and s ~= "" then parts[#parts + 1] = s end
            end
            v = table.concat(parts, " ")
        end
        if type(v) == "string" and v ~= "" then return v end
        return nil
    end

    local function rowOf(client, quest)
        local log = ask(client, "questLog")
        if type(log) ~= "table" then return nil end
        for _, row in ipairs(log) do
            if type(row) == "table" and row.id == quest then return row end
        end
        return nil
    end

    function api.For(quest)
        if not ctx or not number(quest) then return nil end
        local client = ctx.client
        local QL = ns.Nav.QuestLevel
        local shown = QL.Shown(ask(client, "gameSetting", QL.SHOW_GAME_KEY))
        local p = { text = textOf(client, quest) }
        local level = questie(client, quest, "questLevel")
        if shown and number(level) and level >= 1 then
            p.level = level
            p.says = QT.Says(level, ask(client, "level"))
        end
        local row = rowOf(client, quest)
        if row then
            p.title = row.title
            p.tag = QL.TagFor(k, quest)
            p.objectives = row.objectives
            p.xp = ask(client, "questRewardXp", quest)
        end
        return QT.Lines(p)
    end

    k:Module({
        name = QT.NAME,
        needs = { "client" },
        provides = { For = api.For },
        start = function(c) ctx = c end,
        stop = function() ctx = nil end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.questTip = QT.Declare(ns)
