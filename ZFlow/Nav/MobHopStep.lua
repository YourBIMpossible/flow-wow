local _, ns = ...
-- The arrow's step hops from mob group to mob group (FLOW-PARITY A2-25, the
-- arrow hook's logic; lead section 674), after legacy Flow's
-- Modules/Nav/AreaHop.lua (H.Tick, :185-230): while the step is a kill
-- objective, once the player first reaches one of its mob groups, the
-- arrow points at the group being worked; when that group is worked (the
-- player walked out of it, or stood in it Nav/MobHop.lua MH.STAY seconds
-- with no fight and nothing looted) it points at the next group not yet
-- worked, in Nav/MobHop.lua's chain order. Until the first group is
-- reached, and once every group is worked, the arrow goes the usual way.
--
-- The groups are Nav/MobHop.lua's (module "mobHop", Plan(npcId)), from the
-- player's Questie spawns. The mob is Questie's: the quest's ObjectiveData[i]
-- of Type "monster" (objective i of the log is ObjectiveData[i], as
-- Nav/QuestRead.lua reads it). LOOK ONLY: nothing is targeted or cast.
--
-- A worked group rests MobHop.lua MH.REST seconds, then counts again, and a
-- group further than MH.RANGE yards is not offered; the next group is the
-- nearest such one (Flow H.Resting :101-104, H.Next :108-119). Without
-- yards the chain order is kept. The arrow's line "Next group: N yd"
-- (Flow H.Text :142) is the lead's: the step carries
-- hop = { n, of, yards, next = { n, yards } or nil } for it.
--
-- Pure:
--   HS.NpcOf(quest, i) -> the mob id of a kill objective, or nil
--   HS.Next(state, count, f) -> the group to point at (1..count), or nil
--     state: kept between calls ({} to start); f = { inside = the group the
--     player stands in or nil, now, busy (last fight or loot), done,
--     yards = { [i] = yards to group i } or nil }
--   HS.After(state, count, f) -> the group after the one pointed at, or nil
--   HS.Point(step, groups, n, yards, nextN, nextYards) -> a copy of step
--     pointed at group n
-- Module "mobHopStep": Refine(step) -> the step pointed at its group, or
--   the step itself. The arrow's hook (UI/Arrow.lua, the lead's) calls it.
--
-- A2-25 part (b), lead section 1009. A collect objective (an item: the
-- mobs that drop it and the objects that hold it, Questie's npcDrops and
-- objectDrops) and an object objective hop as a kill objective does. The
-- groups are those of the step's objective and of the other open
-- objectives of the quest log (HS.Open, MobHop.lua MH.AHEAD of them, the
-- step's first; Flow H.Collect :82-97 looks the route's steps ahead), each
-- objective's grouped by itself; a group not the step's own carries its
-- objective's words: hop.title, hop.next.title. They are planned again
-- when the open objectives change or MH.REFRESH seconds pass (Flow :165),
-- and the groups worked keep that mark by id (HS.Remap). Herb and ore
-- steps are not quest objectives and never reach here.
-- On a taxi, dead or a ghost (HS.Halted) the step goes the usual way and
-- the time does not count as standing in a group (Flow H.Tick :190-196).
-- The player's own waypoint and follow come before the quest step in the
-- arrow's chain (UI/Arrow.lua :793-802, :908), so the hook never runs then.
--   HS.SourcesOf(quest, i[, db]) -> { npcs, objects } of objective i, or nil
--   HS.Open(rows, current) -> { { quest, objective, key, title } }
--   HS.Halted(client) -> "taxi", "dead" or nil
--   HS.Remap(state, oldIds, newIds) -> state with its groups by new index
-- A2-25 part (c): setting HS.SETTING (bool, account), on as made (Flow's
-- default); off, Refine returns the step itself. "<slash> hop on|off"
-- switches it and says the state; the words are ours (section 757).
-- Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local HS = {}
N.MobHopStep = HS

