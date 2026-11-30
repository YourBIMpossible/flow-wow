local _, ns = ...
-- Hard and elite quests held off the solo route (C-12; the rule of legacy
-- Flow's QuestData.lua HARD_ABOVE / ELITE_SOLO_ABOVE and Goals.lua's hold,
-- no text of it). Solo, with the setting on (default):
--   hard:  a quest HARD_ABOVE or more levels above you is held until you
--          are within HARD_ABOVE - 1 levels of it;
--   elite: an elite (group) quest is held until you are ELITE_SOLO_ABOVE
--          levels above it.
-- C-12 for the quests in the log (lead section 967 item 2), as Flow's
-- Goals.lua :247-270: with mobMax (the highest level of every mob the
-- quest needs, known for each), a hard quest is not held when mobMax is
-- within HARD_ABOVE - 1 of you, and an elite one is held until you are
-- ELITE_SOLO_ABOVE above mobMax (above the quest's level when mobMax is not
-- known). The route holds the log's objective steps by it (TripRoute
-- T.Held), as the pick-ups were held before.
-- Grouped, or with the setting off, nothing is held. A level or tag not
-- known holds nothing on its own.
--
-- The elite tag: Questie's QuestieDB.IsGroupQuest(id) (its quest tag is
-- ELITE), read by Nav/RoutePickups.lua.
--
-- Pure:
--   H.Held{ level, elite, myLevel, grouped, on, mobMax } -> held (true|false), why
--   H.Facts(db, id) -> { level, elite, mobMax } (each absent when not
--     known) or nil without a QuestieDB: from Questie's questLevel,
--     IsGroupQuest and the objectives' creatures and item droppers
--     (QueryNPCSingle minLevel / maxLevel), at most H.MOBS_MAX mobs read
-- With the add-on running:
--   H.On() -> the setting (true unless turned off)
--   H.HeldNow{ level, elite, myLevel, mobMax } -> H.Held with the
--     player's group state (client.grouped) and the setting filled in
--   H.ForQuest(id) -> why or nil: a quest of the log held now, its facts
--     read from the player's Questie and kept for the session once its
--     level is known. Kept as read: a quest whose mobs' levels were not all
--     known then stays on the quest-level rule for the session.
-- Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local H = {}
N.QuestHold = H

H.NAME = "questHold"
H.SETTING = "nav.holdHard"
H.HARD_ABOVE = 3
H.ELITE_SOLO_ABOVE = 3
H.WHY_HARD = "hard: level %d, held until you are %d"
H.WHY_ELITE = "elite: held until you are %d"
H.MOBS_MAX = 12

local function int(v)
    if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then return nil end
    return v
end

function H.Held(a)
    if type(a) ~= "table" or a.on == false or a.grouped == true then return false end
    local level, my = int(a.level), int(a.myLevel)
    if not level or level <= 0 or not my then return false end
    local mobMax = int(a.mobMax)
    if mobMax and mobMax <= 0 then mobMax = nil end
    -- As Flow (Goals.lua:265-270): each rule gives a level, and the quest is
    -- held until the higher one; the line says that one.
    local hardAt, eliteAt = nil, nil
    if level - my >= H.HARD_ABOVE then
        -- Flow: not held when every mob it needs is known and near you.
        if not (mobMax and mobMax - my < H.HARD_ABOVE) then hardAt = level - H.HARD_ABOVE + 1 end
    end
    if a.elite == true then
        local base = level
        if mobMax then base = mobMax end
        if my < base + H.ELITE_SOLO_ABOVE then eliteAt = base + H.ELITE_SOLO_ABOVE end
    end
    if eliteAt and (not hardAt or eliteAt >= hardAt) then return true, H.WHY_ELITE:format(eliteAt) end
    if hardAt then return true, H.WHY_HARD:format(level, hardAt) end
    return false
end

local function query(db, name, id, field)
    if type(db[name]) ~= "function" then return nil end
    local ok, v = pcall(db[name], id, field)
    if ok then return v end
    return nil
end

local function levelOfNpc(db, id)
    local hi = query(db, "QueryNPCSingle", id, "maxLevel")
    if type(hi) == "number" and hi > 0 then return hi end
    local lo = query(db, "QueryNPCSingle", id, "minLevel")
    if type(lo) == "number" and lo > 0 then return lo end
    return nil
