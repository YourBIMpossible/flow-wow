local _, ns = ...
-- Class quests end to end (lead section 242, DRUID-2), on the whole add-on
-- loaded on a fake client. A Druid at the level a class-quest form is taught
-- is told to ask the class trainer, in words only. When the form is learned
-- and one quest has just left the quest log, that quest is kept for the
-- account with the spell it gave, so a later Druid on the account is told
-- the quest by its title. No quest id comes from a table: each is one the
-- player held. Offline: the reads are the fake client ones, not the game.
-- Not tested in game.
local tests = {}

local BEAR = 5487
local QUEST, OTHER = 9001, 9002
local TITLE, OTHER_TITLE = "Test class quest", "Test other quest"
local ASK = "Bear Form: ask your class trainer at level 10"

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {})
    c.setSaved(ns.id.charDB, {})
    c.setClass(opts.class or "DRUID")
    c.setLevel(opts.level or 10)
    c.setSpellId("Bear Form", BEAR)
    c.setSpell(BEAR, { known = opts.knowsBear == true })
    if opts.log ~= false then c.setQuestLog(opts.log or {}) end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function prompt(addon)
    local M = ns.ClassQuests or {}
    for _, p in ipairs(addon.advisor.List()) do
        if p.id == M.PROMPT then return p.text end
    end
    return nil
end

local function kept(c)
    local account = c.saved(ns.id.accountDB)
    local learned = type(account.learned) == "table" and account.learned or {}
    local quests = type(learned.classQuests) == "table" and learned.classQuests or {}
    return quests.DRUID
end

local function row(id, title, complete)
    return { id = id, title = title, complete = complete == true, objectives = {} }
end

-- The quest is handed in: it leaves the log and the form is learned, in
-- either order.
local function handIn(c, logAfter, learnFirst)
    local function learn()
        c.setSpell(BEAR, { known = true })
        c.learnSpell({ id = BEAR, name = "Bear Form" })
    end
    if learnFirst then learn() end
    c.setQuestLog(logAfter)
    c.fire("QUEST_TURNED_IN", QUEST)
    c.fire("QUEST_LOG_UPDATE")
    if not learnFirst then learn() end
    c.advance(1, 5)
end

tests["class quests: a druid at level 10 is told to ask the class trainer, in words only"] = function(t)
    local _, addon = start()
    t.eq(prompt(addon), ASK)
end

tests["class quests: nothing before the level, nothing once the form is known, nothing for another class"] = function(t)
    local _, a1 = start({ level = 9 })
    t.eq(prompt(a1), nil, "level 9")
    local _, a2 = start({ knowsBear = true })
    t.eq(prompt(a2), nil, "the form known")
    local _, a3 = start({ class = "MAGE" })
    t.eq(prompt(a3), nil, "a mage")
end

tests["class quests: the quest that left the log when the form was learned is kept for the account"] = function(t)
    local c, addon = start({ log = { row(QUEST, TITLE, true), row(OTHER, OTHER_TITLE) } })
    t.eq(prompt(addon), ASK)
    handIn(c, { row(OTHER, OTHER_TITLE) })
    t.eq(kept(c), { [QUEST] = { title = TITLE, spell = "Bear Form" } })
    t.eq(prompt(addon), nil, "the form is learned")
end

-- Section 236: data arriving late. The spell is learned before the log
-- update says the quest has gone; the quest is still matched.
tests["class quests: the form learned before the log update still finds its quest"] = function(t)
    local c = start({ log = { row(QUEST, TITLE, true), row(OTHER, OTHER_TITLE) } })
    handIn(c, { row(OTHER, OTHER_TITLE) }, true)
    t.eq(kept(c), { [QUEST] = { title = TITLE, spell = "Bear Form" } })
end

tests["class quests: two quests gone at once keep nothing; unknown stays unknown"] = function(t)
    local c = start({ log = { row(QUEST, TITLE, true), row(OTHER, OTHER_TITLE, true) } })
    handIn(c, {})
    t.eq(kept(c), nil)
end

tests["class quests: a quest dropped long before the form is learned keeps nothing, in either order"] = function(t)
    local c = start({ log = { row(QUEST, TITLE) } })
    c.setQuestLog({})
    c.fire("QUEST_REMOVED", QUEST)
    c.advance(60, 60)
    c.setSpell(BEAR, { known = true })
    c.learnSpell({ id = BEAR, name = "Bear Form" })
    c.advance(1, 5)
    t.eq(kept(c), nil, "quest gone first")
    local c2 = start({ log = { row(QUEST, TITLE) } })
    c2.setSpell(BEAR, { known = true })
    c2.learnSpell({ id = BEAR, name = "Bear Form" })
    c2.advance(60, 60)
    c2.setQuestLog({})
    c2.fire("QUEST_REMOVED", QUEST)
    c2.advance(1, 5)
    t.eq(kept(c2), nil, "spell learned first")
