local _, ns = ...

-- FLOW-PARITY D-33, the no-window step (lead section 1079; Zen-3's PLAN,
-- from-zen RESULTS "PLAN D-33 Flow Meters"), after legacy Flow's
-- Modules/Meters.lua (b657e6e5:1-27, M.Pick :96-102, M.Sort :117-127,
-- M.IsDummy :130-132): who has the most threat and damage per second in
-- your group, the top two and you (the third when you are one of them).
-- Said by the word only: no window (the Flow Meters window is Muse's),
-- nothing saved, nothing counted from a combat log.
--
--   <slash> meters    threat, then damage per second, now
--
-- The numbers are the game's own, through two LEAD NEEDS (Core/Client.lua;
-- until they exist the word says which read is missing):
--   client.groupThreat() -> { { name, value, me, hidden } } | nil
--     you and each group member against your target
--     (UnitDetailedThreatSituation(unit, "target"), the share of the
--     tank's threat in percent), in the group's order
--   client.damageMeter() -> { { name, value, me, hidden } } | nil
--   (grouped: client.grouped(), IsInGroup; true only on a plain yes)
--     the current fight's damage per second, per player
--     (C_DamageMeter.GetCombatSessionFromType(current, damage done),
--     amount per second; me = isLocalPlayer), in the game's order
--   (lead-meters d4c2fb96: threat lists you first, then c.party()'s order,
--   a member not on the list left out, {} with no target; the meter is {}
--   with no fight now.)
--   nil: the read does not exist on this client or failed. hidden = true:
--   value (and maybe name) is a secret the game hides in a fight; it is
--   never compared, added or looked into here, only handed to
--   string.format (under pcall) to be said.
-- Readable lists are sorted, biggest first; a list with any hidden value
-- keeps the order it came in. Shown in a group, or solo when your target
-- is a training dummy, as Flow's.
--
-- Pure:
--   M.Rows(entries, n) -> the rows to say (copies), at most n (3 as made)
--   M.IsDummy(name) -> bool;  M.Show(grouped, targetName) -> bool
--   M.Lines(kind, entries, n) -> the lines for one list
ns.Meters = ns.Meters or {}
local M = ns.Meters

M.NAME = "meters"
M.WORD = "meters"
M.HELP = "who has the most threat and damage per second in your group now: the top two and you"
M.ROWS = 3
M.THREAT = "Threat"
M.DPS = "Damage per second"
M.HEAD = "%s:"
M.HEAD_HIDDEN = "%s (the game hides the numbers in a fight; its own order):"
M.ROW = "  %d. %s %s%s"
M.YOU = " (you)"
M.HIDDEN = "(hidden)"
M.UNNAMED = "?"
M.EMPTY = "  nothing yet."
M.NOT_SHOWN = "The meters are for a group, or a training dummy as your target."
-- Said in plain words, never the client function's name (lead section 1082).
M.NO_READ = "This client gives no %s read yet, so that list cannot be said."
M.READ_WORDS = { groupThreat = "threat", damageMeter = "damage meter" }
-- An empty answer, said as what it is (lead section 1087).
M.EMPTY_FOR = { groupThreat = "  no one is on your target's threat list, or you have no target.",
    damageMeter = "  no fight on the damage meter now." }

local function readable(e)
    return type(e) == "table" and e.hidden ~= true and type(e.value) == "number" and e.value == e.value
end

local function allReadable(list)
    for _, e in ipairs(list) do
        if not readable(e) then return false end
    end
    return true
end

function M.Rows(entries, n)
    if type(entries) ~= "table" then return {} end
    if type(n) ~= "number" or n < 1 then n = M.ROWS end
    local list = {}
    for i, e in ipairs(entries) do
        if type(e) == "table" then
            list[#list + 1] = { name = e.name, value = e.value, me = e.me == true, hidden = e.hidden == true, order = i }
        end
    end
    -- Only a list of plain numbers is sorted; anything hidden keeps the order.
    if allReadable(list) then
        table.sort(list, function(a, b)
            if a.value ~= b.value then return a.value > b.value end
            return a.order < b.order
        end)
    end
    local rows = math.min(n, #list)
    local mine = nil
    for i, e in ipairs(list) do
        if e.me then mine = i end
    end
    local out = {}
    for i = 1, rows do out[i] = list[i] end
    -- Three rows: the top two and you; you in the top two adds the third.
    -- More rows: the top ones, you in the last row if you would fall off.
    if mine ~= nil and mine > rows and rows >= 1 then out[rows] = list[mine] end
    return out
end

function M.IsDummy(name)
    return type(name) == "string" and name:lower():find("dummy", 1, true) ~= nil
end

function M.Show(grouped, targetName)
    if grouped == true then return true end
    return M.IsDummy(targetName)
end

-- A readable amount in short: "56", "1.2k", "34k", "1.2m". A hidden one is
-- handed to string.format("%.0f") under pcall, never compared; when that
-- refuses it (a table, as a secret is in this Lua) or gives no string,
-- M.HIDDEN.
local function amount(e)
    if readable(e) then
        local v = e.value
        if v >= 1e6 then return string.format("%.1fm", v / 1e6) end
        if v >= 1e4 then return string.format("%.0fk", v / 1e3) end
        if v >= 1e3 then return string.format("%.1fk", v / 1e3) end
        return string.format("%.0f", v)
    end
    local ok, text = pcall(string.format, "%.0f", e.value)
    if ok and type(text) == "string" then return text end
    return M.HIDDEN
end

-- Twin's CH1 (lead section 1086): a hidden row's name goes straight to
-- tostring under pcall, before anything compares it; on the real client a
-- secret may say its type is "string". (Twin's CH1, lead section 1095:
-- string.format("%s") refuses a table in Lua 5.1; tostring takes one.) An
-- empty name is said empty, as given (Twin's N2).
local function nameOf(e)
    if e.hidden == true then
        local ok, text = pcall(tostring, e.name)
        if ok and type(text) == "string" then return text end
        return M.UNNAMED
    end
    if type(e.name) == "string" and e.name ~= "" then return e.name end
    return M.UNNAMED
end

function M.Lines(kind, entries, n)
    local list = {}
    if type(entries) == "table" then list = entries end
    local hidden = not allReadable(list)
    local out = {}
    if hidden then out[1] = M.HEAD_HIDDEN:format(kind) else out[1] = M.HEAD:format(kind) end
    local rows = M.Rows(list, n)
    if #rows == 0 then
        out[2] = M.EMPTY
        return out
    end
    for i, e in ipairs(rows) do
        local you = ""
        if e.me then you = M.YOU end
        out[#out + 1] = M.ROW:format(i, nameOf(e), amount(e), you)
    end
    return out
end

function M.Declare(k, diag)
    local api = {}
    local ctx

    local function client()
        if ctx and ctx.client then return ctx.client end
        return k.client
    end
    local function tell(line)
        local c = client()
        if type(c) ~= "table" or type(c.print) ~= "function" then return end
        local id = k.id or ns.id
        pcall(c.print, id.title .. ": " .. tostring(line))
    end
    local function ask(name)
        local c = client()
        if type(c) ~= "table" or type(c[name]) ~= "function" then return false, nil end
        local ok, v = pcall(c[name])
        if not ok then return true, nil end
        return true, v
    end

    function api.Lines()
        -- Twin's N1: the game's own "in a group" read (IsInGroup).
        local _, inGroup = ask("grouped")
        local grouped = inGroup == true
        local _, target = ask("targetName")
        if not M.Show(grouped, target) then return { M.NOT_SHOWN } end
        local out = {}
        for _, part in ipairs({ { "groupThreat", M.THREAT }, { "damageMeter", M.DPS } }) do
            local has, list = ask(part[1])
            -- nil: the read is missing or raised (the lead's shape, lead
            -- section 1087); an empty list is a true answer: no target, or
            -- no fight on the meter now.
            if not has or type(list) ~= "table" then
                out[#out + 1] = M.NO_READ:format(M.READ_WORDS[part[1]])
            elseif #list == 0 then
                out[#out + 1] = M.HEAD:format(part[2])
                out[#out + 1] = M.EMPTY_FOR[part[1]]
            else
                for _, line in ipairs(M.Lines(part[2], list, M.ROWS)) do out[#out + 1] = line end
            end
        end
        return out
    end

    if diag and type(diag.commands) == "table" then
        diag.commands[M.WORD] = function()
            for _, line in ipairs(api.Lines()) do tell(line) end
        end
        if type(diag.help) == "table" then diag.help[M.WORD] = M.HELP end
    end

    k:Module({
        name = M.NAME,
        needs = { "client" },
        provides = { Lines = function() return api.Lines() end },
        start = function(c) ctx = c end,
        stop = function() ctx = nil end,
    })
    return api
end

ns.meters = M.Declare(ns, ns.diag)