end

function H.Facts(db, id)
    if type(db) ~= "table" then return nil end
    local out = {}
    local level = query(db, "QueryQuestSingle", id, "questLevel")
    if type(level) == "number" and level > 0 then out.level = level end
    if type(db.IsGroupQuest) == "function" then
        local ok, v = pcall(db.IsGroupQuest, id)
        if ok and type(v) == "boolean" then out.elite = v end
    end
    -- The mobs: the objectives' creatures (obj[1]) and the droppers of
    -- their items (obj[3]). One mob with no level known: no mobMax.
    local obj = query(db, "QueryQuestSingle", id, "objectives")
    if type(obj) ~= "table" then return out end
    local mobs, seen = {}, {}
    local function add(npc)
        if type(npc) == "number" and not seen[npc] and #mobs < H.MOBS_MAX then
            seen[npc] = true
            mobs[#mobs + 1] = npc
        end
    end
    if type(obj[1]) == "table" then
        for _, e in ipairs(obj[1]) do
            if type(e) == "table" then add(e[1]) end
        end
    end
    if type(obj[3]) == "table" then
        for _, e in ipairs(obj[3]) do
            if type(e) == "table" and type(e[1]) == "number" then
                local drops = query(db, "QueryItemSingle", e[1], "npcDrops")
                if type(drops) == "table" then
                    for _, npc in ipairs(drops) do add(npc) end
                end
            end
        end
    end
    if #mobs == 0 then return out end
    local most = 0
    for _, npc in ipairs(mobs) do
        local l = levelOfNpc(db, npc)
        if not l then return out end
        if l > most then most = l end
    end
    out.mobMax = most
    return out
end

local current
local facts = {}   -- [quest id] = H.Facts, kept for the session

function H.On()
    local s = current and current.settings
    if type(s) ~= "table" or type(s.get) ~= "function" then return true end
    local ok, v = pcall(s.get, s, H.SETTING)
    return not (ok and v == false)
end

function H.Grouped()
    local c = current and current.client
    if type(c) ~= "table" or type(c.grouped) ~= "function" then return nil end
    local ok, v = pcall(c.grouped)
    if ok and type(v) == "boolean" then return v end
    return nil
end

function H.HeldNow(a)
    if type(a) ~= "table" then return false end
    return H.Held({ level = a.level, elite = a.elite, myLevel = a.myLevel, mobMax = a.mobMax,
                    grouped = H.Grouped(), on = H.On() })
end

function H.ForQuest(id)
    local c = nil
    if current then c = current.client end
    if type(c) ~= "table" or id == nil then return nil end
    local f = facts[id]
    if f == nil then
        local db = nil
        if type(c.questieModule) == "function" then
            local ok, v = pcall(c.questieModule, "QuestieDB")
            if ok and type(v) == "table" then db = v end
        end
        if not db then return nil end
        f = H.Facts(db, id)
        if type(f) ~= "table" then return nil end
        -- Kept only once Questie knew the quest's level (not while it loads).
        if f.level then facts[id] = f end
    end
    local my = nil
    if type(c.level) == "function" then
        local ok, v = pcall(c.level)
        if ok then my = v end
    end
    local held, why = H.HeldNow({ level = f.level, elite = f.elite, myLevel = my, mobMax = f.mobMax })
    if held then return why end
    return nil
end

function H.Declare(k)
    k:Setting({ key = H.SETTING, scope = "account", type = "bool", default = true,
        label = "Hold hard and elite quests while solo", group = "travel.route",
        help = "Solo, a quest 3 or more levels above you stays off the route until you are within 2 levels of it"
            .. " (not when every creature it needs is known and within 2 levels of you),"
            .. " and an elite quest until you are 3 levels above its highest creature (the quest, when that is not known). In a group they are routed as usual.",
        synonyms = { "elite", "group", "hard", "solo", "route", "quest", "hold" } })
    k:Module({
        name = H.NAME,
        needs = { "client", "settings" },
        provides = { Held = H.HeldNow, On = H.On, ForQuest = H.ForQuest },
        start = function(c) current = c end,
        stop = function()
            current = nil
            facts = {}
        end,
    })
end

H.Declare(ns)
