local _, ns = ...

-- Tests for the gear verdict on the game's item tooltip, as the player
-- reads it (fix-gearverdict, owner screenshot 2026-12-02 ~21:13 PST): ONE
-- verdict per item, answering for the role you are in, from one
-- computation. The fixture mirrors the screenshot: a pair of cloth mittens
-- held up to the mail gloves worn, scored by a pack with three roles --
-- worse for damage (-9.8) and for tanking (-7.3), an upgrade for healing
-- (+2.9). The old composition printed all three verdicts, a score line and
-- a vs line for this one item, and the tank comparison appeared twice, so
-- two computations that disagreed had somewhere to contradict each other
-- (the screenshot's -7.3 verdict beside a +7.3 vs entry). These tests fail
-- before the fix: the hover adds five lines, not one.
--
-- The fake client is shaped as in Tests/Gear/TooltipModule.lua: hand-made
-- reads, the item-tooltip hook replaced, c.hover(link) playing the game
-- filling a tooltip and returning what was added.

local M = ns.GearTooltipModule
local tests = {}

local STR, STA = "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_STAMINA_SHORT"
local ARM, HEAL = "RESISTANCE0_NAME", "ITEM_MOD_SPELL_HEALING_DONE_SHORT"
local MITTENS, GLOVES = "item:101", "item:102"

local function packs()
    return { SHAMAN = {
        weights = {
            dps = { evidence = "first guess", values = { [STR] = 1, [STA] = 0.35, [ARM] = 0.07 } },
            heal = { evidence = "first guess", values = { [HEAL] = 0.7, [STA] = 0.25, [ARM] = 0.05 } },
            tank = { evidence = "first guess", values = { [ARM] = 0.1, [STA] = 0.5, [STR] = 0.1 } },
        },
        proficiency = { evidence = "first guess", [4] = { [1] = true } },
    } }
end

-- opts.account / opts.char: the saved tables the kernel's store reads.
local function client(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {})
    c.setSaved(ns.id.charDB, opts.char or {})
    c.setClass("SHAMAN")
    c.setItem(MITTENS, { kind = "INVTYPE_HAND", stats = { [ARM] = 26, [STA] = 6, [HEAL] = 9 } })
    c.setItem(GLOVES, { kind = "INVTYPE_HAND", stats = { [ARM] = 114, [STR] = 5, [STA] = 2 } })
    c.setWorn(10, GLOVES)
    local types = { [MITTENS] = { 4, 1, 1 }, [GLOVES] = { 4, 3, 1 } }
    c.unmet = { [MITTENS] = {}, [GLOVES] = {} }
    local gear = c.gear
    c.gear = function(link)
        local g = gear(link)
        local ty = types[link]
        if ty then g.classID, g.subclassID, g.minLevel = ty[1], ty[2], ty[3] end
        if c.unmet[link] ~= nil then g.unmet = c.unmet[link] end
        return g
    end
    c.myLevel = 10
    c.level = function() return c.myLevel end
    c.hooks, c.cancelled = {}, 0
    c.onItemTooltip = function(fn)
        c.hooks[#c.hooks + 1] = fn
        return function()
            c.cancelled = c.cancelled + 1
            for i = #c.hooks, 1, -1 do
                if c.hooks[i] == fn then table.remove(c.hooks, i) end
            end
        end
    end
    c.hover = function(link)
        local added = {}
        for i = 1, #c.hooks do
            c.hooks[i](link, function(text, r, g, b) added[#added + 1] = { text = text, r = r, g = g, b = b } end)
        end
        return added
    end
    return c
end

local function start(c)
    local k = ns.Kernel({}, c)
    local api = M.Declare(k, packs())
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, api
end

local function texts(added)
    local out = {}
    for i = 1, #added do out[i] = added[i].text end
    return out
end

tests["gear verdict: one line only - an upgrade for a kept other role folds into a keep line"] = function(t)
    local c = client()
    start(c)
    local added = texts(c.hover(MITTENS))
    t.eq(added, { "Keep: better for heal (+2.9)" },
        "one verdict for the item, not one per role with a score dump: " .. table.concat(added, " | "))
    for i = 1, #added do
        t.ok(added[i]:find("tank", 1, true) == nil, "the tank comparison is not presented at all: " .. added[i])
        t.ok(added[i]:sub(1, 6) ~= "Score ", "no score line: " .. added[i])
        t.ok(added[i]:sub(1, 3) ~= "vs ", "no vs line: " .. added[i])
    end
end

-- Through the whole add-on (ns.offline.addon) and the real tooltip entry
-- point, as in Tests/E2E/GearTooltipScore.lua: the unit harness above
-- cannot save spec.role (its row is another module's), so the chosen-role
-- case is played here with the real Warrior pack (dps Strength 1.0,
-- Stamina 0.35; tank Stamina 1.0, Strength 0.6): the worn helm (2 Stamina,
-- 2 Strength) scores 2.7 dps / 3.2 tank, the strength helm (10 Strength)
-- 10 / 6, so for a tank the gain is +2.8.
tests["gear verdict: the role you are in answers when the item is an upgrade for it"] = function(t)
    local STA, STR = "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_STRENGTH_SHORT"
    local function helm(stats)
        return { kind = "INVTYPE_HEAD", stats = stats, classID = 4, subclassID = 3, minLevel = 1, unmet = {} }
    end
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, { settings = { spec = { role = "tank" } } })
    c.setClass("WARRIOR")
    c.setLevel(10)
    c.setDualWield(false)
    c.setWeaponSkills({ "Swords", "Defense" })
    c.setItem("item:201", helm({ [STA] = 2, [STR] = 2 }))
    c.setItem("item:202", helm({ [STR] = 10 }))
    c.setWorn(1, "item:201")
    ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    local added = {}
    for _, a in ipairs(c.showItemTooltip("item:202")) do added[#added + 1] = a.text end
    t.eq(added, { "Upgrade for your head piece (+2.8, tank)" },
        "one line, for the role he is in: " .. table.concat(added, " | "))
end

tests["gear verdict: your own role's answer stands when the better role is not kept"] = function(t)
    local c = client({ account = { settings = { gear = { keepOffspec = false } } } })
    start(c)
    local added = texts(c.hover(MITTENS))
    t.eq(added, { "Not an upgrade for your hands (-9.8, dps)" })
    -- One computation feeds the verdict: the line on the tooltip is the
    -- verdict line for that same comparison, not a second computation.
    local lines = M.Lines(c, packs(), MITTENS, { role = "dps" })
    t.eq(added[1], lines and lines[1] and lines[1].text, "the same line the one comparison composes")
end

tests["gear verdict: hovering what you wear says so, once"] = function(t)
    local c = client()
    start(c)
    t.eq(texts(c.hover(GLOVES)), { "You're wearing this." })
end

tests["gear verdict: there is no gear score setting left to switch the dump back on"] = function(t)
    local c = client()
    local k = start(c)
    t.eq(M.SCORE_SETTING, nil, "the module no longer names a score setting")
    t.eq(k.settings:row("gear.tooltipScore"), nil, "and no such row is registered")
end

-- C-37's inputs are not the tooltip's: the reward board reads its verdicts
-- from GearVerdict directly, and they are the same after the fix as before.
tests["gear verdict: the reward board (C-37) reads the same verdicts as before"] = function(t)
    local c = client()
    c.setItem("item:103", { kind = "INVTYPE_FEET", stats = { [STA] = 1 } })
    c.setWorn(8, false)
    local gear = c.gear
    c.gear = function(link)
        local g = gear(link)
        if link == "item:103" then g.classID, g.subclassID, g.minLevel = 4, 1, 1; g.unmet = {} end
        return g
    end
    c.questChoices = function()
        return { { index = 1, link = MITTENS }, { index = 2, link = "item:103" } }
    end
    c.itemInfo = function() return { sellPrice = 100 } end
    local board = ns.GearRewardMark.Board(c, packs(), nil)
    t.eq(type(board), "table", "the board was built")
    if type(board) ~= "table" then return end
    t.eq(board.roles, { "dps", "heal", "tank" })
    t.eq(board.choices[1].roles, { dps = "worse", heal = "upgrade", tank = "worse" },
        "the mittens' verdict per role, as the board always read them")
end

return tests
