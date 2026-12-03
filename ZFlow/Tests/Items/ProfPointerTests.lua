local _, ns = ...

-- Tests for the profession POINTER selection (owner report, 2026-12-02:
-- a Gray Bear's tooltip said "First Aid needs Bruiseweed (0/11)" for a
-- recipe whose other materials he did not have and had no way to get:
-- the pointer named one ingredient of a step he could not finish).
--
-- The pointer surfaces -- the mob-tooltip line and nameplate marks
-- (UI/PlateQuests.lua, C-20), the purple echo and the minimap profession
-- dot (Nav/ProfFeed.lua's pick) -- share one selection, P.PointerPlan
-- (Items/ProfPlan.lua): the plan's steps, gated by the recipe's FULL
-- missing set (the same bags/bank/smelt accounting the plan's own steps
-- use; UI/ProfDock.lua shows that set in full, in the window, where it
-- belongs). The rules pinned here:
--   * a recipe he can already make beats one he must gather for;
--   * among gather-for recipes, the first whose missing set he can
--     actually COMPLETE wins: every missing material obtainable by him --
--     a node of a gathering profession HE holds (input.gatherKinds), or a
--     vendor price seen. The auction-house fallback of ProfSources.For
--     is not a way he can be sent: it names no price and no place;
--   * when no candidate's missing set is completable, the pointer names
--     no material at all (steps empty, why "no materials": the window
--     holds the full missing lists);
--   * P.Plan itself is untouched: the window and the sell protection
--     keep the whole story.
-- Pure: every recipe, item, price, node and vendor here is made up.
--
-- Red before the code: ns.ProfPlan.PointerPlan does not exist, and
-- ProfSources.For takes no notice of input.gatherKinds, so the pointer
-- tests fail and the source test sees a gather step it should not give.

local tests = {}

local function P() return ns.ProfPlan end
local function S() return ns.ProfSources end
local function PQ() return ns.PlateQuests end

-- Items: 3 Test Cloth, 4 Test Thread, 6 Testbloom (an herb), 7 Test
-- Spice, 8 Test Ribbon.
local NAMES = { [3] = "Test Cloth", [4] = "Test Thread", [6] = "Testbloom",
    [7] = "Test Spice", [8] = "Test Ribbon" }
-- What a vendor was seen charging: cloth, thread and ribbon can be
-- bought; bloom comes only from a node; spice from nowhere seen.
local VENDOR = { [3] = 30, [4] = 50, [8] = 20 }
-- The plan's own price read (candidate order): spice is cheap, so a
-- spice recipe sorts first among equals -- the trap these tests set.
local COST = { [3] = 10, [4] = 5, [6] = 8, [7] = 1, [8] = 40 }

local BLOOM_NODE = { kind = "Herb Gathering", node = "Testbloom", map = 1429, x = 0.6, y = 0.5 }
local HERB = { ["Herb Gathering"] = true }

local BOOK = {
    ["Test Patch"] = { profession = "Tailoring", makes = 53, mats = { [3] = 1 } },
    ["Test Charm"] = { profession = "Tailoring", makes = 55, mats = { [7] = 2 } },
    ["Test Wrap"] = { profession = "Tailoring", makes = 56, mats = { [6] = 3, [4] = 1 } },
    ["Test Ribbonwork"] = { profession = "Tailoring", makes = 57, mats = { [8] = 1, [7] = 1 } },
    ["Test Bloom Bandage"] = { profession = "Tailoring", makes = 58, mats = { [6] = 3 } },
}
local COLOURS = {}
for name in pairs(BOOK) do COLOURS[name] = { optimal = { lo = 45, hi = 50 } } end

local function input(over)
    local i = {
        prof = "Tailoring", skill = 50, max = 75,
        book = BOOK, colours = COLOURS,
        bags = {}, bank = {},
        price = function(item) return COST[item] end,
        name = function(item) return NAMES[item] end,
        here = { map = 1429, x = 0.5, y = 0.5 },
        nodes = { BLOOM_NODE },
        vendorPrice = function(item) return VENDOR[item] end,
        gatherKinds = HERB,
    }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

-- Only some recipes in the book.
local function only(...)
    local book, colours = {}, {}
    for _, name in ipairs({ ... }) do
        book[name] = BOOK[name]
        colours[name] = COLOURS[name]
    end
    return { book = book, colours = colours }
end

local MATERIAL_KINDS = { gather = true, buy_vendor = true, buy_auction = true, find_material = true }

local function materialSteps(steps)
    local out = {}
    for _, s in ipairs(steps or {}) do
        if type(s) == "table" and MATERIAL_KINDS[s.kind] then out[#out + 1] = s end
    end
    return out
end

local function namesItem(steps, item)
    for _, s in ipairs(steps or {}) do
        if type(s) == "table" and s.item == item then return true end
    end
    return false
end

local function guarded(t)
    if type(P()) ~= "table" or type(P().PointerPlan) ~= "function" then
        t.ok(false, "ProfPlan.PointerPlan")
        return false
    end
    return true
end

tests["prof pointer: the pointer plan exists beside the plan"] = function(t)
    t.eq(type(P()), "table", "ns.ProfPlan")
    if type(P()) ~= "table" then return end
    t.eq(type(P().PointerPlan), "function", "ProfPlan.PointerPlan")
end

tests["prof pointer: two materials missing, one with no way to get it: neither is named"] = function(t)
    if not guarded(t) then return end
    -- Ribbonwork needs ribbon (a vendor sells it) and spice (no node, no
    -- vendor, nothing seen). Gathering the ribbon finishes nothing.
    local inp = input(only("Test Ribbonwork"))
    local steps, why = P().PointerPlan(inp)
    t.eq(materialSteps(steps), {}, "no material step at all")
    t.eq(#steps, 0, "no steps: the pointer invents no direction")
    t.eq(why, "no materials", "the honest state, as the plan says it")
    t.ok(not namesItem(steps, 8), "the obtainable one is not named either")
    t.ok(not namesItem(steps, 7), "nor the unobtainable one")
    -- The full plan is untouched: it still names both, for the window.
    local full = P().Plan(inp)
    t.ok(namesItem(full, 8) and namesItem(full, 7), "P.Plan still tells the whole story")
end

tests["prof pointer: one material missing and obtainable at a vendor: it is named"] = function(t)
    if not guarded(t) then return end
    local steps = P().PointerPlan(input(only("Test Patch")))
    local mats = materialSteps(steps)
    t.eq(#mats, 1, "one material step")
    t.eq(mats[1] and mats[1].kind, "buy_vendor")
    t.eq(mats[1] and mats[1].item, 3, "the cloth")
    t.eq(mats[1] and mats[1].count, 1, "the units short for the craft")
    t.eq(steps[#steps] and steps[#steps].kind, "craft", "then the craft itself")
    t.eq(steps[#steps] and steps[#steps].recipe, "Test Patch")
end

tests["prof pointer: one material missing and gatherable by his own Herbalism: it is named"] = function(t)
    if not guarded(t) then return end
    local steps = P().PointerPlan(input(only("Test Bloom Bandage")))
    local mats = materialSteps(steps)
    t.eq(#mats, 1, "one material step")
    t.eq(mats[1] and mats[1].kind, "gather")
    t.eq(mats[1] and mats[1].item, 6, "the bloom")
    t.eq(mats[1] and mats[1].count, 3)
    t.eq(mats[1] and mats[1].target, { map = 1429, x = 0.6, y = 0.5 }, "at the node seen")
end

tests["prof pointer: a recipe he can already make beats one he must gather for"] = function(t)
    if not guarded(t) then return end
    -- Charm sorts first (its spice is priced cheapest) but cannot be
    -- made; Patch can, from the cloth in his bags.
    local steps = P().PointerPlan(input({ book = { ["Test Charm"] = BOOK["Test Charm"],
        ["Test Patch"] = BOOK["Test Patch"] }, colours = { ["Test Charm"] = COLOURS["Test Charm"],
        ["Test Patch"] = COLOURS["Test Patch"] }, bags = { [3] = 1 } }))
    t.eq(materialSteps(steps), {}, "no gathering is suggested")
    t.ok(not namesItem(steps, 7), "the spice is never named")
    t.eq(steps[#steps] and steps[#steps].kind, "craft")
    t.eq(steps[#steps] and steps[#steps].recipe, "Test Patch", "the makeable one")
end

tests["prof pointer: a material he cannot obtain is never the named direction"] = function(t)
    if not guarded(t) then return end
    -- The bloom's only source is its node, and he holds no Herbalism:
    -- the node is not a way for him, whatever it is for someone else.
    local over = only("Test Bloom Bandage")
    over.gatherKinds = {}
    local steps, why = P().PointerPlan(input(over))
    t.eq(materialSteps(steps), {}, "no material step")
    t.eq(#steps, 0, "no direction")
    t.eq(why, "no materials")
    t.ok(not namesItem(steps, 6), "the bloom is not named")
end

tests["prof pointer: the completable recipe beats the cheaper one he cannot finish"] = function(t)
    if not guarded(t) then return end
    -- Charm (spice: no way to get it) sorts before Patch (cloth: a
    -- vendor sells it). The pointer takes the one he can finish.
    local inp = input({ book = { ["Test Charm"] = BOOK["Test Charm"],
        ["Test Patch"] = BOOK["Test Patch"] }, colours = { ["Test Charm"] = COLOURS["Test Charm"],
        ["Test Patch"] = COLOURS["Test Patch"] } })
    local steps = P().PointerPlan(inp)
    t.ok(namesItem(steps, 3), "the cloth is named")
    t.ok(not namesItem(steps, 7), "the spice is not")
    t.eq(steps[#steps] and steps[#steps].recipe, "Test Patch", "the completable recipe")
end

tests["prof pointer: one lone want, no way known and none closed to him: the want is named"] = function(t)
    if not guarded(t) then return end
    -- Charm alone in the book, its spice with no vendor price and no
    -- node: nothing completable competes with it, and the spice is
    -- the whole distance between him and the craft. The plan's
    -- standing answer names the want (its auction-house step) -- the
    -- bars of the section 413 walk. It stays a last resort only: the
    -- pin above keeps it behind any recipe he can finish outright.
    local steps = P().PointerPlan(input(only("Test Charm")))
    t.ok(namesItem(steps, 7), "the spice is named")
    t.eq(steps[#steps] and steps[#steps].kind, "craft", "then the craft")
    t.eq(steps[#steps] and steps[#steps].recipe, "Test Charm")
end

tests["prof pointer: every missing material obtainable: the direction names the whole set"] = function(t)
    if not guarded(t) then return end
    -- Wrap needs bloom (his Herbalism) and thread (a vendor). Both are
    -- named, so following the steps finishes the recipe.
    local steps = P().PointerPlan(input(only("Test Wrap")))
    local byItem = {}
    for _, s in ipairs(materialSteps(steps)) do byItem[s.item] = s.kind end
    t.eq(byItem, { [4] = "buy_vendor", [6] = "gather" }, "both materials, each by its way")
    t.eq(steps[#steps] and steps[#steps].kind, "craft")
    t.eq(steps[#steps] and steps[#steps].recipe, "Test Wrap")
end

tests["prof pointer: the gathers lead and the vendor buys follow, as upstream's BuyNow orders them"] = function(t)
    if not guarded(t) then return end
    -- Upstream (Modules/Crafting/SkillPlan.lua, SP.BuyNow): what a
    -- vendor sells is bought when the craft is otherwise ready, not
    -- carried while the rest is gathered. Wrap's thread sorts before
    -- its bloom by item key, so without the rule the buy would lead.
    local steps = P().PointerPlan(input(only("Test Wrap")))
    local mats = materialSteps(steps)
    t.eq(#mats, 2, "both materials named")
    t.eq(mats[1] and mats[1].kind, "gather", "the gathering leads")
    t.eq(mats[1] and mats[1].item, 6, "the bloom first")
    t.eq(mats[2] and mats[2].kind, "buy_vendor", "the buy follows")
    t.eq(mats[2] and mats[2].item, 4, "the thread second")
end

tests["prof pointer: a recipe short of a smelted bar is short of its ore"] = function(t)
    if not guarded(t) then return end
    -- A bar is made, not found: the missing material of a recipe short
    -- of bars is the ore (upstream counts it the same way:
    -- raw[sm.from] += short * sm.n). He holds Mining and the ore has a
    -- node on his map, so the step can be finished: the plan names the
    -- smelt and the craft. Without Mining the ore is out of reach and
    -- no vendor sells the bar: the pointer names nothing.
    local book = {
        ["Test Plate"] = { profession = "Tailoring", makes = 59, mats = { [9] = 1 } },
        ["Smelt Test Bar"] = { profession = "Mining", makes = 9, mats = { [10] = 2 } },
    }
    local colours = { ["Test Plate"] = { optimal = { lo = 45, hi = 50 } } }
    local names = { [9] = "Test Bar", [10] = "Test Ore" }
    local cost = { [9] = 12, [10] = 3 }
    local oreNode = { kind = "Mining", node = "Test Ore", map = 1429, x = 0.55, y = 0.5 }
    local function smeltInput(gatherKinds)
        return input({ book = book, colours = colours,
            name = function(item) return names[item] end,
            price = function(item) return cost[item] end,
            nodes = { oreNode }, gatherKinds = gatherKinds,
            vendorPrice = function() return nil end })
    end
    local steps = P().PointerPlan(smeltInput({ Mining = true }))
    t.ok(#steps > 0, "the step stands: with the ore his to mine, he can finish it")
    t.ok(namesItem(steps, 9), "the bar is named, by the plan's own step for it")
    t.eq(steps[#steps] and steps[#steps].kind, "craft", "the craft closes the plan")
    t.eq(materialSteps(P().PointerPlan(smeltInput(HERB))), {}, "no Mining: the ore's way is closed to him, nothing named")
end

tests["prof sources: a node of a gathering kind he does not hold is not a source for him"] = function(t)
    t.eq(type(S()), "table", "ns.ProfSources")
    if type(S()) ~= "table" then return end
    local function src(over)
        local i = {
            here = { map = 1429, x = 0.5, y = 0.5 },
            nodes = { BLOOM_NODE },
            name = function(item) return NAMES[item] end,
            vendorPrice = function() return nil end,
        }
        for k, v in pairs(over or {}) do i[k] = v end
        return i
    end
    local held = S().For(src({ gatherKinds = HERB }), 6, 3)
    t.eq(held and held.kind, "gather", "his own kind: gather")
    local notHeld = S().For(src({ gatherKinds = {} }), 6, 3)
    t.eq(notHeld and notHeld.kind, "buy_auction", "not his kind: the node is skipped")
    local unknown = S().For(src({}), 6, 3)
    t.eq(unknown and unknown.kind, "gather", "no kinds read: as before, for the callers that never read them")
end

tests["prof pointer: the live input reads the gathering kinds of the professions he holds"] = function(t)
    if not guarded(t) then return end
    local c = ns.make.fakeClient()
    c.setSkillRanks({ Herbalism = { rank = 12, max = 75 }, Tailoring = { rank = 50, max = 75 } })
    local store = { get = function() return nil end }
    local inp = P().Input(c, store, "Tailoring")
    t.eq(type(inp.gatherKinds), "table", "the kinds are read")
    t.eq(inp.gatherKinds and inp.gatherKinds["Herb Gathering"], true, "Herbalism held: its kind")
    t.eq(inp.gatherKinds and inp.gatherKinds["Mining"], nil, "Mining not held: not there")
    local c2 = ns.make.fakeClient()
    c2.setSkillRanks({ Tailoring = { rank = 50, max = 75 } })
    local bare = P().Input(c2, store, "Tailoring")
    t.eq(type(bare.gatherKinds), "table", "read with none held, too")
    t.eq(bare.gatherKinds and next(bare.gatherKinds), nil, "and empty then")
end

tests["prof pointer: the tooltip marks follow the pointer plan, and the line's words are unchanged"] = function(t)
    if not guarded(t) then return end
    t.eq(type(PQ()), "table", "ns.PlateQuests")
    if type(PQ()) ~= "table" then return end
    -- The incompletable recipe: no short materials, so no mob is marked
    -- and no tooltip line is composed for either material.
    local blocked = P().PointerPlan(input(only("Test Ribbonwork")))
    t.eq(PQ().ProfShort("Tailoring", blocked, {}), {}, "nothing short, nothing marked")
    -- The completable one: the cloth is short, and the line keeps the
    -- settled wording (fault 17's line, byte for byte in form).
    local steps = P().PointerPlan(input(only("Test Patch")))
    local short = PQ().ProfShort("Tailoring", steps, {})
    t.eq(short[3] and short[3].prof, "Tailoring")
    t.eq(short[3] and short[3].have, 0)
    t.eq(short[3] and short[3].need, 1)
    local list = { { kind = "prof", what = "loot", prof = "Tailoring", item = 3,
        have = 0, need = 1, label = "0/1" } }
    local lines = PQ().TipLines(list, {}, function(key) return NAMES[key] end)
    t.eq(lines, { "Tailoring needs Test Cloth (0/1)" }, "the pinned wording, untouched")
end

return tests
