-------------------------------------------------------------------------------
-- Dungeon runs: which dungeon quests you can do on *this* trip, how to get
-- them before you go, and whether the trip beats questing.
--
-- Flow never plans "a dungeon". It plans one run at a time: the dungeon's
-- quests you can do now, at your level, in one wing. Later parts of a chain,
-- quests above you and other wings are the next run, and show up only once
-- they're ready. That handles phased dungeons with no per-dungeon scripts.
--
-- Each quest gets one state (D.State):
--   ready      in your log
--   pickup     doable now, the giver is outside
--   unlock     earlier quests come first; they're doable now and short:
--              they go on the route as "unlocks <quest>"
--   inside     starts inside (an item that drops there, a giver inside)
--   followup   needs an earlier part of this dungeon's chain, but the giver
--              is at the entrance or inside: same run
--   nextrun    needs an earlier part turned in outside, or is above you
--   notforyou  class, race, reputation, profession, faction, or ruled out
--              by a quest you did (the reason is kept, said once)
--   toolong    the lead-in is more than 3 quests, or starts above you
--
-- Reads Questie (and QuestieDB) at runtime; without them it stays hidden.
-- Flow ships no quest data.
-------------------------------------------------------------------------------

local _, ns = ...
local D = {}
ns.dungeons = D

D.LEVEL_ABOVE = 2      -- quests up to 2 levels above you count for this run
D.FLOOR = 5            -- quests more than 5 levels below you aren't worth it
D.MAX_STEPS = 3        -- lead-in quests allowed before "too long"
D.LONG_STEPS = 6       -- ... with "Include long lead-ins" on
D.MIN_QUESTS = 3       -- a run worth suggesting has at least this many quests
D.THRESHOLD = 1.25     -- and beats your questing XP per hour by this much
D.RUN_MINUTES = 45     -- a run's length until Flow has timed yours
D.KILLS = 100          -- elites killed in a run (rough, any dungeon)
D.PARTY_SHARE = 0.26   -- your part of a kill's XP in a group of 5 (with the group bonus)
D.STOP_MINUTES = 2     -- each pickup: talk, read, accept
D.RUN_SPEED = 7        -- yards per second on foot (mounts only make it better)
D.BREADCRUMB_YARDS = 150 -- a breadcrumb is taken when its giver is this close to a step you make anyway

