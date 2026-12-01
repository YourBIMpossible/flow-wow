local _, ns = ...
-- The quest route's pick-ups (lead section 375 item 7, TN-1; the rule of
-- legacy Flow's Goals.lua newQuests, no data of it): quests the player can
-- take now whose giver Questie places on the player's map. Read from
-- Questie at runtime (client.questieModule); nothing copied, nothing
-- accepted. Nav/TripRoute.lua adds them as optional stops (TN-2): kept
-- only when on the way.
--
-- How they are found: once per plan (never per tick), Questie's quest list
-- (QuestieDB.QuestPointers) is walked; a quest whose required level or
-- quest level is out of reach is passed over on the quick query
-- (QueryQuestSingle) before its quest table is read. The rest are read as
-- Nav/DungeonRead.lua reads them, their first giver's spawns placed by
-- ZoneDB. Of the candidates on this map the P.MAX nearest are kept.
--
-- Class quests (row A2-04, the rule of legacy Flow's Goals.lua
-- addClassQuests): a quest whose requiredClasses (Questie
-- Database/QuestieDB.lua:1533, a class bitmask, bit n - 1 for class n) names
-- only the player's class is a pick-up even outside the level window, once
-- its required level is reached; it is always kept and marked classQuest.
-- A2-04 (lead section 967 item 4), as Flow's Goals.lua :603-628: a class
-- quest whose giver is in another zone is not dropped: Read puts it in
-- opts.elsewhere (with the giver's map) for the route to list off the way.
-- Its label names the spell its chain leads to when that is known from
-- real data: the account's learned class quests (opts.classSpells, from
-- Spells/ClassQuests.lua: { [quest id] = { title, spell } }, the quest that
-- taught a spell as the game showed it), reached through Questie's
-- nextQuestInChain. Not reached: no spell is named.
--
-- Pure:
--   P.IsClassQuest(q, me) -> true when q is for me.classId alone
--   P.Candidate(q, ctx) -> true | false, why[, waits]
--     waits is true when the quest is held by an "after X" need
--     (Nav/StepNeeds.lua) and nothing else refused it first (A2-17)
--     q in the shape S.State takes; ctx = { level, log = { [id] = true },
--     done(id) -> true | false | nil (not known), me (S.Eligible),
--     grouped (true | false | nil), holdOn (false: the hold is off),
--     lowOn (true: low-level quests are kept, Nav/LowQuests.lua, A2-05),
--     battlegrounds (true: battleground quests are offered) };
--     q.zoneOrSort: Questie's zone or sort; a battleground quest
--     (Nav/BattlegroundQuests.lua, A2-06) is passed over unless
--     ctx.battlegrounds is true.
--   P.LeadsTo(id, nextOf, learned[, max]) -> the spell name, or nil: id
--     and the quests after it (nextOf(id), at most P.CHAIN_MAX) until one
--     is in learned with a spell
--   P.ClassLabel(name, who, spell) -> the class quest's label
--   P.GiverMap(zones, spawns, areaMap) -> the map of the giver's lowest
--     area that has one, or nil
--   P.Nearest(list, here, max) -> every classQuest item on here.map first,
--     then the max nearest of the rest
--   P.NextSteps(route, pickups, here, max) -> the pick-ups whose quest is
--     not a stop of route (row A2-03, lead section 667; the rule of legacy
--     Flow's Goals.lua "pickups" nav goal: a quest to accept is a goal the
--     arrow may offer), on here.map, nearest first, at most max (P.MAX);
--     each { kind = "next", quest, label, why = P.OFF_ROUTE, place }.
--     route: the shape TripRoute's View/Current give ({ stops = { { quest } } })
--     or nil; pickups: what P.Read gives.
-- Client reads: P.Read(client, here, log) -> list or nil, why[, waiting]
--   waiting (A2-17, lead section 967): the pick-ups on this map held by an
--   "after X" need, nearest first, at most P.MAX; each is a pick-up item
--   with held = the need's words. They are not offered as stops.
-- Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local S = ns.DungeonStates
local P = {}
N.RoutePickups = P

