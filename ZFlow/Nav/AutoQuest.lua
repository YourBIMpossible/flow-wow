local _, ns = ...

-- Quest automation at the npc (parity rows C-01, C-02, C-03, C-04 and
-- the accept half of C-06; owner decision 2026-12-02: auto-accept and
-- auto turn-in are IN). The rules are upstream Flow's own, from
-- Modules/Quests/AutoTurnIn.lua and the accepting half of
-- Modules/Quests/QuestShare.lua:
--
--   Talk (GOSSIP_SHOW, QUEST_GREETING): a finished quest of the npc's is
--   opened first; with none, the first new quest worth taking is opened
--   (not grey, not repeatable; upstream AutoTurnIn.lua:84-133). Turn-ins
--   are gated by quests.autoTurnIn, new quests by quests.autoAccept and
--   by room in the log.
--   The quest page (QUEST_DETAIL): accepted, when it is not offered by
--   another player and the log has room; a quest the game already took
--   (its own auto-accept) is not taken again (:155-162). A quest an item
--   starts is accepted the same way: no npc stands there, so it is no
--   player's offer.
--   The progress page (QUEST_PROGRESS): Complete is pressed when the
--   quest can be completed, except a quest that takes gold from you,
--   which is left to you (:164-172).
--   The reward page (QUEST_COMPLETE): the reward is taken when there is
--   no choice to make: none offered, or the one there is. WITH A CHOICE
--   OF REWARDS NOTHING IS TAKEN AND NOTHING IS PICKED: the turn-in waits
--   for the player (the owner's rule, 2026-12-02; upstream stopped the
--   same way, :174-187, and Gear/RewardMark.lua already marks a pick
--   and asks, there). No reward-choosing exists here in any form.
--   A party share (QUEST_DETAIL from a player in your party or raid):
--   accepted unless the log is full (QuestShare.lua:155-163). An escort
--   a party or raid member starts (QUEST_ACCEPT_CONFIRM): joined
--   (:166-171). Both are gated by quests.share.
--   Hold Shift while you talk to do it yourself this time: every half
--   of AutoTurnIn stands down (accept and turn-in; the share half has
--   no Shift guard upstream and has none here).
--
-- All three switches are on as made, as upstream's (its settings rows:
-- Modules/Settings.lua:685-690 and :622-623). The words are upstream's:
-- "<slash> accept on|off" and "<slash> turnin on|off". Upstream's third
-- word, "share on|off", is not free here: <slash> share is already the
-- word that offers one of your quests to your group
-- (Nav/QuestShare.lua), so the share switch lives in Settings only.
-- Sharing your own quests out is that file's, on the player's word
-- only; this module never shares, it only accepts.
--
-- One divergence from upstream, deliberate: after an escort confirm,
-- upstream hid the game's QUEST_ACCEPT popup by hand. That is a
-- Blizzard frame; as with the invite popup (Nav/InviteAccept.lua), it
-- is left to the game here.
--
-- CLIENT NEEDS (Core/Client.lua, with ClientFake models and
-- CaptureCoverage lines; every one a first guess, not seen in game).
-- Until they land, the module is wholly inert: each handler checks for
-- its read and its act first, and with either missing it does nothing
-- and reports nothing.
--   Reads:
--     client.questGossip() -> { active, available } or nil: the open
--       talk's quests. active rows { id, title, complete }, available
--       rows { id, title, trivial, repeatable }; a list that cannot be
--       read is nil in the table, and the table itself is nil when
--       neither can. C_GossipInfo.GetActiveQuests (.questID, .title,
--       .isComplete) and GetAvailableQuests (.questID, .title,
--       .isTrivial, .repeatable or .frequency > 0); the older
--       GetGossipActiveQuests (6 values a quest: name, level, trivial,
--       complete, ...) and GetGossipAvailableQuests (7: name, level,
--       trivial, frequency, repeatable, legendary, ignored) with id
--       the quest's place in the list, as upstream reads them.
--     client.questGreeting() -> the same shape for the plain quest
--       window, ids the quests' places: GetNumActiveQuests with
--       GetActiveTitle(i) (title, complete), GetNumAvailableQuests
--       with GetAvailableTitle(i) and GetAvailableQuestInfo(i)
--       (trivial, frequency, repeatable).
--     client.questDetail() -> { title, fromPlayer, fromParty, auto }
--       or nil: the quest on the page. fromPlayer: the offering unit
--       "npc" is a player (false when there is no such unit: an item
--       starts the quest); fromParty: that player is in your party or
--       raid (UnitInParty / UnitInRaid on "npc"); auto:
--       QuestGetAutoAccept() is true, the game took it already.
--       title: GetTitleText().
--     client.questProgress() -> { completable, moneyToGet, title }
--       or nil: IsQuestCompletable(), GetQuestMoneyToGet(),
--       GetTitleText() of the progress page.
--     client.groupMember(name) -> true, false or nil: UnitInParty(name)
--       or UnitInRaid(name); nil when neither call is there.
--   Acts (each -> true when the game took it; false, "noCall" when the
--   call is not there; false, "raised" when it raised; KIND "act"):
--     client.selectOfferedQuest(window, which, id): window "gossip"
--       C_GossipInfo.SelectActiveQuest / SelectAvailableQuest by quest
--       id, else SelectGossipActiveQuest / SelectGossipAvailableQuest
--       by place; window "greeting" SelectActiveQuest /
--       SelectAvailableQuest by place. which: "active" or "available".
--     client.acceptQuest(): AcceptQuest().
--     client.completeQuest(): CompleteQuest().
--     client.takeQuestReward(index): GetQuestReward(index); the module
--       only ever passes 0 (nothing to choose) or 1 (the one reward).
--     client.confirmAcceptQuest(): ConfirmAcceptQuest().
--   Reads already there and used: client.questChoices() (the reward
--   page's choice count is its length), client.questLog() and
--   client.questLogMax() (room in the log), client.modifiers() (Shift).
--
--   AQ.PickFinished(list)  -> place, id of the first complete row
--   AQ.PickAvailable(list) -> place, id of the first row neither
--     trivial nor repeatable
--   AQ.Reward(n)           -> 0 or 1 to take, nil to leave the choice
--   AQ.ShouldAccept(on, fromPlayer, freeSlots) -> bool (upstream's
--     rule, :47-50: freeSlots nil, not known, goes ahead)
--   api.last() -> the last report, nil before the first attempt:
--     { kind = "autoQuest", action, ok, reason, id or index }
--     action: openFinished, openNew, accept, acceptShared, complete,
--     reward, confirm. reason, when not ok: refused, raised, full,
--     gold, choices.
--
-- Nothing is saved; the npc's name and the quest's title are read for
-- the report only and never stored. Not tested in game.

local AQ = {}
ns.Nav.AutoQuest = AQ

AQ.NAME = "autoQuest"
AQ.ACCEPT_SETTING = "quests.autoAccept"
AQ.TURNIN_SETTING = "quests.autoTurnIn"
AQ.SHARE_SETTING = "quests.share"
AQ.ACCEPT_WORD = "accept"
AQ.TURNIN_WORD = "turnin"
AQ.ACCEPT_HELP = "accept new quests for you: accept on|off"
AQ.TURNIN_HELP = "turn in finished quests for you: turnin on|off"

-- Pure: the first finished quest in an npc's list
-- ({ { id, complete }, ... }): its place and id, or nil.
function AQ.PickFinished(list)
    if type(list) ~= "table" then return nil end
    for i, q in ipairs(list) do
        if type(q) == "table" and q.complete then return i, q.id end
    end
    return nil
end

-- Pure: the first new quest worth opening ({ { id, trivial,
-- repeatable }, ... }): its place and id, or nil. Grey (trivial) and
-- repeatable quests are left to the player.
function AQ.PickAvailable(list)
    if type(list) ~= "table" then return nil end
    for i, q in ipairs(list) do
        if type(q) == "table" and not q.trivial and not q.repeatable then return i, q.id end
    end
    return nil
end

-- Pure: which reward to take: 0 when there is nothing to choose, 1
-- when there is only the one, nil (you choose) when there are several.
function AQ.Reward(nChoices)
    if type(nChoices) ~= "number" then nChoices = 0 end
    if nChoices == 0 then return 0 end
    if nChoices == 1 then return 1 end
    return nil
end

-- Pure: accept the quest on the page? Only when it is on, not one
-- another player offers, and with room in the quest log (nil free
-- slots: cannot tell, go ahead).
function AQ.ShouldAccept(enabled, fromPlayer, freeSlots)
    if enabled ~= true then return false end
    if fromPlayer == true then return false end
    if freeSlots ~= nil and freeSlots <= 0 then return false end
    return true
end

-- One read of the client; nil when it has no such read or the read
-- raises. An answer that is no table is no answer.
local function ask(client, read, ...)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    local ok, v = pcall(client[read], ...)
    if not ok then return nil end
    return v
end

-- One acting call: "done" when the game took it, "refused" when it
-- answered no, "raised" when it raised, nil when the client has no
-- such call (nothing attempted).
local function act(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, done = pcall(client[name], ...)
    if not ok then return "raised" end
    if done == true then return "done" end
    return "refused"
end

function AQ.Declare(k, diag)
    local api = {}
    local ctx
    local last

    local function say(line)
        if ctx then ctx.client.print(ns.id.title .. ": " .. line) end
    end

    function api.last() return last end

    local function report(action, outcome, extra)
        if outcome == nil then return end
        local r = { kind = "autoQuest", action = action, ok = outcome == "done" }
        if outcome ~= "done" then r.reason = outcome end
        if type(extra) == "table" then
            for key, v in pairs(extra) do r[key] = v end
        end
        last = r
    end

    local function stop(action, reason)
        last = { kind = "autoQuest", action = action, ok = false, reason = reason }
    end

    local function settingOn(key)
        if not ctx then return false end
        return ctx.settings:get(key) ~= false
    end

    -- Shift held while talking: do it yourself this time. A modifier
    -- read that is missing or raises is no answer: as upstream, the
    -- half stays on.
    local function shiftDown()
        local client = ctx.client
        if type(client) ~= "table" or type(client.modifiers) ~= "function" then return false end
        local out = { pcall(client.modifiers) }
        if out[1] ~= true then return false end
        return out[3] == true
    end

    local function turnInOn()
        if not settingOn(AQ.TURNIN_SETTING) then return false end
        return not shiftDown()
    end

    local function acceptOn()
        if not settingOn(AQ.ACCEPT_SETTING) then return false end
        return not shiftDown()
    end

    -- Room in the quest log: the most it holds less the quests in it,
    -- or nil when either cannot be read (cannot tell: go ahead).
    local function freeSlots()
        local client = ctx.client
        local rows = ask(client, "questLog")
        if type(rows) ~= "table" then return nil end
        local most = ask(client, "questLogMax")
        if type(most) ~= "number" or most <= 0 then return nil end
        return most - #rows
    end

    -- One talk (gossip or the plain quest window): the finished quest
    -- first; with none, the first new one, with room in the log.
    local function onTalk(window, read)
        local turn = turnInOn()
        local acc = acceptOn()
        if not turn and not acc then return end
        local client = ctx.client
        local lists = ask(client, read)
        if type(lists) ~= "table" then return end
        if turn then
            local _, id = AQ.PickFinished(lists.active)
            if id ~= nil then
                report("openFinished", act(client, "selectOfferedQuest", window, "active", id), { id = id })
                return
            end
        end
        if acc then
            if freeSlots() == 0 then return end
            local _, id = AQ.PickAvailable(lists.available)
            if id ~= nil then
                report("openNew", act(client, "selectOfferedQuest", window, "available", id), { id = id })
            end
        end
    end

    local function onDetail()
        local client = ctx.client
        local d = ask(client, "questDetail")
        if type(d) ~= "table" then return end
        if d.fromPlayer == true then
            -- Offered by another player: only your own group's share
            -- is taken, and only with the share switch on.
            if not settingOn(AQ.SHARE_SETTING) then return end
            if d.fromParty ~= true then return end
            if freeSlots() == 0 then stop("acceptShared", "full") return end
            report("acceptShared", act(client, "acceptQuest"))
            return
        end
        if d.auto == true then return end   -- the game took it already
        local free = freeSlots()
        if not AQ.ShouldAccept(acceptOn(), false, free) then
            if acceptOn() and free == 0 then stop("accept", "full") end
            return
        end
        report("accept", act(client, "acceptQuest"))
    end

    local function onProgress()
        if not turnInOn() then return end
        local client = ctx.client
        local d = ask(client, "questProgress")
        if type(d) ~= "table" then return end
        if d.completable ~= true then return end
        if type(d.moneyToGet) == "number" and d.moneyToGet > 0 then
            stop("complete", "gold")   -- a quest that takes your gold is left to you
            return
        end
        report("complete", act(client, "completeQuest"))
    end

    local function onComplete()
        if not turnInOn() then return end
        local client = ctx.client
        local choices = ask(client, "questChoices")
        if type(choices) ~= "table" then return end
        local pick = AQ.Reward(#choices)
        if pick == nil then
            -- A choice of rewards: nothing is taken, nothing is picked;
            -- the turn-in waits for the player.
            stop("reward", "choices")
            return
        end
        report("reward", act(client, "takeQuestReward", pick), { index = pick })
    end

    local function onConfirm(name)
        if not settingOn(AQ.SHARE_SETTING) then return end
        if type(name) ~= "string" or name == "" then return end
        local client = ctx.client
        local member = ask(client, "groupMember", name)
        if member ~= true then return end
        report("confirm", act(client, "confirmAcceptQuest"))
    end

    k:Module({
        name = AQ.NAME,
        needs = { "client", "bus", "settings" },
        settings = { {
            key = AQ.ACCEPT_SETTING, scope = "account", type = "bool", default = true,
            label = "Accept new quests for you",
            help = "Talk to a quest giver and their first new quest is opened and accepted for you, "
                .. "after any finished quests are handed in. Grey and repeatable quests are left to you, "
                .. "and nothing is accepted while your quest log is full. A quest an item starts is "
                .. "accepted too. Hold Shift while you talk to do it yourself this time.",
            group = "travel",
            synonyms = { "accept", "quest", "quests", "giver", "npc" },
        }, {
            key = AQ.TURNIN_SETTING, scope = "account", type = "bool", default = true,
            label = "Turn in finished quests for you",
            help = "Talk to the quest giver and a finished quest is handed in for you: it is picked "
                .. "from their list, completed, and its reward taken. With several rewards to choose "
                .. "from, nothing is taken: the choice is left to you. A quest that takes gold from "
                .. "you is left to you. Hold Shift while you talk to do it yourself this time.",
            group = "travel",
            synonyms = { "turnin", "handin", "quest", "quests", "reward", "finish" },
        }, {
            key = AQ.SHARE_SETTING, scope = "account", type = "bool", default = true,
            label = "Accept quests your party shares with you",
            help = "A quest a member of your party or raid shares with you is accepted for you, and "
                .. "an escort quest one of them starts is joined, unless your quest log is full. "
                .. "Quests offered by a player outside your group are left to you.",
            group = "party",
            synonyms = { "share", "shared", "party", "group", "escort", "accept" },
        } },
        start = function(c)
            ctx = c
            c.bus:on(AQ.NAME, "GOSSIP_SHOW", function() onTalk("gossip", "questGossip") end)
            c.bus:on(AQ.NAME, "QUEST_GREETING", function() onTalk("greeting", "questGreeting") end)
            c.bus:on(AQ.NAME, "QUEST_DETAIL", onDetail)
            c.bus:on(AQ.NAME, "QUEST_PROGRESS", onProgress)
            c.bus:on(AQ.NAME, "QUEST_COMPLETE", onComplete)
            c.bus:on(AQ.NAME, "QUEST_ACCEPT_CONFIRM", onConfirm)
        end,
        stop = function() ctx = nil end,
    })

    if diag and type(diag.commands) == "table" then
        local function word(setting, wordName, phrase)
            return function(rest)
                if not ctx then return end
                local w = tostring(rest or ""):lower():match("^%s*(%S*)")
                if w == "on" or w == "off" then ctx.settings:set(setting, w == "on") end
                local state = "on"
                if ctx.settings:get(setting) == false then state = "off" end
                say(phrase .. ": " .. state .. " (" .. ns.id.slash .. " " .. wordName .. " on|off).")
            end
        end
        diag.commands[AQ.ACCEPT_WORD] = word(AQ.ACCEPT_SETTING, AQ.ACCEPT_WORD, "accept new quests for you")
        diag.commands[AQ.TURNIN_WORD] = word(AQ.TURNIN_SETTING, AQ.TURNIN_WORD, "turn in finished quests for you")
        if type(diag.help) == "table" then
            diag.help[AQ.ACCEPT_WORD] = AQ.ACCEPT_HELP
            diag.help[AQ.TURNIN_WORD] = AQ.TURNIN_HELP
        end
    end
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.autoQuest = AQ.Declare(ns, ns.diag)
