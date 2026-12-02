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
-- yards the chain order is kept. The arrow's line "More N yd away"
-- (Flow H.Text :142) is the lead's: the step carries
-- hop = { n, of, yards, next = { n, yards } or nil } for it.
--
-- Pure:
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
--   HS.SourcesOf(quest, i[, db]) -> { npcs, objects[, coords] } of
--       objective i, or nil: Nav/QuestRead.lua N.ObjectiveSources
--   HS.Open(rows, current) -> { { quest, objective, key, title } }
--   HS.Halted(client) -> "taxi", "dead" or nil
--   HS.Remap(state, oldIds, newIds) -> state with its groups by new index
--   HS.YardsTo(group, here, size) -> yards to the group's nearest spot (its
--       middle when it has none), as MobHop.lua's header and Flow H.YardsTo
--       :80-88 measure; Zen's note (f), lead section 1012
--   HS.Inside(groups, here, size, yards) -> the nearest group on here.map
--       within MH.INSIDE of a spot, or nil; fills yards[i] for each group
-- A2-25 part (c): setting HS.SETTING (bool, account), on as made (Flow's
-- default); off, Refine returns the step itself. "<slash> hop on|off"
-- switches it and says the state; the words are ours (section 757).
-- The minimap area outline's feed (lead DISPATCH, the area OUTLINE): the
-- places of the objective the arrow points at, as Flow's Goals.lua gives
-- a kill, collect or use objective its area (:285 :351 :399). Never read
-- from routeArea.
--   HS.AreaPoints(db, zones, quest, i, map[, cap]) -> { { map, x, y } } of
--       objective i's spawns on map, at most cap (HS.AREA_MAX), or nil
--   module Area(heading) -> those places for the quest step Refine last
--       gave, when heading is that step's place; else nil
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
HS.AREA_MAX = 80     -- places in the area at most, as Flow's Goals.lua MAX_POINTS
HS.HELP = "the arrow walks you from group to group of a quest's mobs and things: hop on|off"

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function HS.SourcesOf(quest, i, db)
    if type(quest) ~= "table" or type(quest.ObjectiveData) ~= "table" or type(i) ~= "number" then return nil end
    if type(N.ObjectiveSources) ~= "function" then return nil end
    return N.ObjectiveSources(db, quest.ObjectiveData[i])
end

function HS.Open(rows, current)
    local out, seen = {}, {}
    local cap = 12
    if N.MobHop and N.MobHop.AHEAD then cap = N.MobHop.AHEAD end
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
    if type(rows) ~= "table" then rows = {} end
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

function HS.YardsTo(g, here, size)
    if type(g) ~= "table" or type(here) ~= "table" or type(size) ~= "table" then return nil end
    local function to(x, y)
        if type(x) ~= "number" or type(y) ~= "number" then return nil end
        local dx, dy = (x - here.x) * size.w, (y - here.y) * size.h
        return math.sqrt(dx * dx + dy * dy)
    end
    local best
    if type(g.spots) == "table" then
        for _, sp in ipairs(g.spots) do
            local d
            if type(sp) == "table" then d = to(sp.x, sp.y) end
            if d and (best == nil or d < best) then best = d end
        end
    end
    if best == nil then best = to(g.x, g.y) end
    return best
end

function HS.Inside(groups, here, size, yards)
    local MH = N.MobHop
    local inside, near
    if type(groups) ~= "table" then groups = {} end
    for i, g in ipairs(groups) do
        local d = HS.YardsTo(g, here, size)
        if type(yards) == "table" then yards[i] = d end
        if d and MH and type(here) == "table" and g.map == here.map and d <= MH.INSIDE
            and (near == nil or d < near) then
            inside, near = i, d
        end
    end
    return inside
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
    if type(newIds) == "table" then
        for j, id in ipairs(newIds) do at[id] = j end
    end
    local old = {}
    if type(oldIds) == "table" then old = oldIds end
    if type(state.worked) == "table" then
        local worked = {}
        for i, t in pairs(state.worked) do
            local j
            if old[i] ~= nil then j = at[old[i]] end
            if j then worked[j] = t end
        end
        state.worked = worked
    end
    if state.at ~= nil then
        local j
        if old[state.at] ~= nil then j = at[old[state.at]] end
        if j then
            state.at = j
        else
            state.at, state.entered, state.since = nil, false, nil
        end
    end
    return state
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
    -- A mob group is an area in A1-09's sense (its own inside rule is the
    -- same 45 yards, MH.INSIDE): the step carries the area radius, so
    -- Guide reports the player here in the band and the arrow rings.
    out.radius = N.AREA_YARDS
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

