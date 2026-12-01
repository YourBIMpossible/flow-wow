local _, ns = ...

-- Parity row A2-12 (lead section 794): a step with no place says which mobs
-- drop what it needs and how often, as Flow's Modules/Nav/Goals.lua
-- (ns.quests.DropRate :440 and MobLines :452), but from the player's own
-- loot record (Items/Drops.lua, char "learned.drops": { [npc id] = { name,
-- looted, items = { [item key] = { count, times } } } }), never a table or
-- another add-on's rate (owner section 611). A share is said only from
-- Drops.MIN_SAMPLES loots of that creature on, as Drops itself says; below
-- it, the counts. A mob's level, when the caller knows it (the player's own
-- Questie), is put after its name.
--   rows  = DL.Rows(book, itemName, nameOf)  { { npc, name, times, looted,
--           share } } most often first; nameOf(item key) -> the item's name
--   lines = DL.Lines(rows, levelOf)          at most MAX, then DL.MORE; levelOf(npc) ->
--           min, max (or nil)
-- A2-12 (b) (lead section 1101; Flow Goals.lua b657e6e5:439-446 asks
-- QuestieDB.GetItemDroprate(item, npc) and reads r[1]): the player's own
-- installed Questie's drop rate, said as Questie's (owner section 611), in
-- our own words (section 757), never Flow's bare "<mob>: N%".
--   DL.Rate(db, item, npc) -> percent 0..100 or nil: db.GetItemDroprate(item,
--     npc) with a dot (as the installed Questie defines it) under pcall; a
--     number, r[1] or r.dropRate; anything else, or a raise, is nil
--   DL.RateFrom(db) -> rateOf(item, npc) or nil (no GetItemDroprate)
--   DL.RateFor(client) -> DL.RateFrom(client.questieModule("QuestieDB"))
--   DL.HasRate(client) -> true / false, for the diag's sources line
--   DL.Lines(rows, levelOf, rateOf): a row with your own share (from
--     Drops.MIN_SAMPLES loots) says it as before; below that, with a
--     rateOf: DL.QUESTIE (DL.QUESTIE_UNDER under 1%), or DL.UNKNOWN when
--     Questie has no rate or a rate of 0, each followed by your own counts (DL.COUNTS,
--     lead section 1104); with no rateOf, the counts as before.
--   Each row carries `item`, the item id it matched, for the rate.
-- Pure. Showing the lines on the words-only step (Nav/QuestSource.lua's
-- worded step, shown by UI/Arrow.lua) needs the store and the item read
-- there: a LEAD NEED. Not tested in game.
ns.Nav = ns.Nav or {}
local DL = {}
ns.Nav.DropLines = DL

DL.MAX = 6           -- as Flow's MOB_LINES
DL.LINE = "%s: %d of your %d loots"
DL.SHARE = " (%d%%)"
-- Lead section 808: past MAX, how many more mobs drop it (as Flow's
-- Goals.lua:467-469), in our own words.
DL.MORE = "%d more mobs also drop it"
-- A2-12 (lead section 989): the level after the name, in our own words.
DL.LEVELS = " (level %d-%d)"
DL.LEVEL = " (level %d)"
-- A2-12 (b): Questie's rate, or none known, after the mob's name.
DL.QUESTIE = ": Questie says about %d%%"
DL.QUESTIE_UNDER = ": Questie says under 1%"
DL.UNKNOWN = ": drop chance not known yet"
-- Lead section 1104: the player's own counts stay after those words.
DL.COUNTS = " (%d of %d looted)"

local function count(v) return type(v) == "number" and v == v and v >= 0 and v ~= math.huge end

local function minSamples()
    local D = ns.Drops
    if type(D) == "table" and count(D.MIN_SAMPLES) then return D.MIN_SAMPLES end
    return 30
end

-- The item id of a drop book key: a number, or the id before a suffix.
local function idOf(key)
    if type(key) == "number" then return key end
    if type(key) == "string" then return tonumber(key:match("^(%d+)")) end
    return nil
end

