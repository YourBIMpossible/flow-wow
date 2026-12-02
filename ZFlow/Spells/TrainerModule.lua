local _, ns = ...

-- Trainer and spell learning (F8), the module that joins the pieces:
--   at a trainer   the window's list is kept per trainer, for later
--                  (Spells/TrainerList.lua), and while the window is open an
--                  advisor prompt says how many spells can be learned there
--                  and names the first few, with cost
--                  and the chat window lists every spell that can be learned
--                  there with its cost (C-52)
--   rank-ups       a prompt per spell with a higher rank you could learn at
--                  your level, at a trainer seen before
--                  (Spells/TrainerListRankUp.lua); kept in step at login, at
--                  every trainer visit, at a level-up and when you learn a spell
--   a new spell    one line, "New spell: Moonfire (Rank 2)" (UI/SpellCard.lua),
--                  printed when you learn it
--   rank swap      when you learn a higher rank of a spell that stands on
--                  your bars, every bar slot holding an older rank of it is
--                  rewritten with the new one (upstream Modules/NewSpell.lua,
--                  its upgradeBars). In a fight the swap waits for the fight
--                  to end. The rewrite itself is the client's one
--                  bar-writing call, replaceBarSpell(name, id): until the
--                  lead wires it, this half asks nothing and stays quiet.
-- Look-only apart from the rank swap: nothing is trained, bought or cast.
--
--   api = TrainerModule.Declare(k)
--     api.lists()    a copy of the kept lists ({} when none)
--     api.errors()   how many events could not be worked out
--   ns.use(TrainerModule.NAME) -> { Lists = api.lists, Errors = api.errors }
--
-- Client reads (Core/Client.lua): trainer() with its services and filter,
-- watchTrainer(), faction(), clock(), level() and onSpellLearned(fn). Each
-- one that is missing means "not known": nothing is kept and no prompt is
-- claimed for it. The rank swap also reads actionSpells() (the spell names
-- on the bars), inCombat() and listen("PLAYER_REGEN_ENABLED", fn), and asks
-- replaceBarSpell(name, id) to rewrite slots (a CLIENT NEED: the call is
-- the lead's to wire in Core/Client.lua; absent, nothing is asked).
--
-- Saved data: char "learned.trainerLists" (TrainerList's table, keyed by
-- TrainerList.Key, which never holds a dot).
--
-- Settings (on by default):
--   spells.trainerList   "What you can learn at trainers": the prompt at an
--                        open trainer, and the lists kept (char)
--   spells.rankUp        "Rank-up reminders" (char)
--   spells.newSpellCard  "New spell line" (char)
--   spellbar.upgradeRanks  the rank swap (account: the place the Flow
--                        import lands it, Import/FromFlow.lua)
--
-- The card is a printed line for now: the shared panel it will move to is
-- F9's (FEATURE-PLAN), not built yet.

local M = {}
ns.TrainerModule = M

M.NAME = "trainerLists"
M.PATH = "learned.trainerLists"
M.SETTING_LIST = "spells.trainerList"
M.SETTING_RANKUP = "spells.rankUp"
M.SETTING_CARD = "spells.newSpellCard"
M.SETTING_SWAP = "spellbar.upgradeRanks"
M.PROMPT = "aps.trainer"
M.PRIORITY = 2
M.MAX_NAMED = 3

local function ask(client, read, ...)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    return client[read](...)
end

-- The prompt for an open trainer: how many can be learned now, and the
-- first few by name with their cost (F-085 trainer wording when unknown).
-- nil when nothing can be learned or the list cannot be read.
function M.LearnText(reading)
    if type(reading) ~= "table" or type(reading.services) ~= "table" then return nil end
    local can = {}
    for _, r in ipairs(reading.services) do
        if type(r) == "table" and r.state == "available" and type(r.name) == "string" then can[#can + 1] = r end
    end
    if #can == 0 then return nil end
    local named = {}
    for i = 1, math.min(#can, M.MAX_NAMED) do
        local r = can[i]
        local cost = (type(r.cost) == "number" and ns.Prices and ns.Prices.Coin) and ns.Prices.Coin(r.cost)
            or ns.TrainerList.PRICE_UNKNOWN
        named[i] = (type(r.rank) == "string" and (r.name .. " (" .. r.rank .. ")") or r.name) .. ", " .. cost
    end
    local word = " spells"
    if #can == 1 then word = " spell" end
    local text = "You can learn " .. #can .. word .. " here: " .. table.concat(named, "; ")
    if #can > #named then text = text .. " and " .. (#can - #named) .. " more" end
    return text
end

-- The chat list at an open trainer (C-52): a heading, then one line for
-- each spell that can be learned now, with its rank and cost. With nothing
-- to learn, one line says so. nil when the list cannot be read.
M.CHAT_HEAD = "you can learn here:"
M.CHAT_NONE = "nothing new to learn here right now."
function M.ChatLines(reading)
    if type(reading) ~= "table" or type(reading.services) ~= "table" then return nil end
    local out = {}
    for _, r in ipairs(reading.services) do
        if type(r) == "table" and r.state == "available" and type(r.name) == "string" then
            local name = r.name
            if type(r.rank) == "string" and r.rank ~= "" then name = name .. " (" .. r.rank .. ")" end
            local cost = ns.TrainerList.PRICE_UNKNOWN
            if type(r.cost) == "number" and ns.Prices and ns.Prices.Coin then
                cost = ns.Prices.Coin(r.cost) or cost
            end
            out[#out + 1] = "  " .. name .. " - " .. cost
        end
    end
    if #out == 0 then return { M.CHAT_NONE } end
    table.insert(out, 1, M.CHAT_HEAD)
    return out
end

local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end

-- The rank swap (upstream Modules/NewSpell.lua: its snapshot diff answers
-- "this name's rank changed" at the learn moment; here the client's
-- onSpellLearned carries that same answer, the learned spell's name and
-- new id). The swap a learned spell asks for, or nil: the learned row
-- must carry a name and an id, and the name must stand on the bars (bars:
-- the client's actionSpells() answer, { [name] = slot }; a spell not on
-- the bars has no slot to rewrite, and bars not read ask nothing). Which
-- slots hold an older rank only the client can see (no read gives a
-- slot's spell id), so the rewrite itself is the client's call, with
-- upstream's own test for a slot: its spell's name is this name and its
-- id is not the new one.
function M.SwapAsk(spell, bars)
    if type(spell) ~= "table" then return nil end
    if type(spell.name) ~= "string" or spell.name == "" then return nil end
    if type(spell.id) ~= "number" then return nil end
    if type(bars) ~= "table" or bars[spell.name] == nil then return nil end
    return { name = spell.name, id = spell.id }
end

-- Upstream's line, said once a swap lands on at least one slot
-- (Modules/NewSpell.lua, in upgradeBars). nil when nothing was rewritten.
M.SWAP_TEXT = "%s: the new rank is on your bars now (%d slot(s))."
function M.SwapLine(name, count)
    if type(name) ~= "string" or name == "" then return nil end
    if type(count) ~= "number" or count < 1 then return nil end
    return string.format(M.SWAP_TEXT, name, count)
end

function M.Declare(k)
    local api = {}
    local errors, seen = 0, {}
    function api.errors() return errors end

    local ctxRef
    local function lists()
        if not ctxRef then return {} end
        local saved = ctxRef.store:get("char", M.PATH)
        return type(saved) == "table" and saved or {}
    end
    function api.lists() return copy(lists()) end

    local function failed(what, err)
        errors = errors + 1
        local text = tostring(err)
        if not seen[text] then
            seen[text] = true
            k.problems:add("spells", what, text)
        end
    end

    local shown, stopLearned, stopSwap, stopRegen = {}, nil, nil, nil
    local function refreshRankUps(ctx, advisor)
        if ctx.settings:get(M.SETTING_RANKUP) ~= true then
            shown = ns.TrainerListRankUp.Sync(advisor, {}, {}, nil, shown)
            return
        end
        shown = ns.TrainerListRankUp.Refresh(ctx.client, advisor, lists(), {}, shown)
    end

    -- The rank swap: [name] = the newest learned id waiting out a fight.
    -- One attempt, at the learn moment and again when a fight ends: the
    -- setting off, or the client's bar-writing call not wired, ends it
    -- quietly; in a fight (or combat not known) the newest id is kept for
    -- the fight's end, as upstream keeps the name. The client answers
    -- "combat" when it refused for the fight: kept again the same way.
    local swapPending = {}
    local function attemptSwap(ctx, name, id)
        if ctx.settings:get(M.SETTING_SWAP) ~= true then swapPending[name] = nil return end
        if type(ctx.client.replaceBarSpell) ~= "function" then swapPending[name] = nil return end
        if ask(ctx.client, "inCombat") ~= false then swapPending[name] = id return end
        local plan = M.SwapAsk({ name = name, id = id }, ask(ctx.client, "actionSpells"))
        swapPending[name] = nil
        if plan == nil then return end
        local ok, count, why = pcall(ctx.client.replaceBarSpell, plan.name, plan.id)
        if not ok then failed("rank swap", count) return end
        if count == nil and why == "combat" then swapPending[name] = id return end
        local line = M.SwapLine(plan.name, count)
        if line then ctx.client.print(k.id.title .. ": " .. line) end
    end

    k:Module({
        name = M.NAME,
        needs = { "client", "store", "bus", "advisor" },
        settings = {
            { key = M.SETTING_LIST, scope = "char", type = "bool", default = true,
              label = "What you can learn at trainers",
              help = "At a trainer, list in chat what you can learn there and what it costs, and keep the list. It trains nothing.",
              group = "combat.spells", synonyms = { "trainer", "train", "spells", "cost" } },
            { key = M.SETTING_RANKUP, scope = "char", type = "bool", default = true,
              label = "Rank-up reminders",
              help = "Say when a trainer you have seen teaches a higher rank of a spell you know, at your level.",
              group = "combat.spells", synonyms = { "trainer", "rank", "spells", "reminder" } },
            { key = M.SETTING_CARD, scope = "char", type = "bool", default = true,
              label = "New spell line",
              help = "When you learn a spell, print one line with its name and rank.",
              group = "combat.spells", synonyms = { "spell", "learned", "new", "chat" } },
            { key = M.SETTING_SWAP, scope = "account", type = "bool", default = true,
              label = "Replace bar spells with new ranks when you train them",
              help = "When you learn a higher rank of a spell, every action bar slot with an older rank of it gets the new one (after the fight, if you are in one). A lower rank you put back on purpose stays until you learn the next rank.",
              group = "combat.spells", synonyms = { "rank", "bars", "upgrade", "train", "spells" } },
        },
        provides = { Lists = api.lists, Errors = api.errors },
        start = function(ctx)
            ctxRef = ctx
            local advisor = ctx.use("advisor")
            if type(ctx.client.watchTrainer) == "function" then ctx.client.watchTrainer() end

            ctx.bus:on(M.NAME, "TRAINER_SHOW", function()
                local ok, err = pcall(function()
                    if ctx.settings:get(M.SETTING_LIST) ~= true then return end
                    local reading = ask(ctx.client, "trainer")
                    if type(reading) ~= "table" then return end
                    -- C-52: the list in chat, once for each time the window opens.
                    local chat = M.ChatLines(reading)
                    for i = 1, #(chat or {}) do
                        if i == 1 then
                            ctx.client.print(k.id.title .. ": " .. chat[i])
                        else
                            ctx.client.print(chat[i])
                        end
                    end
                    local text = M.LearnText(reading)
                    if text and type(advisor) == "table" then advisor.Add(M.PROMPT, text, M.PRIORITY) end
                    local before = lists()
                    local after = ns.TrainerList.Record(copy(before), reading, ask(ctx.client, "clock"),
                        ask(ctx.client, "faction"))
                    ctx.store:set("char", M.PATH, after)
                end)
                if not ok then failed("trainer", err) end
                local okUp, errUp = pcall(refreshRankUps, ctx, advisor)
                if not okUp then failed("rank-up", errUp) end
            end)
            ctx.bus:on(M.NAME, "TRAINER_CLOSED", function()
                if type(advisor) == "table" then advisor.Remove(M.PROMPT) end
            end)
            ctx.bus:on(M.NAME, "PLAYER_LEVEL_UP", function()
                local ok, err = pcall(refreshRankUps, ctx, advisor)
                if not ok then failed("rank-up", err) end
            end)
            stopLearned = ask(ctx.client, "onSpellLearned", function(spell)
                if ctx.settings:get(M.SETTING_CARD) == true then
                    -- Lead section 242: the class pack gives the card its tip.
                    local okClass, class = pcall(ask, ctx.client, "class")
                    local pack
                    if okClass and type(class) == "string" and type(ns.Packs) == "table" then
                        pack = ns.Packs[class]
                    end
                    local lines = ns.SpellCard.Lines(ns.SpellCard.Build(spell, pack))
                    for i = 1, #lines do ctx.client.print(k.id.title .. ": " .. lines[i]) end
                end
                local ok, err = pcall(refreshRankUps, ctx, advisor)
                if not ok then failed("rank-up", err) end
            end)
            stopSwap = ask(ctx.client, "onSpellLearned", function(spell)
                if type(spell) ~= "table" then return end
                if type(spell.name) ~= "string" or type(spell.id) ~= "number" then return end
                local ok, err = pcall(attemptSwap, ctx, spell.name, spell.id)
                if not ok then failed("rank swap", err) end
            end)
            if type(ctx.client.listen) == "function" then
                stopRegen = ctx.client.listen("PLAYER_REGEN_ENABLED", function()
                    local names = {}
                    for name in pairs(swapPending) do names[#names + 1] = name end
                    table.sort(names)
                    for _, name in ipairs(names) do
                        local ok, err = pcall(attemptSwap, ctx, name, swapPending[name])
                        if not ok then failed("rank swap", err) end
                    end
                end)
            end

            local ok, err = pcall(refreshRankUps, ctx, advisor)
            if not ok then failed("rank-up", err) end
        end,
        stop = function()
            if type(stopLearned) == "function" then stopLearned() end
            stopLearned = nil
            if type(stopSwap) == "function" then stopSwap() end
            stopSwap = nil
            if type(stopRegen) == "function" then stopRegen() end
            stopRegen = nil
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.trainerModule = M.Declare(ns)
