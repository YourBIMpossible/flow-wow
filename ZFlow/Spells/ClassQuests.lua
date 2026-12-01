local _, ns = ...

-- Class quests (lead section 242, DRUID-2): the quests a class trainer sends
-- you on for a spell (Bear Form, Aquatic Form for a Druid), learned from the
-- quest log of the player, never from a table of ids.
--   before any is seen  one advisor prompt in words only:
--                       "Bear Form: ask your class trainer at level 10"
--                       (the level is the pack spell level)
--   when it is learned  a class-quest spell is learned (onSpellLearned)
--                       within M.WINDOW seconds of exactly one quest leaving
--                       the log, in either order: that quest is kept for the
--                       account under learned.classQuests.<CLASS>[id] =
--                       { title, spell }. None, or more than one gone at
--                       once, keeps nothing: unknown stays unknown.
--   after               a later character of that class on the account is
--                       told the quest by the title kept, or that it is in
--                       the log.
-- The class-quest spells are the pack spells whose note is "class quest".
-- Look-only: nothing is accepted, handed in or trained.
-- Needs game test: the order of the hand-in, QUEST_LOG_UPDATE and the spell
-- learned event, and how far apart they come; both orders are taken here.
--
-- Pure parts:
--   M.Spells(pack)              { { name, level }, ... } lowest level first
--   M.Gone(before, now)         the rows of before whose id is not in now
--   M.Text(spell, kept, inLog[, open, zoneOf])  the prompt words for one
--                               spell; with no quest kept for it, the first
--                               open class quest (C-07), else as before;
--                               beside the words, that open quest's id
--                               (nil when none is named; lead section 1048)
--   M.Open(rows, level, inLog)  C-07 (lead section 1034; Flow ClassQuests.lua
--                               CQ.Open :38-50): the class quests of
--                               ClassQuestList's L.Quests rows not done and
--                               not in the log, at your level or below,
--                               newest for your level first
--   M.StateLine(spell, kept, read, inLog, level)  FLOW-PARITY A2-04 (b)
--                               (lead section 1125; Flow ClassQuests.lua
--                               b657e6e5): one line saying where the
--                               spell's quest stands, in our own words. The
--                               quest is the one kept for the spell; read(id)
--                               gives ClassQuestList's L.Row for a quest
--                               (nil with no Questie), whose preGroup (every
--                               one first) and preSingle (one of them first)
--                               lead back along Questie's chain. The first
--                               step not done says: pick up (from its giver),
--                               in your log, or needs level N; all done says
--                               done. No quest kept: not known yet.
--   M.StateLines(spells, kept, read, inLog, level)  one line per spell
--   M.NpcId(guid)               the npc number in a creature GUID, or nil
--   M.NotOffered(step, offered) A2-04 caller (lead section 1156; Flow
--                               b657e6e5 Modules/Quests/QuestData.lua:417-441
--                               Q.OfferedNow, :482-505 checkOffers): true when
--                               client.offeredQuests' read lists quests and
--                               the step's quest (step.id, step.name) is not
--                               among them by number or by title; false when
--                               it is; nil when nothing can be said (no read,
--                               count 0: Flow concludes nothing there either,
--                               :470; a list with only hand-ins is said
--                               nothing about here, unlike Flow's :425).
-- At the giver's window (GOSSIP_SHOW, QUEST_GREETING, and QUEST_DETAIL when
-- no list of that npc came in the DIRECT seconds before, as Flow's
-- Q.IsDirect :460-466), the prompt for the open class quest gets the
-- NOT_OFFERED words when that npc (client.serviceNpc's GUID, else its
-- name) is the quest's Questie giver and the quest is not offered. Kept
-- until a later window offers it, a hand-in or a new level. A read only:
-- nothing is picked, accepted or closed. Event names and the GUID shape are
-- first guesses, not tested in game.
--
-- Saved data: account "learned.classQuests" = { [CLASS] = { [questId] =
-- { title, spell } } }.
-- Setting (char, on by default): spells.classQuests "Class quest reminders".

local M = {}
ns.ClassQuests = M

M.NAME = "classQuests"
M.PATH = "learned.classQuests"
M.SETTING = "spells.classQuests"
M.PROMPT = "aps.classQuest"
M.PRIORITY = 2
M.NOTE = "class quest"
-- Seconds a quest gone from the log and a spell learned may be apart and
-- still be matched.
M.WINDOW = 5