function DL.Rows(book, itemName, nameOf)
    local out = {}
    if type(book) ~= "table" or type(itemName) ~= "string" or itemName == "" or type(nameOf) ~= "function" then
        return out
    end
    local need = minSamples()
    for npc, e in pairs(book) do
        if type(e) == "table" and type(e.items) == "table" and count(e.looted) and e.looted > 0 then
            local times, item = 0, nil
            for key, it in pairs(e.items) do
                local ok, name = pcall(nameOf, key)
                if ok and name == itemName and type(it) == "table" and count(it.times) then
                    times = times + it.times
                    if item == nil then item = idOf(key) end
                end
            end
            if times > 0 then
                local row = { npc = npc, name = tostring(e.name or ("creature " .. tostring(npc))), times = times,
                              looted = e.looted, item = item }
                if e.looted >= need then row.share = math.floor(times / e.looted * 100 + 0.5) end
                out[#out + 1] = row
            end
        end
    end
    table.sort(out, function(a, b)
        if a.times ~= b.times then return a.times > b.times end
        return a.name < b.name
    end)
    return out
end

local function percent(v) return count(v) and v <= 100 end

-- Questie's answer as a percent, or nil.
local function rateIn(r)
    if type(r) == "table" then
        if r[1] ~= nil then r = r[1] else r = r.dropRate end
    end
    if percent(r) then return r end
    return nil
end

function DL.Rate(db, item, npc)
    if type(db) ~= "table" or type(db.GetItemDroprate) ~= "function" or item == nil or npc == nil then return nil end
    -- Lazy's N1 (lead section 1105): the installed Questie defines it with
    -- a dot (Database/QuestieDB.lua:439, DropTables/dropDB.lua:126, read on
    -- White), so it is asked that way only.
    local ok, r = pcall(db.GetItemDroprate, item, npc)
    if not ok then return nil end
    return rateIn(r)
end

function DL.RateFrom(db)
    if type(db) ~= "table" or type(db.GetItemDroprate) ~= "function" then return nil end
    return function(item, npc) return DL.Rate(db, item, npc) end
end

local function questieDb(client)
    if type(client) ~= "table" or type(client.questieModule) ~= "function" then return nil end
    local ok, db = pcall(client.questieModule, "QuestieDB")
    if ok and type(db) == "table" then return db end
    return nil
end

function DL.RateFor(client)
    return DL.RateFrom(questieDb(client))
end

function DL.HasRate(client)
    local db = questieDb(client)
    return db ~= nil and type(db.GetItemDroprate) == "function"
end

function DL.Lines(rows, levelOf, rateOf)
    local out = {}
    if type(rows) ~= "table" then return out end
    for i = 1, math.min(#rows, DL.MAX) do
        local r = rows[i]
        local name = r.name
        if type(levelOf) == "function" then
            local ok, lo, hi = pcall(levelOf, r.npc)
            -- (A level of 0 is no level: shown only when it is above 0.)
            if ok and count(lo) and lo > 0 then
                if count(hi) and hi ~= lo then name = name .. DL.LEVELS:format(lo, hi)
                else name = name .. DL.LEVEL:format(lo) end
            end
        end
        local line = DL.LINE:format(name, r.times, r.looted)
        if r.share then
            line = line .. DL.SHARE:format(r.share)
        elseif type(rateOf) == "function" then
            local okR, rate = pcall(rateOf, r.item, r.npc)
            -- Lazy's N2 (lead section 1105): a rate of exactly 0 is no rate.
            if not okR or not percent(rate) or rate == 0 then
                line = name .. DL.UNKNOWN .. DL.COUNTS:format(r.times, r.looted)
            elseif rate > 0 and rate < 1 then
                line = name .. DL.QUESTIE_UNDER .. DL.COUNTS:format(r.times, r.looted)
            else
                line = name .. DL.QUESTIE:format(math.floor(rate + 0.5)) .. DL.COUNTS:format(r.times, r.looted)
            end
        end
        out[#out + 1] = line
    end
    if #rows > DL.MAX then out[#out + 1] = DL.MORE:format(#rows - DL.MAX) end
    return out
end
