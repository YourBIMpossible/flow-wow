local _, ns = ...

-- FLOW-PARITY B-50, the words-only part (lead sections 1090, 1091), after
-- legacy Flow's dungeon route line (Modules/Nav/Dungeons.lua b657e6e5:
-- D.ModeText :1525-1535, D:ModeItems :1536-1567, D:RefreshToggle
-- :1568-1590): while a dungeon run is prepared, Flow shows one line under
-- the arrow and opens a few choices on a click. Here the same line and
-- choices are said in chat and made with words; the line under the arrow
-- and its click menu wait for the lead (UI/Arrow.lua, UI/ArrowMenu.lua).
--
--   <slash> dungeon run           the run's line (dungeonRun.Line), its
--                                 counts and quest rows, and the choices
--   <slash> dungeon run leave     off the dungeon route (the run is kept)
--   <slash> dungeon run back      back on it (only this run's steps)
--   <slash> dungeon run prep      "get ready on the way" on or off
--   <slash> dungeon run cancel    the run is let go
--
-- The choices are Nav/DungeonMode.lua's Items through Nav/DungeonRun.lua
-- (module "dungeonRun": Line, Items, Act, State). "ask" (ask your group in
-- chat, FLOW-PARITY B-51) is held, so it is never offered here. Every other
-- word after "dungeon" is Nav/DungeonVisit.lua's, as before. The choices
-- change only the player's own route plan (what Act saves); nothing is
-- targeted, cast, bought or said in chat. Our own words.
--
-- Pure:
--   DRW.Lines(line, items) -> the word's lines: the line, the grey rows
--     indented, then each choice as CHOICE; with no line, { NONE }
ns.Nav = ns.Nav or {}
local N = ns.Nav
local DRW = {}
N.DungeonRunWords = DRW

DRW.NAME = "dungeonRunWords"
DRW.WORD = "dungeon"
DRW.SUB = "run"
DRW.RUN = "dungeonRun"
DRW.CHOICES = { leave = true, back = true, prep = true, cancel = true }
DRW.CHOICE = "  %s: %s%s"
DRW.ON = " (on)"
DRW.NONE = "No dungeon run is prepared; plan one from the dungeon quests to have one."
DRW.CANCELLED = "The dungeon run is let go."
DRW.USAGE = "Say %s dungeon run, or %s dungeon run followed by leave, back, prep or cancel."
DRW.HELP_MORE = "; dungeon run says the prepared run and its choices (leave, back, prep, cancel)"

function DRW.Lines(line, items)
    if type(line) ~= "string" or line == "" then return { DRW.NONE } end
    local out = { line }
    if type(items) ~= "table" then return out end
    for _, it in ipairs(items) do
        if type(it) == "table" and it.title ~= true and it.sep ~= true and type(it.text) == "string" then
            if it.disabled == true then
                out[#out + 1] = "  " .. it.text
            elseif DRW.CHOICES[it.action] then
                local on = ""
                if it.checked == true then on = DRW.ON end
                out[#out + 1] = DRW.CHOICE:format(it.action, it.text, on)
            end
        end
    end
    return out
end

function DRW.Declare(k, diag)
    local api = {}

    local function run()
        if type(k.use) ~= "function" then return nil end
        local ok, r = pcall(k.use, DRW.RUN)
        if ok and type(r) == "table" then return r end
        return nil
    end
    local function tell(lines)
        local c = k.client
        if type(c) ~= "table" or type(c.print) ~= "function" then return end
        local id = k.id or ns.id
        for _, line in ipairs(lines) do pcall(c.print, id.title .. ": " .. tostring(line)) end
    end
    local function call(r, name, ...)
        if type(r) ~= "table" or type(r[name]) ~= "function" then return nil end
        local ok, v = pcall(r[name], ...)
        if ok then return v end
        return nil
    end
    local function slash()
        local id = k.id or ns.id
        if type(id) == "table" then return tostring(id.slash) end
        return ""
    end

    function api.Lines()
        local r = run()
        local line = call(r, "Line")
        if type(line) ~= "string" then return { DRW.NONE } end
        return DRW.Lines(line, call(r, "Items"))
    end

    local function choose(word)
        local r = run()
        if type(call(r, "Line")) ~= "string" then return tell({ DRW.NONE }) end
        if not DRW.CHOICES[word] then return tell({ DRW.USAGE:format(slash(), slash()) }) end
        call(r, "Act", word)
        if word == "cancel" then return tell({ DRW.CANCELLED }) end
        local line = call(r, "Line")
        if type(line) ~= "string" then return tell({ DRW.CANCELLED }) end
        tell({ line })
    end

    if diag and type(diag.commands) == "table" then
        local prior = diag.commands[DRW.WORD]
        diag.commands[DRW.WORD] = function(rest, raw)
            local first, second = tostring(rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
            if first == DRW.SUB then
                if second == nil or second == "" then return tell(api.Lines()) end
                return choose(second)
            end
            if type(prior) == "function" then return prior(rest, raw) end
        end
        if type(diag.help) == "table" and type(diag.help[DRW.WORD]) == "string" then
            diag.help[DRW.WORD] = diag.help[DRW.WORD] .. DRW.HELP_MORE
        end
    end

    k:Module({
        name = DRW.NAME,
        needs = {},
        provides = { Lines = function() return api.Lines() end },
    })
    return api
end

ns.dungeonRunWords = DRW.Declare(ns, ns.diag)