end

tests["class quests: a quest gone with a spell that no class quest gives keeps nothing"] = function(t)
    local c = start({ log = { row(QUEST, TITLE, true) } })
    c.setQuestLog({})
    c.fire("QUEST_LOG_UPDATE")
    c.learnSpell({ id = 8921, name = "Moonfire" })
    c.advance(1, 5)
    t.eq(kept(c), nil)
end

-- Section 236: a reload in the middle. A later Druid on the same account
-- reads the kept quest back and is told it by its title.
tests["class quests: a reload, then another druid on the account is told the quest by title"] = function(t)
    local c = start({ log = { row(QUEST, TITLE, true) } })
    handIn(c, {})
    local account = c.saved(ns.id.accountDB)
    local _, a2 = start({ account = account })
    t.eq(prompt(a2), "Bear Form: ask your class trainer for " .. TITLE)
    local _, a3 = start({ account = account, log = { row(QUEST, TITLE) } })
    t.eq(prompt(a3), "Bear Form: " .. TITLE .. " is in your quest log")
end

-- Section 236: a read that fails then recovers. The log can not be read at
-- login; the words still show, and once the log answers the quest is found.
tests["class quests: a log that can not be read at first, then recovers"] = function(t)
    local c, addon = start({ log = false })
    t.eq(prompt(addon), ASK, "words with no log")
    c.setQuestLog({ row(QUEST, TITLE, true) })
    c.fire("QUEST_LOG_UPDATE")
    handIn(c, {})
    t.eq(kept(c), { [QUEST] = { title = TITLE, spell = "Bear Form" } })
end

-- C-07 (lead section 1034), through the add-on on a made-up Questie: a
-- druid at level 10 with no quest kept is told the open druid quest of
-- that level, its giver and zone, from the player's own Questie. Without
-- Questie the words are today's (the first test above).
local function questie()
    local quests = {
        [7001] = { name = "Test Bear Quest", requiredClasses = 1024, questLevel = 10, requiredLevel = 10,
                   startedBy = { { 801 } } },
        [7002] = { name = "Warrior Thing", requiredClasses = 1, questLevel = 10, requiredLevel = 10,
                   startedBy = { { 801 } } },
        [7003] = { name = "Later Druid Thing", requiredClasses = 1024, questLevel = 20, requiredLevel = 20,
                   startedBy = { { 801 } } },
    }
    local npcs = { [801] = { name = "Test Giver", spawns = { [40] = { { 50, 50 } } } } }
    local db = { QuestPointers = { [7001] = true, [7002] = true, [7003] = true }, NPCPointers = { [801] = true } }
    function db.QueryQuestSingle(id, field)
        local q = quests[id]
        if not q then return nil end
        return q[field]
    end
    function db.QueryNPCSingle(id, field)
        local n = npcs[id]
        if not n then return nil end
        return n[field]
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) if area == 40 then return 1438 end return nil end
    return db, zones
end

tests["class quests C-07: a druid at level 10 is told the open druid quest, its giver and zone"] = function(t)
    local M = ns.ClassQuests
    if type(M.OPEN_FROM_IN) ~= "string" then return t.ok(false, "no M.OPEN_FROM_IN") end
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("DRUID"); c.setLevel(10)
    c.setSpellId("Bear Form", BEAR); c.setSpell(BEAR, { known = false })
    c.setQuestLog({})
    for _, id in ipairs({ 7001, 7002, 7003 }) do c.setQuestDone(id, false) end
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setMapName(1438, "Test Glade")
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    t.eq(prompt(addon), M.OPEN_FROM_IN:format("Bear Form", "Test Bear Quest", "Test Giver", "Test Glade"))
    -- Handed in: no longer open, so the words are as before.
    c.setQuestDone(7001, true)
    c.fire("QUEST_TURNED_IN", 7001); c.fire("QUEST_LOG_UPDATE")
    c.advance(1, 5)
    t.eq(prompt(addon), ASK, "none open now")
end

-- "advice route"'s first producer (lead section 1048): the class quest
-- prompt names the open quest on its advisor row, so "advice route <n>"
-- can add it. Fails before: the row had no quest.
tests["class quests C-07: the prompt's row names the open quest, so advice route can add it"] = function(t)
    local M = ns.ClassQuests
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("DRUID"); c.setLevel(10)
    c.setSpellId("Bear Form", BEAR); c.setSpell(BEAR, { known = false })
    c.setQuestLog({})
    for _, id in ipairs({ 7001, 7002, 7003 }) do c.setQuestDone(id, false) end
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setMapName(1438, "Test Glade")
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    local row, at = nil, nil
    for i, p in ipairs(addon.advisor.List()) do
        if p.id == M.PROMPT then row, at = p, i end
    end
    t.eq(row and row.quest, 7001, "the open quest")
    if not at then return end
    local before = #c.printed
    c.slashes[ns.id.slash]("advice route " .. at)
    local out = {}
    for i = before + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    local all = table.concat(out, " | ")
    t.ok(all:find("Custom route:", 1, true) ~= nil, "added to your custom route: " .. all)
