local _, ns = ...

-- The quest reward mark (G14): when a quest is handed in and the game offers
-- a choice of rewards, the choice that is the biggest upgrade for the role
-- you chose carries a mark on its button. The player picks. Look only:
-- nothing here takes a reward, completes a quest or clicks anything.
-- Legacy Flow's Modules/Gear/QuestRewards.lua drew the same green arrow on
-- the best pick (and more marks this does not draw).
--
--   pick, why = GearRewardMark.Pick(client, packs, role)
--   api       = GearRewardMark.Declare(k[, packs])
--     api.marked()   the choice marked now, or nil
--     api.errors()   how many times the pick could not be worked out
--   ns.use(GearRewardMark.NAME) -> { Marked = api.marked, Errors = api.errors,
--                                    Board = api.board }
--
-- Parity row C-37, the data half (lead section 668), as Flow's
-- Modules/Gear/QuestRewards.lua (:147-149) and SpecBadge.lua (:35, :100):
-- for each choice, its verdict for each spec of your class, and its sell
-- price, with the best seller. The badges and the coin are the drawing
-- lane's; the one mark above is unchanged.
--   board, why = GearRewardMark.Board(client, packs, role)
--     board = { roles = { role, ... } (the specs the class pack has
--               weights for, sorted), chosen = role or nil,
--               choices = { { index, link, roles = { [role] = verdict },
--                             sell = copper or nil }, ... },
--               bestSell = index or nil, best = index or nil }
--     verdict: "upgrade", "same", "worse", "cannot" (you cannot use it) or
--     "notGear"; a role left out is not known yet (the item or its verdict
--     not read, or no finite delta): never a guess. As the tooltip says
--     it (RM.Verdict). sell: the game's sell price
--     (itemInfo().sellPrice). bestSell: the one choice that sells for the
--     most; nil when any price is not read, two tie, or none sells.
--     nil and why (GearRewardMark.WHY) when the choices are not read or
--     fewer than two. Reads only, as Pick.
--     best (C-37, lead section 1128; Flow QuestRewards.lua b657e6e5
--     :110-149): the choice Pick gives for the same role, or nil when Pick
--     gives none (or raises), so the best for you and the best to sell come
--     from one table.
--   api.board() -> the board now while a reward window is open, else nil
--
-- Parity row C-03 (lead section 704), as Flow's Modules/Quests/
-- AutoTurnIn.lua (:190-201): at a turn-in with a choice of rewards the
-- add-on stops and asks. Z-Flow takes no reward by itself, so the stop is
-- the game's own window; the ask is one chat line, once a window, at the
-- turn-in (QUEST_COMPLETE, not the offer) with two or more choices, with
-- the mark's setting on: RM.ASK, then the best upgrade for your spec and
-- the best to sell when the board names them. Nothing is picked.
--   RM.AskLine(board, nameOf, role) -> the line; nameOf(index) -> the
--     choice's name or nil. A choice whose name is not read is not named.
--
-- Pick: the index of the choice to mark, or nil and why (GearRewardMark.WHY).
--   client.questChoices()  { { index, link } ... } for the open choice; nil
--                          when it cannot be read. A link not given yet is
--                          a choice not read.
--   client.gear(link), class(), level(), weaponSkills(): as the tooltip
--   verdict reads them (Gear/Verdict.lua), with the class pack's weights.
--   role  spec.role (Rotation/Role.lua). One the pack has weights for: only
--         that role counts. None chosen: the biggest upgrade for any role.
-- No pick when: fewer than two choices; any choice is not read yet or has
-- no verdict (never a guess while one could be better); nothing is an
-- upgrade; or two choices are the same biggest upgrade. An item you cannot
-- use is never the pick. What is not gear is passed over.
--
-- The module: on QUEST_DETAIL (the offer, P-QOL) and QUEST_COMPLETE the pick is marked (client.markRewardChoice)
-- and worked out again every TICK seconds while the window is open, so an
-- item loaded late or a role changed moves the mark. QUEST_FINISHED and
-- QUEST_ACCEPTED clear it. An error working it out shows no mark, is counted, and is kept as one
-- "gear" problem per distinct error.
-- Setting: gear.rewardMark (bool, account, on by default).
-- Not tested in game: QUEST_DETAIL, QUEST_ACCEPTED, QUEST_COMPLETE, QUEST_FINISHED and the client reads
-- are first guesses on 16001 (Core/Client.lua questChoices, Diag.NAMES).