-- Wings Questie keeps as their own areas (only Dire Maul files its creatures
-- under them; the others give a wing its own entrance).
D.WING = {
    [10008] = "Library", [10009] = "Armory", [10010] = "Cathedral",
    [10022] = "North", [10023] = "West", [10024] = "West", [10025] = "West",
    [10026] = "East", [10027] = "East",
}
-- Wings told apart by their bosses (Questie files every creature in these
-- under the one dungeon). A quest that targets a boss, or an item a boss
-- drops, is that boss's wing; any other creature goes to the wing whose
-- boss levels it fits. { name, title (the run's name), bosses = { npc ids } }
D.WINGS = {
    [796] = {   -- Scarlet Monastery
        { name = "Graveyard", bosses = { 3983, 4543, 6488, 6489, 6490 } },
        { name = "Library", bosses = { 3974, 6487 } },
        { name = "Armory", bosses = { 3975 } },
        { name = "Cathedral", bosses = { 4542, 3976, 3977 } },
    },
    [1583] = {  -- Blackrock Spire
        { name = "Lower", title = "Lower Blackrock Spire", bosses = { 9196, 9236, 9237, 10596, 10584, 9736,
            10220, 10268, 9568, 9596, 9718, 10376, 10509, 9219 } },
        { name = "Upper", title = "Upper Blackrock Spire", bosses = { 9816, 10264, 10899, 10429, 10339,
            10430, 10363, 16042 } },
    },
    [2017] = {  -- Stratholme
        { name = "Live", title = "Stratholme (Live)", bosses = { 10558, 10516, 10808, 11032, 10997, 10811,
            10813, 10393, 11143 } },
        { name = "Undead", title = "Stratholme (Undead)", bosses = { 10435, 10437, 10438, 10439, 10436,
            10440, 10809 } },
    },
}
-- Dire Maul's wings (and Stratholme's Gauntlet) are listed as dungeons of
-- their own: one dungeon.
local ALIAS = { [10022] = 2557, [10023] = 2557, [10024] = 2557, [10025] = 2557, [10026] = 2557, [10027] = 2557,
                [10001] = 2017 }
-- Battlegrounds Questie lists with the dungeons.
local SKIP = { [2597] = true, [3277] = true, [3358] = true }

local band = bit and bit.band

local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end

-------------------------------------------------------------------------------
-- Pure logic (tested in Tests.lua)
-------------------------------------------------------------------------------

-- The quests that must come first, traced back to what you can do now.
-- q: a Questie quest ({ Id, name, level, requiredLevel, preQuestGroup,
-- preQuestSingle, exclusiveTo }). ctx:
--   get(id) -> quest or nil;  done, log : { [id] = true }
--   eligible(q) -> ok, why;   dungeonOf(id) -> dungeon key or nil
--   atEntrance(q) -> true when its giver is at the entrance or inside
-- Returns the steps in the order you do them ({ id, name, level, minLevel,
-- inLog }), or nil, reason ("nextrun" | "followup" | "notforyou" | "toolong"), why.
function D.Trace(q, ctx)
    local myDungeon = ctx.dungeonOf and ctx.dungeonOf(q.Id)
    local trace
    local function need(id, node, depth, path)
        if ctx.done[id] then return {} end
        if path[id] then return nil, "toolong", "a chain that loops" end
        if myDungeon and ctx.dungeonOf(id) == myDungeon then
            -- An earlier part of this dungeon's own chain.
            if node == q and ctx.atEntrance and ctx.atEntrance(q) then return nil, "followup" end
            return nil, "nextrun", "after an earlier part"
        end
        if ctx.log[id] then return { { id = id, inLog = true } } end
        local p = ctx.get(id)
        if not p then return nil, "notforyou", "an earlier quest Flow can't find" end
        local ok, why = ctx.eligible(p)
        if not ok then return nil, "notforyou", why end
        for _, ex in ipairs(p.exclusiveTo or {}) do
            if ctx.done[ex] or ctx.log[ex] then return nil, "notforyou", "ruled out by a quest you did" end
        end
        path[id] = true
        local sub, r, w = trace(p, depth + 1, path)
        path[id] = nil
        if not sub then return nil, r, w end
        sub[#sub + 1] = { id = id, name = p.name, level = p.level, minLevel = p.requiredLevel }
        return sub
    end
    trace = function(node, depth, path)
        if depth > 8 then return nil, "toolong", "a very long chain" end
        local out = {}
        for _, id in ipairs(node.preQuestGroup or {}) do            -- all of them
            local s, r, w = need(id, node, depth, path)
            if not s then return nil, r, w end
            for _, st in ipairs(s) do out[#out + 1] = st end
        end
        local single = node.preQuestSingle or {}
        if #single > 0 then                                          -- one of them
            local best, firstR, firstW
            for _, id in ipairs(single) do
                if ctx.done[id] then best = {} break end
                local s, r, w = need(id, node, depth, path)
                if s and (not best or #s < #best) then best = s end
                if not s and not firstR then firstR, firstW = r, w end
            end
            if not best then return nil, firstR, firstW end
            for _, st in ipairs(best) do out[#out + 1] = st end
        end
        return out
    end
    local steps, r, w = trace(q, 0, { [q.Id or 0] = true })
    if not steps then return nil, r, w end
    local seen, out = {}, {}
    for _, st in ipairs(steps) do
        if not seen[st.id] then seen[st.id] = true; out[#out + 1] = st end
    end
    return out
end

-- One quest's state (see the top of the file). ctx as D.Trace, plus level,
-- maxSteps, inside(q) -> starts inside. Returns state, info: the reason
-- (notforyou, toolong, nextrun) or the lead-in steps (unlock).
function D.State(q, ctx)
    local id = q.Id
    if ctx.done[id] then return "done" end
    if ctx.log[id] then return "ready" end
    local ok, why = ctx.eligible(q)
    if not ok then return "notforyou", why end
    for _, ex in ipairs(q.exclusiveTo or {}) do
        if ctx.done[ex] or ctx.log[ex] then return "notforyou", "ruled out by a quest you did" end
    end
    if (q.requiredLevel or 0) > ctx.level then return "nextrun", "from level " .. q.requiredLevel end
    local steps, reason, why2 = D.Trace(q, ctx)
    if not steps then return reason, why2 end
    local todo = 0
    for _, st in ipairs(steps) do
        if not st.inLog then
            todo = todo + 1
            if (st.minLevel or 0) > ctx.level or (st.level or 0) > ctx.level + D.LEVEL_ABOVE then
                return "toolong", "a lead-in above your level"
            end
        end
    end
    if todo > (ctx.maxSteps or D.MAX_STEPS) then
        return "toolong", string.format("a long lead-in (%d quests)", todo)
    end
    if #steps > 0 then return "unlock", steps end
    if ctx.inside and ctx.inside(q) then return "inside" end
    return "pickup"
end

-- Cuts the quests into runs: one per dungeon wing, with the quests that fit
-- this trip. entries: { { id, name, level, dungeon, dungeonName, wing, state,
-- info, wingTitle (the run's name, optional) } }. Quests above level +
-- LEVEL_ABOVE are the next run; below floor they're ignored (unless they're
-- in your log). Returns the runs with at least one quest, most quests first:
--   { key, dungeon, wing, name, ready, pickups, inside, followups = { ids },
--     unlocks = { { id, steps } }, leadIns = { steps to pick up },
--     quests = { ids counted }, levels = { [id] = level }, next = n,
--     skipped = { [why] = n }, toolong = { { id, name, why } }, count = n }
function D.CutRuns(entries, level, floor)
    local runs, order = {}, {}
    for _, e in ipairs(entries) do
        local key = tostring(e.dungeon) .. ":" .. (e.wing or "")
        local run = runs[key]
        if not run then
            run = { key = key, dungeon = e.dungeon, wing = e.wing,
                    name = e.wingTitle or ((e.dungeonName or "?") .. (e.wing and (" " .. e.wing) or "")),
                    ready = {}, pickups = {}, inside = {}, followups = {}, unlocks = {}, leadIns = {}, breadcrumbs = {},
                    quests = {}, levels = {}, next = 0, skipped = {}, toolong = {}, count = 0, done = 0,
                    list = {} }   -- (0.35.426: every quest, whatever its state: DungeonQuests.lua)
            runs[key] = run
            order[#order + 1] = run
        end
        run.list[#run.list + 1] = { id = e.id, name = e.name, level = e.level, state = e.state, info = e.info }
        local lv = e.level or 0
        local s = e.state
        if s == "done" then
            run.done = run.done + 1   -- (said beside the run: "2 done")
        elseif s == "notforyou" then
            local why = e.info or "not for you"
            run.skipped[why] = (run.skipped[why] or 0) + 1
        elseif s == "toolong" then
            run.toolong[#run.toolong + 1] = { id = e.id, name = e.name, why = e.info }
        elseif s == "nextrun" or lv > level + D.LEVEL_ABOVE then
            run.next = run.next + 1
        elseif s ~= "ready" and floor and lv < floor and not e.low then
            -- grey: not worth it
        else
            local list = (s == "ready" and run.ready) or (s == "pickup" and run.pickups)
                or (s == "inside" and run.inside) or (s == "followup" and run.followups)
            if s == "unlock" then
                run.unlocks[#run.unlocks + 1] = { id = e.id, steps = e.info }
                for _, st in ipairs(e.info or {}) do
                    if not st.inLog then
                        local dup = false
                        for _, have in ipairs(run.leadIns) do if have.id == st.id then dup = true break end end
                        if not dup then st.unlocks = e.name; run.leadIns[#run.leadIns + 1] = st end
                    end
                end
            elseif list then
                list[#list + 1] = e.id
            end
            if list or s == "unlock" then
                run.quests[#run.quests + 1] = e.id
                run.levels[e.id] = lv
                run.count = run.count + 1
            end
        end
    end
    local out = {}
    for _, run in ipairs(order) do if run.count > 0 then out[#out + 1] = run end end
    table.sort(out, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.key < b.key
    end)
    -- (Second: dungeons at your level whose quests you've all done.)
    local finished = {}
    for _, run in ipairs(order) do
        -- (0.35.493: the run itself, so a finished dungeon still opens its menu.)
        if run.count == 0 and run.done > 0 then run.finished = true; finished[#finished + 1] = run end
    end
    return out, finished
end

-- The dungeon a quest's objectives are in. tops: one entry per objective,
-- where its creatures / objects / item droppers are: a dungeon key, false
-- (somewhere outside, or more than one place) or nil (Questie doesn't say).
-- Every objective Questie places must be in the same dungeon; else nil.
function D.ObjectivesTop(tops)
    local top
    for i = 1, #tops do
        local t = tops[i]
        if t == false then return nil end
        if t ~= nil then
            if top and top ~= t then return nil end
            top = t
        end
    end
    return top
end

-- The wing a quest belongs to. objectives: { { creatures = { { id, level } } } }
-- (the creature to kill, or the ones that drop the item); wings: { { name,
-- bosses = { [id] = true }, lo, hi } } (boss levels). A boss is 2 votes for
-- its wing; any other creature 1 vote for the one wing whose levels it fits
-- (within 2). Most votes wins, a tie the later wing; no votes: the quest's
-- level. Returns the wing or nil.
function D.WingFor(objectives, wings, questLevel)
    if not (wings and #wings > 0) then return nil end
    local function byLevel(lv)
        local best, bd, tie = nil, math.huge, false
        for i, w in ipairs(wings) do
            local d = (lv < w.lo and w.lo - lv) or (lv > w.hi and lv - w.hi) or 0
            if d < bd then best, bd, tie = i, d, false elseif d == bd then tie = true end
        end
        if best and not tie and bd <= 2 then return best end
    end
    local votes = {}
    for _, o in ipairs(objectives or {}) do
        local hit, boss = {}, false
        for _, c in ipairs(o.creatures or {}) do
            for i, w in ipairs(wings) do
                if w.bosses[c.id] then hit[i], boss = 2, true end
            end
        end
        if not boss then
            for _, c in ipairs(o.creatures or {}) do
                local i = c.level and byLevel(c.level)
                if i then hit[i] = 1 end
            end
        end
        for i, v in pairs(hit) do votes[i] = (votes[i] or 0) + v end
    end
    local best, bv = nil, 0
    for i = 1, #wings do
        local v = votes[i] or 0
        if v > 0 and v >= bv then best, bv = i, v end
    end
    if not best and questLevel then best = byLevel(questLevel) end
    return best and wings[best] or nil
end

-- The breadcrumbs worth taking: those whose giver is within radius yards of
-- a step you make anyway. cands: { { at = { cont, wx, wy }, ... } }.
function D.NearStops(cands, stops, radius)
    local out = {}
    for _, c in ipairs(cands or {}) do
        for _, s in ipairs(stops or {}) do
            if c.at and s.cont == c.at.cont then
                local dx, dy = s.wx - c.at.wx, s.wy - c.at.wy
                if dx * dx + dy * dy <= radius * radius then out[#out + 1] = c break end
            end
        end
    end
    return out
end

-- Minutes to gather the pickups on foot, nearest first, ending at the
-- entrance. from, steps, entrance: { cont, wx, wy } (world yards); another
-- continent counts as a long trip.
function D.GatherMinutes(from, stops, entrance)
    local function dist(a, b)
        if not (a and b) then return 0 end
        if a.cont ~= b.cont then return 1500 end
        local dx, dy = a.wx - b.wx, a.wy - b.wy
        return math.sqrt(dx * dx + dy * dy)
    end
    local left, at, yards = {}, from, 0
    for i, s in ipairs(stops or {}) do left[i] = s end
    while #left > 0 do
        local bi, bd = 1, math.huge
        for i, s in ipairs(left) do
            local d = dist(at, s)
            if d < bd then bi, bd = i, d end
        end
        yards = yards + bd
        at = table.remove(left, bi)
    end
    if entrance then yards = yards + dist(at, entrance) end
    return #(stops or {}) * D.STOP_MINUTES + yards / D.RUN_SPEED / 60
end

-- Is the run worth it? o = { level, rate (your XP per hour), runMinutes,
-- gatherMinutes, estimate(questLevel), share(questLevel, myLevel) }.
-- Returns { questXP, mobXP, minutes, perHour, ratio (nil without a rate) }.
function D.Worth(run, o)
    local questXP = 0
    local function add(lv)
        if lv and lv > 0 then questXP = questXP + o.estimate(lv) * o.share(lv, o.level) end
    end
    for _, id in ipairs(run.quests) do add(run.levels[id]) end
    for _, st in ipairs(run.leadIns) do add(st.level) end
    for _, st in ipairs(run.breadcrumbs or {}) do add(st.level) end
    local mobXP = D.KILLS * (o.level * 5 + 45) * 2 * D.PARTY_SHARE
    local minutes = (o.runMinutes or D.RUN_MINUTES) + (o.gatherMinutes or 0)
    local perHour = (questXP + mobXP) / minutes * 60
    return { questXP = questXP, mobXP = mobXP, minutes = minutes, perHour = perHour,
             ratio = (o.rate and o.rate > 0) and perHour / o.rate or nil }
end

-- Your questing XP per hour from samples ({ { t = seconds, xp = gained } },
-- oldest first): the last 2 hours, gaps over 10 minutes (a break, a trip
-- to the auction house) count as 10. Needs 15 minutes of play, else nil.
function D.RateFrom(samples, now)
    local from = now - 7200
    local xp, secs, last = 0, 0, nil
    for _, s in ipairs(samples or {}) do
        if s.t >= from and s.t <= now then
            if last then
                secs = secs + math.min(s.t - last, 600)
                xp = xp + (s.xp or 0)
            end
            last = s.t
        end
    end
    if secs < 900 then return nil end
    return xp / secs * 3600
end

-- Learns a dungeon's run time: a running average of your last 10 runs
-- (minutes). Runs under 5 or over 240 minutes (a peek inside, a night
-- away) don't count. rec: { avg, n } or nil.
function D.LearnTime(rec, minutes)
    if not minutes or minutes < 5 or minutes > 240 then return rec end
    if not rec or not rec.avg then return { avg = minutes, n = 1 } end
    local n = math.min((rec.n or 1) + 1, 10)
    return { avg = rec.avg + (minutes - rec.avg) / n, n = n }
end

-------------------------------------------------------------------------------
-- Questie
-------------------------------------------------------------------------------

local function module(name)
    if not QuestieLoader then return nil end
    local ok, m = pcall(QuestieLoader.ImportModule, QuestieLoader, name)
    return ok and m or nil
end

local function db() return ns.quests and ns.quests.QuestieDB and ns.quests.QuestieDB() end

function D:Available()
    local src = ns:Get("questSource", "questie")
    return src ~= nil and src.available() and module("ZoneDB") ~= nil
end

-- Dungeons: { [top area] = { key, name, areas = { [area] = true },
-- entrances = { { zone, x, y } }, wingEntrance = { [wing] = entrances },
-- ids = { quest ids }, minQ, maxQ } }; area -> top.
local dungeons, areaTop
local function buildDungeons()
    local zdb = module("ZoneDB")
    local ok, list = pcall(function() return zdb:GetDungeons() end)
    if not (ok and type(list) == "table") then return false end
    dungeons, areaTop = {}, {}
    local function top(area)
        local key = ALIAS[area] or area
        local d = dungeons[key]
        if not d then
            local entry = list[key] or {}
            local nameOk, name = pcall(function() return zdb:GetLocalizedDungeonName(key) end)
            d = { key = key, name = (nameOk and name) or entry[1] or ("Dungeon " .. key),
                  areas = { [key] = true }, entrances = entry[4] or {}, wingEntrance = {}, ids = {} }
            dungeons[key] = d
            areaTop[key] = key
        end
        return d
    end
    for area, entry in pairs(list) do
        if not SKIP[area] and type(entry) == "table" then
            local d = top(area)
            d.areas[area] = true
            areaTop[area] = d.key
            if D.WING[area] and entry[4] then d.wingEntrance[D.WING[area]] = entry[4] end
            for _, alt in ipairs(entry[2] or {}) do
                d.areas[alt] = true
                areaTop[alt] = d.key
            end
        end
    end
    return true
end

-- Where Questie places things: the dungeon (key), false (outside or more
-- than one place) or nil (nowhere). Cached; reads QuestieDB directly.
local function placer(qdb)
    local function q(fn, id, field)
        if not (fn and id) then return nil end
        local ok, v = pcall(fn, id, field)
        return ok and v or nil
    end
    local function topOf(spawns)
        if type(spawns) ~= "table" then return nil end
        local t
        for zone in pairs(spawns) do
            local z = areaTop[zone]
            if not z or (t and t ~= z) then return false end
            t = z
        end
        return t
    end
    local function merge(a, b)
        if a == false or b == false then return false end
        if a == nil then return b end
        if b == nil or a == b then return a end
        return false
    end
    local npcTop, objTop, itemTop = {}, {}, {}
    local P = {}
    function P.npc(id)
        if npcTop[id] == nil then
            local t = topOf(q(qdb.QueryNPCSingle, id, "spawns"))
            npcTop[id] = (t == nil) and "none" or t
        end
        local t = npcTop[id]
        if t == "none" then return nil end
        return t
    end
    function P.object(id)
        if objTop[id] == nil then
            local t = topOf(q(qdb.QueryObjectSingle, id, "spawns"))
            objTop[id] = (t == nil) and "none" or t
        end
        local t = objTop[id]
        if t == "none" then return nil end
        return t
    end
    function P.item(id)
        if itemTop[id] == nil then
            local t
            for _, n in ipairs(q(qdb.QueryItemSingle, id, "npcDrops") or {}) do t = merge(t, P.npc(n)) end
            for _, o in ipairs(q(qdb.QueryItemSingle, id, "objectDrops") or {}) do t = merge(t, P.object(o)) end
            itemTop[id] = (t == nil) and "none" or t
        end
        local t = itemTop[id]
        if t == "none" then return nil end
        return t
    end
    -- Raw objectives: { creatures, objects, items, reputation, kill credit }.
    function P.quest(obj)
        if type(obj) ~= "table" then return nil end
        local tops = {}
        for _, c in ipairs(obj[1] or {}) do tops[#tops + 1] = P.npc(c[1]) end
        for _, o in ipairs(obj[2] or {}) do tops[#tops + 1] = P.object(o[1]) end
        for _, it in ipairs(obj[3] or {}) do tops[#tops + 1] = P.item(it[1]) end
        for _, kc in ipairs(type(obj[5]) == "table" and obj[5] or {}) do
            local t
            for _, n in ipairs(kc[1] or {}) do t = merge(t, P.npc(n)) end
            tops[#tops + 1] = t
        end
        return D.ObjectivesTop(tops)
    end
    return P
end

-- Which quests belong to which dungeon: the quest's zone, else where all
-- its objectives are (a quest filed under the giver's zone). Built once, in
-- the background, a few hundred quests a frame.
local indexState = "none"   -- none | building | ready | failed
local dungeonOfId, wingOfZone = {}, {}
local function buildIndex()
    if indexState ~= "none" then return end
    local src = ns:Get("questSource", "questie")
    if not (src and src.available()) then return end
    if not buildDungeons() then indexState = "failed" return end
    indexState = "building"
    local qdb = db()
    local query = qdb and qdb.QueryQuestSingle
    local co = coroutine.create(function()
        local ids = src.allIds()
        local per = query and 300 or 40
        local place = query and placer(qdb)
        local work = 0
        for _, id in ipairs(ids) do
            local zone
            if query then
                local ok, z = pcall(query, id, "zoneOrSort")
                zone = ok and z or nil
            else
                local raw = ns.quests:QuestieGet("GetQuest", id)
                zone = raw and raw.zoneOrSort
            end
            local t = zone and zone > 0 and areaTop[zone]
            work = work + 1
            if not t and place then
                local ok, obj = pcall(query, id, "objectives")
                t = ok and place.quest(obj) or nil
                zone = nil
                work = work + 4
            end
            if t then
                local d = dungeons[t]
                d.ids[#d.ids + 1] = id
                dungeonOfId[id] = t
                wingOfZone[id] = D.WING[zone]
                local lv
                if query then
                    local ok, l = pcall(query, id, "questLevel")
                    lv = ok and l or nil
                end
                if lv and lv > 0 then
                    d.minQ = math.min(d.minQ or lv, lv)
                    d.maxQ = math.max(d.maxQ or lv, lv)
                end
            end
            if work >= per then work = 0; coroutine.yield() end
        end
    end)
    local function step()
        if InCombatLockdown() then C_Timer.After(1, step) return end
        local ok, err = coroutine.resume(co)
        if not ok then
            indexState = "failed"
            ns:Log("quests", "dungeon index failed: " .. tostring(err))
            return
        end
        if coroutine.status(co) == "dead" then
            indexState = "ready"
            D.dirty = true
            -- A run you prepared before the index was ready: its steps now.
            if ns.nav and ns.nav.RequestCollect then ns.nav.RequestCollect("dungeon list ready") end
        else
            C_Timer.After(0, step)
        end
    end
    step()
end

-------------------------------------------------------------------------------
-- Who can do what (the parts of a quest's requirements Questie knows)
-------------------------------------------------------------------------------

local PROFESSION = {
    [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy",
    [182] = "Herbalism", [185] = "Cooking", [186] = "Mining", [197] = "Tailoring",
    [202] = "Engineering", [333] = "Enchanting", [356] = "Fishing", [393] = "Skinning",
}

local npcCache = {}
local function npc(id)
    if not id then return nil end
    if npcCache[id] == nil then npcCache[id] = ns.quests:QuestieGet("GetNPC", id) or false end
    return npcCache[id] or nil
end

local function starterNPC(q) return q.Starts and q.Starts.NPC and npc(q.Starts.NPC[1]) end

function D.Eligible(q)
    if band then
        local _, _, raceID = UnitRace("player")
        local _, _, classID = UnitClass("player")
        if q.requiredRaces and q.requiredRaces ~= 0 and raceID
            and band(q.requiredRaces, 2 ^ (raceID - 1)) == 0 then return false, "for another race or faction" end
        if q.requiredClasses and q.requiredClasses ~= 0 and classID
            and band(q.requiredClasses, 2 ^ (classID - 1)) == 0 then return false, "for another class" end
    end
    if q.requiredMinRep or q.requiredMaxRep then
        local rep = module("QuestieReputation")
        if rep and rep.HasFactionAndReputationLevel then
            local ok, aboveMin, hasMin, belowMax, hasMax = pcall(rep.HasFactionAndReputationLevel, rep,
                q.requiredMinRep, q.requiredMaxRep)
            if ok and not (aboveMin and hasMin and belowMax and hasMax) then
                local fid = (q.requiredMinRep or q.requiredMaxRep)[1]
                local name = fid and GetFactionInfoByID and GetFactionInfoByID(fid)
                return false, "needs reputation" .. (name and (" with " .. name) or "")
            end
        end
    end
    if q.requiredSkill then
        local prof = module("QuestieProfessions")
        if prof and prof.HasProfessionAndSkillLevel then
            local ok, has, level = pcall(prof.HasProfessionAndSkillLevel, prof, q.requiredSkill)
            if ok and not (has and level) then
                local name = PROFESSION[q.requiredSkill[1]] or "a profession"
                return false, "needs " .. name .. ((q.requiredSkill[2] or 0) > 0 and (" " .. q.requiredSkill[2]) or "")
            end
        end
    end
    if q.requiredSpell and q.requiredSpell ~= 0 and IsSpellKnown then
        local known = IsSpellKnown(math.abs(q.requiredSpell))
        if q.requiredSpell > 0 and not known then return false, "needs a spell you don't have" end
        if q.requiredSpell < 0 and known then return false, "ruled out by a spell you know" end
    end
    local giver = starterNPC(q)
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    local f = giver and giver.friendlyToFaction
    if f and ((mine == "Alliance" and f == "H") or (mine == "Horde" and f == "A")) then
        return false, "the other faction's quest"
    end
    return true
end

-- Where a quest's giver is: inside the dungeon, or at its entrance (within
-- a few yards of the doorway on the zone map).
local function giverInside(q, d)
    local g = starterNPC(q)
    if not (g and g.spawns) then return false end
    local any = false
    for zone in pairs(g.spawns) do
        if not d.areas[zone] then return false end
        any = true
    end
    return any
end

local function giverAtEntrance(q, d)
    if giverInside(q, d) then return true end
    local g = starterNPC(q)
    if not (g and g.spawns) then return false end
    for _, e in ipairs(d.entrances) do
        for _, c in ipairs(g.spawns[e[1]] or {}) do
            if math.abs(c[1] - e[2]) < 4 and math.abs(c[2] - e[3]) < 4 then return true end
        end
    end
    return false
end

local function startsInside(q, d)
    local s = q.Starts or {}
    if not (s.NPC and s.NPC[1]) and not (s.GameObject and s.GameObject[1]) and s.Item and s.Item[1] then
        return true   -- an item that drops in there
    end
    return giverInside(q, d)
end

-- A dungeon's boss-defined wings, each with the level band of its bosses
-- (built once per dungeon).
local wingCache = {}
local function wingsOf(d)
    if wingCache[d.key] ~= nil then return wingCache[d.key] or nil end
    local out = {}
    for _, def in ipairs(D.WINGS[d.key] or {}) do
        local w = { name = def.name, title = def.title, bosses = {} }
        for _, id in ipairs(def.bosses) do
            w.bosses[id] = true
            local n = npc(id)
            local lo = n and n.minLevel
            if lo and lo > 0 then
                local hi = n.maxLevel or lo
                w.lo = math.min(w.lo or lo, lo)
                w.hi = math.max(w.hi or hi, hi)
            end
        end
        if w.lo then out[#out + 1] = w end
    end
    wingCache[d.key] = #out >= 2 and out or false
    return wingCache[d.key] or nil
end

local function creature(id)
    local n = npc(id)
    local lo = n and n.minLevel
    return { id = id, level = (lo and lo > 0) and math.floor((lo + (n.maxLevel or lo)) / 2) or nil }
end

local function droppers(itemId)
    local qdb = db()
    if not (qdb and qdb.QueryItemSingle) then return {} end
    local ok, list = pcall(qdb.QueryItemSingle, itemId, "npcDrops")
    return (ok and type(list) == "table") and list or {}
end

-- The wing a quest belongs to: { name, title } or nil. Its zone (Dire Maul),
-- else its bosses and creature levels (D.WINGS), else where most of its
-- creatures are filed.
local function wingOf(id, q, d)
    if wingOfZone[id] then return { name = wingOfZone[id] } end
    local wings = wingsOf(d)
    if wings then
        local objectives = {}
        for _, o in ipairs(q.ObjectiveData or {}) do
            local cs = {}
            if o.Type == "monster" and o.Id then
                cs[1] = creature(o.Id)
            elseif o.Type == "killcredit" then
                for _, n in ipairs(o.IdList or {}) do cs[#cs + 1] = creature(n) end
            elseif o.Type == "item" and o.Id then
                for _, n in ipairs(droppers(o.Id)) do cs[#cs + 1] = creature(n) end
            end
            if #cs > 0 then objectives[#objectives + 1] = { creatures = cs } end
        end
        return D.WingFor(objectives, wings, q.level)
    end
    if count(d.wingEntrance) == 0 then return nil end
    local votes = {}
    for _, o in ipairs(q.ObjectiveData or {}) do
        local m = o.Type == "monster" and npc(o.Id)
        for zone in pairs(m and m.spawns or {}) do
            local w = D.WING[zone]
            if w then votes[w] = (votes[w] or 0) + 1 end
        end
    end
    local best, bn = nil, 0
    for w, n in pairs(votes) do if n > bn then best, bn = w, n end end
    return best and { name = best } or nil
end

-------------------------------------------------------------------------------
-- Runs (cached; recomputed when your log or level changes)
-------------------------------------------------------------------------------

D.dirty = true
local runs, lastCompute = nil, 0

local function charData(field)
    ns.db.nav[field] = ns.db.nav[field] or {}
    return ns.db.nav[field]
end
ns:PerCharacter("nav.dungeonRun")
ns:PerCharacter("nav.dungeonIn")
ns:PerCharacter("nav.dungeonTimes")
ns:PerCharacter("nav.xpSamples")
ns:PerCharacter("nav.dungeonLong")
ns:PerCharacter("nav.dungeonOnly")   -- ("Only the dungeon run": this character's, like the run it follows)

function D:Suggest() return ns.db.nav.dungeonSuggest ~= false end
function D:LongLeadIns(top) return charData("dungeonLong")[top] == true end

local function areaPoint(zone, x, y)
    local map = ns.quests:UiMapForArea(zone)
    return map and { map = map, x = x / 100, y = y / 100 } or nil
end

local function starterPoints(q)
    local g = starterNPC(q)
    if not (g and g.spawns) then return {} end
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
    return (ns.quests.SpreadPoints({ g.spawns }, 6, { map = map })) or {}
end

local function world(p)
    if not (p and ns.nav and ns.nav.ToWorld) then return nil end
    local cont, wx, wy = ns.nav:ToWorld(p.map, p.x, p.y)
    return cont and { cont = cont, wx = wx, wy = wy } or nil
end

-- The run's entrance: the wing's own door, else the nearest of the dungeon's.
local function entranceOf(run, from)
    local d = dungeons[run.dungeon]
    local list = (run.wing and d.wingEntrance[run.wing]) or d.entrances
    local best, bd
    for _, e in ipairs(list or {}) do
        local p = areaPoint(e[1], e[2], e[3])
        local w = world(p)
        local dd = (from and w and from.cont == w.cont) and ((from.wx - w.wx) ^ 2 + (from.wy - w.wy) ^ 2) or math.huge
        if p and (not best or dd < bd) then best, bd = p, dd end
    end
    return best
end

local questCache = {}
local function quest(id)
    if questCache[id] == nil then questCache[id] = ns.quests:QuestieGet("GetQuest", id) or false end
    return questCache[id] or nil
end

function D.QuestingRate()
    local r = D.RateFrom(charData("xpSamples"), time())
    if r then return r, false end
    return ns.xpValue.Estimate(UnitLevel("player")) * 6, true
end

-- Breadcrumbs to the run's pickups and lead-ins you could take: not done,
-- none of the target's breadcrumbs in your log, your level, for you, and a
-- giver Flow can find. { { id, name, level, leadsTo, at = world point } }.
local function breadcrumbsFor(run, ctx)
    local out, seen = {}, {}
    local function open(bq)
        for _, p in ipairs(bq.preQuestGroup or {}) do if not ctx.done[p] then return false end end
        local single = bq.preQuestSingle or {}
        local any = #single == 0
        for _, p in ipairs(single) do if ctx.done[p] then any = true break end end
        for _, x in ipairs(bq.exclusiveTo or {}) do if ctx.done[x] or ctx.log[x] then return false end end
        return any
    end
    local function consider(targetId)
        local target = quest(targetId)
        local list = target and target.breadcrumbs
        local qdb = db()
        if list == nil and target and qdb and qdb.QueryQuestSingle then
            local ok, l = pcall(qdb.QueryQuestSingle, targetId, "breadcrumbs")
            list = ok and l or nil
        end
        if type(list) ~= "table" then return end
        for _, b in ipairs(list) do if ctx.log[b] then return end end
        for _, b in ipairs(list) do
            local bq = not seen[b] and not ctx.done[b] and quest(b)
            seen[b] = true
            if bq and (bq.requiredLevel or 0) <= ctx.level and open(bq) and D.Eligible(bq) then
                local at = world(starterPoints(bq)[1])
                if at then
                    out[#out + 1] = { id = b, name = bq.name, level = bq.level, leadsTo = target.name, at = at }
                end
            end
        end
    end
    for _, id in ipairs(run.pickups) do consider(id) end
    for _, st in ipairs(run.leadIns) do consider(st.id) end
    return out
end

-- Pure: where a dungeon's quests (levels minQ..maxQ) sit against your level.
-- "now": the Dungeons list; "low": every quest more than D.FLOOR levels below
-- you (Lower level dungeons, 0.35.492: "I would like to complete one of the
-- quests in an old dungeon that is now too low level for me"); "high": later.
function D.Band(minQ, maxQ, level)
    if (maxQ or 0) < level - D.FLOOR then return "low" end
    if (minQ or 99) > level + D.LEVEL_ABOVE then return "high" end
    return "now"
end

-- low: the lower level dungeons instead (none of whose quests is in your log:
-- those are in the usual list), with every quest counted whatever its level.
local function compute(low)
    local level = UnitLevel("player")
    local Q = ns.quests
    questCache = {}
    local done = setmetatable({}, { __index = function(_, id) return Q:IsCompleted(id) end })
    local ctx = { get = quest, done = done, log = Q:LogIds(), level = level, eligible = D.Eligible,
                  dungeonOf = function(id) return dungeonOfId[id] end }
    local entries = {}
    for top, d in pairs(dungeons) do
        local band = D.Band(d.minQ, d.maxQ, level)
        local relevant = #d.ids > 0 and band == "now"
        if not relevant then
            for _, id in ipairs(d.ids) do if ctx.log[id] then relevant = true break end end
        end
        if low then relevant = #d.ids > 0 and band == "low" and not relevant end
        if relevant then
            ctx.maxSteps = D:LongLeadIns(top) and D.LONG_STEPS or D.MAX_STEPS
            ctx.inside = function(q) return startsInside(q, d) end
            ctx.atEntrance = function(q) return giverAtEntrance(q, d) end
            for _, id in ipairs(d.ids) do
                local q = quest(id)
                if q and (q.level or 0) > 0 then
                    local ok, st, info = pcall(D.State, q, ctx)
                    if ok then
                        local w = wingOf(id, q, d)
                        entries[#entries + 1] = { id = id, name = q.name, level = q.level, dungeon = top,
                            dungeonName = d.name, wing = w and w.name, wingTitle = w and w.title,
                            state = st, info = info, low = band == "low" or nil }
                    end
                end
            end
        end
    end
    local out, finished = D.CutRuns(entries, level, level - D.FLOOR)
    if low then D.lowFinished = finished else D.finished = finished end
    -- (0.35.493: "it says all done, 6 quests, and I can't select anything in
    -- it anymore ... let me go to the entrance in case I want to meet friends
    -- there." A finished dungeon gets its entrance and the rest too.)
    local all = {}
    for _, run in ipairs(out) do all[#all + 1] = run end
    for _, run in ipairs(finished) do all[#all + 1] = run end
    for _, run in ipairs(all) do run.low = low or nil end
    local rate, estimated = D.QuestingRate()
    local here = ns.nav and ns.nav:PlayerPos()
    local from = here and { cont = here.cont, wx = here.wx, wy = here.wy }
    local times = charData("dungeonTimes")
    for _, run in ipairs(all) do
        run.entrance = entranceOf(run, from)
        local stops = {}
        for _, id in ipairs(run.pickups) do
            local w = world(starterPoints(quest(id) or {})[1])
            if w then stops[#stops + 1] = w end
        end
        for _, st in ipairs(run.leadIns) do
            local w = world(starterPoints(quest(st.id) or {})[1])
            if w then stops[#stops + 1] = w end
        end
        run.breadcrumbs = D.NearStops(breadcrumbsFor(run, ctx), stops, D.BREADCRUMB_YARDS)
        for _, b in ipairs(run.breadcrumbs) do stops[#stops + 1] = b.at end
        run.gatherMinutes = from and D.GatherMinutes(from, stops, world(run.entrance)) or #stops * D.STOP_MINUTES
        local t = times[run.dungeon]
        run.runMinutes = (t and t.avg) or D.RUN_MINUTES
        run.worth = D.Worth(run, { level = level, rate = rate, runMinutes = run.runMinutes,
            gatherMinutes = run.gatherMinutes, estimate = ns.xpValue.Estimate, share = ns.xpValue.Share })
        run.estimatedRate = estimated
    end
    table.sort(out, function(a, b) return (a.worth.ratio or 0) > (b.worth.ratio or 0) end)
    return out
end

-- Timed in /flow perf ("dungeon runs"): it reads every dungeon's quests.
local timedCompute = (ns.perf and ns.perf.Wrap) and ns.perf.Wrap("dungeon runs", compute) or compute

-- The runs at your level (best first), or nil while Questie's data is read.
function D:Runs()
    if not self:Available() then return nil end
    if indexState == "none" then buildIndex() end
    if indexState ~= "ready" then return nil end
    if (self.dirty or not runs) and not InCombatLockdown() and GetTime() - lastCompute > 3 then
        lastCompute = GetTime()
        local ok, r = pcall(timedCompute)
        if ok then runs, self.dirty = r, false; D.gen = (D.gen or 0) + 1
        else ns:Log("quests", "dungeon runs failed: " .. tostring(r)) end
    end
    return runs
end

-- The lower level dungeons with a quest left for you (worked out when asked
-- for: the menu's Lower level dungeons, or a low run on your route), or nil
-- while Questie's data is read.
local lowRuns, lowGen = nil, nil
function D:LowRuns()
    if not self:Runs() then return nil end
    if (not lowRuns or lowGen ~= D.gen) and not InCombatLockdown() then
        local ok, r = pcall(compute, true)
        if ok then lowRuns, lowGen = r, D.gen
        else ns:Log("quests", "lower level dungeon runs failed: " .. tostring(r)) end
    end
    return lowRuns
end

function D:Run(key)
    if not key then return nil end
    for _, run in ipairs(self:Runs() or {}) do if run.key == key then return run end end
    for _, run in ipairs(self:LowRuns() or {}) do if run.key == key then return run end end
    for _, run in ipairs(D.finished or {}) do if run.key == key then return run end end
    for _, run in ipairs(D.lowFinished or {}) do if run.key == key then return run end end
end

-- Every dungeon Questie names, A to Z (Flow Dungeon Map's list). {} without Questie.
function D:AllNames()
    local out, seen = {}, {}
    if not self:Available() then return out end
    if indexState == "none" then buildIndex() end
    for _, d in pairs(dungeons or {}) do
        if type(d.name) == "string" and d.name ~= "" and not seen[d.name] then
            seen[d.name] = true
            out[#out + 1] = d.name
        end
    end
    table.sort(out)
    return out
end

-- Every dungeon the index knows, in the order you'd come to them (lowest
-- quests first, then by name): { { key, name, minQ, maxQ, quests } }, or
-- nil while Questie or the index isn't ready. (The Dungeon Quests window's
-- list; D:AllNames is the names alone, for the map.)
function D:Catalog()
    if not self:Available() then return nil end
    if indexState == "none" then buildIndex() end
    if indexState ~= "ready" then return nil end
    local out = {}
    for key, d in pairs(dungeons) do
        if #d.ids > 0 then
            out[#out + 1] = { key = key, name = d.name, minQ = d.minQ, maxQ = d.maxQ, quests = #d.ids }
        end
    end
    table.sort(out, function(a, b)
        local la, lb = a.minQ, b.minQ
        if la and lb and la ~= lb then return la < lb end
        if la and not lb then return true end
        if lb and not la then return false end
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

-- One dungeon's quests, all of them, whatever their state: the entries
-- compute() would make for that dungeon alone, its wings merged into one
-- list. (D:Runs cuts this trip's runs; the Dungeon Quests window wants the
-- whole dungeon — the quests above and below you too.) Reading only: the
-- states are D.State's, worked out with the same ctx compute() builds;
-- nothing here decides what a quest is. Returns a run-shaped table
--   { dungeon, name, list = { every quest entry }, done, entrance,
--     runKeys = { the keys of its runs on the usual lists } }
-- or nil while Questie or the index isn't ready. Cached until the runs
-- are worked out again (D.gen moves, or the log changes: D.dirty).
local questLists = {}
function D:QuestList(key)
    if not self:Available() then return nil end
    if indexState == "none" then buildIndex() end
    if indexState ~= "ready" then return nil end
    local d = dungeons[key]
    if not d then return nil end
    local cached = questLists[key]
    if cached and cached.gen == (D.gen or 0) and not D.dirty then return cached.run end
    local level = UnitLevel("player")
    local Q = ns.quests
    local done = setmetatable({}, { __index = function(_, id) return Q:IsCompleted(id) end })
    local maxSteps = D.MAX_STEPS
    if D:LongLeadIns(key) then maxSteps = D.LONG_STEPS end
    local ctx = { get = quest, done = done, log = Q:LogIds(), level = level, eligible = D.Eligible,
                  dungeonOf = function(id) return dungeonOfId[id] end,
                  maxSteps = maxSteps,
                  inside = function(q) return startsInside(q, d) end,
                  atEntrance = function(q) return giverAtEntrance(q, d) end }
    local list, doneCount = {}, 0
    for _, id in ipairs(d.ids) do
        local q = quest(id)
        if q and (q.level or 0) > 0 then
            local ok, st, info = pcall(D.State, q, ctx)
            if ok then
                local w = wingOf(id, q, d)
                local wingName
                if w then wingName = w.name end
                list[#list + 1] = { id = id, name = q.name, level = q.level, state = st, info = info,
                    wing = wingName }
                if st == "done" then doneCount = doneCount + 1 end
            end
        end
    end
    local here = ns.nav and ns.nav:PlayerPos()
    local from
    if here then from = { cont = here.cont, wx = here.wx, wy = here.wy } end
    local run = { dungeon = key, name = d.name, list = list, done = doneCount,
                  entrance = entranceOf({ dungeon = key }, from), runKeys = {} }
    -- Its runs on the usual lists (this trip's, the lower level ones, the
    -- finished ones): "Plan the run" prepares those, by their own keys.
    local main = D:Runs()
    if main then
        local seen = {}
        local function take(runs)
            for _, r in ipairs(runs or {}) do
                if r.dungeon == key and not seen[r.key] then
                    seen[r.key] = true
                    run.runKeys[#run.runKeys + 1] = r.key
                end
            end
        end
        take(main)
        take(D:LowRuns())
        take(D:Finished())
        questLists[key] = { gen = D.gen or 0, run = run }
    end
    return run
end

-- Boss loot's readers (BossLoot.lua): the dungeon an area belongs to (a
-- wing's area folds into its dungeon, as the index files it), the name the
-- index gives a dungeon, and the dungeon a creature is placed in.
function D.TopArea(area)
    if not area then return nil end
    return ALIAS[area] or area
end

function D:NameOf(key)
    if not key then return nil end
    if indexState == "none" then buildIndex() end
    local d = dungeons and dungeons[key]
    if d and type(d.name) == "string" and d.name ~= "" then return d.name end
    return nil
end

local lootPlacer
function D:DungeonOfNPC(id)
    if not id then return nil end
    if indexState == "none" then buildIndex() end
    local qdb = db()
    if not qdb then return nil end
    if not lootPlacer then lootPlacer = placer(qdb) end
    local ok, key = pcall(lootPlacer.npc, id)
    if ok then return key end
    return nil
end

-- The one run worth suggesting: at least MIN_QUESTS quests and THRESHOLD x
-- your questing rate. Only the best.
function D:Best()
    local best
    for _, run in ipairs(self:Runs() or {}) do
        local r = run.worth.ratio
        if run.count >= D.MIN_QUESTS and r and r >= D.THRESHOLD and (not best or r > best.worth.ratio) then best = run end
    end
    return best
end

function D:Prepared() return ns.db.nav.dungeonRun and ns.db.nav.dungeonRun.key end

-- Several runs at once (0.35.476). "Just like we have the zones, I think
-- dungeons should be selectable. It seems like you can only have one or the
-- other ... I should be able to do multiples." There was one prepared run:
-- preparing a second dropped the first, so two dungeons could never be on your
-- route together, on "With my questing" or in a custom route. Now the run you
-- prepared last is the first of a set (dungeonRun.key, as before: the map, the
-- key badge and the "only" tick go by it), and the others stay beside it
-- (dungeonRun.also = { [key] = { dungeon, name } }). Every one of them puts
-- its quests and its entrance on your route.
-- Pure: the keys of a saved run record, the one prepared last first.
function D.KeysOf(rec)
    local out, seen = {}, {}
    if type(rec) ~= "table" then return out end
    if rec.key then out[1] = rec.key; seen[rec.key] = true end
    local rest = {}
    for key in pairs(type(rec.also) == "table" and rec.also or {}) do
        if not seen[key] then rest[#rest + 1] = key; seen[key] = true end
    end
    table.sort(rest, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(rest) do out[#out + 1] = key end
    return out
end
-- Pure: the record with `key` (and what it is) put first; the one that was first stays beside it.
function D.WithRun(rec, key, dungeon, name)
    local also = {}
    for k, v in pairs(type(rec) == "table" and type(rec.also) == "table" and rec.also or {}) do also[k] = v end
    if type(rec) == "table" and rec.key and rec.key ~= key then also[rec.key] = { dungeon = rec.dungeon, name = rec.name } end
    also[key] = nil
    return { key = key, dungeon = dungeon, name = name, also = also }
end
-- Pure: the record without `key`; another of the set takes its place when it was first.
function D.WithoutRun(rec, key)
    if type(rec) ~= "table" then return {} end
    local also = {}
    for k, v in pairs(type(rec.also) == "table" and rec.also or {}) do
        if k ~= key then also[k] = v end
    end
    if rec.key ~= key then
        return { key = rec.key, dungeon = rec.dungeon, name = rec.name, also = also }
    end
    local nextKey = D.KeysOf({ also = also })[1]
    if not nextKey then return {} end
    local v = also[nextKey]
    also[nextKey] = nil
    return { key = nextKey, dungeon = v.dungeon, name = v.name, also = also }
end
function D:PreparedKeys() return D.KeysOf(ns.db.nav.dungeonRun) end
function D:IsPrepared(key)
    if key == nil then return false end
    for _, k in ipairs(self:PreparedKeys()) do if k == key then return true end end
    return false
end
-- Takes one run off your route; the others stay.
function D:Unprepare(key)
    ns.db.nav.dungeonRun = D.WithoutRun(ns.db.nav.dungeonRun, key)
    if not self:Prepared() then ns.db.nav.dungeonOnly = nil end
    if ns.nav and ns.nav.Collect then ns.nav:Collect() end
end

function D:Prepare(key)
    local run = self:Run(key)
    if not run then return end
    ns.db.nav.dungeonRun = D.WithRun(ns.db.nav.dungeonRun, key, run.dungeon, run.name)
    local extra = {}
    if #run.leadIns > 0 then extra[#extra + 1] = string.format("%d unlock quests", #run.leadIns) end
    if #run.breadcrumbs > 0 then extra[#extra + 1] = string.format("%d on the way", #run.breadcrumbs) end
    ns:Print(string.format("%s: %d to pick up%s, then the entrance. The route takes you to each.", run.name,
        #run.pickups + #run.leadIns + #run.breadcrumbs,
        #extra > 0 and (" (" .. table.concat(extra, ", ") .. ")") or ""))
    for _, line in ipairs(D.QuestLines(run, D.QuestInfo)) do ns:Print("  " .. line) end
    if ns.nav and ns.nav.Collect then ns.nav:Collect() end
end

function D:Cancel()
    ns.db.nav.dungeonRun = {}
    ns.db.nav.dungeonOnly = nil
    if ns.nav and ns.nav.Collect then ns.nav:Collect() end
end

-- The dungeon a quest is filed under: its name, or nil (not a dungeon's, or
-- the index isn't built yet).
function D.Of(questID)
    local t = questID and dungeonOfId[questID]
    local d = t and dungeons and dungeons[t]
    return d and d.name or nil
end

-- "(D)" on every dungeon step (0.35.521: "Can we have the dungeon steps have
-- a (D) somewhere?"): a dungeon run's pickups and its entrance, and any step
-- for a quest filed under a dungeon (its pickup, its objectives, its hand-in),
-- wherever the step is listed (Flow Tracker, Flow Router, the map), the way
-- "[Elite] " marks an elite one. At the end, so nothing that reads a step's
-- first words is thrown. Pure but for the lookup, which the tests pass in.
D.TAG = " (D)"
function D.IsDungeonStep(goal, of)
    if type(goal) ~= "table" then return false end
    if goal.provider == "dungeon" or (type(goal.key) == "string" and goal.key:find("^dungeon:")) then return true end
    local key = goal.key
    local qid = type(key) == "string" and tonumber(key:match("^pickup:(%d+)$") or key:match("^(%d+):")) or nil
    return qid ~= nil and (of or D.Of)(qid) ~= nil
end
function D.Tag(list, of)
    local n = 0
    for _, g in ipairs(list or {}) do
        if D.IsDungeonStep(g, of) then
            g.dungeonStep = true
            local text = g.text
            if type(text) == "string" and text:sub(-#D.TAG) ~= D.TAG then g.text = text .. D.TAG; n = n + 1 end
        end
    end
    return n
end

function D:GoToEntrance(key)
    local run = self:Run(key)
    if run and run.entrance then ns.waypoint:Set(run.entrance.map, run.entrance.x, run.entrance.y, run.name) end
end

-- The prepared run's pickups and lead-ins: the pickups provider leaves
-- these to us (so they're tagged with the dungeon and not listed twice).
local claimedFor, claimed = nil, {}
function D:Claims(id)
    local keys = self:PreparedKeys()
    if #keys == 0 then return false end
    -- (Every run on your route claims its own: 0.35.476. Worked out again when the set, or a run's list, changes.)
    local runs, sig = {}, {}
    for _, key in ipairs(keys) do
        local run = self:Run(key)
        if run then runs[#runs + 1] = run; sig[#sig + 1] = tostring(run) end
    end
    local now = table.concat(sig, "|")
    if now ~= claimedFor then
        claimedFor, claimed = now, {}
        for _, run in ipairs(runs) do
            for _, q in ipairs(run.pickups or {}) do claimed[q] = true end
            for _, st in ipairs(run.leadIns or {}) do claimed[st.id] = true end
            for _, b in ipairs(run.breadcrumbs or {}) do claimed[b.id] = true end
        end
    end
    return claimed[id] == true
end

-------------------------------------------------------------------------------
-- Inside: the route shows only the dungeon's quests
-------------------------------------------------------------------------------

local function currentDungeon()
    if not (IsInInstance and dungeons) then return nil end
    local inside, kind = IsInInstance()
    if not inside or kind ~= "party" then return nil end
    local name = GetInstanceInfo and GetInstanceInfo()
    if not name then return nil end
    for key, d in pairs(dungeons) do
        if d.name == name then return key end
        for area in pairs(d.areas) do
            if C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(area) == name then return key end
        end
    end
end

-------------------------------------------------------------------------------
-- Walking in: which of this dungeon's quests you have, and which you don't
-------------------------------------------------------------------------------
-- "While I was in that dungeon there were some quests I missed: how can we
-- prevent that? It would be great if it showed, when zoning in to an
-- instance, the quests missing for that one." (0.35.211) Said once in chat
-- when you enter (and kept in the log); /flow dungeon says it again.
-- Bosses and where they stand aren't here yet: Flow has no dungeon maps.

-- Pure: this dungeon's quests, split. ids: its quests; get(id) -> quest;
-- inLog[id]; done(id); eligible(q) -> bool; level: yours.
--   -> have (names in your log), missing ({ id, name, level, from })
function D.EnterSplit(ids, get, inLog, done, eligible, level)
    local have, missing = {}, {}
    for _, id in ipairs(ids or {}) do
        local q = get(id)
        if q and q.name then
            if inLog[id] then
                have[#have + 1] = q.name
            elseif not done(id) and eligible(q) and (not level or (q.requiredLevel or 0) <= level) then
                missing[#missing + 1] = { id = id, name = q.name, level = q.level, from = q.from }
            end
        end
    end
    table.sort(have)
    table.sort(missing, function(a, b) return tostring(a.name) < tostring(b.name) end)
    return have, missing
end

-- Pure: the lines to say. max: how many missing quests are named.
function D.EnterLines(name, have, missing, max)
    max = max or 6
    local out = {}
    if #have == 0 and #missing == 0 then return out end
    out[1] = string.format("%s: %d of its quests in your log%s", name, #have, #have > 0 and (": " .. table.concat(have, ", ")) or "")
    if #missing > 0 then
        local names = {}
        for i = 1, math.min(max, #missing) do
            local m = missing[i]
            names[i] = m.name .. (m.from and (" (" .. m.from .. ")") or "")
        end
        out[2] = string.format("Not in your log (%d): %s%s", #missing, table.concat(names, "; "),
            #missing > max and string.format("; and %d more", #missing - max) or "")
        out[3] = "Some may need an earlier quest first. Leave and pick them up, or ask your group to share them."
    end
    return out
end

function D.HereLines()
    local here = currentDungeon()
    local d = here and dungeons and dungeons[here]
    if not d then return {}, nil end
    local Q = ns.quests
    local function get(id)
        local q = quest(id)
        if not q then return nil end
        local giver = starterNPC(q)
        return { name = q.name, level = q.level, requiredLevel = q.requiredLevel, raw = q, from = giver and giver.name or nil }
    end
    local have, missing = D.EnterSplit(d.ids, get, Q:LogIds(), function(id) return Q:IsCompleted(id) end,
        function(q) local ok, yes = pcall(D.Eligible, q.raw); return ok and yes == true end, UnitLevel("player"))
    return D.EnterLines(d.name, have, missing), here
end

local saidFor
local function onEnter()
    local ok, lines, here = pcall(D.HereLines)
    if not ok then ns:Log("quests", "dungeon entry check failed: " .. tostring(lines)) return end
    if not here then saidFor = nil return end
    if here == saidFor then return end
    saidFor = here
    for i, l in ipairs(lines) do
        if i == 1 then ns:Print(l) else print("  " .. l) end
        ns:Log("quests", "dungeon entry: " .. l)
    end
end
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
    ns:On(ev, function() if C_Timer then C_Timer.After(4, onEnter) end end)
end
ns.commands.dungeon = function()
    local ok, lines, here = pcall(D.HereLines)
    if not ok then ns:Print("dungeon check failed: " .. tostring(lines)) return end
    if not here then ns:Print("you're not in a dungeon Flow knows (it says this dungeon's quests when you walk in)") return end
    if #lines == 0 then ns:Print("no quests of this dungeon for you that Flow knows of") return end
    for i, l in ipairs(lines) do if i == 1 then ns:Print(l) else print("  " .. l) end end
end

local function questOf(key)
    return tonumber(key:match("^(%d+):") or key:match("^pickup:(%d+)$") or "")
end

-- Does step g stay on the route inside dungeon `here`? Its quests, your own
-- waypoint, a party member's quests and the shared party route.
-- (A shared party step's key is "party:<id>"; it has no kind.)
function D.KeepInside(g, here, dungeonOf)
    local k = g.key or ""
    local id = questOf(k)
    return (id ~= nil and dungeonOf(id) == here) or k:find("^user:") ~= nil or k:find("^help:") ~= nil
        or k:find("^party:") ~= nil
end

function D:FilterInside(list)
    local here = currentDungeon()
    if not here then return list end
    local out = {}
    local function dungeonOf(id) return dungeonOfId[id] end
    for _, g in ipairs(list) do
        if D.KeepInside(g, here, dungeonOf) then out[#out + 1] = g end
    end
    -- None of your quests here are filed under this dungeon: keep the route.
    for _, g in ipairs(out) do
        local id = g.key and questOf(g.key)
        if id then return out end
    end
    return list
end

-------------------------------------------------------------------------------
-- Route: Dungeon run (the Route menu). Only the prepared run's steps: its
-- pickups and entrance, the objectives and turn-ins of its quests in your log
-- (with their unlock and on-the-way quests), your waypoint and the party's.
-------------------------------------------------------------------------------

function D:RunOnly() return ns.db.nav.dungeonOnly == true and self:Prepared() ~= nil end

-- Route: Dungeon run for `key` (else the run you prepared, else the best
-- one); false turns it off (the run stays prepared).
function D:SetRunOnly(key)
    if key == false then
        ns.db.nav.dungeonOnly = nil
        if ns.nav and ns.nav.Collect then ns.nav:Collect() end
        return
    end
    key = key or self:Prepared() or (self:Best() and self:Best().key)
    if not key then
        ns:Print("no dungeon run to follow: open Dungeons in the Route menu and prepare one")
        return
    end
    ns.db.nav.dungeonOnly = true
    if self:Prepared() ~= key then self:Prepare(key)
    elseif ns.nav and ns.nav.Collect then ns.nav:Collect() end
end

-- Its tick in the Route menu, under what the route includes (Menu.lua); nil
-- without Questie's dungeons. A tick, not one of several routes (the three
-- routes became ticks in 0.35.157): on, only the run's steps stay, whatever
-- else is ticked; click it again for your ticks back.
function D:RouteItem()
    if not self:Available() then return nil end
    local key = self:Prepared()
    local name = key and ns.db.nav.dungeonRun.name
    if not name then
        local best = self:Best()
        name = best and best.name
    end
    if not name then
        return { text = "|cff777777Only the dungeon run (prepare one under Dungeons, below)|r", disabled = true }
    end
    return { text = "Only the dungeon run: " .. name, checked = self:RunOnly(),
             tip = "Only this run's steps: its quests, then the entrance. Click again to go back to what you ticked above.",
             func = function() if self:RunOnly() then self:SetRunOnly(false) else self:SetRunOnly() end end }
end

-- Every quest the run needs: the ones it counts, their unlocks, lead-ins and
-- the quests on the way.
function D.RunIds(run)
    local ids = {}
    for _, id in ipairs(run.quests or {}) do ids[id] = true end
    for _, st in ipairs(run.leadIns or {}) do ids[st.id] = true end
    for _, u in ipairs(run.unlocks or {}) do
        for _, st in ipairs(u.steps or {}) do ids[st.id] = true end
    end
    for _, b in ipairs(run.breadcrumbs or {}) do ids[b.id] = true end
    return ids
end

-- Getting ready for the run (0.35.263). "When I say I'm going to do the
-- dungeon, it should also have me hit the trainer, maybe the bank, and get
-- prepped: I don't want to miss my class training while I'm in Thunder Bluff
-- for the dungeon quest." The dungeon route used to drop everything but the
-- run's own steps. It keeps the errands now: training that's waiting (class
-- spells, a profession tier, a weapon skill), selling and repairing, and
-- your bank. They're planned in with the run's steps, so the one in the
-- town the run takes you to is done on the way.
D.PREP_PROVIDERS = { merchant = true, repair = true, banker = true, weaponskill = true }
-- Pure: is this step an errand to do before a run?
function D.IsPrep(g)
    if not g then return false end
    if D.PREP_PROVIDERS[g.provider or ""] then return true end
    local k = g.key or ""
    return k:find("^train:") ~= nil
end
function D:PrepOn() return ns.db.nav.dungeonPrep ~= false end

-- Does step g stay on Route: Dungeon run? ids = D.RunIds(run). prep: keep
-- the errands too (nil: as the setting says).
function D.KeepForRun(g, ids, prep)
    if g.provider == "dungeon" then return true end
    if prep and D.IsPrep(g) then return true end
    local k = g.key or ""
    local id = questOf(k)
    if id then return ids[id] == true end
    return k:find("^user:") ~= nil or k:find("^help:") ~= nil or k:find("^party:") ~= nil
end

function D:FilterOnly(list)
    if not self:RunOnly() then return list end
    local run = self:Run(self:Prepared())
    if not run then return list end
    local ids, out = D.RunIds(run), {}
    for _, g in ipairs(list) do
        if D.KeepForRun(g, ids, self:PrepOn()) then out[#out + 1] = g end
    end
    return out
end

-- The route only plans the continent you're on, so a run whose quest givers
-- are across the sea would show nothing. These say where they are: map pins
-- (MapOverlay.lua), rows in the Flow Router and the arrow's text.
D.CONTINENTS = { [0] = "Eastern Kingdoms", [1] = "Kalimdor" }

-- How to cross to continent `to` (Classic: zeppelins for the Horde, boats for
-- the Alliance, Booty Bay - Ratchet for anyone).
function D.TravelHint(to, faction)
    if to == 1 then
        if faction == "Horde" then
            return "Zeppelin to Orgrimmar: the tower outside Undercity (Tirisfal Glades) or Grom'gol (Stranglethorn Vale)."
        elseif faction == "Alliance" then
            return "Boat from Menethil Harbor (Wetlands) to Auberdine or Theramore."
        end
        return "Boat from Booty Bay to Ratchet."
    elseif to == 0 then
        if faction == "Horde" then
            return "Zeppelin from the tower outside Orgrimmar (Durotar) to Undercity or Grom'gol."
        elseif faction == "Alliance" then
            return "Boat from Auberdine (Darkshore) or Theramore to Menethil Harbor."
        end
        return "Boat from Ratchet to Booty Bay."
    end
end

-- The run's steps with no spot on continent `cont`: { { goal, cont } }. With
-- Route: Dungeon run every step counts (the route holds nothing else);
-- otherwise only the run's own (pickups, entrance).
function D:AwayGoals(goals, cont)
    local out = {}
    if not (cont and self:Prepared()) then return out end
    local only = self:RunOnly()
    for _, g in ipairs(goals or {}) do
        if (only or g.provider == "dungeon") and not g.anywhere then
            local here, there = false, nil
            for _, pt in ipairs(g.points or {}) do
                if pt.cont == cont then here = true break end
                there = there or pt.cont
            end
            if not here and there then out[#out + 1] = { goal = g, cont = there } end
        end
    end
    return out
end

-- What the arrow says when nothing on your continent is left but the run's
-- steps are elsewhere: text, sub; nil when that isn't so.
function D:AwayHint(goals, cont, faction)
    local away = self:AwayGoals(goals, cont)
    if #away == 0 then return nil end
    local to = away[1].cont
    local run = ns.db.nav.dungeonRun
    return string.format("%s: %d step%s in %s", (run and run.name) or "Dungeon run", #away,
            #away > 1 and "s" or "", D.CONTINENTS[to] or "another continent"),
        D.TravelHint(to, faction) or "Travel there: they show on its map."
end

-------------------------------------------------------------------------------
-- Route steps for a prepared run
-------------------------------------------------------------------------------

-- Can you pick this quest up now? (ns.quests:Available; true when it can't tell.)
function D.TakeNow(q, available)
    available = available or function(x) return ns.quests:Available(x) end
    local ok, yes = pcall(available, q)
    return not ok or yes ~= false
end

-- Pure: is there still something to do inside? A quest of the run that's in
-- your log and not finished, one to pick up first, or one that starts in
-- there. (0.35.440: "I have one quest that's complete, and I wanted to just
-- wrap that up ... what it actually shows is Enter Ragefire Chasm ... it
-- shouldn't be telling me to go into the instance." With only a finished
-- quest left, the run is its hand-in.)
--   complete(id) -> true when that quest in your log is finished
function D.WorkInside(run, complete)
    if #(run.pickups or {}) + #(run.leadIns or {}) + #(run.inside or {}) + #(run.followups or {}) > 0 then return true end
    for _, id in ipairs(run.ready or {}) do
        if not complete(id) then return true end
    end
    return false
end

-- Pure: the quests Flow Banker holds things for (parked: { [itemID] = { quest = id } }).
function D.HeldQuests(parked)
    local out = {}
    for _, p in pairs(type(parked) == "table" and parked or {}) do
        if type(p) == "table" and p.quest then out[p.quest] = true end
    end
    return out
end
-- What the entrance step says when everything outside is done, and with other runs on your route.
D.READY_LINE = "Everything for it is picked up: you're ready to go in."
function D.OthersLine(n)
    return string.format("%d other dungeon%s on your route: go in now, or get %s quests first. The route shows both.",
        n, n == 1 and " is" or "s are", n == 1 and "its" or "their")
end
ns:Register("navGoal", "dungeon", {
    collect = function()
        local keys = D:PreparedKeys()
        if #keys == 0 then return nil end
        local goals, taken = {}, {}
        -- (0.35.476: each run on your route, one after the other; a quest two
        -- of them count is picked up once.)
        local F = ns.focus
        local custom = F and F.Active and F.Active() or false
        local anyLine = custom and F.AnyDungeon and F.AnyDungeon() or false
        for _, key in ipairs(keys) do
        local run = D:Run(key)
        if run and D.OnRouteNow(custom, anyLine, anyLine and F.HasDungeon(key)) then
        local needed, unplaced = {}, {}
        local function pickup(id, why, optional)
            local q = quest(id)
            if not q or ns.quests:InLog(id) then return end
            if taken[id] then
                if not optional then needed[#needed + 1] = "pickup:" .. id end
                return
            end
            -- Only what you can take now, the way the pickups source checks
            -- it: a later part waits until the part before it is turned in
            -- (the giver doesn't offer it yet), and quests not offered to you
            -- (an event's, another race's or class's) stay off the route.
            if not D.TakeNow(q) then return end
            local pts = starterPoints(q)
            local g = starterNPC(q)
            if #pts == 0 then
                -- (Questie doesn't place its giver: said on the entrance step)
                if not optional then
                    unplaced[#unplaced + 1] = (q.name or "quest") .. (g and g.name and (" from " .. g.name) or "")
                end
                return
            end
            goals[#goals + 1] = {
                key = "pickup:" .. id, weight = optional and 1.2 or 1.0, optional = optional or nil, level = q.level,
                npcs = g and g.name and { g.name } or nil, kind = "accept", points = pts,
                title = q.name, text = "Accept: " .. (q.name or "quest") .. " (" .. why .. ")",
                details = { string.format("Level %d quest from %s.", q.level or 0, g and g.name or "?"),
                            optional and "Optional: only if you pass by. Skipping it never blocks the run."
                                or ("For your " .. run.name .. " run.") },
            }
            taken[id] = true
            if not optional then needed[#needed + 1] = "pickup:" .. id end
        end
        for _, id in ipairs(run.pickups) do pickup(id, "for " .. run.name) end
        for _, st in ipairs(run.leadIns) do pickup(st.id, "unlocks " .. (st.unlocks or "a dungeon quest")) end
        -- Breadcrumbs: picked up only on the way, never part of the chain.
        for _, b in ipairs(run.breadcrumbs or {}) do pickup(b.id, "leads to " .. (b.leadsTo or "a dungeon quest"), true) end
        -- The entrance, after the pickups (optional breadcrumbs don't hold
        -- it back), so the whole trip shows; not while you're in there or
        -- just came out. (It used to appear only once every pickup was in
        -- your log: until then the route didn't say where the run went.)
        local been = ns.db.nav.dungeonIn
        local finished = {}
        for _, q in ipairs(ns.quests.LogEntries and ns.quests.LogEntries() or {}) do
            if q.complete then finished[q.id] = true end
        end
        -- A quest whose things lie in your bank for a hand-in across the sea is
        -- finished too (0.35.478). "It just told me to go into Ragefire Chasm
        -- so that I can turn in one quest ... The Power to Destroy." Its two
        -- books were in the bank (Flow Banker parks them: the hand-in is in the
        -- Undercity), so the game called the quest unfinished again, and the
        -- run looked like it had work inside.
        for id in pairs(D.HeldQuests(ns.db.banker and ns.db.banker.parked)) do finished[id] = true end
        local inside = D.WorkInside(run, function(id) return finished[id] == true end)
        if run.entrance and inside and not currentDungeon() and not (been and been.key == run.dungeon) then
            local details = { string.format("%d quests for this run.", run.count) }
            if #needed > 0 then details[#details + 1] = string.format("After the %d pickup%s.", #needed, #needed > 1 and "s" or "")
            else details[#details + 1] = D.READY_LINE end
            if #keys > 1 then details[#details + 1] = D.OthersLine(#keys - 1) end
            for _, u in ipairs(unplaced) do details[#details + 1] = "Not on the map (find the giver yourself): " .. u .. "." end
            goals[#goals + 1] = {
                key = "dungeon:" .. run.key, weight = 0.8, kind = "waypoint", points = { run.entrance },
                title = run.name, text = "Enter " .. run.name, deps = #needed > 0 and needed or nil,
                details = details,
            }
        end
        end
        end
        return goals
    end,
})

-------------------------------------------------------------------------------
-- In a group: the run's quests your party is missing
-------------------------------------------------------------------------------

-- { { id, names = { who lacks it } } } for run quests in your log.
function D:PartyMissing(run)
    local out = {}
    if not (run and ns.party and ns.party:InGroup() and ns.partyHelp and ns.partyHelp.All) then return out end
    local all = ns.partyHelp.All() or {}
    for _, id in ipairs(run.ready) do
        local names = {}
        for name, prog in pairs(all) do
            if type(prog) == "table" and prog[id] == nil then names[#names + 1] = name end
        end
        if #names > 0 then out[#out + 1] = { id = id, names = names } end
    end
    return out
end

function D:ShareMissing(run)
    if not (ns.questShare and ns.questShare.Queue) then return end
    for _, m in ipairs(self:PartyMissing(run)) do ns.questShare.Queue(m.id, false) end
end

-------------------------------------------------------------------------------
-- Words
-------------------------------------------------------------------------------

local function ratioText(run)
    return run.worth.ratio and string.format("%.1fx", run.worth.ratio) or "?"
end

-- Questie's flags for a quest (a number), or nil.
function D.QuestFlags(id)
    local q = quest(id)
    return q and tonumber(q.questFlags) or nil
end

-- Who gives quest id and where: { name, level, giver, zone, item }. The
-- giver is the NPC (or object) that starts it; item: it starts from an item.
function D.QuestInfo(id)
    local q = quest(id)
    if not q then return { name = "quest " .. tostring(id) } end
    local info = { name = q.name, level = q.level }
    local g = starterNPC(q)
    if g then
        info.giver = g.name
        local zone = g.zoneID
        if not zone and g.spawns then zone = next(g.spawns) end
        info.zone = zone and ns.quests:ZoneName(zone) or nil
    elseif q.Starts and q.Starts.Item and q.Starts.Item[1] then
        info.item = true
    elseif q.Starts and q.Starts.GameObject and q.Starts.GameObject[1] then
        local o = ns.quests:QuestieGet("GetObject", q.Starts.GameObject[1])
        info.giver = o and o.name or nil
    end
    return info
end

-- Pure: how a quest that starts inside says where it starts, or nil when
-- Flow can't tell (its row then keeps the plain form). info: D.QuestInfo's
-- for that quest. The item wording is Z-Flow's (its dungeon window's
-- "missable" lines): a quest that starts from a drop in here is the one a
-- run walks past, so the row says not to leave without it while the quest
-- can still be started -- D.State files a quest as inside only while it
-- is not in your log and not handed in, so the line never restates a
-- quest already picked up. (QuestInfo does not carry the item's name, so
-- the item is not named; Z-Flow names it when it has been read and falls
-- back to this same unnamed form when it hasn't.)
function D.InsideNote(info)
    if not info then return nil end
    if info.item then return "starts from an item dropped inside: don't leave without it" end
    if info.giver then return "from " .. info.giver .. ", inside" end
    return nil
end
-- Pure: a quest's place in its chain: "Step 2 of 3", or nil when it stands
-- alone. Walks back over preQuestSingle/preQuestGroup and forward over
-- nextQuestInChain, the way Questie files them. q: a Questie quest;
-- get(id) -> a Questie quest or nil. (The Dungeon Quests window's rows:
-- Z-Flow's DungeonStates.lua words it the same way.)
D.CHAIN_MAX = 30   -- the most quests the chain line walks either way
function D.ChainText(q, get)
    if type(q) ~= "table" or type(get) ~= "function" then return nil end
    local function firstOf(list) return type(list) == "table" and list[1] or nil end
    local seen = { [q.Id or 0] = true }
    local back, at = 0, q
    while back < D.CHAIN_MAX do
        local id = firstOf(at.preQuestSingle) or firstOf(at.preQuestGroup)
        if id == nil or seen[id] then break end
        seen[id] = true
        back = back + 1
        local p = get(id)
        if type(p) ~= "table" then break end
        at = p
    end
    local ahead = 0
    at = q
    while ahead < D.CHAIN_MAX do
        local id = at.nextQuestInChain
        if type(id) ~= "number" or id == 0 or seen[id] then break end
        seen[id] = true
        ahead = ahead + 1
        local p = get(id)
        if type(p) ~= "table" then break end
        at = p
    end
    local total = back + 1 + ahead
    if total < 2 then return nil end
    return string.format("Step %d of %d", back + 1, total)
end
-- A quest's chain place by id, or nil.
function D.ChainOf(id)
    local q = id and quest(id)
    if not q then return nil end
    return D.ChainText(q, quest)
end

-- One line per quest of the run, in the order you do them: the ones to pick
-- up (with who gives them and where), the lead-ins they need, then the
-- ones in your log and the ones that start inside. info(id) -> D.QuestInfo.
D.QUEST_LINES = 12
function D.QuestLines(run, info)
    local lines = {}
    local function add(prefix, id, inside)
        local i = info(id) or {}
        local who = ""
        if inside then
            local note = D.InsideNote(i)
            if note then who = " - " .. note end
        elseif i.giver then who = " - " .. i.giver .. (i.zone and (", " .. i.zone) or "")
        elseif i.item then who = " - starts from an item" end
        lines[#lines + 1] = string.format("%s %s%s%s", prefix, i.name or ("quest " .. tostring(id)),
            i.level and string.format(" (%d)", i.level) or "", who)
    end
    for _, st in ipairs(run.leadIns or {}) do add("Unlock:", st.id) end
    for _, id in ipairs(run.pickups or {}) do add("Pick up:", id) end
    for _, b in ipairs(run.breadcrumbs or {}) do add("On the way:", b.id) end
    for _, id in ipairs(run.ready or {}) do add("In your log:", id) end
    for _, id in ipairs(run.inside or {}) do add("Starts inside:", id, true) end
    if #lines > D.QUEST_LINES then
        local more = #lines - D.QUEST_LINES
        for i = #lines, D.QUEST_LINES + 1, -1 do lines[i] = nil end
        lines[#lines + 1] = string.format("... and %d more.", more)
    end
    return lines
end

-- info (optional, D.QuestInfo): list the quests too, one per line.
function D.Summary(run, solo, info)
    local lines = {}
    lines[#lines + 1] = string.format("%s: about %s your questing XP per hour%s.", run.name, ratioText(run),
        run.estimatedRate and " (estimated)" or "")
    local parts = {}
    if #run.ready > 0 then parts[#parts + 1] = #run.ready .. " ready" end
    if #run.pickups > 0 then parts[#parts + 1] = #run.pickups .. " to pick up" end
    if #run.leadIns > 0 then parts[#parts + 1] = #run.leadIns .. " lead-in" .. (#run.leadIns > 1 and "s" or "") end
    local nb = #(run.breadcrumbs or {})
    if nb > 0 then parts[#parts + 1] = nb .. " breadcrumb" .. (nb > 1 and "s" or "") .. " on the way" end
    if #run.inside > 0 then parts[#parts + 1] = #run.inside .. " start inside" end
    if #run.followups > 0 then parts[#parts + 1] = #run.followups .. " follow-up" .. (#run.followups > 1 and "s" or "") end
    if #parts > 0 then lines[#lines + 1] = table.concat(parts, ", ") .. "." end
    if run.next > 0 then lines[#lines + 1] = run.next .. " more next run." end
    for why, n in pairs(run.skipped) do lines[#lines + 1] = string.format("Not for you (%d): %s.", n, why) end
    for _, t in ipairs(run.toolong) do lines[#lines + 1] = "Skipped " .. (t.name or "?") .. ": " .. (t.why or "long lead-in") .. "." end
    lines[#lines + 1] = string.format("About %d min (%d to gather).", math.floor(run.worth.minutes + 0.5),
        math.floor(run.gatherMinutes + 0.5))
    if solo then lines[#lines + 1] = "Needs a group." end
    if info then
        for _, line in ipairs(D.QuestLines(run, info)) do lines[#lines + 1] = line end
    end
    return lines
end

-------------------------------------------------------------------------------
-- /flow dungeons: the runs at your level as a checklist (0.35.255)
-------------------------------------------------------------------------------
-- "I want to know just the dungeons for my level, or the one I want to run;
-- collect those quests; then I know if I have all the quests before I start."
-- All of that was in the arrow's right-click menu only. /flow dungeons lists
-- each run with its quests and what you still have to pick up;
-- /flow dungeons <name> prepares that run (its pickups go on the route, then
-- the entrance); /flow dungeons off cancels it. Also in the diagnostics.

-- Pure: a run's quests at a glance ("5 quests: 2 in your log, 3 to get; 1
-- done"), so it's plain what you have done already and what's left.
-- 0.35.295: "Just say 3 of 5. If I hover: 3 quests completed, you're on 1,
-- you're missing 1, there's 5 total." Pure: the numbers.
--   done: handed in before; on: in your log; missing: still to pick up
--   outside; inside: start inside the dungeon; total: all of them.
function D.Counts(run)
    local done = run.done or 0
    local on = #(run.ready or {})
    local missing = #(run.pickups or {}) + #(run.leadIns or {})
    local inside = #(run.inside or {}) + #(run.followups or {})
    return { done = done, on = on, missing = missing, inside = inside, total = done + on + missing + inside }
end
-- Pure: "3 of 5": done, out of all of them.
function D.CountText(run)
    local c = D.Counts(run)
    return string.format("%d of %d", c.done, c.total)
end
-- Pure: the same in full, one short line each (a heading first).
function D.CountLines(run)
    local c = D.Counts(run)
    local function q(n) return n == 1 and "1 quest" or (n .. " quests") end
    local out = { run.name or "Dungeon run" }
    out[#out + 1] = string.format("- %s completed", q(c.done))
    out[#out + 1] = string.format("- You're on %s", q(c.on))
    out[#out + 1] = string.format("- You're missing %s%s", q(c.missing), c.missing > 0 and " (to pick up outside)" or "")
    if c.inside > 0 then out[#out + 1] = string.format("- %s inside the dungeon", c.inside == 1 and "1 starts" or (c.inside .. " start")) end
    out[#out + 1] = string.format("- %s in all", q(c.total))
    return out
end

-- The dungeon route (0.35.257). "If I enter that mode, it's not clear I'm in
-- it: it keeps looking like standard questing. Show it like the party route:
-- a dungeon route you can leave or go back into." A line under the arrow
-- while a run is prepared; a click opens its few choices.
-- Pure: the line. name: the run; on: you're on the dungeon route (only its
-- steps); have: its quests in your log; total: its quests this run.
function D.ModeText(name, on, done, total)
    if not name then return nil end
    if not on then return string.format("%s prepared (your usual route)", name) end
    return string.format("Dungeon route: %s, %d of %d", name, done, total)
end
function D:ModeItems()
    local key = self:Prepared()
    local run = key and self:Run(key)
    local name = key and ns.db.nav.dungeonRun.name or "Dungeon run"
    local items = { { title = true, text = name } }
    local function grey(text) return { text = "|cff999999" .. text .. "|r", disabled = true } end
    if run then
        for i, line in ipairs(D.CountLines(run)) do
            if i > 1 then items[#items + 1] = grey(line) end
        end
        items[#items + 1] = grey(D.HaveLine(run))
        local ok, lines = pcall(D.QuestLines, run, D.QuestInfo)
        for _, l in ipairs(ok and lines or {}) do items[#items + 1] = grey(l) end
        items[#items + 1] = { sep = true }
    end
    if self:RunOnly() then
        items[#items + 1] = { text = "Leave the dungeon route (back to your usual route; the run is kept)",
            func = function() D:SetRunOnly(false); D:RefreshToggle() end }
    else
        items[#items + 1] = { text = "Back on the dungeon route (only this run's steps)",
            func = function() D:SetRunOnly(key); D:RefreshToggle() end }
    end
    if run then
        items[#items + 1] = { text = "Ask my group in chat who has its quests", func = function() D:AskParty(run) end }
    end
    items[#items + 1] = { text = "Get ready on the way: training, selling and repairs, your bank", checked = D:PrepOn(), stay = true,
        refresh = function(it) it.checked = D:PrepOn() end,
        func = function()
            ns.db.nav.dungeonPrep = not D:PrepOn()
            if ns.nav and ns.nav.Collect then ns.nav:Collect() end
        end }
    items[#items + 1] = { text = "Cancel this run", func = function() D:Cancel(); D:RefreshToggle() end }
    return items
end
-- Pure: does the run's line show under the arrow? (0.35.546: "I have a dungeon where it's just
-- part of my route, and so I don't think it should show". Only while you're on the dungeon
-- route, its steps alone; a run that's just part of your route is in the Flow menu's "Only the
-- dungeon run", and a custom route has its own line, Focus.lua.)
function D.ToggleShows(prepared, runOnly)
    return prepared and runOnly and true or false
end
function D:RefreshToggle()
    local arrow = _G.FlowNavArrow
    if not arrow then return end
    local key = self:Prepared()
    if not D.ToggleShows(key ~= nil, self:RunOnly()) then
        if self.toggle then self.toggle:Hide() end
        return
    end
    if not self.toggle then
        local t = CreateFrame("Button", nil, arrow)
        t:SetSize(260, 16)
        t.text = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        t.text:SetAllPoints()
        t:SetScript("OnClick", function() ns.menu:Open(D:ModeItems()) end)
        self.toggle = t
    end
    -- (Where it sits: with the arrow's other lines, by length. Nav.lua N.LayoutLines.)
    if self.toggle:GetNumPoints() == 0 then self.toggle:SetPoint("TOP", arrow, "BOTTOM", 0, -50) end
    local run = self:Run(key)
    local counts = run and D.Counts(run) or { done = 0, total = 0 }
    local have, total = counts.done, counts.total
    local on = self:RunOnly()
    local c = ns.theme.user
    self.toggle.text:SetText(string.format("|cff%s%s|r  |cff888888(click: change)|r", on and c.hex or "ffffff",
        D.ModeText(ns.db.nav.dungeonRun.name or "the run", on, have, total)))
    self.toggle:Show()
end
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(2, function() pcall(D.RefreshToggle, D) end)
end

-- Ask your group in chat (0.35.260): "join parties and ask them if they
-- have those quests". Sharing through Flow only reaches members who run
-- Flow; this is one line of party chat anyone can read, sent when you click.
D.ASK_MAX = 250   -- the chat box takes 255 letters
-- Pure: the line. missing, have: quest names.
function D.AskText(name, missing, have, max)
    max = max or D.ASK_MAX
    local text
    if #missing > 0 then
        text = string.format("%s quests I still need: %s. Can anyone share them?", name, table.concat(missing, ", "))
    elseif #have > 0 then
        text = string.format("%s quests I can share: %s. Say if you need one.", name, table.concat(have, ", "))
    else
        return nil
    end
    if #text > max then text = text:sub(1, max - 3) .. "..." end
    return text
end
-- Pure: where it's said: your raid, your party, or nowhere (alone).
function D.AskChannel(inRaid, inGroup)
    if inRaid then return "RAID" end
    if inGroup then return "PARTY" end
    return nil
end
function D:AskParty(run)
    if not run then return false end
    local function names(ids)
        local out = {}
        for _, id in ipairs(ids or {}) do
            local i = D.QuestInfo(id)
            if i and i.name then out[#out + 1] = i.name end
        end
        return out
    end
    local need = names(run.pickups)
    for _, st in ipairs(run.leadIns or {}) do
        local i = D.QuestInfo(st.id)
        if i and i.name then need[#need + 1] = i.name end
    end
    local text = D.AskText(run.name, need, names(run.ready))
    local channel = D.AskChannel(IsInRaid and IsInRaid(), IsInGroup and IsInGroup())
    if not text then ns:Print("nothing to ask about for " .. run.name) return false end
    if not channel then ns:Print("you're not in a group. The line would be: " .. text) return false end
    SendChatMessage(text, channel)
    return true
end

-- What the game offers for joining a dungeon group (for the diagnostics:
-- nothing is joined from here).
function D.QueueLines()
    local names = { "C_LFGList", "C_LFGInfo", "LFGListFrame", "PVEFrame", "LFDParentFrame", "LFGParentFrame",
                    "JoinLFG", "JoinSingleLFG", "SetLFGRoles", "GetLFGRoles", "GetNumRFDungeons", "GetLFDChoiceEnabledState",
                    "C_PartyInfo", "LFGBrowseFrame", "GroupFinderFrame" }
    local there = {}
    for _, n in ipairs(names) do if _G[n] ~= nil then there[#there + 1] = n end end
    local out = { "  the game's group finder, as this client has it: " .. (#there > 0 and table.concat(there, ", ") or "none of the ones Flow knows") }
    if GetLFGRoles then
        local ok, leader, tank, healer, dps = pcall(GetLFGRoles)
        if ok then
            out[#out + 1] = string.format("  your roles there: tank %s, healer %s, damage %s, leader %s",
                tostring(ns.api.Safe(tank)), tostring(ns.api.Safe(healer)), tostring(ns.api.Safe(dps)), tostring(ns.api.Safe(leader)))
        end
    end
    return out
end

-- Pure: "do I have them all?" for one run.
function D.HaveLine(run)
    local have = #(run.ready or {})
    local get = #(run.pickups or {}) + #(run.leadIns or {})
    local inside = #(run.inside or {})
    local tail = inside > 0 and string.format(" %d more start%s inside.", inside, inside == 1 and "s" or "") or ""
    if get == 0 and have == 0 then return "Nothing to pick up outside." .. tail end
    if get == 0 then return string.format("You have all %d of its quests you can get outside: ready to go.%s", have, tail) end
    return string.format("You have %d of %d: %d still to pick up before you go in.%s", have, have + get, get, tail)
end
-- Pure: the run a typed name means (a part of its name, any case), or nil.
function D.Find(list, text)
    text = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    for _, run in ipairs(list or {}) do
        if (run.name or ""):lower():find(text, 1, true) then return run end
    end
    return nil
end
function D.Lines()
    if not D:Available() then return { "dungeon runs: Questie isn't loaded (Flow reads the dungeon quests from it)" } end
    local list = D:Runs()
    if not list then return { "dungeon runs: still reading Questie's dungeons; ask again in a moment" } end
    if #list == 0 then return { "dungeon runs: no dungeon quests at your level" } end
    local out = { string.format("dungeon runs at your level: %d (/flow dungeons <name> prepares one, /flow dungeons off cancels)", #list) }
    local prepared = D:Prepared()
    for i, run in ipairs(list) do
        if i > 6 then break end
        out[#out + 1] = string.format("%s%s: %s", prepared == run.key and "* " or "", run.name, D.CountText(run))
        out[#out + 1] = "  " .. D.HaveLine(run)
        local ok, lines = pcall(D.QuestLines, run, D.QuestInfo)
        for _, l in ipairs(ok and lines or {}) do out[#out + 1] = "    " .. l end
    end
    for _, f in ipairs(D.finished or {}) do
        out[#out + 1] = string.format("%s: all done (%d quest%s)", f.name, f.done, f.done == 1 and "" or "s")
    end
    local okQ, q = pcall(D.QueueLines)
    for _, l in ipairs(okQ and q or {}) do out[#out + 1] = l end
    return out
end
ns.commands.dungeons = function(arg)
    arg = arg or ""
    if arg:lower() == "leave" or arg:lower() == "back" then
        if not D:Prepared() then ns:Print("no dungeon run prepared (/flow dungeons lists them)") return end
        D:SetRunOnly(arg:lower() == "back" and D:Prepared() or false)
        D:RefreshToggle()
        ns:Print(arg:lower() == "back" and "back on the dungeon route" or "your usual route again; the run is kept (/flow dungeons back)")
        return
    end
    if arg:lower() == "off" then
        D:Cancel()
        D:RefreshToggle()
        ns:Print("dungeon run cancelled: back to your usual route")
        return
    end
    if arg ~= "" then
        local run = D.Find(D:Runs(), arg)
        if not run then ns:Print("no dungeon run at your level called \"" .. arg .. "\" (/flow dungeons lists them)") return end
        D:SetRunOnly(run.key)
        D:RefreshToggle()
        ns:Print("you're on the dungeon route for " .. run.name .. ": its steps"
            .. (D:PrepOn() and ", your training, vendor and bank on the way" or "") .. ", then the entrance. " .. D.HaveLine(run)
            .. " (/flow dungeons leave: your usual route; /flow dungeons off: cancel)")
        return
    end
    for i, l in ipairs(D.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
end

-------------------------------------------------------------------------------
-- The arrow menu's "Dungeons" section
-------------------------------------------------------------------------------

-- Grey menu lines in the theme's muted colour.
local function muted(text)
    local c = ns.theme and ns.theme.muted
    return c and c.hex and ("|cff" .. c.hex .. text .. "|r") or text
end

-- What a quest asks, as the quest data words it; and where its giver stands
-- (DungeonQuests.lua: the hover and the click of a quest's row).
function D.QuestText(id)
    local q = quest(id)
    local text = q and q.objectivesText
    if type(text) == "table" then text = table.concat(text, " ") end
    return type(text) == "string" and text ~= "" and text or nil
end
function D.GiverPoint(id)
    local q = quest(id)
    return q and starterPoints(q)[1] or nil
end

-- A dungeon on your route, three ways (0.35.426). "Only this run on your
-- route, add to my custom route, straight to the entrance, include long
-- lead-in chains, which is confusing to me ... I'm either wanting you to
-- include this dungeon in my planning, so I'm going to just go questing and
-- doing dungeons, and I'll get these quests while I do the work. Else, I want
-- to turn off everything and just do these." It was two ticks and a third
-- about chains; it's one choice of three now, and the chains go with it:
-- "Only this dungeon" takes the long ones too.
D.MODES = {
    { key = "off", text = "Off my route",
      tip = "Flow doesn't plan this dungeon. Its quests already in your log stay there." },
    { key = "with", text = "With my questing",
      tip = "Flow plans this dungeon along with everything else: the quests you can pick up for it go on your route (and a short chain that opens one, up to 3 quests), and after them the entrance. Your other steps stay." },
    { key = "only", text = "Clear custom route, add this dungeon",
      tip = "Clears your custom route and makes it just this dungeon's quest chains (the order then says Custom route): every quest you can get for it, the chains of other quests that open them (up to 6 quests each), then the entrance. Errands on the way stay: training, selling, repairs, your bank. Other dungeons stay ticked: they're back on your route when you go back to Shortest or Most XP." },
}
D.ONLY_TEXT = D.MODES[3].text
D.ADD_TEXT = "Add this dungeon to custom route"
-- Pure: are a run's steps on the route now? On a custom route that has
-- dungeon lines, only the runs that are lines (0.35.496: two dungeons were
-- ticked, "Only this dungeon" was picked for one, and the route had both).
--   custom: a custom route is on; anyLine: it has a dungeon; hasLine: this one
function D.OnRouteNow(custom, anyLine, hasLine)
    if custom and anyLine then return hasLine == true end
    return true
end
-- Pure: which of the three a run is on.
function D.ModeOf(prepared, only)
    if not prepared then return "off" end
    return only and "only" or "with"
end
function D:RunMode(key)
    local F = ns.focus
    return D.ModeOf(self:IsPrepared(key), (self:RunOnly() and self:Prepared() == key) or (F and F.OnlyDungeon and F.OnlyDungeon(key)) or false)
end
function D:SetRunMode(run, mode)
    local long = charData("dungeonLong")
    local wantLong = (mode == "only") or nil
    if long[run.dungeon] ~= wantLong then
        long[run.dungeon] = wantLong
        D.dirty = true
    end
    -- (0.35.440: "Only this dungeon" is a custom route of just this run, so the
    -- order says Custom route and not Most XP first: "when the user starts doing
    -- things for dungeons, switch to the custom route, because that's what
    -- we're doing." It was a tick of its own under the usual order.)
    local F = ns.focus
    local function leaveCustom()
        if F and F.HasDungeon and F.HasDungeon(run.key) then
            F.RemoveDungeon(run.key)
            if F.Active and not F.Active() and ns.xpValue and ns.xpValue:IsCustom() then ns.xpValue:SetMode(ns.xpValue:Base()) end
        end
    end
    if mode == "off" then
        leaveCustom()
        if self:IsPrepared(run.key) then self:Unprepare(run.key) end
    elseif mode == "only" then
        if F and F.AddDungeon and F.Clear then
            ns.db.nav.dungeonOnly = nil
            if not (F.OnlyDungeon and F.OnlyDungeon(run.key)) then
                F.Clear("only this dungeon")
                F.AddDungeon(run)
            end
            if ns.nav and ns.nav.Collect then ns.nav:Collect() end
        else
            self:SetRunOnly(run.key)
        end
    else
        leaveCustom()
        ns.db.nav.dungeonOnly = nil
        if not self:IsPrepared(run.key) then self:Prepare(run.key)
        elseif ns.nav and ns.nav.Collect then ns.nav:Collect() end
    end
end

-- A dungeon's own menu (0.35.383, rebuilt 0.35.426): one flat menu.
--   the dungeon's name in gold: point at it for the run's notes;
--   the level of its quests, how many are done, what the run is worth;
--   Off my route / With my questing / Clear custom route, add this dungeon: one choice, stays open;
--   Straight to the entrance; Add this dungeon to custom route; your group's entries;
--   Quests: every quest Flow knows for the dungeon, one row each, with an
--     icon for what it is for you, and on hover what it asks and the next
--     thing to do to get it, or why you can't (DungeonQuests.lua);
--   back to all dungeons.
-- Every entry says what it does when you point at it.
function D.RunItems(run)
    local F, DQ = ns.focus, ns.dungeonQuests
    local notes = { run.name }
    for _, line in ipairs(D.Summary(run, not ns.party:InGroup(), D.QuestInfo)) do notes[#notes + 1] = line end
    local levels = DQ and DQ.Levels(run.list)
    local items = {
        { title = true, text = run.name, tipLines = notes },
        { text = muted((levels and ("Quests level " .. levels .. "; ") or "") .. D.CountText(run) .. " done; about " .. ratioText(run) .. " your questing XP an hour"),
          disabled = true },
    }
    for _, m in ipairs(D.MODES) do
        local it = { text = m.text, radio = true, stay = true, mode = m.key, tip = m.tip,
            checked = D:RunMode(run.key) == m.key,
            func = function() D:SetRunMode(run, m.key) end }
        it.refresh = function(row) row.checked = D:RunMode(run.key) == m.key end
        items[#items + 1] = it
    end
    items[#items + 1] = { text = "Straight to the entrance", disabled = not run.entrance,
        tip = "Sets your waypoint on the dungeon's entrance: the arrow goes there now, and back to your route when you arrive.",
        func = function() D:GoToEntrance(run.key) end }
    if F and F.AddDungeon then
        local inCustom = F.HasDungeon(run.key)
        items[#items + 1] = { text = inCustom and "In your custom route (click: take it out)" or D.ADD_TEXT, custom = true,
            tip = "Your custom route is the quest lines you picked, and nothing else (the bar under the Flow Tracker). This adds the dungeon's quest chains and its entrance to it, beside whatever else you've added (nothing is cleared), "
                .. "and turns the run on. Clear the custom route from that bar or the top of the Flow menu.",
            func = function()
                if F.HasDungeon(run.key) then F.RemoveDungeon(run.key)
                else
                    local title = F.AddDungeon(run)
                    if title then ns:Print("Custom route: " .. tostring(title) .. " (the dungeon run) added.") end
                end
            end }
    end
    items[#items + 1] = { text = "Ask my group who has its quests",
        tip = "Says in party (or raid) chat which of this run's quests you're missing, so someone who has them can share.",
        func = function() D:AskParty(run) end }
    local missing = D:PartyMissing(run)
    if #missing > 0 then
        items[#items + 1] = { text = string.format("Share quests (%d)", #missing),
            tip = "Shares the run's quests in your log that someone in your group doesn't have.",
            func = function() D:ShareMissing(run) end }
    end
    -- Its quests, one row each.
    if DQ then
        local rows, list = DQ.Items(run)
        if #rows > 0 then
            items[#items + 1] = { title = true, text = "Quests", tipLines = { "Quests", DQ.Tally(list),
                "Point at one for what it asks and the next thing to do to get it. Click one you can go and get: your waypoint goes to its giver." } }
            for _, r in ipairs(rows) do items[#items + 1] = r end
        end
    end
    -- (0.35.481) The game's map of it, with its bosses: Flow Dungeon Map.
    if ns.dungeonMap then
        items[#items + 1] = { text = "Flow Dungeon Map: its map and bosses", map = true,
            tipLines = { "Flow Dungeon Map", "The game's own map of " .. tostring(run.name) .. ", each floor on a button, with the bosses the game places on it.",
                "/flow dungeonmap opens it for the dungeon you're in." },
            func = function() ns.dungeonMap:Show(run.name) end }
    end
    -- What its bosses drop (BossLoot.lua, the reader of BossLootData.lua).
    if ns.bossLoot then
        items[#items + 1] = { text = "Boss loot: what its bosses drop", bossLoot = true,
            tipLines = { "Boss loot", "Every drop in Flow's table for " .. tostring(run.name) .. "'s bosses: the pieces for your class, your role's first.", "/flow bossloot opens it for any dungeon." },
            func = function() ns.bossLoot:Show(run.key) end }
    end
    items[#items + 1] = { text = muted("< All dungeons (the Flow menu)"),
        func = function() C_Timer.After(0.05, function() ns.menu:Open(ns.menu:RouteItems()) end) end }
    return items
end
local function runMenu(run)
    ns.menu:Open(D.RunItems(run))
end
D._runMenu = runMenu   -- (tests)

-- The zone a run's entrance is in ("Ashenvale"), or nil. 0.35.495: "I don't
-- know exactly where the dungeons are ... picking the right dungeon for the
-- area they're going to be in is not exactly clear."
function D.ZoneOfRun(run)
    local map = run and run.entrance and run.entrance.map
    local info = map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    local name = info and info.name
    if type(name) ~= "string" or name == "" or name == run.name then return nil end
    return name
end
-- Pure: a dungeon's row: "Blackfathom Deeps, Ashenvale 22-30: 0 of 7".
function D.RowText(name, zone, levels, count, dim)
    dim = dim or function(x) return x end
    return string.format("%s%s%s: %s", tostring(name), zone and dim(", " .. zone) or "", levels and (" " .. dim(levels)) or "", tostring(count))
end

-- One dungeon's row (the Dungeons list and Lower level dungeons).
local function runRow(run)
    local DQ = ns.dungeonQuests
    local levels = DQ and DQ.Levels(run.list)
    local zone = D.ZoneOfRun(run)
    local lines = D.CountLines(run)
    lines[#lines + 1] = "- about " .. ratioText(run) .. " your questing XP per hour"
    if levels then table.insert(lines, 2, "- its quests are level " .. levels) end
    if zone then table.insert(lines, 2, "- its entrance is in " .. zone) end
    lines[#lines + 1] = D:IsPrepared(run.key) and "On your route. Click: its quests, one by one, and how it's on your route."
        or "Click: its quests, one by one, and putting it on your route."
    return {
        text = D.RowText(run.name, zone, levels, D.CountText(run), muted),
        tipLines = lines, zone = zone,
        checked = D:IsPrepared(run.key), state = run.name, opens = true, run = run.key,
        func = function() C_Timer.After(0.05, function() runMenu(run) end) end,
    }
end

D.LOW_TITLE = "Lower level and finished dungeons"
-- Pure: the menu's one line when it has no dungeon to open. runs nil: still
-- reading; nLow, nDone: the lower level dungeons with a quest left, and the
-- finished ones.
function D.LowNote(reading, nLow, nDone)
    if reading then return "Reading Questie's dungeons..." end
    if nLow + nDone == 0 then return "No lower level or finished dungeon has quests for you" end
    if nLow == 0 then return "No lower level dungeon has a quest left for you" end
    return nil
end
-- The finished dungeons, the lower level ones first.
function D:Finished()
    local out = {}
    for _, run in ipairs(D.lowFinished or {}) do out[#out + 1] = run end
    for _, run in ipairs(D.finished or {}) do out[#out + 1] = run end
    return out
end
function D:LowItems()
    local list = self:LowRuns()
    local done = list and self:Finished() or {}
    local items = { { title = true, text = D.LOW_TITLE, tipLines = { D.LOW_TITLE,
        string.format("Dungeons whose quests are all more than %d levels below you, and every dungeon whose quests you've all done. Each still opens: its quests, its entrance, its map.", D.FLOOR),
        "A dungeon with one of its quests in your log is in the Dungeons list itself." } } }
    for _, run in ipairs(list or {}) do items[#items + 1] = runRow(run) end
    local note = D.LowNote(not list, #(list or {}), #done)
    if note then items[#items + 1] = { text = muted(note), disabled = true } end
    if #done > 0 then
        items[#items + 1] = { title = true, text = "Finished", tipLines = { "Finished", "Every quest Flow knows for you there is handed in. Click one for its quests and its entrance." } }
        for _, run in ipairs(done) do items[#items + 1] = runRow(run) end
    end
    items[#items + 1] = { text = muted("< All dungeons (the Flow menu)"),
        func = function() C_Timer.After(0.05, function() ns.menu:Open(ns.menu:RouteItems()) end) end }
    return items
end
local function lowMenu() ns.menu:Open(D:LowItems()) end
D._lowMenu = lowMenu   -- (tests)

function D:MenuItems()
    if not self:Available() then return {} end
    local items = { { sep = true }, { title = true, text = "Dungeons" } }
    local list = self:Runs()
    if not list then
        items[#items + 1] = { text = muted("Reading Questie's dungeons..."), disabled = true }
    elseif #list == 0 then
        items[#items + 1] = { text = muted("No dungeon quests at your level"), disabled = true }
    else
        local prepared = self:Prepared()
        for i, run in ipairs(list) do
            if i > 6 then break end
            -- (a tick on every run that's on your route, several at once since 0.35.476; state: what the folded Dungeons
            -- row says; opens: an arrow, it opens the run's menu.)
            items[#items + 1] = runRow(run)
        end
        if prepared then
            local n = #D:PreparedKeys()
            items[#items + 1] = { text = n > 1 and string.format("Clear all %d dungeon runs", n)
                    or ("Clear the dungeon run (" .. tostring(ns.db.nav.dungeonRun.name or "the one on your route") .. ")"),
                tip = "Takes every dungeon run off your route. One at a time: Off my route in that dungeon's menu.",
                func = function() D:Cancel() end }
        end
    end
    -- (0.35.492) The dungeons below your level, in a menu of their own.
    if list then
        items[#items + 1] = { text = D.LOW_TITLE, opens = true, low = true,
            tipLines = { D.LOW_TITLE, string.format("Dungeons whose quests are all more than %d levels below you, and dungeons you've finished, aren't in this list. Click: all of them, each with its quests, its entrance and its map.", D.FLOOR) },
            func = function() C_Timer.After(0.05, lowMenu) end }
    end
    -- (0.35.495: a rule, then what isn't a dungeon: Suggest dungeons and the map.)
    items[#items + 1] = { rule = true }
    if ns.dungeonMap then
        items[#items + 1] = { text = "Flow Dungeon Map", map = true,
            tipLines = { "Flow Dungeon Map", "The game's map of a dungeon, with its bosses: the one you're in, the one on your route, or pick any from its Dungeons button." },
            func = function() ns.dungeonMap:Show() end }
    end
    if ns.dungeonWindow then
        items[#items + 1] = { text = "Dungeon Quests window", dungeonWindow = true,
            tipLines = { "Dungeon Quests", "Every dungeon, and every quest Flow knows for the one you pick: what you have, what to pick up before you go, what starts inside, and what's for later. Its buttons put the entrance on your arrow and a run on your route." },
            func = function() ns.dungeonWindow:Show() end }
    end
    if ns.bossLoot then
        items[#items + 1] = { text = "Boss loot", bossLoot = true,
            tipLines = { "Boss loot", "What each dungeon's bosses can drop: pick a dungeon, see every boss and its drops, the pieces for your class first, your role's on top.", "/flow bossloot <name> opens it at that dungeon." },
            func = function() ns.bossLoot:Show() end }
    end
    items[#items + 1] = { text = "Suggest dungeons", tip = "A gold key above the Flow Tracker when a dungeon run is worth doing at your level: hover it for the run, click it to put the run on your route. It only suggests: nothing goes on your route until you click. It stays away while you're on a custom route.", checked = self:Suggest(), minor = true,
        func = function() ns.db.nav.dungeonSuggest = not self:Suggest() end }
    return items
end

-------------------------------------------------------------------------------
-- The key badge: a run worth doing (or the one you prepared). It belongs with
-- the route, so it sits atop the quest list: above the top-left corner of
-- Questie's tracker, else of the Flow Tracker, else (neither showing) well
-- clear of the arrow. Its own key-shaped picture (tools/make-key-art.py).
-------------------------------------------------------------------------------

local statusCache, statusAt, statusKey = nil, 0, nil
do
    local function status()
        -- (Worked out at most every 2 s, and again at once when you prepare
        -- or cancel a run, so the badge and its click never lag behind.)
        local key = D:Prepared()
        if GetTime() - statusAt < 2 and key == statusKey then return statusCache end
        statusAt, statusKey = GetTime(), key
        statusCache = nil
        if not (D:Suggest() and D:Available()) or currentDungeon() then return nil end
        -- (On a custom route the key only shows for a run you added to it: Focus.lua.)
        local F = ns.focus
        if F and F.KeyShows and not F.KeyShows(true, F.Active(), key ~= nil and F.HasDungeon(key)) then return nil end
        local run = key and D:Run(key) or D:Best()
        if not run then return nil end
        local solo = not ns.party:InGroup()
        local prepared = key == run.key
        local T = ns.theme
        statusCache = {
            icon = "Interface\\AddOns\\Flow\\Modules\\Nav\\Art\\DungeonKey",
            text = ratioText(run),
            color = solo and T.muted or T.good,
            tip = table.concat(D.Summary(run, solo, D.QuestInfo), "\n"),
            click = function() if D:IsPrepared(run.key) then D:Unprepare(run.key) else D:Prepare(run.key) end end,
            clickText = prepared and "Cancel this run" or "Prepare this run",
        }
        return statusCache
    end
    D.KeyStatus = status

    local badge
    D._badge = function() return badge end   -- (tests)
    -- Where it hangs: the top of whichever quest list is showing.
    local function shown(f) return f and f:IsShown() and f:GetLeft() and f end
    local function place(b)
        local list = shown(_G.Questie_BaseFrame) or shown(_G.FlowTracker)
        local arrow = not list and shown(_G.FlowNavArrow)
        if not (list or arrow) then return false end
        b:ClearAllPoints()
        if list then b:SetPoint("BOTTOMLEFT", list, "TOPLEFT", 0, 2)
        else b:SetPoint("RIGHT", arrow, "LEFT", -40, 0) end
        return true
    end
    local function build()
        local b = CreateFrame("Button", "FlowDungeonBadge", UIParent)
        b:SetSize(26, 26)
        b:SetFrameStrata("MEDIUM")
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.text = b:CreateFontString(nil, "OVERLAY")
        b.text:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        b.text:SetPoint("LEFT", b, "RIGHT", 2, 0)
        b:SetScript("OnEnter", function(self)
            local st = self.status
            if not st then return end
            ns.Tip(self, "ANCHOR_TOP")
            GameTooltip:AddLine(st.tip or "", 1, 1, 1, true)
            GameTooltip:AddLine("Click: " .. st.clickText, 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            local st = self.status
            if st then pcall(st.click); statusAt = 0 end
        end)
        return b
    end

    local elapsed = 1
    local driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 1 then return end
        elapsed = 0
        local ok, st = pcall(status)
        if not (ok and st) then
            if badge then badge.status = nil; badge:Hide() end
            return
        end
        badge = badge or build()
        if not place(badge) then badge:Hide() return end
        local c = st.color
        badge.status = st
        badge.tex:SetTexture(st.icon)
        badge.text:SetText(st.text or "")
        badge.text:SetTextColor(c[1], c[2], c[3])
        badge:Show()
    end)
end

-------------------------------------------------------------------------------
-- Events: XP rate, run times, staying current
-------------------------------------------------------------------------------

local lastXP, lastMax, lastLevel
local function onXP()
    local xp, max, level = UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
    if lastXP and not (IsInInstance and IsInInstance()) then
        local gained = (level > lastLevel) and ((lastMax - lastXP) + xp) or (xp - lastXP)
        if gained > 0 then
            local s = charData("xpSamples")
            s[#s + 1] = { t = time(), xp = gained }
            while #s > 200 do table.remove(s, 1) end
        end
    end
    lastXP, lastMax, lastLevel = xp, max, level
end

-- Run timing: entering -> leaving. A death walk (out and back in within 10
-- minutes) is the same run.
local function onZone()
    local here = currentDungeon()
    local inn = ns.db.nav.dungeonIn
    if here then
        if inn and inn.key == here and inn.left and time() - inn.left < 600 then
            inn.left = nil
        elseif not (inn and inn.key == here and not inn.left) then
            ns.db.nav.dungeonIn = { key = here, t = time() }
        end
        D.dirty = true
        return
    end
    if inn and inn.key and not inn.left then inn.left = time() end
end

local function finishRun()
    local inn = ns.db.nav.dungeonIn
    if not (inn and inn.key and inn.left and time() - inn.left >= 600) then return end
    local times = charData("dungeonTimes")
    times[inn.key] = D.LearnTime(times[inn.key], (inn.left - inn.t) / 60)
    local run = ns.db.nav.dungeonRun
    if run and run.dungeon == inn.key then ns.db.nav.dungeonRun = {}; ns.db.nav.dungeonOnly = nil end
    ns.db.nav.dungeonIn = {}
    D.dirty = true
end

local function dirty() D.dirty = true end
ns:On("PLAYER_XP_UPDATE", onXP)
ns:On("PLAYER_ENTERING_WORLD", function()
    onXP()
    C_Timer.After(5, function() buildIndex(); finishRun(); onZone() end)
end)
ns:On("ZONE_CHANGED_NEW_AREA", function() finishRun(); onZone() end)
ns:On("QUEST_LOG_UPDATE", dirty)
ns:On("QUEST_TURNED_IN", dirty)
ns:On("PLAYER_LEVEL_UP", dirty)
