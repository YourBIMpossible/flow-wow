local _, ns = ...
-- Z-Flow custom route: the quest lines the player picked (parity rows
-- A1-44, A1-45, A1-47, A1-48; DISPATCH 960, rebuilt on zflow 3253b923).
-- A line is what "Go here next" on a quest step stands for: the quests
-- before it not done yet, the quest, and the quests Questie chains after
-- it, in the order they are done.
--   A1-44  Add(quest): the quest's line joins the custom route (quest
--          lines only: a step with no quest adds nothing).
--   A1-45  RemoveFrom(quest): the line now ends before that quest (its
--          first quest: the line goes); RemoveLine(quest): the whole line.
--   A1-47  a line whose quests are all done (none in the log, each done)
--          leaves with F.DONE; the last one to leave adds F.FINISHED
--          (our own words, DISPATCH 982).
--          The route follows these lines (Nav/TripRoute.lua T.FocusLines,
--          T.Plan; DISPATCH 966): only their quests while any can be done here.
--   A1-48  `<slash> focus` lists the lines, with where a cut line ends and
--          what blocks it; `<slash> focus clear` clears.
-- A1-46's bar under the tracker reads Active() and Titles() and calls
-- Clear() (Muse's design note). Saved per character at char F.PATH
-- ({ { quest, stop, title } }, where Import/FromFlow.lua puts Flow's
-- nav.focus). Quest data is asked of the installed Questie at runtime
-- (client.questieModule("QuestieDB").GetQuest, as Nav/QuestRead.lua asks
-- it) and what is done of client.questDone. Questie missing: a line is its
-- one quest.
-- Compared with Flow Modules/Nav/Focus.lua: F.Before, F.After, F.Line,
-- F.Cut, F.AddKey, F.RemoveFrom, F.RemoveLine, F.Filter's done lines,
-- F.Missing, F.DumpLines and `/flow focus [clear]`. Flow's class-spell
-- line names (teach) are left out: no class quest data here. Flow's route
-- mode words ("back to Most XP", the errand ticks) are not: Z-Flow has no
-- route mode choice. The route walking only these lines is T.Plan's; when
-- none can be done here it plans the usual route and marks it waiting.
-- LOOK ONLY: nothing is accepted, handed in or abandoned. Not tested in game.
--
-- Pure:
--   F.Before(id, get, isDone) -> ids    quests to do before id, earliest first
--   F.After(id, get) -> ids             quests chained after id, in order
--   F.Line(id, get, isDone) -> ids, title
--   F.Cut(ids, stop) -> ids             the ids before stop (nil: all)
--   F.Missing(id, get, isDone) -> ids   named prerequisites the data lacks
--   F.Lines(lines, idsOf, slash[, missingOf]) -> the word's lines
--     get(id) -> Questie's quest table or nil; isDone(id) -> true when done
-- Module (ns.use(F.NAME)): Add, RemoveFrom, RemoveLine, Clear, TitleOf,
--   Quests, Lines, Active, Titles.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local F = {}
N.Focus = F

F.NAME = "focus"
F.WORD = "focus"
F.HELP = "your custom route: routes take only these quest lines' quests (your usual route when none can be done here); focus clear returns to your usual route; focus remove <n> takes line n off"
F.PATH = "state.nav.focus"
F.MAX_BACK = 12              -- Flow: F.MAX_BACK
F.MAX_AFTER = 20             -- Flow: F.MAX_AFTER
F.EVERY = 2                  -- seconds between looks for done lines (Flow's ticker)

F.ADDED = "Custom route: %s added. Your route now follows your custom lines only, and your usual route when none of them can be done here."
F.DONE = "Custom route: every quest of %s is handed in, so it leaves your list."
F.FINISHED = "Your custom route list is empty; the route is your usual one again."
F.HEADER = "custom route lines: %d"
F.LINE = "  %d. %s: quests %s%s"
F.ENDS = " (ends before %s)"
F.BLOCKED = "     blocked: needs quest(s) %s first, which the quest data doesn't have (not routed)"
F.CLEAR_HINT = "  %s focus clear"
F.CLEARED = "custom route cleared"
-- A1-45 (lead section 1059; Flow Modules/Nav/Focus.lua b657e6e5:345-350
-- F.RemoveLine): "focus remove <n>" takes line n, as the focus word numbers
-- them, off the list. Our own words.
F.REMOVED = "Custom route: %s is off your list."
F.NO_LINE = "There is no custom line %s; %s focus lists them."
F.REMOVE_USAGE = "Say %s focus remove <number>; %s focus lists the lines."
F.UNNAMED = "a quest line"
F.NUMBERED = "quest %s"

local function quest(get, id)
    local ok, q = pcall(get, id)
    if ok and type(q) == "table" then return q end
    return nil
end

local function list(v)
    if type(v) == "table" then return v end
    return {}
end

local function named(q)
    if q and type(q.name) == "string" and q.name ~= "" then return q.name end
    return nil
end

function F.Before(id, get, isDone, out, seen, depth, missing)
    out = out or {}
    seen = seen or {}
    depth = depth or 0
    local q = quest(get, id)
    if not q or depth >= F.MAX_BACK then return out end
    local pres = {}
    for _, p in ipairs(list(q.preQuestGroup)) do
        if not isDone(p) then pres[#pres + 1] = p end
    end
    local single, any = list(q.preQuestSingle), false
    for _, p in ipairs(single) do
        if isDone(p) then any = true end
    end
    if not any and #single > 0 then pres[#pres + 1] = single[1] end
    for _, p in ipairs(pres) do
        if not seen[p] then
            seen[p] = true
            if quest(get, p) then
                F.Before(p, get, isDone, out, seen, depth + 1, missing)
                out[#out + 1] = p
            elseif missing then
                missing[#missing + 1] = p
            end
        end
    end
    return out
end

-- The prerequisites of id (not done) the quest data names but cannot
-- give: a line that needs them is blocked there (Flow F.Missing).
function F.Missing(id, get, isDone)
    local missing = {}
    F.Before(id, get, isDone, nil, nil, nil, missing)
    return missing
end

function F.After(id, get)
    local out, seen, cur = {}, { [id] = true }, quest(get, id)
    for _ = 1, F.MAX_AFTER do
        if not cur then break end
        local nextId = tonumber(cur.nextQuestInChain)
        if not nextId or nextId == 0 or seen[nextId] then break end
        cur = quest(get, nextId)
        if not cur then break end
        seen[nextId] = true
        out[#out + 1] = nextId
    end
    return out
end

function F.Line(id, get, isDone)
    local ids, seen = {}, {}
    local function add(x)
        if not seen[x] then
            seen[x] = true
            ids[#ids + 1] = x
        end
    end
    for _, p in ipairs(F.Before(id, get, isDone)) do add(p) end
    add(id)
    for _, n in ipairs(F.After(id, get)) do add(n) end
    local title = named(quest(get, ids[#ids])) or named(quest(get, id))
    if not title then title = F.NUMBERED:format(tostring(id)) end
    return ids, title
end

function F.Cut(ids, stop)
    if stop == nil then return ids end
    local out = {}
    for _, x in ipairs(ids) do
        if x == stop then break end
        out[#out + 1] = x
    end
    return out
end

local function joined(ids)
    local names = {}
    for j, x in ipairs(list(ids)) do names[j] = tostring(x) end
    return table.concat(names, ", ")
end

function F.Lines(lines, idsOf, slash, missingOf)
    local out = { F.HEADER:format(#list(lines)) }
    for i, line in ipairs(list(lines)) do
        local ids, title = idsOf(line)
        local ends = ""
        if line.stop ~= nil then ends = F.ENDS:format(tostring(line.stop)) end
        out[#out + 1] = F.LINE:format(i, tostring(line.title or title or F.UNNAMED), joined(ids), ends)
        local miss = nil
        if missingOf then miss = missingOf(line) end
        if type(miss) == "table" and #miss > 0 then
            out[#out + 1] = F.BLOCKED:format(joined(miss))
        end
    end
    out[#out + 1] = F.CLEAR_HINT:format(tostring(slash or ""))
    return out
end

function F.Declare(k, diag)
    local api = {}
    local ctx

    local function client()
        if ctx and ctx.client then return ctx.client end
        return k.client
    end

    local function store()
        if ctx and ctx.store then return ctx.store end
        return k.store
    end

    local function ask(name, ...)
        local c = client()
        if type(c) ~= "table" or type(c[name]) ~= "function" then return nil end
        local ok, v = pcall(c[name], ...)
        if ok then return v end
        return nil
    end

    local function tell(line)
        local c = client()
        if type(c) ~= "table" or type(c.print) ~= "function" then return end
        pcall(function()
            local said = tostring(line)
            local id = k.id or ns.id
            if type(id) == "table" and type(id.title) == "string" then said = id.title .. ": " .. said end
            c.print(said)
        end)
    end

    -- Questie's GetQuest (either call form, as QuestRead's), or nil.
    local function source()
        local db = ask("questieModule", "QuestieDB")
        if type(db) ~= "table" or type(db.GetQuest) ~= "function" then return nil end
        return function(id)
            local ok, v = pcall(db.GetQuest, id)
            if ok and v ~= nil then return v end
            ok, v = pcall(db.GetQuest, db, id)
            if ok then return v end
            return nil
        end
    end

    local function isDone(id) return ask("questDone", id) == true end

    local function saved()
        local s = store()
        if type(s) ~= "table" then return nil end
        local ok, v = pcall(s.get, s, "char", F.PATH)
        if ok and type(v) == "table" then return v end
        return nil
    end

    -- The saved list, made when there is none; nil when it cannot be saved.
    local function lines()
        local have = saved()
        if have then return have end
        local s = store()
        if type(s) ~= "table" then return nil end
        local ok, set = pcall(s.set, s, "char", F.PATH, {})
        if not ok or not set then return nil end
        return saved()
    end

    local function idsOf(line)
        if type(line) ~= "table" or line.quest == nil then return nil, nil end
        local get = source()
        if not get then return F.Cut({ line.quest }, line.stop), nil end
        local ids, title = F.Line(line.quest, get, isDone)
        return F.Cut(ids, line.stop), title
    end

    local function titleOf(line)
        if type(line.title) == "string" and line.title ~= "" then return line.title end
        local _, title = idsOf(line)
        if title then return title end
        return F.NUMBERED:format(tostring(line.quest))
    end

    local function lineOf(id)
        for i, line in ipairs(saved() or {}) do
            for _, x in ipairs(idsOf(line) or {}) do
                if x == id then return i end
            end
        end
        return nil
    end

    -- DISPATCH 969 (Zen's CHANGES-2): a change to the list plans the route
    -- again at once (Nav/TripRoute.lua Replan: the current quest route,
    -- the player's or one planned by itself, stays what it was).
    local function replan()
        local use = k.use
        if ctx and ctx.use then use = ctx.use end
        if type(use) ~= "function" then return end
        local okUse, route = pcall(use, "tripRoute")
        if not okUse or type(route) ~= "table" or type(route.Replan) ~= "function" then return end
        pcall(route.Replan)
    end

    function api.Add(id)
        id = tonumber(id)
        if not id or lineOf(id) then return nil end
        local mine = lines()
        if not mine then return nil end
        local line = { quest = id }
        line.title = titleOf(line)
        mine[#mine + 1] = line
        tell(F.ADDED:format(line.title))
        replan()
        return line.title
    end

    function api.RemoveFrom(id)
        id = tonumber(id)
        if not id then return false end
        local i = lineOf(id)
        if not i then return false end
        local mine = saved()
        local ids = idsOf(mine[i]) or {}
        if ids[1] == id then
            table.remove(mine, i)
        else
            mine[i].stop = id
        end
        replan()
        return true
    end

    function api.RemoveLine(id)
        id = tonumber(id)
        if not id then return false end
        local i = lineOf(id)
        if not i then return false end
        table.remove(saved(), i)
        replan()
        return true
    end

    -- Empties the custom route and says so (the word and the bar alike).
    -- false: there was nothing to clear.
    function api.Clear()
        local mine = saved()
        if not mine or #mine == 0 then return false end
        for i = #mine, 1, -1 do mine[i] = nil end
        tell(F.CLEARED)
        replan()
        return true
    end

    -- The title of the line that holds quest id, or nil when none does.
    function api.TitleOf(id)
        id = tonumber(id)
        if not id then return nil end
        local i = lineOf(id)
        if not i then return nil end
        return titleOf(saved()[i])
    end

    -- The quests of every line ({ [id] = true }), for a route reader.
    function api.Quests()
        local out = {}
        for _, line in ipairs(saved() or {}) do
            for _, x in ipairs(idsOf(line) or {}) do out[x] = true end
        end
        return out
    end

    -- A1-46: is a custom route on?
    function api.Active()
        local mine = saved()
        return mine ~= nil and #mine > 0
    end

    -- A1-46: the picked lines' titles, in the order they were picked.
    function api.Titles()
        local out = {}
        for _, line in ipairs(saved() or {}) do out[#out + 1] = titleOf(line) end
        return out
    end

    local function missingOf(line)
        local get = source()
        if not get or type(line) ~= "table" or line.quest == nil then return nil end
        return F.Missing(line.quest, get, isDone)
    end

    function api.Lines()
        local id = k.id or ns.id
        local slash = nil
        if type(id) == "table" then slash = id.slash end
        return F.Lines(saved() or {}, idsOf, slash, missingOf)
    end

    -- A1-47: lines whose quests are all done leave, each with a line.
    local function look()
        local mine = saved()
        if not mine or #mine == 0 or not source() then return end
        local inLog = {}
        if type(N.QuestLogRows) == "function" then
            local ok, rows = pcall(N.QuestLogRows, client())
            if ok then
                for _, row in ipairs(list(rows)) do
                    if type(row) == "table" and row.id ~= nil then inLog[row.id] = true end
                end
            end
        end
        local any = false
        for i = #mine, 1, -1 do
            local ids = idsOf(mine[i])
            local left = false
            for _, x in ipairs(ids or {}) do
                if inLog[x] or not isDone(x) then left = true end
            end
            if ids and not left then
                tell(F.DONE:format(titleOf(mine[i])))
                table.remove(mine, i)
                any = true
            end
        end
        if any and #mine == 0 then tell(F.FINISHED) end
        if any then replan() end
    end

    if diag and type(diag.commands) == "table" then
        local function slashOf()
            local id = k.id or ns.id
            if type(id) == "table" then return tostring(id.slash) end
            return ""
        end
        diag.commands[F.WORD] = function(rest)
            local first, arg = tostring(rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
            if first == "clear" then
                if not api.Clear() then tell(F.CLEARED) end
                return
            end
            -- A1-45: one line off, by its number in the list.
            if first == "remove" then
                if arg == nil or arg == "" then return tell(F.REMOVE_USAGE:format(slashOf(), slashOf())) end
                local mine = saved()
                local n = tonumber(arg)
                if not mine or not n or mine[n] == nil then return tell(F.NO_LINE:format(arg, slashOf())) end
                local title = titleOf(mine[n])
                table.remove(mine, n)
                tell(F.REMOVED:format(tostring(title)))
                if #mine == 0 then tell(F.FINISHED) end
                replan()
                return
            end
            for _, line in ipairs(api.Lines()) do tell(line) end
        end
        if type(diag.help) == "table" then diag.help[F.WORD] = F.HELP end
    end

    k:Module({
        name = F.NAME,
        needs = { "client", "store" },
        provides = {
            Add = function(id) return api.Add(id) end,
            RemoveFrom = function(id) return api.RemoveFrom(id) end,
            RemoveLine = function(id) return api.RemoveLine(id) end,
            Clear = function() return api.Clear() end,
            TitleOf = function(id) return api.TitleOf(id) end,
            Quests = function() return api.Quests() end,
            Lines = function() return api.Lines() end,
            Active = function() return api.Active() end,
            Titles = function() return api.Titles() end,
        },
        ticks = { { every = F.EVERY, when = "always", run = function() look() end } },
        start = function(c) ctx = c end,
        stop = function() ctx = nil end,
    })
    return api
end

-- The add-on's own: declared when this file loads, started at login.
ns.focus = F.Declare(ns, ns.diag)
