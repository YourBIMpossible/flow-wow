local _, ns = ...

-- Tests for ZFlow/UI/CraftBar.lua (upstream Flow #34; Z-Flow CF-34 /
-- P-CRAFT, lead sections 226/234): the craft bar under the profession
-- window. One count row per learned recipe: a count above zero is the
-- tick. Start asks the current recipe once, with its count as the game's
-- repeat; the next recipe waits for the next click. Smelt all (Mining
-- only) ticks every smelt the bags cover. Nothing is asked without a
-- click. The queue, its stops and its lines are Items/CraftQueue.lua's;
-- the progress text is Items/CraftProgress.lua's.
-- Every recipe, item and count here is made up.
-- Offline: the reads are the fake client's, not the game's. Not tested in game.
-- Red before the code: ns.CraftBar does not exist, so every test fails.

local tests = {}

local function B() return ns.CraftBar end
local function has(t)
    t.eq(type(B()), "table", "ns.CraftBar")
    return type(B()) == "table"
end

-- Smelts (spell ids as the game casts them) and their ores.
local COPPER, TIN, SILVER, GOLD = 2657, 3304, 2659, 2660
local ORE_COPPER, ORE_TIN, ORE_SILVER, ORE_GOLD = 2770, 2771, 2772, 2773
local HELD = { [ORE_COPPER] = 5, [ORE_TIN] = 3, [ORE_SILVER] = 4, [ORE_GOLD] = 2 }

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setScreen(1024, 768)
    c.setCombat(false)
    c.setMoving(false)
    local free = opts.free
    if free == nil then free = 4 end
    c.setBags({ { free = free, total = 16, family = 0 } })
    for item, n in pairs(HELD) do c.setItemCount(item, n) end
    if opts.profession == 164 then
        c.setRecipes({ profession = 164, name = "Blacksmithing", skill = 50, max = 75, recipes = {
            { id = 3100, name = "Test Buckle", learned = true, difficulty = "optimal" },
        } })
        c.setRecipeSchematic(3100, { makes = 50, yield = 1, mats = { [ORE_COPPER] = 2 } })
    else
        c.setRecipes({ profession = 186, name = "Mining", skill = 60, max = 75, recipes = {
            { id = COPPER, name = "Copper Bar", learned = true, difficulty = "optimal" },
            { id = TIN, name = "Tin Bar", learned = true, difficulty = "medium" },
            { id = SILVER, name = "Silver Bar", learned = true, difficulty = "medium" },
            { id = GOLD, name = "Gold Bar", learned = true, difficulty = "easy" },
            { id = 2661, name = "Iron Bar", learned = false, difficulty = "easy" },
        } })
        c.setRecipeSchematic(COPPER, { makes = 2342, yield = 1, mats = { [ORE_COPPER] = 1 } })
        c.setRecipeSchematic(TIN, { makes = 2343, yield = 1, mats = { [ORE_TIN] = 1 } })
        c.setRecipeSchematic(SILVER, { makes = 2344, yield = 1, mats = { [ORE_SILVER] = 1 } })
        c.setRecipeSchematic(GOLD, { makes = 2345, yield = 1, mats = { [ORE_GOLD] = 1 } })
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return c, addon
end

local function bar(c)
    for _, h in ipairs(c.rowPanels) do
        if h.spec and type(h.spec.name) == "string" and h.spec.name:find("CraftBar", 1, true) then return h end
    end
    return nil
end

local function row(h, key)
    if h == nil then return nil end
    for _, r in ipairs(h.rows) do if r.key == key then return r end end
    return nil
end

local function line(h)
    if h == nil then return nil end
    for _, r in ipairs(h.rows) do if r.kind == "info" then return r.text end end
    return nil
end

local function finish(c, id, n)
    for _ = 1, n do c.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", id) end
end

-- ------------------------------------------------------------------ pure
tests["craft bar: covered counts the scarcest reagent, and is not read when a count is not"] = function(t)
    if not has(t) then return end
    local have = function(item) return HELD[item] end
    t.eq(B().Covered({ { item = ORE_COPPER, count = 1 } }, have), 5)
    t.eq(B().Covered({ { item = ORE_COPPER, count = 2 } }, have), 2, "two ore a bar")
    t.eq(B().Covered({ { item = ORE_COPPER, count = 1 }, { item = ORE_TIN, count = 1 } }, have), 3,
        "the scarcer reagent decides")
    t.eq(B().Covered({ { item = 9999, count = 1 } }, have), nil, "a count not read")
    t.eq(B().Covered(nil, have), nil, "reagents not read")
    t.eq(B().Covered({}, have), nil, "no reagents read")
end

tests["craft bar: picks are exactly the rows ticked above zero"] = function(t)
    if not has(t) then return end
    local rows = {
        { id = COPPER, name = "Copper Bar", count = 5 },
        { id = TIN, name = "Tin Bar", count = 3 },
        { id = SILVER, name = "Silver Bar", count = 0 },
        { id = GOLD, name = "Gold Bar", count = 0 },
    }
    t.eq(B().Picks(rows), { { id = COPPER, name = "Copper Bar", count = 5 },
        { id = TIN, name = "Tin Bar", count = 3 } }, "copper and tin ticked; silver and gold not")
    t.eq(B().Picks({}), {})
    t.eq(B().Picks(nil), {})
end

