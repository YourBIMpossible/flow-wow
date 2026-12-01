local _, ns = ...
-- FLOW-PARITY E-46 (lead section 1106; Zen-3's PLAN E-46, from-zen RESULTS
-- ~:13283-13290; Flow Modules/Items/Reagents.lua b657e6e5:1-25 remembers
-- every recipe window's reagents and all its keep rules use them): a
-- reagent of a recipe the player's own profession window showed
-- (char learned.facts.recipeBook, Items/RecipeBook.lua) is kept everywhere
-- the keep-or-sell rule is asked, not only on the bag icon: the sell list,
-- the item tooltip and the loot note agree. ns.Materials.Context merges the
-- recipe book, then the profession plan, then gathered goods. A reagent the
-- plan does not name (a recipe the plan does not make) was kept on the bag
-- icon and offered in the sell list. Loaded the way the game loads it
-- (ns.offline.addon) on a fake client; made-up items. Not tested in game.
-- Fails before: the sell list, the tip and the loot note read only the plan.
local tests = {}

local PLANNED, OLD = "Test Mixture", "Old Bandage"
local MAT, REAGENT = 7600, 7601
local LINK = "|cff9d9d9d|Hitem:7601::::::::20:::::|h[Spool of Thread]|h|r"

-- opts.noBook: no recipe book at all
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    local book = {
        [PLANNED] = { profession = "Tailoring", makes = 8100, mats = { [MAT] = 1 } },
        [OLD] = { profession = "Tailoring", makes = 8101, mats = { [REAGENT] = 1 } },
    }
    if opts.noBook then book = nil end
    c.setSaved(ns.id.charDB, { learned = {
        facts = { profSkill = { Tailoring = { skill = 50, max = 75 } }, recipeBook = book },
        -- Only the planned recipe has a colour: the plan does not make OLD.
        recipeColors = { [PLANNED] = { optimal = { lo = 45, hi = 60 } } },
    } })
    c.setZone(1, 1411); c.setFaction("Horde"); c.setFacing(0)
    c.setPosition(1411, 0.5, 0.5); c.setMapSize(1411, 1000, 500); c.setMapCont(1411, 1)
    c.setItemInfo({
        [MAT] = { name = "Test Dust", quality = 0, sellPrice = 5, classID = 7, subclassID = 11 },
        [REAGENT] = { name = "Spool of Thread", quality = 0, sellPrice = 3, classID = 7, subclassID = 11 },
    })
    c.setBagItems({ { item = MAT, count = 1 }, { item = REAGENT, count = 2 } })
    c.setProfessions({ "Tailoring" })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function named(steps, item)
    for _, s in ipairs(steps or {}) do
        if s.item == item then return true end
        if type(s.mats) == "table" then
            for _, m in ipairs(s.mats) do
                if m.item == item then return true end
            end
        end
    end
    return false
end

local function rowOf(rows, key)
    if type(rows) ~= "table" then return nil end
    for _, r in ipairs(rows) do
        if r.key == key then return r end
    end
    return nil
end

local function listing(c, addon)
    return ns.SellList.Listing(c, addon.store, nil, { status = ns.Reservations.NONE })
end

tests["book mats E-46 e2e: a known recipe's reagent the plan does not name is not on the sell list"] = function(t)
    local c, addon = start()
    t.ok(not named(addon.profPlan.plan("Tailoring"), REAGENT), "the plan does not name it (the case E-46 is about)")
    local l = listing(c, addon)
    t.eq(rowOf(l.list.rows, REAGENT), nil, "not on the sell list")
    local kept = rowOf(l.kept.rows, REAGENT)
    t.ok(kept ~= nil, "kept")
    t.eq(kept and kept.rule, "professionMaterial")
    t.eq(kept and kept.reason, "for Tailoring: " .. OLD, "the reason the player sees")
end

tests["book mats E-46 e2e: the tooltip keeps it and says why; the loot note does not call it junk"] = function(t)
    local c = start()
    local lines = {}
    for _, a in ipairs(c.showItemTooltip(LINK)) do lines[#lines + 1] = ns.ItemPresent.Plain(tostring(a.text)) end
    local all = table.concat(lines, " | ")
    t.ok(all:find("for Tailoring: " .. OLD, 1, true) ~= nil, "the tip says why it is kept: " .. all)
    c.setOwnLoot(function(line) if line == "loot thread" then return LINK, 1 end end)
    local from = #c.printed
    c.fire("CHAT_MSG_LOOT", "loot thread")
    t.eq(#c.printed, from, "no junk note for a kept reagent")
end

tests["book mats E-46 e2e: no recipe book: as before (the reagent is junk)"] = function(t)
    local c, addon = start({ noBook = true })
    local l = listing(c, addon)
    t.ok(rowOf(l.list.rows, REAGENT) ~= nil, "no book: on the sell list as before")
end

tests["book mats E-46 e2e: the bag icon still keeps it"] = function(t)
    local c, addon = start()
    local context = ns.BagMarks.Context(c, addon.store, addon.settings, nil, nil, nil)
    local d = ns.Disposition.Decide({ key = REAGENT, quality = 0, sellPrice = 3, classID = 7, name = "Spool of Thread" },
        context)
    t.eq(d.action, "keep")
    t.eq(d.rule, "professionMaterial")
end

-- -------------------------------------------------------------- pure
tests["book mats E-46: RB.Materials from the book; shared reagents, no mats and bad rows"] = function(t)
    local RB = ns.RecipeBook
    if type(RB.Materials) ~= "function" then return t.ok(false, "no RecipeBook.Materials") end
    local out = RB.Materials({
        ["B Recipe"] = { profession = "Tailoring", mats = { [2320] = 1, [2589] = 2 } },
        ["A Recipe"] = { profession = "First Aid", mats = { [2589] = 1 } },
        ["No Mats"] = { profession = "Tailoring", mats = {} },
        ["No Prof"] = { mats = { [1] = 1 } },
        ["Bad Mats"] = { profession = "Tailoring", mats = "x" },
        ["Bad Item"] = { profession = "Tailoring", mats = { ["not an item"] = 1 } },
        [5] = { profession = "Tailoring", mats = { [3] = 1 } },
        ["Junk"] = "x",
    })
    t.eq(out[2589], { { prof = "First Aid", what = "A Recipe" }, { prof = "Tailoring", what = "B Recipe" } },
        "a shared reagent: each use, by recipe name")
    t.eq(out[2320], { { prof = "Tailoring", what = "B Recipe" } })
    local n = 0
    for _ in pairs(out) do n = n + 1 end
    t.eq(n, 2, "nothing from the bad rows")
    t.eq(RB.Materials(nil), {})
    t.eq(RB.Materials("x"), {})
end

tests["book mats E-46: Materials.Merge: the book first, then the plan, then gathered; no use twice"] = function(t)
    local M = ns.Materials
    if type(M) ~= "table" or type(M.Merge) ~= "function" then return t.ok(false, "no Items/Materials.lua") end
    local book = { [1] = { { prof = "Tailoring", what = "Old Bandage" } }, [2] = { { prof = "Tailoring", what = "Shirt" } } }
    local plan = { [2] = { { prof = "Tailoring", what = "Shirt", need = 3 } }, [3] = { { prof = "Mining", what = "Bar" } } }
    local gathered = { [2] = { { prof = "Tailoring", what = "cloth", need = 0 } }, [4] = { { prof = "Skinning", what = "skins", need = 0 } } }
    local out = M.Merge(book, plan, gathered)
    t.eq(out[1], { { prof = "Tailoring", what = "Old Bandage" } })
    t.eq(out[2], { { prof = "Tailoring", what = "Shirt", need = 3 } }, "one Tailoring use, with the plan's need")
    t.eq(out[3], { { prof = "Mining", what = "Bar" } })
    t.eq(out[4], { { prof = "Skinning", what = "skins", need = 0 } })
    t.eq(book[2], { { prof = "Tailoring", what = "Shirt" } }, "the inputs are not changed")
    t.eq(M.Merge(nil, nil, nil), {})
end

return tests
