-- Tests for ZFlow/UI/PlateQuests.lua (G51, lead sections 226 and 227): a
-- small quest mark over an enemy nameplate whose creature counts toward an
-- unfinished objective of a quest in your log. Which creatures count comes
-- from the installed Questie's objective data at runtime, and from your
-- own learned drops for an item objective; never from a name. Look only.
-- Over the fake client; every name, id and number is made up. Not tested
-- in game.
local _, ns = ...

local PQ = ns.PlateQuests
local tests = {}

-- Twin CH1 (lead section 1052): the named fields of x as a list, or nil
-- when x is no table; in place of "x and { x.a, x.b }".
local function fields(x, ...)
    if type(x) ~= "table" then return nil end
    local out = {}
    for i = 1, select("#", ...) do out[i] = x[select(i, ...)] end
    return out
end

local VERMIN, GNOLL, STRANGER, LEARNED = 2001, 2002, 2003, 2004
local PAW, FANG = 3001, 3002

-- Questie's QuestieDB as its loader would hand it out: GetQuest, GetItem.
local function questie(opts)
    opts = opts or {}
    local quests = {
        [101] = { ObjectiveData = { { Type = "monster", Id = VERMIN }, { Type = "item", Id = PAW } } },
        [102] = { ObjectiveData = { { Type = "item", Id = FANG } } },
    }
    local items = { [PAW] = { npcDrops = { GNOLL } }, [FANG] = { npcDrops = {} } }
    return {
        GetQuest = function(id)
            if opts.raise then error("questie failed (test)") end
            return quests[id]
        end,
        GetItem = function(id) return items[id] end,
    }
end

local function log(opts)
    opts = opts or {}
    return {
        { id = 101, title = "Camp", complete = false, failed = false, objectives = {
            { text = "Kobold Vermin slain: " .. (opts.kills or "3/8"), done = opts.killsDone == true },
            { text = "Gnoll Paw: 0/5", done = false },
        } },
        { id = 102, title = "Fangs", complete = false, failed = false, objectives = {
            { text = "Fang: 1/4", done = false },
        } },
    }
end

-- ---------------------------------------------------------------- pure

tests["plate quests: the names, words and numbers agreed"] = function(t)
    t.ok(type(PQ) == "table", "the module table is there")
    if type(PQ) ~= "table" then return end
    t.eq({ PQ.NAME, PQ.WORD, PQ.OFF, PQ.WAIT, PQ.MARK, PQ.DROPS },
        { "plateQuests", "questmarks", "plateQuests.off", 0.5, "!", "learned.drops" })
    t.eq(PQ.COLOR, { 1, 0.82, 0 })
end

