-- Tests for the quest automation of ZFlow/Nav/AutoQuest.lua (parity rows
-- C-01, C-02, C-03, C-04 and the accept half of C-06; owner decision
-- 2026-12-02: auto-accept and auto turn-in are IN, reward-choosing is
-- NOT): talking to a quest giver hands in a finished quest and opens and
-- accepts a new one; a turn-in with a choice of rewards is left to the
-- player. The acts go through client calls the wired client does not
-- have yet (a CLIENT NEED, named in the module's header); the harness
-- sets recording ones of its own on the fake here, and leaves them off
-- for the no-calls test: with none of them the module is inert. Made-up
-- npcs and quests, test only. Not tested in game.
local _, ns = ...

local AQ = ns.Nav and ns.Nav.AutoQuest
local tests = {}

local FINISHED = { id = 101, title = "Wolves, Done", complete = true }
local UNFINISHED = { id = 102, title = "Boars, Open", complete = false }
local NEW = { id = 201, title = "Fresh Errand" }
local GREY = { id = 202, title = "Old News", trivial = true }
local DAILY = { id = 203, title = "Again Today", repeatable = true }

-- opts (each nil leaves the fake without that call, as an unwired client):
--   gossip / greeting: the lists the window read answers
--     ({ active = {...}, available = {...} }); false: no such read.
--   detail: the questDetail() answer; progress: the questProgress()
--     answer; member: the groupMember(name) answer.
--   log: quest log rows; logMax: questLogMax(); choices: questChoices()
--     rows; shift: hold Shift (the modifiers read).
--   refuse: the acts answer false; raise: the acts raise.
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    local held = { picks = {}, accepts = 0, completes = 0, rewards = {}, confirms = 0 }
    if opts.gossip ~= false then
        c.questGossip = function()
            if opts.gossipRaise then error("the gossip read broke") end
            return opts.gossip
        end
    end
    if opts.greeting ~= false then
        c.questGreeting = function() return opts.greeting end
    end
    if opts.detail ~= false then
        c.questDetail = function() return opts.detail end
    end
    if opts.progress ~= false then
        c.questProgress = function() return opts.progress end
    end
    if opts.member ~= false then
        c.groupMember = function(name) held.memberAsked = name; return opts.member end
    end
    local function act(name)
        return function(...)
            local args = { ... }
            if name == "selectOfferedQuest" then
                held.picks[#held.picks + 1] = { window = args[1], which = args[2], id = args[3] }
            elseif name == "acceptQuest" then held.accepts = held.accepts + 1
            elseif name == "completeQuest" then held.completes = held.completes + 1
            elseif name == "takeQuestReward" then held.rewards[#held.rewards + 1] = args[1]
            elseif name == "confirmAcceptQuest" then held.confirms = held.confirms + 1 end
            if opts.raise then error("the act broke") end
            if opts.refuse then return false, "noCall" end
            return true
        end
    end
    if opts.acts ~= false then
        c.selectOfferedQuest = act("selectOfferedQuest")
        c.acceptQuest = act("acceptQuest")
        c.completeQuest = act("completeQuest")
        c.takeQuestReward = act("takeQuestReward")
        c.confirmAcceptQuest = act("confirmAcceptQuest")
    end
    if opts.log then c.setQuestLog(opts.log) end
    if opts.logMax then c.setQuestLogMax(opts.logMax) end
    if opts.choices then c.setQuestChoices(opts.choices) end
    if opts.shift then c.setModifiers(false, true, false) end
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local diag = { commands = {}, help = {} }
    local w = AQ.Declare(k, diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, w, held, diag
end

local function loaded(t)
    if type(AQ) ~= "table" then t.ok(false, "the module is not loaded") return false end
    return true
end

tests["auto quest: the names and defaults are upstream's"] = function(t)
    if not loaded(t) then return end
    t.eq(AQ.NAME, "autoQuest")
    t.eq({ AQ.ACCEPT_SETTING, AQ.TURNIN_SETTING, AQ.SHARE_SETTING },
        { "quests.autoAccept", "quests.autoTurnIn", "quests.share" })
    local k = start({})
    local rows = { [AQ.ACCEPT_SETTING] = "travel", [AQ.TURNIN_SETTING] = "travel", [AQ.SHARE_SETTING] = "party" }
    for key, group in pairs(rows) do
        local row = k.settings:row(key)
        t.ok(row ~= nil, "the setting row is declared: " .. key)
        if row then
            t.eq(row.default, true, key .. " is on by default, as upstream's")
            t.eq(row.type, "bool", key)
            t.eq(row.group, group, key)
        end
        t.eq(k.settings:get(key), true, key .. " reads on until switched off")
    end
end

tests["auto quest: the finished pick is the first finished quest"] = function(t)
    if not loaded(t) then return end
    local i, id = AQ.PickFinished({ UNFINISHED, FINISHED, { id = 103, title = "Also Done", complete = true } })
    t.eq({ i, id }, { 2, 101 })
    t.eq(AQ.PickFinished({ UNFINISHED }), nil, "nothing finished: nothing opened")
    t.eq(AQ.PickFinished({}), nil)
    t.eq(AQ.PickFinished(nil), nil)
end

tests["auto quest: the new pick skips grey and repeatable quests"] = function(t)
    if not loaded(t) then return end
    local i, id = AQ.PickAvailable({ GREY, DAILY, NEW, { id = 204, title = "Later" } })
    t.eq({ i, id }, { 3, 201 })
    t.eq(AQ.PickAvailable({ GREY, DAILY }), nil, "only grey and repeatable: left to you")
    t.eq(AQ.PickAvailable(nil), nil)
end

tests["auto quest: a reward is taken only when there is no choice"] = function(t)
    if not loaded(t) then return end
    t.eq(AQ.Reward(0), 0, "no rewards to choose from: take it")
    t.eq(AQ.Reward(1), 1, "one reward, no choice to make: take it")
    t.eq(AQ.Reward(2), nil, "two rewards: a choice, left to you")
    t.eq(AQ.Reward(5), nil, "several rewards: left to you")
    t.eq(AQ.Reward(nil), 0, "not read as a number: as upstream, none")
end

tests["auto quest: the accept rule (on, not from a player, room in the log)"] = function(t)
    if not loaded(t) then return end
    t.ok(AQ.ShouldAccept(true, false, 12), "on, from an NPC, room: accept")
    t.ok(AQ.ShouldAccept(true, false, nil), "room not known: accept")
    t.ok(not AQ.ShouldAccept(true, false, 0), "log full: no")
    t.ok(not AQ.ShouldAccept(true, true, 12), "another player offers it: no")
    t.ok(not AQ.ShouldAccept(false, false, 12), "off (or Shift held): no")
end

tests["auto quest: at a gossip npc the finished quest is opened first"] = function(t)
    if not loaded(t) then return end
    local k, c, w, held = start({ gossip = { active = { UNFINISHED, FINISHED }, available = { NEW } } })
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, { { window = "gossip", which = "active", id = 101 } },
        "the finished quest is opened, and no new one after it")
    t.eq(w.last().action, "openFinished")
    t.eq(k.problems:count(), 0)
end

tests["auto quest: at a gossip npc a new quest is opened when none is finished"] = function(t)
    if not loaded(t) then return end
    local k, c, w, held = start({ gossip = { active = { UNFINISHED }, available = { GREY, DAILY, NEW } } })
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, { { window = "gossip", which = "available", id = 201 } },
        "the first new quest worth taking, grey and repeatable skipped")
    t.eq(w.last().action, "openNew")
    t.eq(k.problems:count(), 0)
end

tests["auto quest: at a greeting npc the finished quest wins, by its place"] = function(t)
    if not loaded(t) then return end
    local k, c, _, held = start({ greeting = {
        active = { { id = 1, title = "Open", complete = false }, { id = 2, title = "Done", complete = true } },
        available = { { id = 1, title = "Fresh" } } } })
    c.fire("QUEST_GREETING")
    t.eq(held.picks, { { window = "greeting", which = "active", id = 2 } })
    local k2, c2, _, held2 = start({ greeting = { active = {}, available = { { id = 1, title = "Grey", trivial = true },
        { id = 2, title = "Fresh" } } } })
    c2.fire("QUEST_GREETING")
    t.eq(held2.picks, { { window = "greeting", which = "available", id = 2 } }, "a new one when none is finished")
    t.eq(k.problems:count() + k2.problems:count(), 0)
end

tests["auto quest: a quest an npc offers is accepted"] = function(t)
    if not loaded(t) then return end
    local k, c, w, held = start({ detail = { title = "Fresh Errand", fromPlayer = false } })
    c.fire("QUEST_DETAIL")
    t.eq(held.accepts, 1, "accepted without a click")
    t.eq(w.last().action, "accept")
    t.eq(k.problems:count(), 0)
end

tests["auto quest: a quest the game already took is not accepted again"] = function(t)
    if not loaded(t) then return end
    local k, c, _, held = start({ detail = { title = "Already Yours", fromPlayer = false, auto = true } })
    c.fire("QUEST_DETAIL")
    t.eq(held.accepts, 0)
    t.eq(k.problems:count(), 0)
end

tests["auto quest: a full quest log accepts nothing, an unread one does"] = function(t)
    if not loaded(t) then return end
    local log = {}
    for i = 1, 25 do log[i] = { id = 900 + i, title = "Held " .. i } end
    local k, c, w, held = start({ detail = { title = "Fresh", fromPlayer = false }, log = log, logMax = 25 })
    c.fire("QUEST_DETAIL")
    t.eq(held.accepts, 0, "the log is full")
    t.eq(w.last().reason, "full")
    local k2, c2, _, held2 = start({ detail = { title = "Fresh", fromPlayer = false }, log = log })
    c2.fire("QUEST_DETAIL")
    t.eq(held2.accepts, 1, "the log's size not known: as upstream, go ahead")
    t.eq(k.problems:count() + k2.problems:count(), 0)
end

tests["auto quest: another player's offer is left alone, a party share is taken"] = function(t)
    if not loaded(t) then return end
    local k, c, _, held = start({ detail = { title = "Theirs", fromPlayer = true, fromParty = false } })
    c.fire("QUEST_DETAIL")
    t.eq(held.accepts, 0, "a player outside your group: not yours to take")
    local k2, c2, w2, held2 = start({ detail = { title = "Shared", fromPlayer = true, fromParty = true } })
    c2.fire("QUEST_DETAIL")
    t.eq(held2.accepts, 1, "your party shares it: accepted")
    t.eq(w2.last().action, "acceptShared")
    local k3, c3, _, held3 = start({ detail = { title = "Shared", fromPlayer = true, fromParty = true } })
    k3.settings:set(AQ.SHARE_SETTING, false)
    c3.fire("QUEST_DETAIL")
    t.eq(held3.accepts, 0, "the share switch off: left to you")
    t.eq(k.problems:count() + k2.problems:count() + k3.problems:count(), 0)
end

tests["auto quest: the progress page completes, unless the quest takes gold"] = function(t)
    if not loaded(t) then return end
    local k, c, _, held = start({ progress = { completable = true, moneyToGet = 0, title = "Done" } })
    c.fire("QUEST_PROGRESS")
    t.eq(held.completes, 1, "Complete pressed for you")
    local k2, c2, w2, held2 = start({ progress = { completable = true, moneyToGet = 500, title = "Costly" } })
    c2.fire("QUEST_PROGRESS")
    t.eq(held2.completes, 0, "a quest that takes your gold is left to you")
    t.eq(w2.last().reason, "gold")
    local k3, c3, _, held3 = start({ progress = { completable = false, title = "Not Yet" } })
    c3.fire("QUEST_PROGRESS")
    t.eq(held3.completes, 0, "not completable: nothing pressed")
    t.eq(k.problems:count() + k2.problems:count() + k3.problems:count(), 0)
end

tests["auto quest: the reward page takes no-choice rewards and stops at a choice"] = function(t)
    if not loaded(t) then return end
    local k, c, _, held = start({ choices = {} })
    c.fire("QUEST_COMPLETE")
    t.eq(held.rewards, { 0 }, "nothing to choose: taken")
    local k2, c2, _, held2 = start({ choices = { { index = 1, link = "item:1" } } })
    c2.fire("QUEST_COMPLETE")
    t.eq(held2.rewards, { 1 }, "one reward: taken")
    local k3, c3, w3, held3 = start({ choices = { { index = 1, link = "item:1" }, { index = 2, link = "item:2" } } })
    c3.fire("QUEST_COMPLETE")
    t.eq(held3.rewards, {}, "a choice of rewards: nothing taken, the choice is yours")
    t.eq(w3.last().reason, "choices")
    t.eq(k.problems:count() + k2.problems:count() + k3.problems:count(), 0)
end

tests["auto quest: an escort started by your party is joined"] = function(t)
    if not loaded(t) then return end
    local k, c, _, held = start({ member = true })
    c.fire("QUEST_ACCEPT_CONFIRM", "Friendname")
    t.eq(held.confirms, 1, "confirmed for you")
    t.eq(held.memberAsked, "Friendname")
    local k2, c2, _, held2 = start({ member = false })
    c2.fire("QUEST_ACCEPT_CONFIRM", "Stranger")
    t.eq(held2.confirms, 0, "not your party: left to you")
    local k3, c3, _, held3 = start({ member = true })
    k3.settings:set(AQ.SHARE_SETTING, false)
    c3.fire("QUEST_ACCEPT_CONFIRM", "Friendname")
    t.eq(held3.confirms, 0, "the share switch off: left to you")
    t.eq(k.problems:count() + k2.problems:count() + k3.problems:count(), 0)
end

tests["auto quest: the switches turn their own halves off"] = function(t)
    if not loaded(t) then return end
    local k, c, _, held = start({ gossip = { active = { FINISHED }, available = { NEW } },
        progress = { completable = true, moneyToGet = 0 }, choices = {} })
    k.settings:set(AQ.TURNIN_SETTING, false)
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, { { window = "gossip", which = "available", id = 201 } },
        "turn-in off: the finished quest is not opened, a new one still is")
    c.fire("QUEST_PROGRESS")
    c.fire("QUEST_COMPLETE")
    t.eq(held.completes, 0, "turn-in off: Complete not pressed")
    t.eq(held.rewards, {}, "turn-in off: no reward taken")
    local k2, c2, _, held2 = start({ gossip = { active = { FINISHED }, available = { NEW } },
        detail = { title = "Fresh", fromPlayer = false } })
    k2.settings:set(AQ.ACCEPT_SETTING, false)
    c2.fire("GOSSIP_SHOW")
    t.eq(held2.picks, { { window = "gossip", which = "active", id = 101 } },
        "accept off: the finished quest is still opened, no new one is")
    c2.fire("QUEST_DETAIL")
    t.eq(held2.accepts, 0, "accept off: the offered quest is not taken")
    t.eq(k.problems:count() + k2.problems:count(), 0)
end

tests["auto quest: holding Shift does it yourself this time"] = function(t)
    if not loaded(t) then return end
    local k, c, _, held = start({ shift = true,
        gossip = { active = { FINISHED }, available = { NEW } },
        detail = { title = "Fresh", fromPlayer = false },
        progress = { completable = true, moneyToGet = 0 }, choices = {} })
    c.fire("GOSSIP_SHOW")
    c.fire("QUEST_DETAIL")
    c.fire("QUEST_PROGRESS")
    c.fire("QUEST_COMPLETE")
    t.eq(held.picks, {}, "nothing opened")
    t.eq(held.accepts, 0, "nothing accepted")
    t.eq(held.completes, 0, "nothing completed")
    t.eq(held.rewards, {}, "no reward taken")
    t.eq(k.problems:count(), 0)
end

tests["auto quest: with no quest calls on the client, nothing happens and nothing breaks"] = function(t)
    if not loaded(t) then return end
    local k, c, w, held = start({ gossip = false, greeting = false, detail = false,
        progress = false, member = false, acts = false })
    c.fire("GOSSIP_SHOW")
    c.fire("QUEST_GREETING")
    c.fire("QUEST_DETAIL")
    c.fire("QUEST_PROGRESS")
    c.fire("QUEST_COMPLETE")
    c.fire("QUEST_ACCEPT_CONFIRM", "Friendname")
    t.eq(held.picks, {})
    t.eq(held.accepts + held.completes + held.confirms, 0)
    t.eq(held.rewards, {})
    t.eq(w.last(), nil, "inert: nothing was even attempted")
    t.eq(k.problems:count(), 0)
end

tests["auto quest: a refused or broken act is reported, and nothing else changes"] = function(t)
    if not loaded(t) then return end
    local k, c, w, held = start({ refuse = true, detail = { title = "Fresh", fromPlayer = false } })
    c.fire("QUEST_DETAIL")
    t.eq(held.accepts, 1, "the ask was made")
    t.eq(w.last().ok, false, "and its refusal is the report")
    local k2, c2, w2 = start({ raise = true, detail = { title = "Fresh", fromPlayer = false } })
    c2.fire("QUEST_DETAIL")
    t.eq(w2.last().ok, false)
    t.eq(w2.last().reason, "raised")
    t.eq(k.problems:count() + k2.problems:count(), 0, "a broken act is not a kernel problem")
end

tests["auto quest: the words switch accept and turn-in, as upstream's"] = function(t)
    if not loaded(t) then return end
    local k, c, _, held, diag = start({ detail = { title = "Fresh", fromPlayer = false } })
    t.eq(type(diag.commands.accept), "function", "the accept word")
    t.eq(type(diag.commands.turnin), "function", "the turnin word")
    diag.commands.accept("off")
    t.eq(k.settings:get(AQ.ACCEPT_SETTING), false)
    c.fire("QUEST_DETAIL")
    t.eq(held.accepts, 0)
    diag.commands.accept("on")
    t.eq(k.settings:get(AQ.ACCEPT_SETTING), true)
    diag.commands.turnin("off")
    t.eq(k.settings:get(AQ.TURNIN_SETTING), false)
    t.eq(k.problems:count(), 0)
end

return tests
