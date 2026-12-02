local _, ns = ...

-- RewardBadges (FLOW-PARITY C-37, the drawing half): a row of small
-- role badges on each quest reward choice in the NPC dialog, the
-- best-to-sell coin and the best-choice mark. The data is
-- Gear/RewardMark.lua's board (ns.use("gearRewardMark").Board()):
-- for each choice, its verdict for each of your class's roles, the
-- best to sell and the best for you. This file turns a board into
-- the rows of client.markRewardBadges(rows) and follows the reward
-- window as RewardMark's own mark does. Look only: nothing here
-- takes a reward, completes a quest or clicks anything.
--
-- The look (MUSE-TO-CLAUDE-C32-C37-LOOKS.md, agreed as written):
-- one badge per role the choice serves, in the board's role order,
-- under the reward's name (the client places the row; never over
-- the icon). The badge is the game's own role picture, picked by
-- the client from the role key handed over; its 1px rim carries
-- the role's verdict from the kit theme (UI/Kit/Theme.lua):
-- upgrade = good, worse = bad, same = the plain edge rim. Cannot
-- use is not a rim colour: the badge is faded to half strength
-- with a grey rim (GREY_RIM below — the badge look's own grey,
-- not the theme's edge), so the state reads without the verdict
-- colours. The role you are playing draws at full strength, the
-- other roles at 0.75; a cannot badge is at 0.5 whichever role it
-- is — the half-strength rule wins. The coin sits on the board's
-- bestSell choice, the best mark on its best choice; both may land
-- on one choice. The dialog only, never the quest log: the client
-- call reaches only the dialog's reward buttons.
--
-- The board's roles are the class pack's role words, which are the
-- client's own keys already (Rotation/Role.lua's Ro.WORDS is keyed
-- by them): RB.ROLE_KEY maps each by meaning — dps to "dps", heal
-- to "heal", tank to "tank" — and a role with no key gets no badge
-- (the client would draw nothing for it).
--
-- The spec badge (C-37 follow-on; the lead's lanes-closed note:
-- the spec-per-reward read was already on the board): one added
-- badge per choice naming the spec the reward suits — a role whose
-- verdict on the same board is "upgrade"; the role you are playing
-- when it is one of them, else the first in the board's role order.
-- No upgrade for any role: no spec badge (a "same" or "worse" suits
-- no spec). It is drawn from the same call the badges already draw
-- from, ns.use("gearRewardMark").Board(): the choice's index is
-- the row identity, its roles map is the per-spec verdicts. The
-- badge goes in the same row, after the role badges — beside them,
-- in the next slot of the row under the reward's name, clear of
-- the coin (the button's top right) and the best mark (its top
-- left). It carries the spec's own role key (the client picks the
-- art, as for a role badge; the board carries no icon path and
-- none is invented), a gold rim — the theme's coin colour, "the
-- one it is for", apart from the verdict rims — full strength, and
-- a spec field marking it off from a verdict badge. The client's
-- row draws four slots (c.markRewardBadges' BADGES, widened from
-- three in the same batch as this badge), so a three-role class's
-- role badges and the spec badge fit together; RB.SLOTS mirrors
-- that count and caps the row at it. It follows the badges' own
-- setting (gear.rewardMark): no switch of its own.
--
-- The follow mirrors Gear/RewardMark.lua's: on QUEST_DETAIL (the
-- offer) and QUEST_COMPLETE (the turn-in) the rows are handed over,
-- again every second while the window is open (an item loaded late
-- or a role changed moves the badges), and on GET_ITEM_INFO_RECEIVED
-- while open. QUEST_FINISHED and QUEST_ACCEPTED hand {} — which
-- hides every badge and mark here and lets RewardMark's single
-- mark (client.markRewardChoice, held off while the rows are not
-- empty) work again. The badges follow the mark's own setting
-- (gear.rewardMark): off, no badges, as no mark.
--
--   RewardBadges.Rows(board) -> the rows for client.markRewardBadges
--     ({} for no board); a pure layout.
--   RewardBadges.Declare(k) -> api; api.Refresh(), api.Errors()
--   ns.use(RewardBadges.NAME) -> { Refresh = api.Refresh,
--                                  Errors = api.Errors }
--
-- Not seen in game: the client's role art, name anchor and reward
-- button names are first guesses on 16001 (Core/Client.lua).

local RB = {}
ns.RewardBadges = RB

RB.NAME = "rewardBadges"
RB.SETTING = "gear.rewardMark" -- Gear/RewardMark.lua's RM.SETTING
RB.TICK = 1                     -- RewardMark's own tick, RM.TICK
RB.ALPHA_CHOSEN = 1
RB.ALPHA_OTHER = 0.75
RB.ALPHA_CANNOT = 0.5
RB.SLOTS = 4 -- the slots in the client's badge row (c.markRewardBadges)
RB.ROLE_KEY = { dps = "dps", heal = "heal", tank = "tank" }

-- The cannot-use rim's grey belongs to the settled badge look
-- (C-37, agreed 2026-12-01: the badge faded to half strength with
-- a grey rim). It does not follow the kit theme's edge colour:
-- that edge is the window border colour now (the modern chrome's
-- navy), and the badge keeps its own grey — the value the edge
-- itself held when the look shipped ({ 0.4, 0.4, 0.4, 1 }).
local GREY_RIM = { 0.4, 0.4, 0.4, 1 }