tests["plate quests progress: the count of an objective's text, or nil"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    t.eq(PQ.Progress("Kobold Vermin slain: 3/8"), "3/8")
    t.eq(PQ.Progress("3 / 8 Kobold Vermin slain"), "3/8")
    t.eq(PQ.Progress("Speak with the guard"), nil)
    t.eq(PQ.Progress(nil), nil)
end

tests["plate quests index: Questie's kill and drop creatures, unfinished only"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local rows = log()
    local index = PQ.Index(rows, questie(), nil)
    t.eq(index[VERMIN] and index[VERMIN][1].label, "3/8", "the kill objective's creature")
    t.eq(index[VERMIN] and index[VERMIN][1].kind, "kill")
    t.eq(index[GNOLL] and index[GNOLL][1].label, "0/5", "the creature that drops the item")
    t.eq(index[GNOLL] and index[GNOLL][1].kind, "drop")
    t.eq(index[STRANGER], nil, "a creature of no objective")
    rows[1].objectives[1].done = true
    t.eq(PQ.Index(rows, questie(), nil)[VERMIN], nil, "a finished objective counts no more")
    rows = log()
    rows[1].complete = true
    t.eq(PQ.Index(rows, questie(), nil)[GNOLL], nil, "a quest ready to hand in marks nothing")
end

tests["plate quests index: your own learned drops add an item's creature; no Questie, nothing"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local book = { [LEARNED] = { looted = 2, items = { [FANG] = { count = 1, times = 1 } } } }
    local index = PQ.Index(log(), questie(), book)
    t.eq(index[LEARNED] and index[LEARNED][1].label, "1/4", "learned from your own loot")
    t.eq(index[LEARNED] and index[LEARNED][1].from, "learned")
    t.eq(PQ.Index(log(), nil, book), {}, "no Questie: no objective data, no guess by name")
    t.eq(PQ.Index(nil, questie(), book), {}, "no log")
end

tests["plate quests label: each count once, at most two"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    t.eq(PQ.Label({ { label = "3/8" } }), "3/8")
    t.eq(PQ.Label({ { label = "3/8" }, { label = "3/8" }, { label = "0/5" }, { label = "!" } }), "3/8 0/5")
    t.eq(PQ.Label({}), nil)
    t.eq(PQ.Label(nil), nil)
end

-- ---------------------------------------------------------------- module

-- Every read the mark needs is set: the log, Questie, the creature on the
-- plate, the plate on screen and whether it can be attacked.
local function start()
    local c = ns.make.fakeClient()
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    local api = PQ.Declare(k, d)
    c.setQuestLog(log())
    c.setQuestieModule("QuestieDB", questie())
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1, 2)
    return k, c, api
end

local function markOf(c, unit)
    for i = #c.plateQuestMarks, 1, -1 do
        if c.plateQuestMarks[i].unit == unit then return c.plateQuestMarks[i] end
    end
    return nil
end

local function mob(c, unit, id)
    c.setCanAttack(unit, true)
    c.setPlateCreature(unit, id)
    c.addPlate(unit)
end

local function said(c, rest)
    local before = #c.printed
    c.slashes[ns.id.slash](rest)
    local out = {}
    for i = before + 1, #c.printed do out[#out + 1] = c.printed[i] end
    return table.concat(out, "\n")
end

tests["plate quests module: started, its setting on by default, filed under nameplates"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local k = start()
    t.eq((k:ModuleState(PQ.NAME)), "started")
    t.eq(k.problems:count(), 0)
    t.eq(k.settings:get(PQ.OFF), false)
    local row = k.settings:row(PQ.OFF)
    t.eq(fields(row, "scope", "group"), { "account", "combat.plates" })
    local model = ns.Settings.Model.Default():row(PQ.OFF)
    t.eq(fields(model, "type", "default"), { "bool", false }, "a row of the settings model")
end

tests["plate quests module: a quest mob's plate gets its count, yellow; another gets nothing"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local k, c, api = start()
    mob(c, "nameplate1", VERMIN)
    mob(c, "nameplate2", STRANGER)
    local m = markOf(c, "nameplate1")
    t.ok(m ~= nil and m.shown, "a mark on the quest mob")
    t.eq(m and m.says, "3/8")
    t.eq(m and m.rgb, PQ.COLOR)
    local other = markOf(c, "nameplate2")
    t.ok(other == nil or other.shown == false, "no mark on a creature of no objective")
    t.eq(api.status().shown, 1)
    t.eq(k.problems:count(), 0)
end

tests["plate quests module: a plate you cannot attack gets no mark"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local _, c = start()
    c.setCanAttack("nameplate1", false)
    c.setPlateCreature("nameplate1", VERMIN)
    c.addPlate("nameplate1")
    local m = markOf(c, "nameplate1")
    t.ok(m == nil or m.shown == false)
end

tests["plate quests module: the log changes, read again once after a short wait"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local _, c = start()
    mob(c, "nameplate1", VERMIN)
    local m = markOf(c, "nameplate1")
    c.setQuestLog(log({ kills = "4/8" }))
    c.fire("QUEST_LOG_UPDATE")
    c.fire("UNIT_QUEST_LOG_CHANGED", "player")
    t.eq(m.says, "3/8", "not at once")
    c.advance(0.5, 1)
    t.eq(m.says, "4/8", "half a second on")
end

tests["plate quests module: off hides the marks; the word says the state"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local k, c = start()
    mob(c, "nameplate1", VERMIN)
    local text = said(c, PQ.WORD)
    t.ok(text:find(ns.id.title .. ": quest marks on nameplates: on; 1 nameplate(s) in view, 1 marked", 1, true) ~= nil, text)
    text = said(c, PQ.WORD .. " off")
    t.eq(k.settings:get(PQ.OFF), true)
    t.eq(markOf(c, "nameplate1").shown, false)
    t.ok(text:find("quest marks on nameplates: off", 1, true) ~= nil, text)
    said(c, PQ.WORD .. " on")
    c.advance(0.5, 1)
    t.eq(markOf(c, "nameplate1").shown, true, "on again")
end

tests["plate quests: only nameplate units are asked about"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local _, c = start()
    local seen = {}
    for _, name in ipairs({ "canAttack", "plateCreature", "plateQuestMark", "guid", "unitInfo" }) do
        local real = c[name]
        c[name] = function(unit, ...)
            seen[#seen + 1] = tostring(unit)
            return real(unit, ...)
        end
    end
    mob(c, "nameplate1", VERMIN)
    c.fire("QUEST_LOG_UPDATE")
    c.advance(1, 2)
    t.ok(#seen > 0, "something was asked")
    for _, unit in ipairs(seen) do
        t.ok(unit:find("^nameplate%d+$") ~= nil, "asked about " .. unit)
    end
end

tests["plate quests: look only - nothing casts, clicks, targets or writes a CVar"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local _, c, api = start()
    for _, tbl in ipairs({ PQ, api }) do
        -- Only a function can act: a number such as TARGET_ICON (C-18, the
        -- raid icon for the mob you have targeted) is a name, not an act.
        for name, value in pairs(tbl) do
            local n = tostring(name):lower()
            if type(value) == "function" then
                for _, bad in ipairs({ "cast", "click", "target", "press", "secure", "cvar" }) do
                    t.ok(not n:find(bad, 1, true), "an acting name: " .. n)
                end
            end
        end
    end
    mob(c, "nameplate1", VERMIN)
    t.eq(#c.secureButtons, 0, "no secure button made")
end

-- ---------------------------------------------------------------- lead section 274

-- PM-1: Questie with names, its ObjectiveData in another order than the log.
local function namedQuestie(data)
    local npcs = { [VERMIN] = { name = "Kobold Vermin" }, [STRANGER] = { name = "Murloc" } }
    local items = { [PAW] = { name = "Gnoll Paw", npcDrops = { GNOLL } } }
    return {
        GetQuest = function(id) if id == 101 then return { ObjectiveData = data } end return nil end,
        GetNPC = function(id) return npcs[id] end,
        GetItem = function(id) return items[id] end,
    }
end

tests["plate quests index (PM-1): a log objective is matched to Questie's by its name, not its place"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local reordered = { { Type = "item", Id = PAW }, { Type = "monster", Id = VERMIN } }
    local index = PQ.Index({ log()[1] }, namedQuestie(reordered), nil)
    t.eq(index[VERMIN] and index[VERMIN][1].label, "3/8", "the kill count on the kill creature")
    t.eq(index[GNOLL] and index[GNOLL][1].label, "0/5", "the item count on the creature that drops it")
end

tests["plate quests index (PM-1): names that match no objective give no mark, never a guess"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local other = { { Type = "monster", Id = STRANGER }, { Type = "monster", Id = STRANGER } }
    local index = PQ.Index({ log()[1] }, namedQuestie(other), nil)
    t.eq(index[STRANGER], nil, "Questie names a Murloc; the log speaks of Kobold Vermin and Gnoll Paw")
end

tests["plate quests index (PM-2): a '.' call answering no table is no answer; the ':' form is asked"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local db = {
        GetQuest = function(a, b)
            if type(a) == "table" then
                return { ObjectiveData = { { Type = "monster", Id = VERMIN } } }
            end
            return "not a quest"
        end,
    }
    local index = PQ.Index({ log()[1] }, db, nil)
    t.eq(index[VERMIN] and index[VERMIN][1].label, "3/8", "the ':' form's table is taken")
    db.GetQuest = function() return 7 end
    t.eq(PQ.Index({ log()[1] }, db, nil), {}, "neither form a table: nothing")
end

tests["plate quests module (PM-3): switching off by the setting hides the marks on the next look"] = function(t)
    if type(PQ) ~= "table" then return t.ok(false, "no module") end
    local k, c, api = start()
    mob(c, "nameplate1", VERMIN)
    local m = markOf(c, "nameplate1")
    t.eq(m and m.shown, true)
    k.settings:set(PQ.OFF, true)
    c.advance(PQ.LOOK or 0.5, 1)
    t.eq(m and m.shown, false, "hidden with no quest event and no plate change")
    t.eq(api.status().shown, 0)
    k.settings:set(PQ.OFF, false)
    c.advance(1, 2)
    t.eq(m and m.shown, true, "on again: back")
end

-- Parity rows C-17 and C-18, the data half (lead section 715), as Flow's
-- Modules/QuestMarks.lua (:1-20: skull to kill, diamond for a drop, a mark
-- on the unit your step is about): which kind each marked mob is (kill,
-- loot or use), read from the player's own Questie objective data, and
-- whether it is the player's current target. "use": a creature objective
-- of a quest that hands you an item (Questie's sourceItemId) whose log
-- line does not say "slain". The icons are the drawing lane's. Fails
-- before: one "kill" or "drop" kind, no "use", no target.
local USEMOB, TOOL = 2005, 4001
local function useQuestie()
    local db = questie()
    local get = db.GetQuest
    db.GetQuest = function(id)
        if id == 103 then
            return { sourceItemId = TOOL, ObjectiveData = { { Type = "monster", Id = USEMOB } } }
        end
        return get(id)
    end
    return db
end
local function useLog()
    local rows = log()
    rows[#rows + 1] = { id = 103, title = "Testing", complete = false, failed = false, objectives = {
        { text = "Tested Silithid: 1/5", done = false },
    } }
    return rows
end

tests["plate quests kinds: kill, loot and use, from Questie's objective data"] = function(t)
    local index = PQ.Index(useLog(), useQuestie(), nil)
    t.eq(index[VERMIN] and index[VERMIN][1].what, "kill")
    t.eq(index[GNOLL] and index[GNOLL][1].what, "loot")
    t.eq(index[USEMOB] and index[USEMOB][1].what, "use")
    t.eq(type(PQ.Kinds), "function")
    if type(PQ.Kinds) ~= "function" then return end
    t.eq(PQ.Kinds({ { what = "loot" }, { what = "kill" }, { what = "loot" } }), { "kill", "loot" },
        "each once, in a fixed order")
    t.eq(PQ.Kinds(nil), {})
end

tests["plate quests kinds: a slain line of a quest that hands an item stays kill"] = function(t)
    local rows = useLog()
    rows[3].objectives[1].text = "Silithid slain: 1/5"
    local index = PQ.Index(rows, useQuestie(), nil)
    t.eq(index[USEMOB] and index[USEMOB][1].what, "kill")
end

tests["plate quests mark data: the kinds on a plate, and whether it is your target"] = function(t)
    local _, c, api = start()
    t.eq(type(api.markOf), "function")
    if type(api.markOf) ~= "function" then return end
    mob(c, "nameplate1", VERMIN)
    mob(c, "nameplate2", GNOLL)
    c.setPlateIsTarget("nameplate2", true)
    c.advance(1, 2)
    local a, b = api.markOf("nameplate1"), api.markOf("nameplate2")
    t.eq(fields(a, "kinds", "label", "target"), { { "kill" }, "3/8", false })
    t.eq(fields(b, "kinds", "target"), { { "loot" }, true })
    t.eq(api.markOf("nameplate3"), nil, "no plate, no mark")
    t.eq(api.markOf("target"), nil, "only nameplate units")
end

tests["plate quests mark data: a target the client cannot read is unknown, never no"] = function(t)
    local _, c, api = start()
    if type(api.markOf) ~= "function" then return t.ok(false, "no markOf") end
    mob(c, "nameplate1", VERMIN)
    c.plateIsTarget = function() error("refused (test)") end
    c.advance(1, 2)
    local m = api.markOf("nameplate1")
    t.eq(m and m.target, nil)
end

-- Parity row C-19, the data half (lead sections 720/721), as Flow's
-- Modules/QuestMarks.lua (:24-26, a yellow "!" on a mob that drops an item
-- that starts a quest you can take): read from the player's own Questie,
-- each quest whose Starts.Item lists an item, that item's npcDrops, kept
-- only for a quest you can take (Nav/RoutePickups.lua P.Candidate: not in
-- your log, not done, for you, in reach, earlier quests done). Each such
-- NPC gets what = "starts". The icon is the drawing lane's. Fails before:
-- no "starts".
local OLDBONE, BONE = 2006, 4002
local function startsDb(extra)
    local db = questie()
    local get = db.GetQuest
    local starts = {
        [201] = { Id = 201, name = "An Old Bone", level = 10, requiredLevel = 8,
                  Starts = { Item = { BONE } } },
        [202] = { Id = 202, name = "Done Before", level = 10, requiredLevel = 8,
                  Starts = { Item = { BONE } } },
        [203] = { Id = 203, name = "Too High", level = 40, requiredLevel = 38,
                  Starts = { Item = { BONE } } },
    }
    for id, q in pairs(extra or {}) do starts[id] = q end
    db.QuestPointers = { [101] = true, [102] = true, [201] = true, [202] = true, [203] = true }
    db.GetQuest = function(id)
        if starts[id] then return starts[id] end
        return get(id)
    end
    local item = db.GetItem
    db.GetItem = function(id)
        if id == BONE then return { npcDrops = { OLDBONE } } end
        return item(id)
    end
    return db
end
local function startsCtx()
    return { level = 10, log = { [101] = true, [102] = true }, me = {},
             done = function(id) return id == 202 end }
end

tests["plate quests starts: a mob dropping an item that starts a quest you can take"] = function(t)
    t.eq(type(PQ.Starts), "function")
    if type(PQ.Starts) ~= "function" then return end
    local got = PQ.Starts(startsDb(), startsCtx())
    local list = got[OLDBONE]
    t.eq(list and #list, 1, "only the quest you can take: not done, not too high")
    local first = nil
    if type(list) == "table" then first = list[1] end
    t.eq(fields(first, "quest", "what", "label", "from"), { 201, "starts", PQ.MARK, "questie" })
    t.eq(got[VERMIN], nil, "a kill objective is not a start")
end

tests["plate quests starts: a quest in your log, no list or a failing Questie gives nothing"] = function(t)
    if type(PQ.Starts) ~= "function" then return t.ok(false, "no Starts") end
    local ctx = startsCtx()
    ctx.log[201] = true
    t.eq(PQ.Starts(startsDb(), ctx)[OLDBONE], nil, "already in your log")
    local db = startsDb()
    db.QuestPointers = nil
    t.eq(PQ.Starts(db, startsCtx()), {}, "no quest list")
    db = startsDb()
    db.GetQuest = function() error("questie failed (test)") end
    t.eq(PQ.Starts(db, startsCtx()), {}, "a failing Questie")
    t.eq(PQ.Starts(nil, startsCtx()), {})
    t.eq(PQ.Starts(startsDb(), nil), {})
end

tests["plate quests starts: the plate of such a mob is marked, its kind starts"] = function(t)
    local c = ns.make.fakeClient()
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    local api = PQ.Declare(k, d)
    c.setLevel(10)
    c.setQuestLog(log())
    c.setQuestieModule("QuestieDB", startsDb())
    c.setQuestDone(202, true)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1, 2)
    mob(c, "nameplate1", OLDBONE)
    c.advance(1, 2)
    t.eq(markOf(c, "nameplate1") and markOf(c, "nameplate1").says, PQ.MARK)
    local m = type(api.markOf) == "function" and api.markOf("nameplate1") or nil
    t.eq(m and m.kinds, { "starts" })
end

-- C-19 (lead section 723): walking every Questie quest is a large pass, so
-- it is sliced as Nav/DungeonRead.lua's R.Step: at most PQ.SLICE quests a
-- frame, out of a fight only, never in one frame; "starts" is not known
-- (no mark) until the pass is done. Fails before: one pass in one call.
local function manyDb(n)
    local db = startsDb()
    for i = 1, n do db.QuestPointers[1000 + i] = true end
    return db
end

tests["plate quests starts pass: at most PQ.SLICE quests a step, the answer only when done"] = function(t)
    t.eq(PQ.SLICE, 200)
    t.eq(type(PQ.StartsPass), "function")
    t.eq(type(PQ.StartsStep), "function")
    if type(PQ.StartsPass) ~= "function" or type(PQ.StartsStep) ~= "function" then return end
    local db, ctx = manyDb(450), startsCtx()
    local st = PQ.StartsPass(db, ctx)
    t.eq(st.state, "building")
    t.eq(PQ.StartsResult(st), nil, "not known before the pass")
    PQ.StartsStep(st, db, ctx)
    t.eq(st.at, PQ.SLICE, "one slice")
    t.eq(st.state, "building")
    t.eq(PQ.StartsResult(st), nil, "not known halfway")
    local steps = 1
    while st.state == "building" and steps < 10 do
        PQ.StartsStep(st, db, ctx)
        steps = steps + 1
    end
    t.eq(steps, 3, "455 quests: three slices")
    t.eq(st.state, "ready")
    local got = PQ.StartsResult(st)
    t.eq(got and got[OLDBONE] and got[OLDBONE][1].quest, 201)
    t.eq(PQ.Starts(db, ctx)[OLDBONE][1].quest, 201, "the whole pass at once gives the same")
    t.eq(PQ.StartsPass(nil, ctx).state, "none", "no Questie: nothing to walk")
end

tests["plate quests starts pass: it waits out a fight, then marks the mob"] = function(t)
    local c = ns.make.fakeClient()
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    PQ.Declare(k, d)
    c.setLevel(10)
    c.setQuestLog(log())
    c.setQuestieModule("QuestieDB", manyDb(900))
    c.setQuestDone(202, true)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.setCombat(true)
    c.fire("PLAYER_ENTERING_WORLD")
    mob(c, "nameplate1", OLDBONE)
    c.advance(5, 20)
    local m = markOf(c, "nameplate1")
    t.ok(m == nil or m.shown == false, "in a fight the pass does not move: no mark yet")
    c.setCombat(false)
    c.advance(1, 1)
    m = markOf(c, "nameplate1")
    t.ok(m == nil or m.shown == false, "one frame is one slice: not done")
    c.advance(1, 10)
    m = markOf(c, "nameplate1")
    t.eq(m and m.shown, true, "done: the mob is marked")
    t.eq(m and m.says, PQ.MARK)
end

-- C-19 (lead section 727): the pass runs again only when the quest log or
-- your level changed; a loading screen with the same log keeps the answer.
-- Fails before: every read started the pass again and dropped the marks.
tests["plate quests starts pass: the same log again keeps the answer, a changed log walks again"] = function(t)
    local c = ns.make.fakeClient()
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    PQ.Declare(k, d)
    c.setLevel(10)
    c.setQuestLog(log())
    c.setQuestieModule("QuestieDB", manyDb(900))
    c.setQuestDone(202, true)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    mob(c, "nameplate1", OLDBONE)
    c.advance(1, 20)
    t.eq(markOf(c, "nameplate1") and markOf(c, "nameplate1").shown, true, "done")
    c.fire("PLAYER_ENTERING_WORLD")
    c.advance(1, 1)
    t.eq(markOf(c, "nameplate1") and markOf(c, "nameplate1").shown, true, "same log: kept, no new walk")
    local rows = log()
    rows[2].complete = true
    c.setQuestLog(rows)
    c.fire("QUEST_LOG_UPDATE")
    c.advance(1, 2)
    local m = markOf(c, "nameplate1")
    t.ok(m == nil or m.shown == false, "a changed log: walked again, no mark until done")
end

-- C-19, Zen-3 CHANGES-1 (lead section 727): a read builds its index with no
-- starts of the old pass: a quest you just took does not keep its drop
-- marked while the new pass runs. A pass that failed answers nothing ({}),
-- never its part-filled list.
tests["plate quests starts pass: a quest just taken drops its mark at once"] = function(t)
    local c = ns.make.fakeClient()
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    PQ.Declare(k, d)
    c.setLevel(10)
    c.setQuestLog(log())
    c.setQuestieModule("QuestieDB", manyDb(900))
    c.setQuestDone(202, true)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    mob(c, "nameplate1", OLDBONE)
    c.advance(1, 20)
    t.eq(markOf(c, "nameplate1") and markOf(c, "nameplate1").shown, true, "the old pass marked it")
    local rows = log()
    rows[#rows + 1] = { id = 201, title = "An Old Bone", complete = false, failed = false, objectives = {} }
    c.setQuestLog(rows)
    c.fire("QUEST_LOG_UPDATE")
    c.advance(PQ.WAIT + 0.1, 1)
    local m = markOf(c, "nameplate1")
    t.ok(m == nil or m.shown == false, "taken: no mark while the new pass runs")
    c.advance(1, 20)
    m = markOf(c, "nameplate1")
    t.ok(m == nil or m.shown == false, "taken: no mark after it either")
end

tests["plate quests starts pass: a failed pass answers nothing"] = function(t)
    t.eq(PQ.StartsResult({ state = "failed", out = { [1] = { { what = "starts" } } } }), {})
    t.eq(PQ.StartsResult({ state = "none", out = {} }), {})
end

-- C-17/C-18, the pure half (lead sections 1042, 1043): the icon a marked
-- plate shows, as the number of the game's raid target picture (1..8) the
-- plate label's h.icon(n) takes; the client picks the picture. One kind
-- gives its number; several give the first in PQ.ICON_ORDER; a quest
-- starter alone gives none (its "!" text stays); your target gives the
-- marker's number too. Fails before: IconOf gave texture paths.
local function whole(n) return type(n) == "number" and n >= 1 and n <= 8 and math.floor(n) == n end

tests["plate quests C-17: one kind gives its number, 1 to 8"] = function(t)
    if type(PQ.IconOf) ~= "function" then return t.ok(false, "no PQ.IconOf") end
    t.eq(PQ.ICON_OF, { kill = 8, loot = 3, use = 6 })
    t.eq(PQ.IconOf({ kinds = { "kill" }, label = "3/8" }), 8)
    t.eq(PQ.IconOf({ kinds = { "loot" }, label = "1/5" }), 3)
    t.eq(PQ.IconOf({ kinds = { "use" }, label = "0/5" }), 6)
    t.ok(whole(PQ.TARGET_ICON), "the marker is a number 1..8")
    t.eq(PQ.ICON, nil, "no texture path: the client picks the picture")
end

tests["plate quests C-17: several kinds give the first in a fixed order, whatever order they come in"] = function(t)
    if type(PQ.IconOf) ~= "function" then return t.ok(false, "no PQ.IconOf") end
    t.eq(PQ.ICON_ORDER, { "kill", "loot", "use" })
    t.eq(PQ.IconOf({ kinds = { "kill", "loot" }, label = "x" }), 8)
    t.eq(PQ.IconOf({ kinds = { "use", "loot", "kill" }, label = "x" }), 8, "order given does not matter")
    t.eq(PQ.IconOf({ kinds = { "starts", "use" }, label = "x" }), 6, "an objective's number, not the starter's text")
end

tests["plate quests C-17: a quest starter alone gives no number; your target gives the marker"] = function(t)
    if type(PQ.IconOf) ~= "function" then return t.ok(false, "no PQ.IconOf") end
    t.eq({ PQ.IconOf({ kinds = { "starts" }, label = "!", target = true }) }, {}, "the text mark stays")
    local icon, target = PQ.IconOf({ kinds = { "kill" }, label = "3/8", target = true })
    t.eq({ icon, target }, { 8, 1 })
    t.ok(PQ.TARGET_ICON ~= PQ.ICON_OF.kill and PQ.TARGET_ICON ~= PQ.ICON_OF.loot
        and PQ.TARGET_ICON ~= PQ.ICON_OF.use, "the marker is none of the kinds' numbers")
    local _, none = PQ.IconOf({ kinds = { "kill" }, label = "3/8", target = false })
    t.eq(none, nil, "not your target: no marker")
    local _, unread = PQ.IconOf({ kinds = { "kill" }, label = "3/8" })
    t.eq(unread, nil, "not read: no marker")
end

tests["plate quests C-17: no mark or no kinds gives nothing"] = function(t)
    if type(PQ.IconOf) ~= "function" then return t.ok(false, "no PQ.IconOf") end
    t.eq(PQ.IconOf(nil), nil)
    t.eq(PQ.IconOf("kill"), nil)
    t.eq(PQ.IconOf({ kinds = {}, label = "x" }), nil)
    t.eq(PQ.IconOf({ label = "x" }), nil)
    t.eq(PQ.IconOf({ kinds = { "talk" }, label = "x" }), nil, "a kind with no number")
    t.eq({ PQ.IconOf({ kinds = {}, target = true }) }, {}, "no kinds: no marker either")
end

-- C-17/C-18, the draw hook (lead sections 1048, 1049, 1052): the quest
-- mark's own handle (client.plateQuestMark) shows PQ.IconOf's number beside
-- its text through h.icon(n); h.icon(nil) clears it when the plate is
-- handed out again, the mark goes, or the row is off. A handle with no
-- h.icon keeps the text as before. Run against the fake's own h.icon and
-- h.iconNow (Core/ClientFake.lua, the lead's 2fb6c108; Twin CH2).
-- Fails before: no PQ.ICONS row, no icon drawn.

tests["plate quests C-17: icons on quest mobs, one row, on by default, under nameplates"] = function(t)
    if type(PQ.ICONS) ~= "string" then return t.ok(false, "no PQ.ICONS") end
    local k = start()
    t.eq(k.settings:get(PQ.ICONS), true)
    local row = k.settings:row(PQ.ICONS)
    t.eq(fields(row, "scope", "group", "label"), { "account", "combat.plates", "Icons on quest mobs" })
    local model = ns.Settings.Model.Default():row(PQ.ICONS)
    t.eq(fields(model, "type", "default"), { "bool", true }, "a row of the settings model")
end

tests["plate quests C-17 draw: a kill mob's plate shows the skull beside its count; a loot mob the diamond"] = function(t)
    if type(PQ.ICONS) ~= "string" then return t.ok(false, "no PQ.ICONS") end
    local k, c = start()
    mob(c, "nameplate1", VERMIN)
    mob(c, "nameplate2", GNOLL)
    t.eq(fields(markOf(c, "nameplate1"), "iconNow", "shown", "says"), { 8, true, "3/8" },
        "the skull, the text kept beside it")
    t.eq(fields(markOf(c, "nameplate2"), "iconNow"), { 3 }, "the diamond")
    t.eq(k.problems:count(), 0)
end

tests["plate quests C-17 draw: your target's plate shows the marker, and goes back when it is not"] = function(t)
    if type(PQ.ICONS) ~= "string" then return t.ok(false, "no PQ.ICONS") end
    local _, c = start()
    mob(c, "nameplate1", VERMIN)
    c.setPlateIsTarget("nameplate1", true)
    c.fire("PLAYER_TARGET_CHANGED")
    t.eq(fields(markOf(c, "nameplate1"), "iconNow"), { PQ.TARGET_ICON }, "the marker")
    c.setPlateIsTarget("nameplate1", false)
    c.fire("PLAYER_TARGET_CHANGED")
    t.eq(fields(markOf(c, "nameplate1"), "iconNow"), { 8 }, "the skull again")
end

tests["plate quests C-17 draw: the row off clears the icon and keeps the text; on draws it again"] = function(t)
    if type(PQ.ICONS) ~= "string" then return t.ok(false, "no PQ.ICONS") end
    local k, c = start()
    mob(c, "nameplate1", VERMIN)
    k.settings:set(PQ.ICONS, false)
    c.advance(PQ.LOOK + 0.1, 2)
    t.eq(fields(markOf(c, "nameplate1"), "iconNow", "shown", "says"), { nil, true, "3/8" },
        "cleared, the text stays")
    k.settings:set(PQ.ICONS, true)
    c.advance(PQ.LOOK + 0.1, 2)
    t.eq(fields(markOf(c, "nameplate1"), "iconNow"), { 8 }, "back")
end

tests["plate quests C-17 draw: a plate handed out again, or a mark gone, has its icon cleared"] = function(t)
    if type(PQ.ICONS) ~= "string" then return t.ok(false, "no PQ.ICONS") end
    local _, c = start()
    mob(c, "nameplate1", VERMIN)
    local h = markOf(c, "nameplate1")
    t.eq(fields(h, "iconNow"), { 8 })
    c.removePlate("nameplate1")
    t.eq(fields(h, "iconNow", "shown"), { nil, false }, "the plate frame goes back to the game: its icon cleared")
    mob(c, "nameplate2", VERMIN)
    local h2 = markOf(c, "nameplate2")
    t.eq(fields(h2, "iconNow"), { 8 })
    c.setQuestLog(log({ killsDone = true }))
    c.fire("QUEST_LOG_UPDATE")
    c.advance(PQ.WAIT + 0.1, 4)
    t.eq(fields(h2, "iconNow", "shown"), { nil, false }, "the objective is done: the mark and its icon go")
end

-- Twin's nit (lead section 1052): the game hands a plate frame out again
-- with whatever picture it had, shown or hidden. A handle taken for a plate
-- starts with h.icon(nil), so an old picture never comes back with it.
tests["plate quests C-17 draw: a handle taken again starts with its old picture cleared"] = function(t)
    if type(PQ.ICONS) ~= "string" then return t.ok(false, "no PQ.ICONS") end
    local _, c = start()
    local made = c.plateQuestMark
    local first = {}
    c.plateQuestMark = function(unit)
        local h = made(unit)
        if type(h) == "table" then
            -- As a frame used before: an old picture on it.
            h.iconNow = 6
            local icon = h.icon
            function h.icon(n)
                if first[h] == nil then
                    first[h] = false
                    if n ~= nil then first[h] = n end
                end
                return icon(n)
            end
        end
        return h
    end
    mob(c, "nameplate1", VERMIN)
    local h = markOf(c, "nameplate1")
    t.eq(first[h], false, "the first call clears")
    t.eq(fields(h, "iconNow"), { 8 }, "then its own number")
    c.removePlate("nameplate1")
    c.setPlateCreature("nameplate1", STRANGER)
    c.addPlate("nameplate1")
    t.eq(fields(h, "iconNow", "shown"), { nil, false }, "a creature of no objective: nothing old shows")
end

tests["plate quests C-17 draw: with no h.icon the text mark is as before; no mark, no icon"] = function(t)
    if type(PQ.ICONS) ~= "string" then return t.ok(false, "no PQ.ICONS") end
    local k, c = start()
    local made = c.plateQuestMark
    c.plateQuestMark = function(unit)
        local h = made(unit)
        if type(h) == "table" then h.icon = nil end
        return h
    end
    mob(c, "nameplate1", VERMIN)
    t.eq(fields(markOf(c, "nameplate1"), "shown", "says", "iconNow"), { true, "3/8", nil })
    t.eq(k.problems:count(), 0, "no h.icon is no problem")
    local _, c2 = start()
    mob(c2, "nameplate3", STRANGER)
    t.eq(fields(markOf(c2, "nameplate3"), "iconNow"), nil, "a creature of no objective gets no handle, no icon")
end

-- ---------------------------------------------------- C-20 profession mobs
-- Flow b657e6e5 Modules/QuestMarks.lua:54-85 (ProfMobs), :435 (bags): the
-- mobs that drop a material your profession plan is short of. Our own
-- words; the items come from the plan, the mobs from Questie and your drops.

local MEAT, HIDE = 3101, 3102
local BOAR, WOLF = 2101, 2102

local function profDb()
    local items = { [MEAT] = { npcDrops = { BOAR } }, [HIDE] = { npcDrops = {} } }
    return { GetItem = function(id) return items[id] end }
end

tests["plate quests prof (C-20): the short materials of a plan, with what the bags hold"] = function(t)
    local steps = {
        { kind = "find_material", item = MEAT, count = 6, recipe = "Roast" },
        { kind = "craft", recipe = "Roast", item = 9999, count = 4 },
        { kind = "buy_vendor", item = 4000, count = 0 },
    }
    local out = PQ.ProfShort("Cooking", steps, { [MEAT] = 2 })
    t.eq(fields(out[MEAT], "prof", "have", "need"), { "Cooking", 2, 8 }, "short 6 with 2 held: 2 of 8")
    t.eq(out[9999], nil, "what a craft makes is no material")
    t.eq(out[4000], nil, "nothing short, nothing marked")
    t.eq(PQ.ProfShort(nil, steps, {}), {}, "no profession, nothing")
end

tests["plate quests prof (C-20): each short item's mobs, from Questie and your own drops"] = function(t)
    local short = { [MEAT] = { prof = "Cooking", have = 2, need = 8 },
                    [HIDE] = { prof = "Leatherworking", have = 0, need = 3 } }
    local book = { [WOLF] = { items = { [HIDE] = { count = 1, times = 1 } } } }
    local idx = PQ.ProfIndex(short, profDb(), book)
    t.eq(fields(idx[BOAR] and idx[BOAR][1], "kind", "what", "prof", "item", "label", "from"),
        { "prof", "loot", "Cooking", MEAT, "2/8", "questie" })
    t.eq(fields(idx[WOLF] and idx[WOLF][1], "prof", "item", "from"), { "Leatherworking", HIDE, "learned" })
    t.eq(PQ.ProfIndex(short, nil, nil), {}, "no Questie and no drops, nothing")
end

tests["plate quests prof (C-20): the tooltip line names the profession, the item and the count"] = function(t)
    local list = { { kind = "prof", what = "loot", prof = "Cooking", item = MEAT, have = 2, need = 8, label = "2/8" } }
    local lines = PQ.TipLines(list, {}, function(key) if key == MEAT then return "Boar Meat" end end)
    t.eq(lines, { "Cooking needs Boar Meat (2/8)" })
    t.eq(PQ.TipLines(list, {}), { "Cooking needs item 3101 (2/8)" }, "a name not read yet: the id")
end

tests["plate quests prof (C-20): a bag change reads the marks again"] = function(t)
    local has = false
    for _, e in ipairs(PQ.EVENTS) do if e == "BAG_UPDATE_DELAYED" then has = true end end
    t.ok(has, "BAG_UPDATE_DELAYED is listened to")
end

tests["plate quests along (A1-10 feed): the short materials as Along the way rows, by profession then item"] = function(t)
    local short = { [MEAT] = { prof = "Cooking", have = 2, need = 8 },
                    [HIDE] = { prof = "Leatherworking", have = 0, need = 3 } }
    local rows = PQ.Along(short, function(key) if key == MEAT then return "Boar Meat" end end)
    t.eq(#rows, 2)
    t.eq(fields(rows[1], "text", "prof", "item", "have", "need"),
        { "Loot Boar Meat for Cooking as you go (2/8)", "Cooking", MEAT, 2, 8 })
    t.eq(rows[2].text, "Loot item " .. HIDE .. " for Leatherworking as you go (0/3)", "a name not read yet: the id")
    t.eq(PQ.Along(nil), {}, "nothing short, no rows")
    t.eq(PQ.Along({ [MEAT] = { prof = "Cooking", have = 8, need = 8 } }), {}, "none still needed, no row")
end

tests["plate quests along (A1-10 feed): the module gives the rows as Along"] = function(t)
    local k = start()
    local along = k.use(PQ.NAME).Along
    t.eq(type(along), "function", "Along is provided")
    t.eq(type(along()), "table", "a list, empty with no plan")
end

return tests