HS.NAME = "mobHopStep"
HS.BUSY_EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "LOOT_OPENED" }
HS.SETTING = "arrow.mobHop"
HS.WORD = "hop"
HS.LABEL = "Arrow walks you from group to group"
HS.HELP = "the arrow walks you from group to group of a quest's mobs and things: hop on|off"

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function ids(list)
    local out = {}
    if type(list) == "table" then
        for _, id in ipairs(list) do if type(id) == "number" then out[#out + 1] = id end end
    end
    return out
end

local function itemDrops(db, id)
    if type(db) ~= "table" then return nil end
    if type(db.QueryItemSingle) == "function" then
        local okN, npcs = pcall(db.QueryItemSingle, id, "npcDrops")
        local okO, objects = pcall(db.QueryItemSingle, id, "objectDrops")
        return ids(okN and npcs or nil), ids(okO and objects or nil)
    end
    if type(db.GetItem) == "function" then
        local ok, item = pcall(db.GetItem, id)
        if not ok or type(item) ~= "table" then return nil end
        return ids(item.npcDrops), ids(item.objectDrops)
    end
    return nil
end

function HS.SourcesOf(quest, i, db)
    if type(quest) ~= "table" or type(quest.ObjectiveData) ~= "table" or type(i) ~= "number" then return nil end
    local o = quest.ObjectiveData[i]
    if type(o) ~= "table" or type(o.Id) ~= "number" then return nil end
    if o.Type == "monster" then return { npcs = { o.Id }, objects = {} } end
    if o.Type == "object" then return { npcs = {}, objects = { o.Id } } end
    if o.Type == "item" then
        local npcs, objects = itemDrops(db, o.Id)
        if npcs == nil or (#npcs == 0 and #objects == 0) then return nil end
        return { npcs = npcs, objects = objects }
    end
    return nil
end

function HS.Open(rows, current)
    local out, seen = {}, {}
    local cap = (N.MobHop and N.MobHop.AHEAD) or 12
    local function add(quest, i, title)
        local key = tostring(quest) .. ":" .. tostring(i)
        if seen[key] or #out >= cap then return end
        seen[key] = true
        out[#out + 1] = { quest = quest, objective = i, key = key, title = title }
    end
    local function titleOf(row, o)
        if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then return o.text end
        return row.title
    end
    rows = type(rows) == "table" and rows or {}
    if type(current) == "table" and current.quest ~= nil and type(current.objective) == "number" then
        local title
        for _, row in ipairs(rows) do
            if type(row) == "table" and row.id == current.quest and type(row.objectives) == "table" then
                title = titleOf(row, row.objectives[current.objective])
            end
        end
        add(current.quest, current.objective, title)
    end
    for _, row in ipairs(rows) do
        if type(row) == "table" and not row.complete and not row.failed and type(row.objectives) == "table" then
            for i, o in ipairs(row.objectives) do
                if not (type(o) == "table" and o.done) then add(row.id, i, titleOf(row, o)) end
            end
        end
    end
    return out
end

function HS.Halted(client)
    if type(client) ~= "table" then return nil end
    local function yes(name)
        if type(client[name]) ~= "function" then return false end
        local ok, v = pcall(client[name])
        return ok and v == true
    end
    if yes("onTaxi") then return "taxi" end
    if yes("dead") or yes("ghost") then return "dead" end
    return nil
end

function HS.Remap(state, oldIds, newIds)
    if type(state) ~= "table" then return state end
    local at = {}
    for j, id in ipairs(type(newIds) == "table" and newIds or {}) do at[id] = j end
    local old = type(oldIds) == "table" and oldIds or {}
    if type(state.worked) == "table" then
        local worked = {}
        for i, t in pairs(state.worked) do
            local j = old[i] ~= nil and at[old[i]] or nil
            if j then worked[j] = t end
        end
        state.worked = worked
    end
    if state.at ~= nil then
        local j = old[state.at] ~= nil and at[old[state.at]] or nil
        if j then
            state.at = j
        else
            state.at, state.entered, state.since = nil, false, nil
        end
    end
    return state
end

function HS.NpcOf(quest, i)
    if type(quest) ~= "table" or type(quest.ObjectiveData) ~= "table" or type(i) ~= "number" then return nil end
    local o = quest.ObjectiveData[i]
    if type(o) ~= "table" or o.Type ~= "monster" or type(o.Id) ~= "number" then return nil end
    return o.Id
end

-- The nearest group not resting, within range, and not `skip`; without
-- yards, the first such in chain order.
local function nextFree(state, count, f, skip)
    local MH = N.MobHop
    local best, bestD
    for i = 1, count do
        local resting = false
        if MH then resting = MH.Resting(state.worked[i], f.now) end
        local d
        if type(f.yards) == "table" then d = f.yards[i] end
        local inRange = true
        if MH and finite(d) and d > MH.RANGE then inRange = false end
        if i ~= skip and not resting and inRange then
            if not finite(d) then
                if best == nil then return i end
            elseif bestD == nil or d < bestD then
                best, bestD = i, d
            end
        end
    end
    return best
end

local function markWorked(state, f)
    local at = f.now
    if not finite(at) then at = 0 end
    state.worked[state.at] = at
end

function HS.Next(state, count, f)
    if type(state) ~= "table" or type(f) ~= "table" or not finite(count) or count < 1 then return nil end
    if f.done == true then return nil end
    if not state.started then
        if f.inside == nil then return nil end
        state.started, state.worked = true, {}
        state.at, state.entered, state.since = f.inside, true, f.now
        return state.at
    end
    if f.inside ~= nil and f.inside == state.at then
        if not state.entered then state.entered, state.since = true, f.now end
        local MH = N.MobHop
        if MH and MH.MoveOn({ now = f.now, since = state.since, busy = f.busy }) then
            markWorked(state, f)
            state.at, state.entered, state.since = nextFree(state, count, f), false, nil
        end
        return state.at
    end
    if f.inside ~= nil then
        if state.entered then markWorked(state, f) end
        state.at, state.entered, state.since = f.inside, true, f.now
        return state.at
    end
    if state.at ~= nil and state.entered then
        markWorked(state, f)
        state.at, state.entered, state.since = nil, false, nil
    end
    if state.at == nil then state.at = nextFree(state, count, f) end
    return state.at
end

function HS.After(state, count, f)
    if type(state) ~= "table" or type(state.worked) ~= "table" or type(f) ~= "table" then return nil end
    if state.at == nil or not finite(count) then return nil end
    return nextFree(state, count, f, state.at)
end

function HS.Point(step, groups, n, yards, nextN, nextYards)
    if type(step) ~= "table" or type(groups) ~= "table" or type(groups[n]) ~= "table" then return step end
    local g = groups[n]
    local out = {}
    for key, v in pairs(step) do out[key] = v end
    out.place = { map = g.map, x = g.x, y = g.y }
    local own = tostring(step.quest) .. ":" .. tostring(step.objective)
    out.hop = { n = n, of = #groups, yards = yards }
    if g.key ~= nil and g.key ~= own then out.hop.title = g.title end
    if type(nextN) == "number" then
        out.hop.next = { n = nextN, yards = nextYards }
        local h = groups[nextN]
        if type(h) == "table" and h.key ~= nil and h.key ~= own then out.hop.next.title = h.title end
    end
    return out
end

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if ok then return v end
    return nil
end

function HS.Declare(k, diag)
    local api = {}
    local ctx, key, groups, state, busy
    local cancels = {}

    local function client() return ctx and ctx.client or k.client end

    -- The groups of the step's objective and of the other open objectives,
    -- planned again when those change or MobHop.lua MH.REFRESH seconds pass.
    local sig, plannedAt, groupIds
    local function groupsOf(step)
        local c = client()
        local db = ask(c, "questieModule", "QuestieDB")
        if type(db) ~= "table" or type(db.GetQuest) ~= "function" then return nil end
        local function sources(q, i)
            local okQ, quest = pcall(db.GetQuest, q)
            if not okQ then return nil end
            return HS.SourcesOf(quest, i, db)
        end
        if not sources(step.quest, step.objective) then return nil end
        local open = HS.Open(N.QuestLogRows and N.QuestLogRows(c) or {}, step)
        local sets, keys = {}, {}
        for _, o in ipairs(open) do
            local src = sources(o.quest, o.objective)
            if src then
                sets[#sets + 1] = { key = o.key, title = o.title, src = src }
                keys[#keys + 1] = o.key .. "=" .. tostring(o.title)
            end
        end
        local want = table.concat(keys, "|")
        local now = ask(c, "now")
        local MH = N.MobHop
        local stale = want ~= sig or groups == nil
        if not stale and MH and finite(now) and finite(plannedAt) and now - plannedAt >= MH.REFRESH then stale = true end
        if not stale then return groups end
        local hop = k.use and k.use("mobHop")
        if type(hop) ~= "table" or type(hop.PlanSets) ~= "function" then return nil end
        local okP, planned = pcall(hop.PlanSets, sets)
        sig, plannedAt = want, now
        local newIds = {}
        if okP and type(planned) == "table" and #planned > 0 then
            for i, g in ipairs(planned) do newIds[i] = g.id end
            groups = planned
        else
            groups = nil
        end
        state = state or {}
        HS.Remap(state, groupIds, newIds)
        groupIds = newIds
        return groups
    end

    function api.Refine(step)
        if type(step) ~= "table" or step.quest == nil or type(step.objective) ~= "number" or step.turnIn then
            return step
        end
        if ctx and ctx.settings and ctx.settings:get(HS.SETTING) == false then return step end
        local c = client()
        if HS.Halted(c) then
            if type(state) == "table" then state.entered, state.since = false, nil end
            return step
        end
        local list = groupsOf(step)
        if not list then return step end
        local here = ask(c, "position")
        if type(here) ~= "table" then return step end
        local size = ask(c, "mapSize", here.map)
        if type(size) ~= "table" or not finite(size.w) or not finite(size.h) then
            return step
        end
        local inside, yardsTo = nil, {}
        local MH = N.MobHop
        for i, g in ipairs(list) do
            local dx, dy = (g.x - here.x) * size.w, (g.y - here.y) * size.h
            yardsTo[i] = math.sqrt(dx * dx + dy * dy)
            if inside == nil and g.map == here.map and MH and yardsTo[i] <= MH.INSIDE then inside = i end
        end
        local f = { inside = inside, now = ask(c, "now"), busy = busy, done = step.done, yards = yardsTo }
        local n = HS.Next(state, #list, f)
        if not n then return step end
        local after = HS.After(state, #list, f)
        local afterYards
        if after then afterYards = yardsTo[after] end
        return HS.Point(step, list, n, yardsTo[n], after, afterYards)
    end

    k:Module({
        name = HS.NAME,
        needs = { "client", "settings" },
        settings = { {
            -- A new row, on as made (as Flow's): a changed behaviour,
            -- reviewed from another lane (lead section 557).
            key = HS.SETTING, scope = "account", type = "bool", default = true,
            label = HS.LABEL,
            help = "While a quest needs mobs killed or things picked up in an area, the arrow points at "
                .. "the group you are working, then at the nearest one you have not. Off, it keeps to the "
                .. "quest's usual spot.",
            group = "travel.arrow",
            synonyms = { "hop", "group", "mobs", "area", "arrow", "camp" },
        } },
        provides = { Refine = function(step) return api.Refine(step) end },
        start = function(c)
            ctx = c
            if type(c.client.listen) == "function" then
                for _, event in ipairs(HS.BUSY_EVENTS) do
                    local okL, cancel = pcall(c.client.listen, event, function() busy = ask(client(), "now") end)
                    if okL and type(cancel) == "function" then cancels[#cancels + 1] = cancel end
                end
            end
        end,
        stop = function()
            for _, cancel in ipairs(cancels) do pcall(cancel) end
            cancels, ctx, key, groups, state, busy = {}, nil, nil, nil, nil, nil
            sig, plannedAt, groupIds = nil, nil, nil
        end,
    })
    if diag and type(diag.commands) == "table" then
        diag.commands[HS.WORD] = function(rest)
            if not ctx then return end
            local word = tostring(rest or ""):lower():match("^%s*(%S*)")
            if word == "on" or word == "off" then ctx.settings:set(HS.SETTING, word == "on") end
            local state = "on"
            if ctx.settings:get(HS.SETTING) == false then state = "off" end
            ctx.client.print(ns.id.title .. ": arrow group to group: " .. state
                .. " (" .. ns.id.slash .. " " .. HS.WORD .. " on|off).")
        end
        if type(diag.help) == "table" then diag.help[HS.WORD] = HS.HELP end
    end
    return api
end

ns.mobHopStep = HS.Declare(ns, ns.diag)