local function rimOf(color)
    return { color[1], color[2], color[3], color[4] }
end

-- One choice's badge for one role, or nil when the role draws none:
-- no client key for the role, or a verdict that says nothing
-- ("notGear", or the role absent from the choice: not read yet).
local function badgeFor(role, verdicts, chosen, color)
    if type(role) ~= "string" then return nil end
    local key = RB.ROLE_KEY[role]
    if key == nil then return nil end
    local verdict = verdicts[role]
    if verdict == "cannot" then
        return { role = key, rim = rimOf(GREY_RIM), alpha = RB.ALPHA_CANNOT }
    end
    local rim = nil
    if verdict == "upgrade" then rim = color.good end
    if verdict == "worse" then rim = color.bad end
    if verdict == "same" then rim = color.edge end
    if rim == nil then return nil end
    local alpha = RB.ALPHA_OTHER
    if role == chosen then alpha = RB.ALPHA_CHOSEN end
    return { role = key, rim = rimOf(rim), alpha = alpha }
end

-- The spec a choice suits, or nil: a role whose verdict is
-- "upgrade" and which the client has a key for. The chosen role
-- wins when it is one of them; else the first in the board's order.
local function specFor(roles, verdicts, chosen)
    local first = nil
    for r = 1, #roles do
        local role = roles[r]
        if type(role) == "string" and RB.ROLE_KEY[role] ~= nil and verdicts[role] == "upgrade" then
            if role == chosen then return role end
            if first == nil then first = role end
        end
    end
    return first
end

-- The rows for client.markRewardBadges, from a board: keyed by the
-- choice's own index; a choice that shows nothing (no badge, no
-- coin, no best mark) is left out, which hides what it had.
function RB.Rows(board)
    local rows = {}
    if type(board) ~= "table" then return rows end
    if type(board.choices) ~= "table" then return rows end
    local color = ns.KitTheme.color
    local roles = board.roles
    if type(roles) ~= "table" then roles = {} end
    for i = 1, #board.choices do
        local choice = board.choices[i]
        if type(choice) == "table" and type(choice.index) == "number" then
            local verdicts = choice.roles
            if type(verdicts) ~= "table" then verdicts = {} end
            local row = {}
            for r = 1, #roles do
                local badge = badgeFor(roles[r], verdicts, board.chosen, color)
                if badge ~= nil then row[#row + 1] = badge end
            end
            local spec = specFor(roles, verdicts, board.chosen)
            if spec ~= nil and #row < RB.SLOTS then
                row[#row + 1] = { role = RB.ROLE_KEY[spec], rim = rimOf(color.gold), alpha = RB.ALPHA_CHOSEN, spec = true }
            end
            if board.bestSell == choice.index then row.coin = true end
            if board.best == choice.index then row.best = true end
            if #row > 0 or row.coin == true or row.best == true then
                rows[choice.index] = row
            end
        end
    end
    return rows
end

function RB.Declare(k)
    local api = {}
    local ctx, open, tick, errors = nil, false, nil, 0
    local seen = {}
    function api.errors() return errors end

    local function board()
        if type(k) ~= "table" or type(k.use) ~= "function" then return nil end
        local rm = k.use("gearRewardMark")
        if type(rm) ~= "table" or type(rm.Board) ~= "function" then return nil end
        local ok, b = pcall(rm.Board)
        if ok and type(b) == "table" then return b end
        return nil
    end

    local function hand(rows)
        if ctx == nil then return end
        local c = ctx.client
        if type(c) ~= "table" or type(c.markRewardBadges) ~= "function" then return end
        local ok, err = pcall(c.markRewardBadges, rows)
        if not ok then
            errors = errors + 1
            local text = tostring(err)
            if not seen[text] then
                seen[text] = true
                k.problems:add("gear", "reward badges", text)
            end
        end
    end

    local function update()
        if not open or ctx == nil then return end
        if ctx.settings:get(RB.SETTING) ~= true then
            hand({})
            return
        end
        hand(RB.Rows(board()))
    end
    function api.refresh() update() end

    local function close()
        open = false
        if tick then tick() end
        tick = nil
        if ctx ~= nil then hand({}) end
    end

    k:Module({
        name = RB.NAME,
        needs = { "client", "settings", "bus", "sched" },
        provides = { Refresh = api.refresh, Errors = api.errors },
        start = function(c)
            ctx = c
            local function opened()
                open = true
                update()
                if not tick then tick = c.sched:every(RB.NAME, RB.TICK, update) end
            end
            c.bus:on(RB.NAME, "QUEST_COMPLETE", opened)
            c.bus:on(RB.NAME, "QUEST_DETAIL", opened)
            c.bus:on(RB.NAME, "GET_ITEM_INFO_RECEIVED", function()
                if open then update() end
            end)
            c.bus:on(RB.NAME, "QUEST_FINISHED", close)
            c.bus:on(RB.NAME, "QUEST_ACCEPTED", close)
        end,
        stop = function() close() end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.rewardBadges = RB.Declare(ns)