function HS.AreaPoints(db, zones, quest, i, map, cap)
    local MH = N.MobHop
    if map == nil or not MH or type(N.ProfSpotsOf) ~= "function" then return nil end
    local src = HS.SourcesOf(quest, i, db)
    if not src then return nil end
    local most = HS.AREA_MAX
    if finite(cap) then most = cap end
    local spots = N.ProfSpotsOf(zones, MH.SpawnsFor(db, src), most, map)
    if #spots == 0 then return nil end
    return spots
end

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if ok then return v end
    return nil
end

function HS.Declare(k, diag)
    local api = {}
    local ctx, groups, state, busy
    local cancels = {}

    local function client()
        if ctx and ctx.client then return ctx.client end
        return k.client
    end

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
        local rows = {}
        if N.QuestLogRows then rows = N.QuestLogRows(c) end
        local open = HS.Open(rows, step)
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

    local function refine(step)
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
        local yardsTo = {}
        local inside = HS.Inside(list, here, size, yardsTo)
        local f = { inside = inside, now = ask(c, "now"), busy = busy, done = step.done, yards = yardsTo }
        local n = HS.Next(state, #list, f)
        if not n then return step end
        local after = HS.After(state, #list, f)
        local afterYards
        if after then afterYards = yardsTo[after] end
        return HS.Point(step, list, n, yardsTo[n], after, afterYards)
    end

    -- The quest step Refine last gave, for the area; the area kept by
    -- quest, objective and map so a look does not read Questie again.
    local seen, areaKey, areaPts
    function api.Refine(step)
        local out = refine(step)
        seen = nil
        if type(step) == "table" and step.quest ~= nil and type(step.objective) == "number" and not step.turnIn
            and type(out) == "table" and type(out.place) == "table" then
            seen = { quest = step.quest, objective = step.objective, place = out.place }
        end
        return out
    end

    function api.Area(heading)
        if not seen or type(heading) ~= "table" then return nil end
        local p = seen.place
        if heading.map ~= p.map or heading.x ~= p.x or heading.y ~= p.y then return nil end
        local c = client()
        local here = ask(c, "position")
        if type(here) ~= "table" or here.map == nil then return nil end
        local key = tostring(seen.quest) .. ":" .. tostring(seen.objective) .. ":" .. tostring(here.map)
        if key == areaKey then return areaPts end
        local db = ask(c, "questieModule", "QuestieDB")
        if type(db) ~= "table" or type(db.GetQuest) ~= "function" then return nil end
        local okQ, quest = pcall(db.GetQuest, seen.quest)
        if not okQ then return nil end
        areaKey = key
        areaPts = HS.AreaPoints(db, ask(c, "questieModule", "ZoneDB"), quest, seen.objective, here.map)
        return areaPts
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
        provides = { Refine = function(step) return api.Refine(step) end,
                     Area = function(heading) return api.Area(heading) end },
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
            cancels, ctx, groups, state, busy = {}, nil, nil, nil, nil
            sig, plannedAt, groupIds = nil, nil, nil
            seen, areaKey, areaPts = nil, nil, nil
        end,
    })
    if diag and type(diag.commands) == "table" then
        diag.commands[HS.WORD] = function(rest)
            if not ctx then return end
            local word = tostring(rest or ""):lower():match("^%s*(%S*)")
            -- Guarded as the other words are (Plexy's nit, lead section 1031):
            -- a refused write or a failing print breaks nothing.
            if word == "on" or word == "off" then pcall(ctx.settings.set, ctx.settings, HS.SETTING, word == "on") end
            local state = "on"
            local okG, v = pcall(ctx.settings.get, ctx.settings, HS.SETTING)
            if okG and v == false then state = "off" end
            pcall(ctx.client.print, ns.id.title .. ": arrow group to group: " .. state
                .. " (" .. ns.id.slash .. " " .. HS.WORD .. " on|off).")
        end
        if type(diag.help) == "table" then diag.help[HS.WORD] = HS.HELP end
    end
    return api
end

ns.mobHopStep = HS.Declare(ns, ns.diag)

-- ----------------------------------------------------------------------
-- The target button module ("targetStep") lives in this file, folded in
-- from its own Nav/TargetStep.lua (build-targetbutton-r2, White's recut
-- ask): no new addon file and no load-list line, so the slice ships by
-- /reload. The code below is the r1 module unchanged in effect.
-- The target button (owner's ask, 2026-12-01): while the player's
-- current quest step is to slay ONE specific named mob, a button stands
-- with the Flow buttons reading "Target: <name>"; the player clicks it
-- and the mob is targeted, instead of typing /target and the name.
-- The owner's narrowing, his words: "Only when it's a specific add,
-- like if I'm trying to kill Bloodfury Ripper Elite, I'd like to find
-- that add. I don't need it to do every single different version or
-- option inside a quest." So: a count objective (kill 10 harpies), an
-- objective naming several mobs, a place, object or item step and a
-- turn-in all get NO button.
--
-- The game forbids an add-on targeting anything without a real click,
-- so the button is a secure macro button (the client's clickRow,
-- Core/Client.lua c.clickRow: SecureActionButtonTemplate) holding
-- type = "macro" and macrotext = "/targetexact <name>". The click is
-- the player's; nothing here targets, clicks or casts for them. A
-- secure button's attributes can only be set out of combat (the
-- client's handles answer false, "lockdown" in one), so in a fight the
-- button keeps the aim it last took, and the new aim is set when the
-- fight ends (PLAYER_REGEN_ENABLED) or on the next refresh tick.
--
-- Pure:
--   TS.Spec(step, quest, db) -> { name, macro } or nil
--     step:  the arrow's quest step, Nav/QuestSource.lua's shape
--            ({ quest, objective, turnIn, label, detail }); detail is
--            the objective's own text (Nav/QuestSource.lua:69-70).
--     quest: the quest's Questie row (db.GetQuest(step.quest)); its
--            ObjectiveData[i] is objective i of the log
--            (Nav/QuestRead.lua:23).
--     db:    QuestieDB, for GetNPC(id).name (Nav/DungeonRead.lua:568).
--   TS.Label(spec) -> "Target: <name>" or nil
--
-- The single-named-mob reading, from the structured data first:
-- ObjectiveData[i].Type is "monster" (the one switch,
-- Nav/QuestRead.lua:221-232) and its Id resolves to exactly ONE npc
-- id. The required count is the one fact the client does not hand the
-- modules in structured form: c.questLog (Core/Client.lua:2483) keeps
-- only { text, done } of each objective, dropping the game's
-- numRequired. The count is therefore read from the objective's own
-- text the way the add-on already reads it (UI/PlateQuests.lua:103-108,
-- Nav/TrackerList.lua:103): "x/y" in step.detail; the button needs
-- y = 1 and x = 0. No count in the words, no button: never guessed.
--
-- Module "targetStep": Watch(step) is the one call the arrow's hook
-- makes with the settled quest step (or nil) — the hook itself is the
-- lead's patch to UI/Arrow.lua, named in this slice's READY beside the
-- CLIENT NEED for the two handle methods the button's docking and
-- words take (clickRow h.anchor, buttonFace h.word). Without them the
-- module still stands the button (at a fallback place, with the face's
-- creation label) and aims it; it is inert only where the client makes
-- no clickRow at all. Setting TS.SETTING (bool, account), on as made:
-- off, Watch records nothing and no button stands.
-- Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local TS = {}
N.TargetStep = TS

TS.NAME = "targetStep"
TS.SETTING = "targetButton.enabled"
TS.LABEL = "Target button for named quest mobs"
TS.FRAME = "TargetButton"          -- the clickRow's name is framePrefix .. this
TS.SIZE = 52                       -- the Flow button's side (Rotation/FlowButton.lua:98)
TS.FACE_WORD = "Target:"           -- the face's word until h.word names the mob
TS.DEFAULT_POINT = { "CENTER", "CENTER", 0, -140 }   -- fallback place, only until h.anchor lands

-- A number or a list of them -> the whole ids above 0, as a list
-- (Nav/QuestRead.lua's idList, the same reading).
local function idList(v)
    local out = {}
    if type(v) == "number" then v = { v } end
    if type(v) ~= "table" then return out end
    for _, n in ipairs(v) do
        if type(n) == "number" and n > 0 and n == math.floor(n) then out[#out + 1] = n end
    end
    return out
end

-- A function of a Questie module, called both ways it is written in
-- Questie: db.Fn(id), then db:Fn(id). An error is no answer
-- (Nav/QuestRead.lua's call, the same reading).
local function call(mod, name, id)
    if type(mod) ~= "table" or type(mod[name]) ~= "function" then return nil end
    local ok, v = pcall(mod[name], id)
    if ok and v ~= nil then return v end
    ok, v = pcall(mod[name], mod, id)
    if ok then return v end
    return nil
end

-- The "x/y" of an objective's own text (UI/PlateQuests.lua:103-108):
-- how many are done, how many are needed; nil when the words carry no
-- count.
local function countOf(detail)
    if type(detail) ~= "string" then return nil end
    local have, need = detail:match("(%d+)%s*/%s*(%d+)")
    if have == nil then return nil end
    return tonumber(have), tonumber(need)
end

function TS.Spec(step, quest, db)
    if type(step) ~= "table" then return nil end
    if step.turnIn == true then return nil end
    if step.quest == nil or type(step.objective) ~= "number" then return nil end
    if type(quest) ~= "table" or type(quest.ObjectiveData) ~= "table" then return nil end
    local o = quest.ObjectiveData[step.objective]
    if type(o) ~= "table" or o.Type ~= "monster" then return nil end
    local ids = idList(o.Id)
    if #ids ~= 1 then return nil end
    local have, need = countOf(step.detail)
    if need ~= 1 then return nil end
    if have == nil or have >= need then return nil end
    local npc = call(db, "GetNPC", ids[1])
    if type(npc) ~= "table" or type(npc.name) ~= "string" or npc.name == "" then return nil end
    if npc.name:find("\n", 1, true) then return nil end
    return { name = npc.name, macro = "/targetexact " .. npc.name }
end

function TS.Label(spec)
    if type(spec) ~= "table" or type(spec.name) ~= "string" or spec.name == "" then return nil end
    return "Target: " .. spec.name
end

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if ok then return v end
    return nil
end

function TS.Declare(k, diag)
    local api = {}
    local ctx
    local cancels = {}
    local row, face, aimed, placed
    local spec, lastKey

    local function client()
        if ctx and ctx.client then return ctx.client end
        return k.client
    end

    local function settingOff()
        if ctx and ctx.settings and ctx.settings:get(TS.SETTING) == false then return true end
        return false
    end

    local function prefix()
        if type(ns.id) == "table" and type(ns.id.framePrefix) == "string" then return ns.id.framePrefix end
        return ""
    end

    -- The Flow button's frame name, as Rotation/Cooldowns.lua:285-289
    -- reads it for its own anchoring.
    local function flowName()
        local FB = ns.FlowButton
        local base = "FlowButton"
        if type(FB) == "table" and type(FB.FRAME) == "string" then base = FB.FRAME end
        return prefix() .. base
    end

    -- The spec of a step, read live: the quest's Questie row, then the
    -- pure decision. Nil for every step that is not a single named kill.
    local function compute(step)
        if type(step) ~= "table" then return nil end
        local c = client()
        local db = ask(c, "questieModule", "QuestieDB")
        if type(db) ~= "table" or type(db.GetQuest) ~= "function" then return nil end
        local okQ, quest = pcall(db.GetQuest, step.quest)
        if not okQ then return nil end
        return TS.Spec(step, quest, db)
    end

    local function hide()
        if row == nil then return end
        pcall(row.show, 1, false)
        pcall(row.show, 0, false)
    end

    -- Make the row and its face once, out of a fight; false while the
    -- client cannot (a fight, or no clickRow at all).
    local function ensure()
        if row ~= nil then return true end
        local c = client()
        if type(c) ~= "table" or type(c.clickRow) ~= "function" then return false end
        local name = prefix() .. TS.FRAME
        local ok, made = pcall(c.clickRow, { name = name, count = 1, size = TS.SIZE, gap = 0 })
        if not ok or type(made) ~= "table" or type(made.set) ~= "function" then return false end
        row = made
        if type(c.buttonFace) == "function" then
            local okFace, got = pcall(c.buttonFace, { button = name .. "1", label = TS.FACE_WORD })
            if okFace and type(got) == "table" then
                face = got
                if type(face.dim) == "function" then pcall(face.dim, "word") end
                if type(face.mouse) == "function" then pcall(face.mouse, true) end
            end
        end
        -- Docked with the Flow button block: to the Flow button's
        -- right, the Cooldowns faces' spot (Rotation/Cooldowns.lua:369),
        -- once the client's h.anchor lands (CLIENT NEED). Until then a
        -- plain fallback place, so the button still stands somewhere.
        if type(row.anchor) == "function" then
            local okC, okA = pcall(row.anchor, "LEFT", flowName(), "RIGHT", 6, 0)
            if okC and okA == true then placed = true end
        end
        if not placed and type(row.place) == "function" then
            local okC, okP = pcall(row.place, TS.DEFAULT_POINT)
            if okC and okP == true then placed = true end
        end
        return true
    end

    -- Stand the button for the watched spec, or hide it. In a fight the
    -- client's answers are "lockdown" and nothing changes: the button
    -- keeps the aim and the standing it had, and the next tick out of
    -- the fight (or PLAYER_REGEN_ENABLED) sets the new state.
    local function apply()
        if ctx == nil then return end
        if settingOff() then hide() return end
        if spec == nil then hide() return end
        if not ensure() then return end
        if aimed ~= spec.name then
            local okC, okT = pcall(row.set, 1, "type", "macro")
            if not okC or okT ~= true then return end
            local okM = select(2, pcall(row.set, 1, "macrotext", spec.macro))
            if okM ~= true then return end
            if face ~= nil and type(face.word) == "function" then pcall(face.word, TS.Label(spec)) end
            aimed = spec.name
        end
        pcall(row.show, 0, true)
        pcall(row.show, 1, true)
    end

    local function keyOf(step)
        if type(step) ~= "table" then return "" end
        return tostring(step.quest) .. "|" .. tostring(step.objective) .. "|"
            .. tostring(step.turnIn) .. "|" .. tostring(step.detail)
    end

    -- The arrow hook's one call, with the settled quest step (the
    -- player's own quests only) or nil. The spec is worked out again
    -- only when the step changes; apply runs either way.
    function api.Watch(step)
        local key = keyOf(step)
        if key ~= lastKey then
            lastKey = key
            if settingOff() then spec = nil else spec = compute(step) end
        end
        apply()
    end

    -- The spec the button currently answers to (the last Watch's).
    function api.Spec() return spec end

    k:Module({
        name = TS.NAME,
        needs = { "client", "settings" },
        settings = { {
            key = TS.SETTING, scope = "account", type = "bool", default = true,
            label = TS.LABEL,
            help = "While your current quest step is to slay one named mob, a button stands by the "
                .. "Flow button reading \"Target:\" and the mob's name; click it to target that mob. "
                .. "It never stands for kill-so-many quests, steps naming several mobs, or any other "
                .. "step. Set outside fights only: in a fight the button keeps the last mob it was "
                .. "set to. Nothing is targeted for you; the click is yours.",
            group = "combat",
            synonyms = { "target", "mob", "named", "button", "find" },
        } },
        provides = { Watch = function(step) return api.Watch(step) end,
                     Spec = function() return api.Spec() end },
        start = function(c)
            ctx = c
            if type(c.client) == "table" and type(c.client.listen) == "function" then
                local okL, cancel = pcall(c.client.listen, "PLAYER_REGEN_ENABLED", apply)
                if okL and type(cancel) == "function" then cancels[#cancels + 1] = cancel end
            end
            if type(c.sched) == "table" and type(c.sched.every) == "function" then
                pcall(c.sched.every, c.sched, TS.NAME, 1, apply)
            end
            apply()
        end,
        stop = function()
            for _, cancel in ipairs(cancels) do pcall(cancel) end
            cancels, ctx = {}, nil
            row, face, aimed, placed = nil, nil, nil, nil
            spec, lastKey = nil, nil
        end,
    })
    return api
end

ns.targetStep = TS.Declare(ns, ns.diag)
