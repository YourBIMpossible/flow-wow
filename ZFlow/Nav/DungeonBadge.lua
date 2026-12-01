local _, ns = ...
-- The dungeon key badge (FLOW-PARITY B-55), the logic half: a port of
-- legacy Flow's Modules/Nav/Dungeons.lua status() (:1907-1927). A small
-- badge by the quest list shows a run worth doing, or the one prepared:
-- its XP ratio as "2.5x", a tooltip, and a click that prepares or cancels
-- it. Drawing the badge is Muse's; nothing here draws. Pure Lua 5.1.
--
-- The ratio is the player's own measured one (Nav/DungeonVisit.lua
-- V.Ratio: this character's last run of that dungeon against its questing
-- XP per hour), so a run never measured shows "?" and is never suggested;
-- owner section 611. Flow estimated unmeasured runs; that is left out.
--
--   B.Best(list) -> the run with the highest measured ratio, or nil
--     list: { { key, name, ratio, count } }. B-54 (lead section 1031; Flow
--     Dungeons.lua D:Best :957-963): only a run with count (the quests for
--     you now, a whole number) at least B.MIN_QUESTS and ratio at least
--     B.THRESHOLD; a tie goes to the lower name.
--   B.CountOf(st, client, key) -> the quests for you now in that dungeon:
--     the Dungeon Quests pane's quests in your log and to pick up
--     (Nav/DungeonRead.lua R.Pane, "log" and "pickup"), or nil when the
--     pane cannot say.
--   B.Status(s) -> badge | nil
--     s = { inside, prepared = run, best = run, solo, tip = lines }
--     badge = { key, text, tone ("good" | "muted"), tip, action
--               ("prepare" | "cancel"), clickText }
--   B.Build(k, st[, countOf]) -> s, for Status (lead section 639): the
--     refresh hook is one call, B.Status(B.Build(k, st)). k: the add-on's
--     kit (k.client, k.use, k.settings); st: the Dungeon Quests reader's
--     state (Nav/DungeonRead.lua); countOf(key) -> count, B.CountOf by
--     default. B-54: a run is suggested only while "Suggest dungeons"
--     (B.SUGGEST_SETTING, off by default) is on; the prepared run, the
--     player's own, shows either way.
--     prepared comes from the "dungeonRun" module (Nav/DungeonRun.lua,
--     branch zflow-zen3-b50-wire): nil while that module is not loaded.
--     Ratios come from "dungeonVisit" (Ratio); nil without it.
local B = {}
ns.DungeonBadge = B

B.PREPARE = "Prepare this run"
B.CANCEL = "Cancel this run"
B.NEEDS_GROUP = "Needs a group."
B.UNKNOWN = "?"
-- B-54 (lead sections 1029, 1031): Flow's D.MIN_QUESTS and D.THRESHOLD
-- (Dungeons.lua :35-36), checked against the player's own reads: the
-- quests for you now (B.CountOf) and your measured ratio (dungeonVisit).
B.MIN_QUESTS = 3
B.THRESHOLD = 1.25
B.SUGGEST_SETTING = "nav.dungeonSuggest"

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function whole(v)
    return finite(v) and v >= 0 and math.floor(v) == v
end

function B.Best(list)
    local best
    if type(list) ~= "table" then return nil end
    for _, run in ipairs(list) do
        if type(run) == "table" and finite(run.ratio) and run.ratio >= B.THRESHOLD
            and whole(run.count) and run.count >= B.MIN_QUESTS then
            local better = best == nil or run.ratio > best.ratio
            if not better and run.ratio == best.ratio then better = tostring(run.name) < tostring(best.name) end
            if better then best = run end
        end
    end
    return best
end

function B.CountOf(st, client, key)
    local R = ns.DungeonRead
    if type(R) ~= "table" or type(R.Pane) ~= "function" or type(st) ~= "table" or key == nil then return nil end
    local ok, pane = pcall(R.Pane, st, client, key)
    if not ok or type(pane) ~= "table" or pane.why ~= nil or type(pane.groups) ~= "table" then return nil end
    local n = 0
    for _, g in ipairs(pane.groups) do
        if type(g) == "table" and (g.id == "log" or g.id == "pickup") and type(g.rows) == "table" then
            n = n + #g.rows
        end
    end
    return n
end

function B.Status(s)
    if type(s) ~= "table" or s.inside == true then return nil end
    local run, action, clickText = s.prepared, "cancel", B.CANCEL
    if type(run) ~= "table" then run, action, clickText = s.best, "prepare", B.PREPARE end
    if type(run) ~= "table" or run.key == nil then return nil end
    local text = B.UNKNOWN
    if finite(run.ratio) then text = string.format("%.1fx", run.ratio) end
    local tip = {}
    for _, line in ipairs(type(s.tip) == "table" and s.tip or {}) do tip[#tip + 1] = line end
    local tone = "good"
    if s.solo == true then
        tone = "muted"
        tip[#tip + 1] = B.NEEDS_GROUP
    end
    return { key = run.key, text = text, tone = tone, tip = tip, action = action, clickText = clickText }
end

local KINDS = { party = true, raid = true }

local function ask(obj, name, ...)
    if type(obj) ~= "table" or type(obj[name]) ~= "function" then return nil end
    local ok, v = pcall(obj[name], ...)
    if ok then return v end
    return nil
end

local function use(k, name)
    if type(k) ~= "table" or type(k.use) ~= "function" then return nil end
    local ok, m = pcall(k.use, name)
    if ok and type(m) == "table" then return m end
    return nil
end

-- B-54: "Suggest dungeons" is on; a setting that cannot be read is off.
local function suggestOn(k)
    local s = k.settings
    if type(s) ~= "table" or type(s.get) ~= "function" then return false end
    local ok, v = pcall(s.get, s, B.SUGGEST_SETTING)
    return ok and v == true
end

function B.Build(k, st, countOf)
    if type(k) ~= "table" then return {} end
    local c = k.client
    if type(countOf) ~= "function" then
        countOf = function(key) return B.CountOf(st, c, key) end
    end
    local inst = ask(c, "instance")
    local inside = type(inst) == "table" and inst.inside == true and KINDS[inst.kind] == true
    local visit = use(k, "dungeonVisit")
    local function ratio(name)
        local v = ask(visit, "Ratio", name)
        if finite(v) then return v end
        return nil
    end
    local prepared
    local state = ask(use(k, "dungeonRun"), "State")
    if type(state) == "table" and state.key ~= nil then
        prepared = { key = state.key, name = state.name, ratio = ratio(state.name) }
    end
    local list = {}
    local R = ns.DungeonRead
    local suggest = suggestOn(k)
    if suggest and R and type(R.List) == "function" then
        for _, d in ipairs(R.List(st)) do
            local run = { key = d.key, name = d.name, ratio = ratio(d.name) }
            -- The pane only for a run measured well enough to be suggested.
            if finite(run.ratio) and run.ratio >= B.THRESHOLD then
                local okC, n = pcall(countOf, d.key)
                if okC then run.count = n end
            end
            list[#list + 1] = run
        end
    end
    local best = nil
    if suggest then best = B.Best(list) end
    local shown = prepared or best
    local tip = {}
    if type(shown) == "table" then
        tip[1] = tostring(shown.name)
        local V = ns.DungeonVisit
        if finite(shown.ratio) and V and type(V.RATE) == "string" then tip[2] = V.RATE:format(shown.ratio) end
    end
    return { inside = inside, prepared = prepared, best = best, solo = ask(c, "grouped") ~= true, tip = tip }
end