end

tests["class quests C-07: Text gives the open quest's number beside its words, only when it names one"] = function(t)
    local M = ns.ClassQuests
    local spell = { name = "Bear Form", level = 10 }
    local _, quest = M.Text(spell, {}, {}, { { id = 7001, name = "Test Bear Quest", state = "not done" } }, nil)
    t.eq(quest, 7001)
    local _, maybe = M.Text(spell, {}, {}, { { id = 7001, name = "Test Bear Quest", state = "not known" } }, nil)
    t.eq(maybe, 7001, "may still be open: still that quest")
    local _, none = M.Text(spell, {}, {}, {}, nil)
    t.eq(none, nil, "ask your trainer: no quest")
    local _, kept = M.Text(spell, { [9] = { title = "Q", spell = "Bear Form" } }, {}, {}, nil)
    t.eq(kept, nil, "a kept title with no open quest: none")
end

-- A2-04 caller (lead section 1156): at the giver's open window, the class
-- quest step says when its quest is not among those offered (Flow
-- b657e6e5 Modules/Quests/QuestData.lua:417-441 Q.OfferedNow, :482-505
-- checkOffers; our own words). Count 0: nothing said, as Flow.
local GIVER_GUID = "Creature-0-0-0-0-801-0000000001"
local function offerStart()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("DRUID"); c.setLevel(10)
    c.setSpellId("Bear Form", BEAR); c.setSpell(BEAR, { known = false })
    c.setQuestLog({})
    for _, id in ipairs({ 7001, 7002, 7003 }) do c.setQuestDone(id, false) end
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setMapName(1438, "Test Glade")
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end
local function openAt(c, guid, event, window, row)
    c.setServiceNpc(guid, "Test Giver")
    c.setOfferedQuests(window, row)
    c.fire(event)
    c.advance(1, 5)
end

tests["class quests A2-04: the giver's list without the step's quest: the step says so"] = function(t)
    local M = ns.ClassQuests
    if type(M.NOT_OFFERED) ~= "string" then return t.ok(false, "no M.NOT_OFFERED") end
    local c, addon = offerStart()
    local base = M.OPEN_FROM_IN:format("Bear Form", "Test Bear Quest", "Test Giver", "Test Glade")
    openAt(c, GIVER_GUID, "GOSSIP_SHOW", "gossip", { ids = { [7002] = true }, titles = { ["Warrior Thing"] = true } })
    t.eq(prompt(addon), base .. M.NOT_OFFERED:format("Test Bear Quest"))
    -- On offer at a later visit: the line goes.
    openAt(c, GIVER_GUID, "QUEST_GREETING", "greeting", { titles = { ["Test Bear Quest"] = true } })
    t.eq(prompt(addon), base, "on offer by title")
end

tests["class quests A2-04: on offer, none on offer, or another npc: nothing said"] = function(t)
    local M = ns.ClassQuests
    local base = M.OPEN_FROM_IN:format("Bear Form", "Test Bear Quest", "Test Giver", "Test Glade")
    local c, addon = offerStart()
    openAt(c, GIVER_GUID, "GOSSIP_SHOW", "gossip", { ids = { [7001] = true } })
    t.eq(prompt(addon), base, "on offer by id")
    openAt(c, GIVER_GUID, "GOSSIP_SHOW", "gossip", { ids = {}, titles = {}, count = 0, active = 1 })
    t.eq(prompt(addon), base, "count 0: nothing")
    openAt(c, "Creature-0-0-0-0-999-0000000001", "GOSSIP_SHOW", "gossip", { ids = { [7002] = true } })
    t.eq(prompt(addon), base, "not the giver")
    -- A quest window just after the giver's list is the one picked from it.
    local c2, addon2 = offerStart()
    openAt(c2, GIVER_GUID, "GOSSIP_SHOW", "gossip", { ids = { [7001] = true, [7002] = true } })
    openAt(c2, GIVER_GUID, "QUEST_DETAIL", "detail", { ids = { [7002] = true } })
    t.eq(prompt(addon2), base, "detail picked from the list")
    -- A quest window with no list before it: that quest only.
    local c3, addon3 = offerStart()
    openAt(c3, GIVER_GUID, "QUEST_DETAIL", "detail", { ids = { [7002] = true } })
    t.eq(prompt(addon3), base .. M.NOT_OFFERED:format("Test Bear Quest"), "detail straight away")
end

return tests