M.ASK_LEVEL = "%s: ask your class trainer at level %d"
M.ASK_QUEST = "%s: ask your class trainer for %s"
M.IN_LOG = "%s: %s is in your quest log"
-- C-07: the open class quest from your own Questie, its giver and zone
-- when known. Our own words, said as a possibility: Questie does not say
-- which quest teaches the spell (Plexy CHANGES-1, lead section 1038). A
-- quest the client does not say is handed in gets its own lead-in, the
-- MAYBE lines (Plexy's nit, lead section 1047).
M.OPEN_FROM_IN = "%s may come from a class quest; one you have not done: %s from %s (%s)"
M.OPEN_FROM = "%s may come from a class quest; one you have not done: %s from %s"
M.OPEN = "%s may come from a class quest; one you have not done: %s"
M.MAYBE_FROM_IN = "%s may come from a class quest; one that may still be open for you: %s from %s (%s)"
M.MAYBE_FROM = "%s may come from a class quest; one that may still be open for you: %s from %s"
M.MAYBE = "%s may come from a class quest; one that may still be open for you: %s"
-- A2-04 (b), our own words.
M.PICK_UP_FROM = '%s: pick up "%s" from %s'
M.PICK_UP = '%s: pick up "%s"'
M.STATE_IN_LOG = '%s: "%s" is in your log'
M.STATE_DONE = "%s: done"
M.NEEDS_LEVEL = '%s: "%s" needs level %d'
M.NOT_KNOWN = "%s: its quest is not known yet"
M.UNSURE = " (not known whether you handed it in)"
-- A2-04 caller, our own words: a hedge, the read is a first guess.
M.NOT_OFFERED = '; this quest giver does not seem to offer "%s" right now'
-- Seconds after an npc's list in which their quest window is one picked
-- from it (Flow QuestData.lua:372 DIRECT_AFTER_LIST).
M.DIRECT = 30
M.WINDOWS = { GOSSIP_SHOW = "gossip", QUEST_GREETING = "greeting", QUEST_DETAIL = "detail" }
-- The most quests a chain is followed back through.
M.MAX_CHAIN = 20

function M.Spells(pack)
    local out = {}
    local spells = type(pack) == "table" and type(pack.spells) == "table" and pack.spells or {}
    for name, s in pairs(spells) do
        if type(name) == "string" and type(s) == "table" and s.note == M.NOTE and type(s.level) == "number" then
            out[#out + 1] = { name = name, level = s.level }
        end
    end
    table.sort(out, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.name < b.name
    end)
    return out
end

function M.Gone(before, now)
    local out = {}
    if type(before) ~= "table" or type(now) ~= "table" then return out end
    local still = {}
    for _, r in ipairs(now) do
        if type(r) == "table" and r.id ~= nil then still[r.id] = true end
    end
    for _, r in ipairs(before) do
        if type(r) == "table" and r.id ~= nil and not still[r.id] then out[#out + 1] = r end
    end
    return out
end

function M.Open(rows, level, inLog)
    local out = {}
    if type(rows) ~= "table" or type(level) ~= "number" then return out end
    if type(inLog) ~= "table" then inLog = {} end
    for _, q in ipairs(rows) do
        if type(q) == "table" and (q.state == "not done" or q.state == "not known") and not inLog[q.id]
            and (q.minLevel or 0) <= level then
            out[#out + 1] = q
        end
    end
    table.sort(out, function(a, b)
        local la, lb = a.minLevel or a.level or 0, b.minLevel or b.level or 0
        if la ~= lb then return la > lb end
        return tostring(a.name) < tostring(b.name)
    end)
    return out
end

local function nonEmpty(v)
    return type(v) == "string" and v ~= ""
end

-- kept: { [questId] = { title, spell } }; inLog: { [questId] = true };
-- open: M.Open's rows; zoneOf(map) -> the zone's name, or nil.
function M.Text(spell, kept, inLog, open, zoneOf)
    if type(spell) ~= "table" or type(spell.name) ~= "string" then return nil end
    local found
    if type(kept) ~= "table" then kept = {} end
    for id, q in pairs(kept) do
        if type(q) == "table" and q.spell == spell.name and type(q.title) == "string" then
            if type(inLog) == "table" and inLog[id] then return M.IN_LOG:format(spell.name, q.title) end
            if not found then found = q.title end
        end
    end
    if found then return M.ASK_QUEST:format(spell.name, found) end
    local q = nil
    if type(open) == "table" then q = open[1] end
    if type(q) == "table" and nonEmpty(q.name) then
        local name = q.name
        local fromIn, from, plain = M.OPEN_FROM_IN, M.OPEN_FROM, M.OPEN
        if q.state == "not known" then fromIn, from, plain = M.MAYBE_FROM_IN, M.MAYBE_FROM, M.MAYBE end
        local giver, zone = nil, nil
        if nonEmpty(q.giver) then giver = q.giver end
        if giver and type(q.place) == "table" and type(zoneOf) == "function" then
            local okZ, z = pcall(zoneOf, q.place.map)
            if okZ and nonEmpty(z) then zone = z end
        end
        -- Lead section 1048: the open quest's number goes beside the words,
        -- for the advisor row's quest ("advice route <n>").
        local id = nil
        if type(q.id) == "number" and q.id > 0 and math.floor(q.id) == q.id then id = q.id end
        if giver and zone then return fromIn:format(spell.name, name, giver, zone), id end
        if giver then return from:format(spell.name, name, giver), id end
        return plain:format(spell.name, name), id
    end
    return M.ASK_LEVEL:format(spell.name, spell.level)
end

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function readRow(read, id)
    if type(read) ~= "function" then return nil end
    local ok, row = pcall(read, id)
    if ok and type(row) == "table" then return row end
    return nil
end

local function idList(v)
    local out = {}
    if type(v) ~= "table" then return out end
    for _, id in ipairs(v) do
        if type(id) == "number" then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

-- A2-04 (b) r2 (lead section 1134, Twin's CH1 and N1; Flow b657e6e5
-- Modules/Quests/QuestData.lua:635-664 Q.ChainStep): the step before a
-- quest that is still to do, or nil when none is. Every one of a preGroup
-- comes first; of a preSingle, none done, one is needed: the first for
-- your race or class (row.mine, L.Row), else the lowest id.
local function before(read, row)
    for _, p in ipairs(idList(row.preGroup)) do
        local r = readRow(read, p)
        if r == nil or r.state ~= "done" then return p end
    end
    local single = idList(row.preSingle)
    if #single == 0 then return nil end
    for _, p in ipairs(single) do
        local r = readRow(read, p)
        if r ~= nil and r.state == "done" then return nil end
    end
    for _, p in ipairs(single) do
        local r = readRow(read, p)
        if r ~= nil and r.mine == true then return p end
    end
    return single[1]
end

-- The line for one quest to pick up (or to wait for).
local function pickUp(spell, name, row, level)
    local state, min, giver = nil, nil, nil
    if row ~= nil then
        state, min = row.state, row.minLevel
        if nonEmpty(row.giver) then giver = row.giver end
    end
    if finite(level) and finite(min) and min > level then return M.NEEDS_LEVEL:format(spell, name, min) end
    local unsure = ""
    if state ~= "not done" then unsure = M.UNSURE end
    if giver then return M.PICK_UP_FROM:format(spell, name, giver) .. unsure end
    return M.PICK_UP:format(spell, name) .. unsure
end

function M.StateLine(spell, kept, read, inLog, level)
    if type(spell) ~= "table" or type(spell.name) ~= "string" then return nil end
    if type(inLog) ~= "table" then inLog = {} end
    local keptId, title = nil, nil
    if type(kept) == "table" then
        for id, q in pairs(kept) do
            if type(id) == "number" and type(q) == "table" and q.spell == spell.name and nonEmpty(q.title)
                and (keptId == nil or id < keptId) then
                keptId, title = id, q.title
            end
        end
    end
    if keptId == nil then return M.NOT_KNOWN:format(spell.name) end
    -- The teaching quest first: done, then in your log.
    local row = readRow(read, keptId)
    local state = nil
    if row ~= nil then state = row.state end
    if state == "done" then return M.STATE_DONE:format(spell.name) end
    if inLog[keptId] or state == "in log" then return M.STATE_IN_LOG:format(spell.name, title) end
    -- Then back along the chain to the step to do now.
    local name, seen = title, { [keptId] = true }
    for _ = 1, M.MAX_CHAIN do
        if row == nil then break end
        local prev = before(read, row)
        if prev == nil or seen[prev] then break end
        seen[prev] = true
        local prevRow = readRow(read, prev)
        row = prevRow
        name = "Quest " .. prev
        if prevRow ~= nil and nonEmpty(prevRow.name) then name = prevRow.name end
        if inLog[prev] or (row ~= nil and row.state == "in log") then
            return M.STATE_IN_LOG:format(spell.name, name)
        end
    end
    return pickUp(spell.name, name, row, level)
end

function M.StateLines(spells, kept, read, inLog, level)
    local out = {}
    if type(spells) ~= "table" then return out end
    for _, s in ipairs(spells) do
        local line = M.StateLine(s, kept, read, inLog, level)
        if line then out[#out + 1] = line end
    end
    return out
end

function M.NpcId(guid)
    if type(guid) ~= "string" then return nil end
    local id = guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if id == nil then return nil end
    return tonumber(id)
end

function M.NotOffered(step, offered)
    if type(step) ~= "table" or type(offered) ~= "table" then return nil end
    if type(offered.count) ~= "number" or offered.count <= 0 then return nil end
    local ids, titles = offered.ids, offered.titles
    if type(ids) == "table" and step.id ~= nil and ids[step.id] then return false end
    if type(titles) == "table" and nonEmpty(step.name) and titles[step.name] then return false end
    return true
end

local function ask(client, read, ...)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    local ok, v = pcall(client[read], ...)
    if not ok then return nil end
    return v
end

local LOG_EVENTS = { "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }

function M.Declare(k)
    local api = {}
    local stopLearned

    k:Module({
        name = M.NAME,
        needs = { "client", "store", "bus", "settings", "advisor" },
        settings = { {
            key = M.SETTING, scope = "char", type = "bool", default = true,
            label = "Class quest reminders",
            help = "Says when your class trainer has a quest for a new form, and keeps which quest it was "
                .. "for your other characters of that class. It reads your quest log only.",
            group = "combat.spells",
            synonyms = { "quest", "form", "trainer" },
        } },
        start = function(ctx)
            local client = ctx.client
            local advisor = ctx.use("advisor")
            local class = ask(client, "class")
            local spells = M.Spells(type(ns.Packs) == "table" and ns.Packs[class] or nil)
            if #spells == 0 then return end
            -- The last log read that answered; the quests that left it most
            -- recently, and a class-quest spell learned with no quest yet,
            -- each with the time it was seen.
            local last, gone, pending = nil, nil, nil
            local shown
            -- A2-04 caller: the open quest the prompt names, and the quests
            -- a giver's window did not offer ({ [id] = name }).
            local step, notOffered, listAt = nil, {}, {}

            local function now() return tonumber(ask(client, "now")) or 0 end

            -- C-07: your class's quests from your own Questie
            -- (ClassQuestList L.Quests), read once and again after a
            -- hand-in or a new level; none kept while Questie is not there.
            local questRows = nil
            local function classRows()
                if questRows ~= nil then return questRows end
                local L = ns.ClassQuestList
                local db = ask(client, "questieModule", "QuestieDB")
                if type(L) ~= "table" or type(L.Quests) ~= "function" or type(db) ~= "table" then return {} end
                local zones = ask(client, "questieModule", "ZoneDB")
                local ok, rows = pcall(L.Quests, db, zones, L.ClassId(class),
                    function(id) return ask(client, "questDone", id) end, nil)
                if ok and type(rows) == "table" then questRows = rows else questRows = {} end
                return questRows
            end
            local function zoneOf(map)
                local name = ask(client, "mapName", map)
                if nonEmpty(name) then return name end
                return nil
            end
            local function fresh(x) return x ~= nil and now() - x.at <= M.WINDOW end

            local function keep(row, spell)
                local all = ctx.store:table("account", M.PATH)
                if type(all) ~= "table" then return end
                if type(all[class]) ~= "table" then all[class] = {} end
                all[class][row.id] = { title = row.title, spell = spell }
            end

            local function known(name)
                local id = ask(client, "spellId", name)
                if id == nil then return false end
                local s = ask(client, "spell", id)
                return type(s) == "table" and s.known == true
            end

            -- One prompt: the lowest-level class-quest spell due and not known.
            local function refresh()
                local text, quest
                step = nil
                local level = ask(client, "level")
                if ctx.settings:get(M.SETTING) ~= false and type(level) == "number" then
                    local inLog = {}
                    for _, r in ipairs(last or {}) do inLog[r.id] = true end
                    local saved = ctx.store:get("account", M.PATH)
                    local mine = type(saved) == "table" and type(saved[class]) == "table" and saved[class] or {}
                    for _, s in ipairs(spells) do
                        if not text and level >= s.level and not known(s.name) then
                            local open = M.Open(classRows(), level, inLog)
                            text, quest = M.Text(s, mine, inLog, open, zoneOf)
                            step = nil
                            if quest ~= nil and type(open[1]) == "table" and open[1].id == quest then
                                step = open[1]
                            end
                        end
                    end
                end
                if text and quest ~= nil and notOffered[quest] then
                    text = text .. M.NOT_OFFERED:format(tostring(notOffered[quest]))
                end
                if type(advisor) ~= "table" or text == shown then return end
                if text then advisor.Add(M.PROMPT, text, M.PRIORITY, nil, quest) else advisor.Remove(M.PROMPT) end
                shown = text
            end

            -- A quest gone and a spell learned meet: kept only when exactly
            -- one quest went.
            local function match(rows, spell)
                if #rows == 1 then keep(rows[1], spell) end
                gone, pending = nil, nil
            end

            local function readLog()
                local rows = ns.Nav.QuestLogRows(client)
                if type(rows) ~= "table" then return end
                local left = M.Gone(last, rows)
                last = rows
                if #left == 0 then return end
                if fresh(pending) then
                    match(left, pending.spell)
                else
                    gone, pending = { rows = left, at = now() }, nil
                end
            end

            local function learned(spell)
                local name = type(spell) == "table" and spell.name or nil
                for _, s in ipairs(spells) do
                    if s.name == name then
                        readLog()
                        if fresh(gone) then
                            match(gone.rows, name)
                        else
                            gone, pending = nil, { spell = name, at = now() }
                        end
                    end
                end
                refresh()
            end

            for _, ev in ipairs(LOG_EVENTS) do
                ctx.bus:on(M.NAME, ev, function()
                    -- C-07: a hand-in or a quest dropped changes what is open.
                    if ev == "QUEST_TURNED_IN" or ev == "QUEST_REMOVED" then questRows = nil end
                    if ev == "QUEST_TURNED_IN" then notOffered = {} end
                    readLog()
                    refresh()
                end)
            end
            ctx.bus:on(M.NAME, "PLAYER_LEVEL_UP", function()
                questRows = nil
                notOffered = {}
                refresh()
            end)
            local function window(ev)
                local npc = ask(client, "serviceNpc")
                if type(npc) ~= "table" then return end
                local key = npc.guid or npc.name
                if key == nil then return end
                local at = now()
                if ev ~= "QUEST_DETAIL" then
                    listAt[key] = at
                elseif listAt[key] ~= nil and at - listAt[key] < M.DIRECT then
                    return
                end
                if type(step) ~= "table" or step.id == nil then return end
                local npcId = M.NpcId(npc.guid)
                local isGiver = false
                if npcId ~= nil and step.giverId ~= nil then
                    isGiver = npcId == step.giverId
                elseif npcId == nil and nonEmpty(npc.name) then
                    isGiver = npc.name == step.giver
                end
                if not isGiver then return end
                local verdict = M.NotOffered(step, ask(client, "offeredQuests", M.WINDOWS[ev]))
                if verdict == true then
                    notOffered[step.id] = step.name
                elseif verdict == false then
                    notOffered[step.id] = nil
                end
                refresh()
            end
            for ev in pairs(M.WINDOWS) do
                ctx.bus:on(M.NAME, ev, function() window(ev) end)
            end
            stopLearned = ask(client, "onSpellLearned", learned)
            readLog()
            refresh()
        end,
        stop = function()
            if type(stopLearned) == "function" then stopLearned() end
            stopLearned = nil
        end,
    })
    return api
end

ns.classQuests = M.Declare(ns)