-- ---------------------------------------------------------------- module
tests["craft bar: one count row per learned recipe, at what the bags cover"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    local h = bar(c)
    t.ok(h ~= nil and h.shown(), "the bar shows with the profession window")
    if h == nil then return end
    t.eq(row(h, "count:" .. COPPER).value, 5, "copper: five ore")
    t.eq(row(h, "count:" .. TIN).value, 3)
    t.eq(row(h, "count:" .. SILVER).value, 4)
    t.eq(row(h, "count:" .. GOLD).value, 2)
    t.eq(row(h, "count:2661"), nil, "a recipe not learned gets no row")
    t.ok(row(h, "start") ~= nil, "a Start button")
    t.ok(row(h, "smelt") ~= nil, "Mining gets Smelt all")
    c.fire("TRADE_SKILL_CLOSE")
    t.eq(h.shown(), false, "hidden with the window")
end

tests["craft bar: only the ticked recipes are made, one click per recipe"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    local h = bar(c)
    if h == nil then return t.ok(false, "no bar") end
    -- Untick silver and gold; copper and tin stay ticked.
    h.press("count:" .. SILVER, 0)
    h.press("count:" .. GOLD, 0)
    h.press("start")
    t.eq(c.crafts, { { id = COPPER, n = 5 } }, "the first ticked recipe, asked once with its count")
    finish(c, COPPER, 5)
    t.eq(#c.crafts, 1, "the next recipe waits for a click")
    h.press("start")
    t.eq(c.crafts, { { id = COPPER, n = 5 }, { id = TIN, n = 3 } }, "the second click asks the next recipe")
    finish(c, TIN, 3)
    t.eq(line(h), "Made 5 x Copper Bar, 3 x Tin Bar.", "the done line is the queue's")
    t.eq(#c.crafts, 2, "silver and gold were never asked")
end

tests["craft bar: the player can lower a count before starting"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    local h = bar(c)
    if h == nil then return t.ok(false, "no bar") end
    h.press("count:" .. COPPER, 2)
    h.press("count:" .. TIN, 0)
    h.press("count:" .. SILVER, 0)
    h.press("count:" .. GOLD, 0)
    h.press("start")
    t.eq(c.crafts, { { id = COPPER, n = 2 } }, "asked at the lowered count")
end

tests["craft bar: smelt all ticks every smelt the bags cover and starts it"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    local h = bar(c)
    if h == nil then return t.ok(false, "no bar") end
    h.press("smelt")
    t.eq(row(h, "count:" .. COPPER).value, 5)
    t.eq(row(h, "count:" .. TIN).value, 3)
    t.eq(row(h, "count:" .. SILVER).value, 4)
    t.eq(row(h, "count:" .. GOLD).value, 2)
    t.eq(c.crafts, { { id = COPPER, n = 5 } }, "started by the same click")
    finish(c, COPPER, 5); h.press("start")
    finish(c, TIN, 3); h.press("start")
    finish(c, SILVER, 4); h.press("start")
    finish(c, GOLD, 2)
    t.eq(c.crafts, { { id = COPPER, n = 5 }, { id = TIN, n = 3 }, { id = SILVER, n = 4 },
        { id = GOLD, n = 2 } }, "every covered smelt, in the window's order")
    t.eq(line(h), "Made 5 x Copper Bar, 3 x Tin Bar, 4 x Silver Bar, 2 x Gold Bar.")
end

tests["craft bar: no craft is asked without a click"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    local h = bar(c)
    if h == nil then return t.ok(false, "no bar") end
    t.eq(#c.crafts, 0, "opening the window asks nothing")
    finish(c, COPPER, 3)
    t.eq(#c.crafts, 0, "a finish by itself asks nothing")
    c.fire("TRADE_SKILL_LIST_UPDATE")
    t.eq(#c.crafts, 0, "a redraw asks nothing")
end

tests["craft bar: a second click stops the run, with the queue's stop line"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    local h = bar(c)
    if h == nil then return t.ok(false, "no bar") end
    h.press("count:" .. TIN, 0)
    h.press("count:" .. SILVER, 0)
    h.press("count:" .. GOLD, 0)
    h.press("start")
    t.eq(#c.crafts, 1)
    finish(c, COPPER, 2)
    h.press("stop")
    t.eq(c.repeatStops, 1, "the game's repeat is asked to stop")
    t.eq(line(h), "Stopped: you stopped it. Made 2 of 5.")
    t.eq(#c.crafts, 1, "nothing more is asked")
end

tests["craft bar: full bags stop the run before anything is asked"] = function(t)
    if not has(t) then return end
    local c = start({ free = 0 })
    c.fire("TRADE_SKILL_SHOW")
    local h = bar(c)
    if h == nil then return t.ok(false, "no bar") end
    h.press("start")
    t.eq(#c.crafts, 0, "nothing asked")
    t.eq(line(h), "Stopped: your bags are full. Made 0 of 14.")
end

tests["craft bar: no Smelt all away from the Mining window"] = function(t)
    if not has(t) then return end
    local c = start({ profession = 164 })
    c.fire("TRADE_SKILL_SHOW")
    local h = bar(c)
    if h == nil then return t.ok(false, "no bar") end
    t.ok(row(h, "start") ~= nil, "Start is there")
    t.eq(row(h, "smelt"), nil, "Smelt all is Mining only")
    t.eq(row(h, "count:3100").value, 2, "the buckle: five ore, two a craft")
end

return tests