P.MAX = 8        -- pick-ups offered at most
-- A2-05 (lead section 969): Flow's N.LOW_QUEST_BELOW (Modules/Nav/Nav.lua:1334): a quest
-- more than 4 levels under you is low-level (Goals.lua:901 low()).
P.BELOW = 4      -- quests up to 4 levels below the player count
P.LABEL = "Pick up: %s (%s)"
P.CLASS_LABEL = "Pick up your class quest: %s (%s)"
P.CLASS_SPELL_LABEL = "Pick up your class quest: %s (%s), it leads to %s"
P.CHAIN_MAX = 10
P.GIVER = "quest giver"
P.SKIPPED = "skipped: more than " .. N.DETOUR .. " yd off the way"
P.WHY_NO_QUESTIE = "No quests to pick up added: Questie is not loaded."
P.WHY_NO_LIST = "No quests to pick up added: Questie gave no quest list."
P.WHY_BATTLEGROUND = "a battleground quest (the setting is off)"
P.OFF_ROUTE = "a quest to pick up off the planned route"
P.WHY_NO_LEVEL = "No quests to pick up added: your level is not known yet."

local function list(v) return type(v) == "table" and v or {} end

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- low (FLOW-PARITY A1-25, the "everything" route) or the low-quests setting
-- (ctx.lowOn, A2-05): quests far below your level count too.
local function inReach(level, reqLevel, qLevel, low)
    if tonumber(reqLevel) and tonumber(reqLevel) > level then return false, "from level " .. reqLevel end
    local l = tonumber(qLevel)
    if l and l > level + S.LEVEL_ABOVE then return false, "above you" end
    if low ~= true and l and l > 0 and l < level - P.BELOW then return false, "far below you" end
    return true
end

function P.IsClassQuest(q, me)
    if type(q) ~= "table" or type(me) ~= "table" or type(me.classId) ~= "number" then return false end
    return tonumber(q.requiredClasses) == 2 ^ (me.classId - 1)
end