local RM = {}
ns.GearRewardMark = RM

RM.NAME = "gearRewardMark"
RM.SETTING = "gear.rewardMark"
RM.PROBE_PATH = "diag.rewardButtons"  -- account: the G14 reward button probe
RM.ROLE = "spec.role"           -- Rotation/Role.lua's setting
RM.TICK = 1
RM.ASK = "Pick your reward: the choice is yours."
RM.ASK_BEST = "%s is the best upgrade for %s."
RM.ASK_SELL = "%s sells for the most."

RM.WHY = {
    unread = "the reward choices could not be read",
    single = "fewer than two choices",
    waiting = "a choice is not read yet",
    unknown = "a choice has no verdict",
    none = "no choice is an upgrade",
    tie = "two choices are the same upgrade",
}

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function ask(client, read, ...)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    return client[read](...)
end

-- The roles to score by: the chosen one when the pack has weights for it,
-- else every role the pack has weights for, sorted.
local function rolesFor(pack, role)
    local weights = type(pack) == "table" and type(pack.weights) == "table" and pack.weights or {}
    if type(role) == "string" and role ~= "" and type(weights[role]) == "table" then return { role } end
    local out = {}
    for r, w in pairs(weights) do
        if type(r) == "string" and type(w) == "table" then out[#out + 1] = r end
    end
    table.sort(out)
    return out
end

function RM.Pick(client, packs, role)
    local rows = ask(client, "questChoices")
    if type(rows) ~= "table" then return nil, RM.WHY.unread end
    if #rows < 2 then return nil, RM.WHY.single end
    local class = ask(client, "class")
    local pack
    if type(packs) == "table" and class ~= nil then pack = packs[class] end
    local roles = rolesFor(pack, role)
    if #roles == 0 then return nil, RM.WHY.unknown end
    local level = ask(client, "level")
    local skills
    local okSkills, readSkills = pcall(ask, client, "weaponSkills")
    if okSkills and type(readSkills) == "table" then skills = readSkills end

    local best, bestDelta, tie = nil, nil, false
    for i = 1, #rows do
        local row = type(rows[i]) == "table" and rows[i] or {}
        local index = i
        if finite(row.index) then index = row.index end
        local link = row.link
        if type(link) ~= "string" or link == "" then return nil, RM.WHY.waiting end
        local gear = ask(client, "gear", link)
        if type(gear) ~= "table" then return nil, RM.WHY.waiting end
        for r = 1, #roles do
            local lines, detail = ns.GearVerdict.Lines(gear, { pack = pack, role = roles[r], level = level,
                                                                skills = skills })
            if lines == nil then
                -- Not gear: passed over once the item's kind was read.
                if not finite(gear.classID) then return nil, RM.WHY.waiting end
                break
            end
            local can
            if type(detail) == "table" and type(detail.use) == "table" then can = detail.use.can end
            if can == false then break end
            if can ~= true then return nil, RM.WHY.unknown end
            local res = type(detail.result) == "table" and detail.result or {}
            local v = res.verdict
            if v ~= "upgrade" and v ~= "same" and v ~= "worse" then return nil, RM.WHY.unknown end
            if v == "upgrade" and finite(res.delta) and res.delta >= ns.GearTooltip.SAME then
                if bestDelta == nil or res.delta > bestDelta then
                    best, bestDelta, tie = index, res.delta, false
                elseif res.delta == bestDelta and best ~= index then
                    tie = true
                end
            end
        end
    end
    if best == nil then return nil, RM.WHY.none end
    if tie then return nil, RM.WHY.tie end
    return best
end

-- C-37 (Zen-3's review, lead section 701): a verdict result as the
-- tooltip says it (Gear/Tooltip.lua T.Lines): an upgrade or a worse whose
-- gain or loss is under T.SAME is "same"; with no finite delta there is no
-- verdict (nil). Pure.
function RM.Verdict(result)
    if type(result) ~= "table" then return nil end
    local v, delta = result.verdict, result.delta
    if not (v == "upgrade" or v == "same" or v == "worse") or not finite(delta) then return nil end
    if (v == "upgrade" or v == "worse") and math.abs(delta) < ns.GearTooltip.SAME then return "same" end
    return v
end

-- C-37: one choice's verdict for one role, as Pick reads it: "upgrade",
-- "same", "worse", "cannot", "notGear", or nil when not known yet.
local function verdictOf(gear, pack, role, level, skills)
    local lines, detail = ns.GearVerdict.Lines(gear, { pack = pack, role = role, level = level, skills = skills })
    if lines == nil then
        if finite(gear.classID) then return "notGear" end
        return nil
    end
    local can
    if type(detail) == "table" and type(detail.use) == "table" then can = detail.use.can end
    if can == false then return "cannot" end
    if can ~= true then return nil end
    return RM.Verdict(detail.result)
end

function RM.Board(client, packs, role)
    local rows = ask(client, "questChoices")
    if type(rows) ~= "table" then return nil, RM.WHY.unread end
    if #rows < 2 then return nil, RM.WHY.single end
    local class = ask(client, "class")
    local pack
    if type(packs) == "table" and class ~= nil then pack = packs[class] end
    local roles = rolesFor(pack, nil)
    local chosen
    if type(role) == "string" and type(pack) == "table" and type(pack.weights) == "table"
        and type(pack.weights[role]) == "table" then
        chosen = role
    end
    local level = ask(client, "level")
    local skills
    local okSkills, readSkills = pcall(ask, client, "weaponSkills")
    if okSkills and type(readSkills) == "table" then skills = readSkills end
    local board = { roles = roles, chosen = chosen, choices = {} }
    local best, bestPrice, tie, allPrices = nil, 0, false, true
    for i = 1, #rows do
        local row = type(rows[i]) == "table" and rows[i] or {}
        local index = i
        if finite(row.index) then index = row.index end
        local entry = { index = index, roles = {} }
        local link = row.link
        if type(link) == "string" and link ~= "" then
            entry.link = link
            local gear = ask(client, "gear", link)
            if type(gear) == "table" then
                for r = 1, #roles do
                    entry.roles[roles[r]] = verdictOf(gear, pack, roles[r], level, skills)
                end
            end
            local info = ask(client, "itemInfo", link)
            local price = type(info) == "table" and info.sellPrice or nil
            if finite(price) and price >= 0 then entry.sell = price end
        end
        if entry.sell == nil then
            allPrices = false
        elseif entry.sell > bestPrice then
            best, bestPrice, tie = index, entry.sell, false
        elseif entry.sell == bestPrice and entry.sell > 0 then
            tie = true
        end
        board.choices[#board.choices + 1] = entry
    end
    if allPrices and not tie then board.bestSell = best end
    local okPick, pick = pcall(RM.Pick, client, packs, role)
    if okPick and pick ~= nil then board.best = pick end
    return board
end

function RM.AskLine(board, nameOf, role)
    local line = RM.ASK
    if type(board) ~= "table" or type(board.choices) ~= "table" or type(nameOf) ~= "function" then return line end
    local who = board.chosen
    if who == nil then who = role end
    local best, tie
    if type(who) == "string" then
        for _, ch in ipairs(board.choices) do
            if type(ch) == "table" and type(ch.roles) == "table" and ch.roles[who] == "upgrade" then
                if best then tie = true else best = ch.index end
            end
        end
    end
    if best and not tie then
        local ok, name = pcall(nameOf, best)
        -- C-03 follow-up (lead section 720): the role's word (Rotation/
        -- Role.lua Ro.WORDS), never its key; a role with no word: no line.
        local Ro = ns.RotationRole
        local word
        if type(Ro) == "table" and type(Ro.WORDS) == "table" then word = Ro.WORDS[who] end
        if ok and type(name) == "string" and name ~= "" and type(word) == "string" then
            line = line .. " " .. RM.ASK_BEST:format(name, word)
        end
    end
    if board.bestSell ~= nil then
        local ok, name = pcall(nameOf, board.bestSell)
        if ok and type(name) == "string" and name ~= "" then line = line .. " " .. RM.ASK_SELL:format(name) end
    end
    return line
end

-- G14 coin (section 393): when no choice is an upgrade, the choice that
-- sells for the most, to take and sell. nil when the choices or any price
-- are not read, two prices tie, or nothing sells.
function RM.Coin(client)
    local rows = ask(client, "questChoices")
    if type(rows) ~= "table" or #rows < 2 then return nil end
    local best, bestPrice, tie = nil, 0, false
    for _, row in ipairs(rows) do
        if type(row) ~= "table" or type(row.link) ~= "string" then return nil end
        local info = ask(client, "itemInfo", row.link)
        local price = type(info) == "table" and info.sellPrice or nil
        if not finite(price) or price < 0 then return nil end
        if price > bestPrice then
            best, bestPrice, tie = row.index, price, false
        elseif price == bestPrice and price > 0 then
            tie = true
        end
    end
    if tie then return nil end
    return best
end

function RM.Declare(k, packs)
    local api = {}
    local ctx, open, tick, marked, errors = nil, false, nil, nil, 0
    local seen = {}
    function api.marked() return marked end
    function api.errors() return errors end
    -- C-37: the board while a reward window is open. A read that raises
    -- gives nil, as no board.
    function api.board()
        if not open or not ctx then return nil end
        local ok, b = pcall(RM.Board, ctx.client, packs or ns.Packs, ctx.settings:get(RM.ROLE))
        if ok and type(b) == "table" then return b end
        return nil
    end

    local function show(index, kind)
        marked = nil
        local mark = ctx and ctx.client.markRewardChoice
        if type(mark) ~= "function" then return end
        local ok, done = pcall(mark, index, kind or "upgrade")
        if not ok then
            errors = errors + 1
            local text = tostring(done)
            if not seen[text] then
                seen[text] = true
                k.problems:add("gear", "reward mark", text)
            end
            return
        end
        if index ~= nil and done == true then marked = index end
    end

    -- C-03: asked once a turn-in window, once two or more choices are read.
    local turnIn, askedNow = false, false
    local function askOnce()
        if not turnIn or askedNow or type(ctx.client.print) ~= "function" then return end
        local okB, b = pcall(RM.Board, ctx.client, packs or ns.Packs, ctx.settings:get(RM.ROLE))
        if not okB or type(b) ~= "table" then return end
        askedNow = true
        local links = {}
        for _, ch in ipairs(b.choices) do links[ch.index] = ch.link end
        local function nameOf(index)
            local link = links[index]
            if link == nil or type(ctx.client.itemInfo) ~= "function" then return nil end
            local info = ctx.client.itemInfo(link)
            if type(info) == "table" then return info.name end
            return nil
        end
        local line = RM.AskLine(b, nameOf, ctx.settings:get(RM.ROLE))
        local id = k.id
        if type(id) ~= "table" then id = ns.id end
        if type(id) == "table" and type(id.title) == "string" and id.title ~= "" then line = id.title .. ": " .. line end
        pcall(ctx.client.print, line)
    end

    local function update()
        if not open then return end
        if ctx.settings:get(RM.SETTING) ~= true then
            show(nil)
            return
        end
        askOnce()
        local ok, pick, why = pcall(RM.Pick, ctx.client, packs or ns.Packs, ctx.settings:get(RM.ROLE))
        if not ok then
            errors = errors + 1
            local text = tostring(pick)
            if not seen[text] then
                seen[text] = true
                k.problems:add("gear", "reward mark", text)
            end
            show(nil)
            return
        end
        if pick == nil and why == RM.WHY.none then
            local okC, coin = pcall(RM.Coin, ctx.client)
            if okC and coin ~= nil then return show(coin, "coin") end
        end
        show(pick)
    end

    -- RM-2: fewer than 2 choices read - nothing to choose between, so no
    -- repeat. Not read (nil, or the read raised) is not "few": it repeats.
    local function fewChoices()
        local okC, list = pcall(ctx.client.questChoices)
        return okC and type(list) == "table" and #list < 2
    end

    -- G14 probe (RM-1): each reward button's own number and kind, saved
    -- once per reward window in account RM.PROBE_PATH, so a capture says
    -- whether choice i is button i. It changes no mark. A read that is
    -- absent or raises saves nothing.
    local function probe()
        if type(ctx.client.rewardButtons) ~= "function" then return end
        local okR, rows = pcall(ctx.client.rewardButtons)
        if not okR then return end
        local old = ctx.store:get("account", RM.PROBE_PATH)
        local seen = 0
        if type(old) == "table" and type(old.seen) == "number" then seen = old.seen end
        local record = { seen = seen + 1, found = type(rows) == "table" }
        if type(rows) == "table" then
            record.rows = {}
            for i = 1, math.min(#rows, 10) do
                local r = type(rows[i]) == "table" and rows[i] or {}
                record.rows[i] = { index = r.index, id = r.id, kind = r.kind }
            end
        end
        ctx.store:set("account", RM.PROBE_PATH, record)
    end

    local function close()
        open = false
        turnIn, askedNow = false, false
        if tick then tick() end
        tick = nil
        if ctx then show(nil) end
    end

    k:Module({
        name = RM.NAME,
        needs = { "client", "settings", "bus", "sched", "store" },
        settings = { {
            key = RM.SETTING, scope = "account", type = "bool", default = true,
            label = "Mark the best quest reward",
            help = "When a quest offers a choice of rewards, mark the biggest upgrade for your role."
                .. " When none is an upgrade, a coin marks the one that sells for the most."
                .. " You pick; it takes nothing.",
            group = "gear", synonyms = { "reward", "quest", "choice", "mark", "upgrade" },
        } },
        provides = { Marked = api.marked, Errors = api.errors, Board = api.board },
        start = function(c)
            ctx = c
            -- The repeat starts once 2 or more choices are read (LF-1): a
            -- count read late, on an item's data arriving, starts it too.
            local function repeatIfMany()
                if open and not tick and not fewChoices() then tick = c.sched:every(RM.NAME, RM.TICK, update) end
            end
            -- P-QOL: the offer (detail) as well as the turn-in, as Flow did.
            local function opened()
                open = true
                local okP, why = pcall(probe)
                if not okP and not seen[tostring(why)] then
                    seen[tostring(why)] = true
                    k.problems:add("gear", "reward buttons probe", tostring(why))
                end
                update()
                repeatIfMany()
            end
            c.bus:on(RM.NAME, "QUEST_COMPLETE", function()
                turnIn, askedNow = true, false
                opened()
            end)
            c.bus:on(RM.NAME, "QUEST_DETAIL", opened)
            c.bus:on(RM.NAME, "GET_ITEM_INFO_RECEIVED", function()
                if not open or tick then return end
                update()
                repeatIfMany()
            end)
            c.bus:on(RM.NAME, "QUEST_FINISHED", close)
            c.bus:on(RM.NAME, "QUEST_ACCEPTED", close)
        end,
        stop = function() close() end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.gearRewardMark = RM.Declare(ns)
