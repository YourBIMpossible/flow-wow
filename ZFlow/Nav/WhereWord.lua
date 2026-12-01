local _, ns = ...
-- The "where" word (FLOW-PARITY A2-14; lead section 966 item 3): where to
-- quest next, said in chat from the whereNext module's answer
-- (Nav/WhereNext.lua holds the data and its rules), as legacy Flow's
-- /flow where (Modules/Nav/WhereNext.lua :412-437). Words only: nothing is
-- planned, marked or changed. What whereNext does not know is said as not
-- known, never as a zero.
--
--   WhereWord.Lines(list, why, info) -> lines
--     list, why, info as whereNext's Zones() gives them
--   WhereWord.Declare(k, diag) adds the word WORD (and its help line)

ns.Nav = ns.Nav or {}
local WW = {}
ns.Nav.WhereWord = WW

WW.WORD = "where"
WW.SHOW = 8
WW.HELP = "say which zones on this continent have quests you can take at your level"
-- A2-14 (lead section 992): zones with a known XP total first, most XP
-- first; then the rest by how many quests (WhereNext X.Rank).
WW.HEAD = "Where to quest next at level %d (quests you can take there; most XP first when known):"
WW.HEAD_LEVEL = "Where to quest next (quests you can take there; most XP first when known):"
WW.ROW = "  %s: %d"
WW.ROW_XP = "  %s: %d, %d XP"
WW.NO_NAME = "map %d"
WW.MORE = "  (%d more zones not shown)"
WW.DONE_UNKNOWN = "Quests you already handed in may be counted: the game does not say which."
-- A2-14 CHANGES-1: what whereNext could not rule out (WhereNext.lua :17-21).
WW.LOG_UNKNOWN = "Quests already in your log may be counted: the log could not be read."
WW.RACE_UNKNOWN = "Quests for other races may be counted: the game did not say your race."
WW.CLASS_UNKNOWN = "Quests for other classes may be counted: the game did not say your class."
WW.NO_ZONE = "%d quests at your level have no zone, so they are not counted."
WW.WHY = "Where to quest next: %s"
WW.AGAIN = "Ask again in a moment."
WW.NONE = "No zone on this continent has a quest you can take at level %d."
WW.NONE_LEVEL = "No zone on this continent has a quest you can take at your level."
WW.NOT_LOADED = "Where to quest next is not loaded."

function WW.Lines(list, why, info)
    local X = ns.Nav.WhereNext
    if type(list) ~= "table" then
        local line = WW.WHY:format(tostring(why or "not known."))
        if X and why == X.WHY_READING then line = line .. " " .. WW.AGAIN end
        return { line }
    end
    if type(info) ~= "table" then info = {} end
    local level = info.level
    if type(level) ~= "number" then level = nil end
    if #list == 0 then
        if level then return { WW.NONE:format(level) } end
        return { WW.NONE_LEVEL }
    end
    local lines = {}
    if level then
        lines[1] = WW.HEAD:format(level)
    else
        lines[1] = WW.HEAD_LEVEL
    end
    for i = 1, math.min(#list, WW.SHOW) do
        local z = list[i]
        if type(z) == "table" then
            local name = z.name
            if type(name) ~= "string" or name == "" then name = WW.NO_NAME:format(tonumber(z.map) or 0) end
            if type(z.xp) == "number" and z.xp > 0 then
                lines[#lines + 1] = WW.ROW_XP:format(name, tonumber(z.count) or 0, math.floor(z.xp + 0.5))
            else
                lines[#lines + 1] = WW.ROW:format(name, tonumber(z.count) or 0)
            end
        end
    end
    if #list > WW.SHOW then lines[#lines + 1] = WW.MORE:format(#list - WW.SHOW) end
    if info.doneKnown == false then lines[#lines + 1] = WW.DONE_UNKNOWN end
    if info.logKnown == false then lines[#lines + 1] = WW.LOG_UNKNOWN end
    if info.raceKnown == false then lines[#lines + 1] = WW.RACE_UNKNOWN end
    if info.classKnown == false then lines[#lines + 1] = WW.CLASS_UNKNOWN end
    if type(info.noZone) == "number" and info.noZone > 0 then lines[#lines + 1] = WW.NO_ZONE:format(info.noZone) end
    return lines
end

function WW.Declare(k, diag)
    if not diag or type(diag.commands) ~= "table" then return end
    diag.commands[WW.WORD] = function()
        local c = k.client
        local title = nil
        if type(k.id) == "table" then title = k.id.title end
        local function say(text)
            if type(c) == "table" and type(c.print) == "function" then
                c.print(tostring(title) .. ": " .. text)
            end
        end
        local name = "whereNext"
        if type(ns.Nav.WhereNext) == "table" then name = ns.Nav.WhereNext.NAME end
        local mod = nil
        if type(k.use) == "function" then mod = k.use(name) end
        if type(mod) ~= "table" or type(mod.Zones) ~= "function" then return say(WW.NOT_LOADED) end
        local ok, list, why, info = pcall(mod.Zones)
        if not ok then return say(WW.NOT_LOADED) end
        for _, line in ipairs(WW.Lines(list, why, info)) do say(line) end
    end
    if type(diag.help) == "table" then diag.help[WW.WORD] = WW.HELP end
end

-- The addon's own: the word on the addon's slash command.
WW.Declare(ns, ns.diag)