function P.Candidate(q, ctx)
    if type(q) ~= "table" or type(ctx) ~= "table" then return false, "not known" end
    local log = list(ctx.log)
    local done = type(ctx.done) == "function" and ctx.done or function() return nil end
    if log[q.Id] then return false, "in your log" end
    if done(q.Id) == true then return false, "done" end
    if S.Eligible(q, ctx.me) == false then return false, "not for you" end
    for _, ex in ipairs(list(q.exclusiveTo)) do
        if log[ex] or done(ex) == true then return false, "ruled out by a quest you did" end
    end
    local level = tonumber(ctx.level) or 0
    local ok, why = inReach(level, q.requiredLevel, q.level, ctx.low == true or ctx.lowOn == true)
    if not ok then
        local req = tonumber(q.requiredLevel)
        if not P.IsClassQuest(q, ctx.me) or (req and req > level) then return false, why end
    end
    local hold = N.QuestHold
    if hold then
        local held, holdWhy = hold.Held({ level = tonumber(q.level), elite = q.elite,
            myLevel = tonumber(ctx.level), grouped = ctx.grouped, on = ctx.holdOn })
        if held then return false, holdWhy end
    end
    local bg = N.BattlegroundQuests
    if bg and bg.Is(q) and ctx.battlegrounds ~= true then return false, P.WHY_BATTLEGROUND end
    -- A2-17 (lead sections 667, 680): an earlier quest or a spell that still
    -- holds the quest is named, in Nav/StepNeeds.lua's words ("after Old
    -- Letters", "after you learn Bear Form"). A need the game cannot answer
    -- (SN.Why's SN.UNKNOWN) adds nothing and holds nothing: the checks below
    -- then decide, as before, and nothing reads that nil as "not locked".
    local needs = N.StepNeeds
    if needs and type(needs.Why) == "function" then
        local okWhy, need = pcall(needs.Why, q, ctx)
        if okWhy and type(need) == "table" and type(need.text) == "string" then return false, need.text, true end
    end
    for _, id in ipairs(list(q.preQuestGroup)) do
        if done(id) == false then return false, "an earlier quest first" end
    end
    local single = list(q.preQuestSingle)
    if #single > 0 then
        local any = false
        for _, id in ipairs(single) do
            if done(id) ~= false then any = true end
        end
        if not any then return false, "an earlier quest first" end
    end
    return true
end

function P.LeadsTo(id, nextOf, learned, max)
    if type(learned) ~= "table" or type(nextOf) ~= "function" then return nil end
    local seen = {}
    local cur = id
    for _ = 1, (tonumber(max) or P.CHAIN_MAX) + 1 do
        if cur == nil or seen[cur] then return nil end
        seen[cur] = true
        local e = learned[cur]
        if type(e) == "table" and type(e.spell) == "string" and e.spell ~= "" then return e.spell end
        local ok, n = pcall(nextOf, cur)
        if not ok or type(n) ~= "number" or n <= 0 then return nil end
        cur = n
    end
    return nil
end

function P.ClassLabel(name, who, spell)
    if type(spell) == "string" and spell ~= "" then return P.CLASS_SPELL_LABEL:format(name, who, spell) end
    return P.CLASS_LABEL:format(name, who)
end

-- A2-05: low-level, as Flow's low(): the quest level known and under
-- yours by more than P.BELOW.
function P.IsLow(qLevel, level)
    local l, me = tonumber(qLevel), tonumber(level)
    if not l or not me or l <= 0 then return false end
    return l < me - P.BELOW
end

function P.Nearest(items, here, max)
    here = type(here) == "table" and here or {}
    local w, h = 1, 1
    if type(here.size) == "table" and finite(here.size.w) and finite(here.size.h) then
        w, h = here.size.w, here.size.h
    end
    local canMeasure = finite(here.x) and finite(here.y)
    local out, cls = {}, {}
    for _, it in ipairs(list(items)) do
        local p = type(it) == "table" and it.place
        if type(p) == "table" and p.map == here.map and finite(p.x) and finite(p.y) then
            local dx = canMeasure and (p.x - here.x) * w or 0
            local dy = canMeasure and (p.y - here.y) * h or 0
            local into = out
            if it.classQuest == true then into = cls end
            into[#into + 1] = { item = it, d = dx * dx + dy * dy }
        end
    end
    local function nearer(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return (tonumber(a.item.quest) or 0) < (tonumber(b.item.quest) or 0)
    end
    table.sort(out, nearer)
    table.sort(cls, nearer)
    local kept = {}
    for _, c in ipairs(cls) do kept[#kept + 1] = c.item end
    for i = 1, math.min(#out, tonumber(max) or P.MAX) do kept[#kept + 1] = out[i].item end
    return kept
end

function P.NextSteps(route, pickups, here, max)
    if type(here) ~= "table" then return {} end
    local onRoute = {}
    local stops = {}
    if type(route) == "table" then stops = list(route.stops) end
    for _, s in ipairs(stops) do
        if type(s) == "table" and s.quest ~= nil then onRoute[s.quest] = true end
    end
    local w, h = 1, 1
    if type(here.size) == "table" and finite(here.size.w) and finite(here.size.h) then
        w, h = here.size.w, here.size.h
    end
    local canMeasure = finite(here.x) and finite(here.y)
    local found = {}
    for _, it in ipairs(list(pickups)) do
        local p
        if type(it) == "table" then p = it.place end
        if type(p) == "table" and p.map == here.map and finite(p.x) and finite(p.y)
            and it.quest ~= nil and not onRoute[it.quest] and type(it.label) == "string" then
            local d = 0
            if canMeasure then d = ((p.x - here.x) * w) ^ 2 + ((p.y - here.y) * h) ^ 2 end
            found[#found + 1] = { d = d, step = { kind = "next", quest = it.quest, label = it.label,
                why = P.OFF_ROUTE, place = { map = p.map, x = p.x, y = p.y } } }
        end
    end
    table.sort(found, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return (tonumber(a.step.quest) or 0) < (tonumber(b.step.quest) or 0)
    end)
    local out = {}
    for i = 1, math.min(#found, tonumber(max) or P.MAX) do out[i] = found[i].step end
    return out
end

-- --------------------------------------------------------------- reads

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

local function questie(client, name)
    local m = ask(client, "questieModule", name)
    return type(m) == "table" and m or nil
end

local function quick(db, id, name)
    if type(db.QueryQuestSingle) ~= "function" then return nil end
    local ok, v = pcall(db.QueryQuestSingle, id, name)
    if ok then return v end
    return nil
end

-- Questie's group tag (QuestieDB.IsGroupQuest: its quest tag is ELITE):
-- true | false, or nil when not known.
local function eliteTag(db, id)
    if type(db.IsGroupQuest) ~= "function" then return nil end
    local ok, v = pcall(db.IsGroupQuest, id)
    if ok and type(v) == "boolean" then return v end
    return nil
end

local function holdOn()
    local hold = N.QuestHold
    if hold and type(hold.On) == "function" then return hold.On() end
    return true
end

local function lowOn()
    local low = N.LowQuests
    if low and type(low.On) == "function" then return low.On() == true end
    return false
end

local function battlegroundsOn()
    local bg = N.BattlegroundQuests
    if bg and type(bg.On) == "function" then return bg.On() end
    return false
end

-- Row A1-25b: the Everything route (opts.battleground, T.ModeFlags) offers
-- battleground quests whatever their row says, as legacy Flow's "complete"
-- route did (b657e6e5:Modules/Nav/Nav.lua:1354); any other route follows
-- the row (A2-06).
function P.BattlegroundsOn(opts)
    if type(opts) == "table" and opts.battleground == true then return true end
    return battlegroundsOn() == true
end

local function mapOf(zones, area)
    if type(zones.GetUiMapIdByAreaId) ~= "function" then return nil end
    local ok, m = pcall(zones.GetUiMapIdByAreaId, area)
    if ok and type(m) == "number" then return m end
    ok, m = pcall(zones.GetUiMapIdByAreaId, zones, area)
    if ok and type(m) == "number" then return m end
    return nil
end

-- The giver's point on map, nearest the player (the first when the player's
-- place is not known), in shares 0..1; or nil.
local function giverPoint(zones, spawns, here, areaMap)
    local best, bestD
    for area, pts in pairs(list(spawns)) do
        local m = areaMap[area]
        if m == nil then
            m = mapOf(zones, area) or false
            areaMap[area] = m
        end
        if m == here.map then
            for _, pt in ipairs(list(pts)) do
                if type(pt) == "table" and finite(pt[1]) and finite(pt[2])
                    and pt[1] >= 0 and pt[1] <= 100 and pt[2] >= 0 and pt[2] <= 100 then
                    local x, y = pt[1] / 100, pt[2] / 100
                    local d = (finite(here.x) and finite(here.y)) and ((x - here.x) ^ 2 + (y - here.y) ^ 2) or 0
                    if best == nil or d < bestD then best, bestD = { map = m, x = x, y = y }, d end
                end
            end
        end
    end
    return best
end

function P.GiverMap(zones, spawns, areaMap)
    if type(zones) ~= "table" or type(spawns) ~= "table" then return nil end
    local areas = {}
    for area in pairs(spawns) do
        if type(area) == "number" then areas[#areas + 1] = area end
    end
    table.sort(areas)
    for _, area in ipairs(areas) do
        local m = nil
        if type(areaMap) == "table" then m = areaMap[area] end
        if m == nil then
            m = mapOf(zones, area) or false
            if type(areaMap) == "table" then areaMap[area] = m end
        end
        if m then return m end
    end
    return nil
end

-- A1-24 r2 (A2-04 (a), lead section 1136): the giver's first spawn on the
-- first of its areas that has a map, { map, x, y } in shares, or nil; for a
-- class quest whose giver is on another map, so the route can place it.
function P.GiverPlace(zones, spawns, areaMap)
    if type(zones) ~= "table" or type(spawns) ~= "table" then return nil end
    if type(areaMap) ~= "table" then areaMap = {} end
    local areas = {}
    for area in pairs(spawns) do
        if type(area) == "number" then areas[#areas + 1] = area end
    end
    table.sort(areas)
    for _, area in ipairs(areas) do
        local m = areaMap[area]
        if m == nil then
            m = mapOf(zones, area) or false
            areaMap[area] = m
        end
        if m then
            for _, pt in ipairs(list(spawns[area])) do
                if type(pt) == "table" and finite(pt[1]) and finite(pt[2])
                    and pt[1] >= 0 and pt[1] <= 100 and pt[2] >= 0 and pt[2] <= 100 then
                    return { map = m, x = pt[1] / 100, y = pt[2] / 100 }
                end
            end
        end
    end
    return nil
end

-- log: { [id] = true } of the quests in the player's log.
function P.Read(client, here, log, opts)
    local low = type(opts) == "table" and opts.low == true
    local db, zones = questie(client, "QuestieDB"), questie(client, "ZoneDB")
    if not db or not zones or type(db.GetQuest) ~= "function" then return nil, P.WHY_NO_QUESTIE end
    if type(db.QuestPointers) ~= "table" then return nil, P.WHY_NO_LIST end
    local level = tonumber(ask(client, "level"))
    if not level then return nil, P.WHY_NO_LEVEL end
    local class = ask(client, "class")
    local ctx = {
        level = level, log = type(log) == "table" and log or {},
        me = { raceId = ask(client, "raceId"), classId = class and S.CLASS_ID[class] or nil,
               faction = ask(client, "faction") },
        done = function(id) return ask(client, "questDone", id) end,
        -- A2-17: names for the reason a pick-up is held (Questie's quest
        -- name, the game's spell name), and whether a spell is known: the
        -- client's own spell read (c.spell(id).known: C_SpellBook.IsSpellKnown,
        -- else IsPlayerSpell; nil when it cannot say, which holds nothing).
        questName = function(id) return quick(db, id, "name") end,
        spellName = function(id) return ask(client, "spellName", id) end,
        spellKnown = function(id) local s = ask(client, "spell", id) if type(s) == "table" then return s.known end return nil end,
        low = low,
        grouped = ask(client, "grouped"), holdOn = holdOn(), lowOn = lowOn(),
        battlegrounds = P.BattlegroundsOn(opts),
    }
    local found, areaMap, npcs = {}, {}, {}
    local waiting = {}
    for id in pairs(db.QuestPointers) do
        local reach = false
        if type(id) == "number" and not ctx.log[id] then
            local req = quick(db, id, "requiredLevel")
            reach = inReach(level, req, quick(db, id, "questLevel"), low or ctx.lowOn == true)
            if not reach and not (tonumber(req) and tonumber(req) > level) then
                reach = P.IsClassQuest({ requiredClasses = quick(db, id, "requiredClasses") }, ctx.me)
            end
        end
        if reach then
            local ok, qt = pcall(db.GetQuest, id)
            local starts = ok and type(qt) == "table" and type(qt.Starts) == "table" and qt.Starts or nil
            local giver = starts and type(starts.NPC) == "table" and starts.NPC[1] or nil
            if giver and type(db.GetNPC) == "function" then
                local npc = npcs[giver]
                if npc == nil then
                    local okN, v = pcall(db.GetNPC, giver)
                    npc = okN and type(v) == "table" and v or false
                    npcs[giver] = npc
                end
                local place = npc and giverPoint(zones, npc.spawns, here, areaMap)
                local away = nil
                if npc and not place and type(opts) == "table" and type(opts.elsewhere) == "table"
                    and P.IsClassQuest({ requiredClasses = qt.requiredClasses }, ctx.me) then
                    away = P.GiverMap(zones, npc.spawns, areaMap)
                end
                if place or away then
                    local q = { Id = id, name = qt.name, level = qt.level, requiredLevel = qt.requiredLevel,
                        preQuestSingle = qt.preQuestSingle, preQuestGroup = qt.preQuestGroup,
                        exclusiveTo = qt.exclusiveTo, requiredRaces = qt.requiredRaces,
                        requiredClasses = qt.requiredClasses, requiredMinRep = qt.requiredMinRep,
                        requiredMaxRep = qt.requiredMaxRep, requiredSkill = qt.requiredSkill,
                        requiredSpell = qt.requiredSpell, elite = eliteTag(db, id), zoneOrSort = qt.zoneOrSort,
                        giverFaction = type(npc.friendlyToFaction) == "string" and npc.friendlyToFaction or nil }
                    local isClass = P.IsClassQuest(q, ctx.me)
                    local takes, why, waits = false, nil, nil
                    if type(qt.name) == "string" and (place or isClass) then takes, why, waits = P.Candidate(q, ctx) end
                    if takes ~= true and waits == true and place then
                        -- A2-17: held by an earlier quest or a spell; kept with its reason
                        -- (on this map only: a waiting step needs its place).
                        local who = P.GIVER
                        if type(npc.name) == "string" and npc.name ~= "" then who = npc.name end
                        waiting[#waiting + 1] = { kind = "pickup", quest = id, label = P.LABEL:format(qt.name, who),
                                                  place = place, held = why }
                    end
                    if takes == true then
                        local who = type(npc.name) == "string" and npc.name ~= "" and npc.name or P.GIVER
                        local item = { kind = "pickup", quest = id, label = P.LABEL:format(qt.name, who),
                                       place = place }
                        -- A2-05: a low-level pick-up is its own route kind.
                        if P.IsLow(qt.level, level) then item.low = true end
                        if isClass then
                            item.classQuest = true
                            local learned = nil
                            if type(opts) == "table" then learned = opts.classSpells end
                            local spell = P.LeadsTo(id, function(q2) return quick(db, q2, "nextQuestInChain") end, learned)
                            item.label = P.ClassLabel(qt.name, who, spell)
                        end
                        if place then
                            found[#found + 1] = item
                        else
                            -- A2-04: its giver is in another zone. A1-24 r2:
                            -- where, so the route can place it (awayPlace).
                            item.map = away
                            item.awayPlace = P.GiverPlace(zones, npc.spawns, areaMap)
                            opts.elsewhere[#opts.elsewhere + 1] = item
                        end
                    end
                end
            end
        end
    end
    return P.Nearest(found, here, P.MAX), nil, P.Nearest(waiting, here, P.MAX)
end
