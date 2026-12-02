local _, ns = ...
-- C-37 (the drawing half): the badge row on each quest reward choice.
-- The data is Gear/RewardMark.lua's board (ns.use("gearRewardMark").
-- Board(): each choice's verdict for each of your class's roles, the
-- best to sell, the best for you); the drawing is UI/RewardBadges.lua:
-- a pure layout (board -> the rows for client.markRewardBadges) and a
-- module that follows the reward window as RewardMark's own mark does
-- (QUEST_DETAIL / QUEST_COMPLETE, a one-second tick while the window
-- is open, {} handed when it closes so the old single mark works
-- again). The look: MUSE-TO-CLAUDE-C32-C37-LOOKS.md as agreed; the
-- client call: CLAUDE-TO-MUSE-C37-CLIENT-CALL-READY.md. Fake client
-- throughout (c.rewardBadges() is the call's record). Not seen in game.

local RB = ns.RewardBadges
local COLOR = ns.KitTheme.color

-- The cannot-use rim's grey is the settled C-37 look's own (the look
-- doc: "faded to half strength with a grey rim"). It is pinned here
-- as a literal: it was the kit edge's value before the modern chrome
-- recoloured the edge to the window border navy, and the badge keeps
-- this grey whatever the border does.
local GREY = { 0.4, 0.4, 0.4, 1 }

local tests = {}

-- A badge as the fake records it: role, rim, alpha (no icon: the
-- drawing hands the role key over and the client picks the picture).
local function badge(role, rim, alpha)
    return { role = role, rim = { rim[1], rim[2], rim[3], rim[4] }, alpha = alpha }
end

-- The spec badge as the layout hands it over (see the spec-badge
-- tests below): the suiting spec's role key, a gold rim, full
-- strength, and the spec field.
local function specBadge(role)
    return { role = role, rim = { COLOR.gold[1], COLOR.gold[2], COLOR.gold[3], COLOR.gold[4] }, alpha = 1, spec = true }
end

-- The layout, on made-up boards -------------------------------------

tests["reward badges layout: one badge per role, in the board's role order, with the client's role keys"] = function(t)
    local board = {
        roles = { "tank", "heal", "dps" }, chosen = "heal",
        choices = { { index = 1, roles = { tank = "same", heal = "upgrade", dps = "worse" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1], {
        badge("tank", COLOR.edge, 0.75),
        badge("heal", COLOR.good, 1),
        badge("dps", COLOR.bad, 0.75),
        specBadge("heal"),
    }, "badges in the board's role order, keyed as the client names them, the spec badge after them")
end

tests["reward badges layout: a role the client has no key for draws no badge"] = function(t)
    local board = {
        roles = { "dps", "odd" }, chosen = "dps",
        choices = { { index = 1, roles = { dps = "upgrade", odd = "upgrade" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1], { badge("dps", COLOR.good, 1), specBadge("dps") }, "only the known role, and its spec badge")
end

tests["reward badges layout: the rims are the theme's verdict colours"] = function(t)
    local board = {
        roles = { "dps" }, chosen = nil,
        choices = {
            { index = 1, roles = { dps = "upgrade" } },
            { index = 2, roles = { dps = "worse" } },
            { index = 3, roles = { dps = "same" } },
        },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1][1].rim, COLOR.good, "upgrade: the good rim")
    t.eq(rows[2][1].rim, COLOR.bad, "worse: the bad rim")
    t.eq(rows[3][1].rim, COLOR.edge, "same: the plain rim, no verdict colour")
    t.eq(rows[1][1].alpha, 0.75, "no role chosen: every badge at the other-role strength")
end

tests["reward badges layout: the chosen role is full strength, the others 0.75"] = function(t)
    local board = {
        roles = { "dps", "tank" }, chosen = "tank",
        choices = { { index = 1, roles = { dps = "upgrade", tank = "upgrade" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1][1].alpha, 0.75, "not your role")
    t.eq(rows[1][2].alpha, 1, "your role")
end

tests["reward badges layout: cannot use is half strength with a grey rim, even for your own role"] = function(t)
    local board = {
        roles = { "dps", "tank" }, chosen = "dps",
        choices = { { index = 1, roles = { dps = "cannot", tank = "cannot" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1], {
        badge("dps", GREY, 0.5),
        badge("tank", GREY, 0.5),
    }, "the half-strength rule wins over the chosen-role rule")
end

tests["reward badges layout: the cannot-use rim is the settled grey, not the theme's edge colour"] = function(t)
    local board = {
        roles = { "dps" }, chosen = "dps",
        choices = { { index = 1, roles = { dps = "cannot" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1][1].rim, { 0.4, 0.4, 0.4, 1 },
        "the cannot-use rim is the grey the settled look shipped with, pinned as a value")
    t.eq(rows[1][1].alpha, 0.5, "and the badge is still faded to half strength")
end

tests["reward badges layout: not gear and verdicts not read draw no badge"] = function(t)
    local board = {
        roles = { "dps", "tank" }, chosen = "dps",
        choices = {
            { index = 1, roles = { dps = "notGear", tank = "notGear" } },
            { index = 2, roles = { dps = "upgrade" } }, -- tank not read yet
            { index = 3, roles = {} },
        },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1], nil, "not gear: no row")
    t.eq(rows[2], { badge("dps", COLOR.good, 1), specBadge("dps") }, "only the role with a verdict, and its spec badge")
    t.eq(rows[3], nil, "nothing read: no row")
end

tests["reward badges layout: the coin on the best to sell, the best mark on the best, both on one choice"] = function(t)
    local board = {
        roles = { "dps" }, chosen = "dps", bestSell = 2, best = 2,
        choices = {
            { index = 1, roles = { dps = "worse" } },
            { index = 2, roles = { dps = "notGear" } },
        },
    }
    local rows = RB.Rows(board)
    t.eq(rows[2], { coin = true, best = true }, "one choice can carry both marks and no badge")
    t.eq(rows[1].coin, nil)
    t.eq(rows[1].best, nil)

    local apart = {
        roles = { "dps" }, chosen = "dps", bestSell = 1, best = 2,
        choices = {
            { index = 1, roles = { dps = "worse" } },
            { index = 2, roles = { dps = "upgrade" } },
        },
    }
    local rows2 = RB.Rows(apart)
    t.eq(rows2[1].coin, true, "the coin on the best to sell")
    t.eq(rows2[1].best, nil)
    t.eq(rows2[2].best, true, "the best mark on the best for you")
    t.eq(rows2[2].coin, nil)
end

tests["reward badges layout: rows are keyed by the choice's own index"] = function(t)
    local board = {
        roles = { "dps" }, chosen = "dps",
        choices = {
            { index = 2, roles = { dps = "upgrade" } },
            { index = 5, roles = { dps = "worse" } },
        },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1], nil)
    t.eq(rows[2], { badge("dps", COLOR.good, 1), specBadge("dps") })
    t.eq(rows[5], { badge("dps", COLOR.bad, 1) })
end

-- The spec badge (C-37 follow-on): one added badge per choice that
-- names the spec the reward suits -- a role whose verdict on the
-- board is "upgrade" -- drawn after the role badges in the same row,
-- with a gold rim (the coin's colour family: the one it is for) at
-- full strength and a spec field marking it off from a verdict badge.
-- The row the client draws has four slots (c.markRewardBadges,
-- widened from three in the same batch as this badge), so a
-- three-role class's role badges and the spec badge fit together;
-- RB.SLOTS mirrors that count and caps the row at it.
tests["reward badges layout: the client's row has four slots"] = function(t)
    t.eq(RB.SLOTS, 4, "RB.SLOTS mirrors the four slots of c.markRewardBadges' row")
end

tests["reward badges layout: the spec badge names the spec the choice suits, after the role badges"] = function(t)
    local board = {
        roles = { "dps", "tank" }, chosen = "dps",
        choices = { { index = 1, roles = { dps = "upgrade", tank = "worse" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1], {
        badge("dps", COLOR.good, 1),
        badge("tank", COLOR.bad, 0.75),
        specBadge("dps"),
    }, "the suiting spec's badge last, in the same role key")
end

tests["reward badges layout: the chosen spec wins when more than one spec suits"] = function(t)
    local board = {
        roles = { "tank", "dps" }, chosen = "dps",
        choices = { { index = 1, roles = { tank = "upgrade", dps = "upgrade" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1][3], specBadge("dps"), "your spec, not the board's first")
end

tests["reward badges layout: no chosen spec - the first suiting spec in the board's order"] = function(t)
    local board = {
        roles = { "tank", "dps" }, chosen = nil,
        choices = { { index = 1, roles = { tank = "upgrade", dps = "upgrade" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1][3], specBadge("tank"), "the board's role order decides")
end

tests["reward badges layout: no spec badge when no spec is upgraded by the choice"] = function(t)
    local board = {
        roles = { "dps", "tank" }, chosen = "dps",
        choices = {
            { index = 1, roles = { dps = "worse", tank = "same" } },
            { index = 2, roles = { dps = "cannot", tank = "cannot" } },
        },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1], { badge("dps", COLOR.bad, 1), badge("tank", COLOR.edge, 0.75) }, "worse and same suit no spec")
    t.eq(rows[2], { badge("dps", GREY, 0.5), badge("tank", GREY, 0.5) }, "cannot suits no spec")
end

tests["reward badges layout: the spec badge leaves the coin and the best mark where they were"] = function(t)
    local board = {
        roles = { "dps" }, chosen = "dps", bestSell = 1, best = 1,
        choices = { { index = 1, roles = { dps = "upgrade" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1], { badge("dps", COLOR.good, 1), specBadge("dps"), coin = true, best = true },
        "the spec badge joins the row; both marks stay on the choice")
end

tests["reward badges layout: a full row of role badges still carries the spec badge in the fourth slot"] = function(t)
    local board = {
        roles = { "dps", "heal", "tank" }, chosen = "tank",
        choices = { { index = 1, roles = { dps = "worse", heal = "same", tank = "upgrade" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1], {
        badge("dps", COLOR.bad, 0.75),
        badge("heal", COLOR.edge, 0.75),
        badge("tank", COLOR.good, 1),
        specBadge("tank"),
    }, "three role badges fill the first three slots; the spec badge takes the fourth")
end

tests["reward badges layout: a role that draws no badge leaves room for the spec badge"] = function(t)
    local board = {
        roles = { "dps", "heal", "tank" }, chosen = "dps",
        choices = { { index = 1, roles = { dps = "upgrade", heal = "notGear", tank = "worse" } } },
    }
    local rows = RB.Rows(board)
    t.eq(rows[1], {
        badge("dps", COLOR.good, 1),
        badge("tank", COLOR.bad, 0.75),
        specBadge("dps"),
    }, "two role badges drawn, the spec badge takes a free slot")
end

tests["reward badges layout: no board, no rows"] = function(t)
    t.eq(RB.Rows(nil), {})
    t.eq(RB.Rows({}), {})
    t.eq(RB.Rows({ roles = { "dps" }, choices = {} }), {})
    t.eq(RB.Rows("board"), {})
end

-- The follow, on the whole add-on -----------------------------------

local STA, STR = "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_STRENGTH_SHORT"
local WORN, TOUGH, STRONG, WEAK, CANNOT, NOTGEAR = "item:21", "item:22", "item:23", "item:24", "item:25", "item:26"

local function helm(stats, extra)
    local g = { kind = "INVTYPE_HEAD", stats = stats, classID = 4, subclassID = 3, minLevel = 1, unmet = {} }
    if extra then for k, v in pairs(extra) do g[k] = v end end
    return g
end

local function choices(...)
    local out = {}
    for i, link in ipairs({ ... }) do out[i] = { index = i, link = link } end
    return out
end

-- A warrior at level 10 wearing the WORN helm, role dps. The board
-- for (WEAK, STRONG, TOUGH, CANNOT, NOTGEAR), read from the data
-- module itself: WEAK worse for both roles; STRONG and TOUGH an
-- upgrade for both; CANNOT cannot for both (a level it cannot use);
-- NOTGEAR not gear for both; the best for dps is STRONG (2); the
-- best to sell is NOTGEAR (5, the highest price).
local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, { settings = { spec = { role = "dps" } } })
    c.setClass("WARRIOR")
    c.setLevel(10)
    c.setDualWield(false)
    c.setItem(WORN, helm({ [STA] = 2, [STR] = 2 }))
    c.setItem(TOUGH, helm({ [STA] = 10 }))
    c.setItem(STRONG, helm({ [STR] = 10 }))
    c.setItem(WEAK, helm({ [STA] = 1 }))
    c.setItem(CANNOT, helm({ [STR] = 10 }, { unmet = { "Requires Level 99" } }))
    c.setItem(NOTGEAR, { classID = 15 })
    c.setWorn(1, WORN)
    c.setItemInfo({ [22] = { sellPrice = 40 }, [23] = { sellPrice = 90 }, [24] = { sellPrice = 15 },
        [25] = { sellPrice = 50 }, [26] = { sellPrice = 200 } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function later(c) c.advance(2, 4) end

-- A row as the fake records it: the badges, and coin / best always
-- present (false when not asked for).
local function recRow(badges, coin, best)
    local r = { coin = coin == true, best = best == true }
    for i, b in ipairs(badges) do r[i] = b end
    return r
end

-- The spec badge as the fake records it: the fake's copy of a badge
-- carries the spec field through, as it does icon (the lead's
-- ClientFake change lands in the same batch as this re-cut).
-- STRONG and TOUGH are upgrades for both roles and the chosen role
-- is dps, so each carries the gold dps spec badge after its role
-- badges.
local function drawnRows()
    return {
        [1] = recRow({ badge("dps", COLOR.bad, 1), badge("tank", COLOR.bad, 0.75) }),
        [2] = recRow({ badge("dps", COLOR.good, 1), badge("tank", COLOR.good, 0.75), specBadge("dps") }, false, true),
        [3] = recRow({ badge("dps", COLOR.good, 1), badge("tank", COLOR.good, 0.75), specBadge("dps") }),
        [4] = recRow({ badge("dps", GREY, 0.5), badge("tank", GREY, 0.5) }),
        [5] = recRow({}, true),
    }
end

tests["reward badges: the board is drawn on the turn-in window"] = function(t)
    local c = boot()
    c.setQuestChoices(choices(WEAK, STRONG, TOUGH, CANNOT, NOTGEAR))
    c.fire("QUEST_COMPLETE")
    t.eq(c.rewardBadges(), drawnRows(), "one row per choice, from the board")
    t.eq(c.rewardMarked(), 2, "the data module's own mark is still asked for")
    later(c)
    t.eq(c.rewardBadges(), drawnRows(), "and stays drawn while the window is open")
end

tests["reward badges: the offer window draws them too; closing hands back empty rows"] = function(t)
    local c = boot()
    c.setQuestChoices(choices(WEAK, STRONG, TOUGH, CANNOT, NOTGEAR))
    c.fire("QUEST_DETAIL")
    t.eq(c.rewardBadges(), drawnRows(), "drawn on the offer")
    c.fire("QUEST_FINISHED")
    t.eq(c.rewardBadges(), {}, "empty rows on close: the old single mark works again")
    later(c)
    t.eq(c.rewardBadges(), {}, "and stays empty")
end

tests["reward badges: accepting the quest closes them too"] = function(t)
    local c = boot()
    c.setQuestChoices(choices(WEAK, STRONG))
    c.fire("QUEST_DETAIL")
    t.ok(next(c.rewardBadges()) ~= nil, "drawn on the offer")
    c.fire("QUEST_ACCEPTED", 1, 101)
    t.eq(c.rewardBadges(), {}, "empty rows on accept")
end

tests["reward badges: the mark's setting off - no badges"] = function(t)
    local c, addon = boot()
    addon.settings:set("gear.rewardMark", false)
    c.setQuestChoices(choices(WEAK, STRONG, TOUGH, CANNOT, NOTGEAR))
    c.fire("QUEST_COMPLETE")
    later(c)
    t.eq(c.rewardBadges(), {}, "the badges follow the reward mark's setting")
end

tests["reward badges: no window or too few choices - no badges"] = function(t)
    local c = boot()
    c.setQuestChoices(nil)
    c.fire("QUEST_COMPLETE")
    later(c)
    t.eq(c.rewardBadges(), {}, "the choices not read")
    c.fire("QUEST_FINISHED")
    c.setQuestChoices(choices(WEAK))
    c.fire("QUEST_COMPLETE")
    later(c)
    t.eq(c.rewardBadges(), {}, "one choice: no board, no badges")
    c.fire("QUEST_FINISHED")
end

tests["reward badges: a choice read late joins the rows"] = function(t)
    local c = boot()
    c.setQuestChoices({ { index = 1, link = WEAK }, { index = 2 } }) -- the link not given yet
    c.fire("QUEST_COMPLETE")
    t.eq(c.rewardBadges()[2], nil, "nothing for a choice not read")
    c.setQuestChoices(choices(WEAK, STRONG))
    later(c)
    -- Two choices only: STRONG is both the best for dps and the best
    -- to sell (90 against 15, every price read), so both marks land.
    t.eq(c.rewardBadges()[2], recRow({ badge("dps", COLOR.good, 1), badge("tank", COLOR.good, 0.75), specBadge("dps") }, true, true),
        "drawn once its item is read, the spec badge with it")
end

return tests
