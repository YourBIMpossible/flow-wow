local _, ns = ...

-- Tests for ZFlow/UI/CraftBar.lua (upstream Flow #34; Z-Flow CF-34 /
-- P-CRAFT, lead sections 226/234): the craft bar with the profession
-- window. Since the owner's screenshot report (2026-12-02) the bar is
-- a kit window (the two-grey look, like the Professions panel) with
-- the plain panel behind it, and its list is only the recipes the
-- bags cover: a recipe that cannot be made gets no row. "Create all"
-- stands at the very top; under it an "All" checkbox, on by default —
-- with All on, Create all makes every listed recipe at the count its
-- stepper shows; with All off, only the recipes whose stepper the
-- player set. A row's count is its tick: above zero, the recipe is
-- picked. Create all asks the current recipe once, with its count as
-- the game's repeat; the next recipe waits for the next click (its
-- button then reads "Create next"). Smelt all (Mining only) ticks
-- every smelt the bags cover. Nothing is asked without a click. The
-- queue and its stop reasons are Items/CraftQueue.lua's; the finish
-- and stop lines the bar shows are its own, and they run ahead of
-- the player (owner's guidance rule, 2026-12-02): a finish names
-- what can be made next, a stop names what is still to make --
-- never what was already made. The progress text while a craft is
-- going is Items/CraftProgress.lua's.
-- Every recipe, item and count here is made up.
-- Offline: the reads are the fake client's, not the game's. Not tested in game.
-- Red before the code: the bar drew on the plain panel only, listed
-- every learned recipe (zeros and all) and had no All checkbox, so
-- the kit-window tests fail.

local tests = {}

local function B() return ns.CraftBar end
local function has(t)
    t.eq(type(B()), "table", "ns.CraftBar")
    return type(B()) == "table"
end

-- Smelts (spell ids as the game casts them) and their ores.
local COPPER, TIN, SILVER, GOLD = 2657, 3304, 2659, 2660
local MYSTERY, HEAVY = 2662, 2663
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
    if opts.kitFails and type(c.setKitFails) == "function" then c.setKitFails(opts.kitFails) end
    if opts.profession == 164 then
        c.setRecipes({ profession = 164, name = "Blacksmithing", skill = 50, max = 75, recipes = {
            { id = 3100, name = "Test Buckle", learned = true, difficulty = "optimal" },
            { id = 3101, name = "Test Mail", learned = true, difficulty = "optimal" },
        } })
        c.setRecipeSchematic(3100, { makes = 50, yield = 1, mats = { [ORE_COPPER] = 2 } })
        c.setRecipeSchematic(3101, { makes = 51, yield = 1, mats = { [ORE_COPPER] = 6 } })
    else
        c.setRecipes({ profession = 186, name = "Mining", skill = 60, max = 75, recipes = {
            { id = COPPER, name = "Copper Bar", learned = true, difficulty = "optimal" },
            { id = TIN, name = "Tin Bar", learned = true, difficulty = "medium" },
            { id = SILVER, name = "Silver Bar", learned = true, difficulty = "medium" },
            { id = GOLD, name = "Gold Bar", learned = true, difficulty = "easy" },
            { id = MYSTERY, name = "Mystery Bar", learned = true, difficulty = "easy" },
            { id = HEAVY, name = "Heavy Bar", learned = true, difficulty = "easy" },
            { id = 2661, name = "Iron Bar", learned = false, difficulty = "easy" },
        } })
        c.setRecipeSchematic(COPPER, { makes = 2342, yield = 1, mats = { [ORE_COPPER] = 1 } })
        c.setRecipeSchematic(TIN, { makes = 2343, yield = 1, mats = { [ORE_TIN] = 1 } })
        c.setRecipeSchematic(SILVER, { makes = 2344, yield = 1, mats = { [ORE_SILVER] = 1 } })
        c.setRecipeSchematic(GOLD, { makes = 2345, yield = 1, mats = { [ORE_GOLD] = 1 } })
        c.setRecipeSchematic(MYSTERY, { makes = 2346, yield = 1, mats = { [9998] = 1 } })
        c.setRecipeSchematic(HEAVY, { makes = 2347, yield = 1, mats = { [ORE_COPPER] = 6 } })
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return c, addon
end

local function window(c) return c.kitWindows()[B().ID] end

local function part(w, key)
    if w == nil then return nil end
    for _, p in ipairs(w.parts) do if p.key == key then return p end end
    return nil
end

local function indexOf(w, key)
    if w == nil then return nil end
    for i, p in ipairs(w.parts) do if p.key == key then return i end end
    return nil
end

local function status(w)
    local p = part(w, "status")
    if p == nil then return nil end
    return p.text
end

local function panel(c)
    for _, h in ipairs(c.rowPanels) do
        if h.spec and type(h.spec.name) == "string" and h.spec.name:find("CraftBar", 1, true) then return h end
    end
    return nil
end

local function prow(h, key)
    if h == nil then return nil end
    for _, r in ipairs(h.rows) do if r.key == key then return r end end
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
tests["craft bar: a row stands for every learned recipe the bags cover, and no other"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    local w = window(c)
    t.ok(w ~= nil and w.shown, "the bar's kit window shows with the profession window")
    if w == nil then return end
    t.ok(type(w.title) == "string" and w.title:find(": Mining", 1, true) ~= nil, "titled with the profession")
    for _, id in ipairs({ COPPER, TIN, SILVER, GOLD }) do
        t.ok(part(w, "count:" .. id) ~= nil, "a stepper for recipe " .. id)
    end
    t.eq(part(w, "count:" .. MYSTERY), nil, "its reagents were not read: no row")
    t.eq(part(w, "count:" .. HEAVY), nil, "the bags cover none of it: no row")
    t.eq(part(w, "count:2661"), nil, "a recipe not learned gets no row")
    c.fire("TRADE_SKILL_CLOSE")
    t.eq(window(c).shown, false, "hidden with the window")
end

tests["craft bar: Create all stands at the very top, above All and the rows"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    local w = window(c)
    if w == nil then return t.ok(false, "no window") end
    local top = part(w, "start")
    t.ok(top ~= nil, "the Create all button stands")
    if top then t.eq(top.text, "Create all") end
    t.ok(indexOf(w, "start") < indexOf(w, "allBox"), "Create all above the All checkbox")
    t.ok(indexOf(w, "allBox") < indexOf(w, "count:" .. COPPER), "All above the recipe rows")
    t.ok(part(w, "smelt") ~= nil, "Mining gets Smelt all")
end

tests["craft bar: only the ticked recipes are made, one click per recipe"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    local w = window(c)
    if w == nil then return t.ok(false, "no window") end
    -- Untick silver and gold; copper and tin stay ticked. All is on, so
    -- the untouched rows still count.
    t.eq(c.kitChange(B().ID, "count:" .. SILVER, 0), true)
    t.eq(c.kitChange(B().ID, "count:" .. GOLD, 0), true)
    t.eq(c.kitClick(B().ID, "start"), true, "Create all takes the click")
    t.eq(c.crafts, { { id = COPPER, n = 5 } }, "the first ticked recipe, asked once with its count")
    finish(c, COPPER, 5)
    t.eq(#c.crafts, 1, "the next recipe waits for a click")
    t.eq(part(window(c), "start").text, "Create next", "the button now asks the next recipe")
    t.eq(c.kitClick(B().ID, "start"), true)
    t.eq(c.crafts, { { id = COPPER, n = 5 }, { id = TIN, n = 3 } }, "the second click asks the next recipe")
    finish(c, TIN, 3)
    t.eq(status(window(c)), "You can make now: Copper Bar x5.",
        "the done line points at what can be made next, not at what was made")
    t.eq(#c.crafts, 2, "silver and gold were never asked")
end

tests["craft bar: the player can lower a count before starting"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    if window(c) == nil then return t.ok(false, "no window") end
    t.eq(c.kitChange(B().ID, "count:" .. COPPER, 2), true)
    t.eq(c.kitChange(B().ID, "count:" .. TIN, 0), true)
    t.eq(c.kitChange(B().ID, "count:" .. SILVER, 0), true)
    t.eq(c.kitChange(B().ID, "count:" .. GOLD, 0), true)
    t.eq(c.kitClick(B().ID, "start"), true)
    t.eq(c.crafts, { { id = COPPER, n = 2 } }, "asked at the lowered count")
end

tests["craft bar: a stepper cannot pass what the bags cover"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    if window(c) == nil then return t.ok(false, "no window") end
    t.eq(c.kitChange(B().ID, "count:" .. COPPER, 6), false, "six asked, five covered: refused")
    t.eq(c.kitChange(B().ID, "count:" .. COPPER, -1), false, "below zero: refused")
    t.eq(c.kitChange(B().ID, "count:" .. COPPER, 5), true, "the covered count itself stands")
    t.eq(c.kitChange(B().ID, "count:" .. COPPER, 0), true, "down to nothing stands")
end

tests["craft bar: with All off, Create all makes only the recipes whose stepper the player set"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    if window(c) == nil then return t.ok(false, "no window") end
    t.eq(c.kitClick(B().ID, "allBox"), true, "the All box takes the click and turns off")
    t.eq(c.kitClick(B().ID, "start"), false, "nothing set by hand: Create all stands dimmed")
    t.eq(#c.crafts, 0, "nothing is made")
    t.eq(c.kitChange(B().ID, "count:" .. COPPER, 2), true)
    t.eq(c.kitChange(B().ID, "count:" .. TIN, 0), true, "tin set by hand, to nothing")
    t.eq(c.kitClick(B().ID, "start"), true)
    t.eq(c.crafts, { { id = COPPER, n = 2 } },
        "the one recipe set by hand, at its set count; tin set to zero and the untouched rows are left out")
end

tests["craft bar: smelt all ticks every smelt the bags cover and starts it"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    if window(c) == nil then return t.ok(false, "no window") end
    t.eq(c.kitClick(B().ID, "smelt"), true)
    t.eq(c.crafts, { { id = COPPER, n = 5 } }, "started by the same click")
    finish(c, COPPER, 5); c.kitClick(B().ID, "start")
    finish(c, TIN, 3); c.kitClick(B().ID, "start")
    finish(c, SILVER, 4); c.kitClick(B().ID, "start")
    finish(c, GOLD, 2)
    t.eq(c.crafts, { { id = COPPER, n = 5 }, { id = TIN, n = 3 }, { id = SILVER, n = 4 },
        { id = GOLD, n = 2 } }, "every covered smelt, in the window's order")
    t.eq(status(window(c)), "You can make now: Copper Bar x5.",
        "the done line points at what can be made next")
end

tests["craft bar: no craft is asked without a click"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    if window(c) == nil then return t.ok(false, "no window") end
    t.eq(#c.crafts, 0, "opening the window asks nothing")
    finish(c, COPPER, 3)
    t.eq(#c.crafts, 0, "a finish by itself asks nothing")
    c.fire("TRADE_SKILL_LIST_UPDATE")
    t.eq(#c.crafts, 0, "a redraw asks nothing")
end

tests["craft bar: a second click stops the run, with the bar's stop line"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    if window(c) == nil then return t.ok(false, "no window") end
    t.eq(c.kitChange(B().ID, "count:" .. TIN, 0), true)
    t.eq(c.kitChange(B().ID, "count:" .. SILVER, 0), true)
    t.eq(c.kitChange(B().ID, "count:" .. GOLD, 0), true)
    t.eq(c.kitClick(B().ID, "start"), true)
    t.eq(#c.crafts, 1)
    finish(c, COPPER, 2)
    t.eq(c.kitClick(B().ID, "stop"), true)
    t.eq(c.repeatStops, 1, "the game's repeat is asked to stop")
    t.eq(status(window(c)), "Stopped: you stopped it. Still to make: Copper Bar x3.",
        "the stop line counts what is left, not what was made")
    t.eq(#c.crafts, 1, "nothing more is asked")
end

tests["craft bar: full bags stop the run before anything is asked"] = function(t)
    if not has(t) then return end
    local c = start({ free = 0 })
    c.fire("TRADE_SKILL_SHOW")
    if window(c) == nil then return t.ok(false, "no window") end
    t.eq(c.kitClick(B().ID, "start"), true)
    t.eq(#c.crafts, 0, "nothing asked")
    t.eq(status(window(c)), "Stopped: your bags are full. Still to make: Copper Bar x5.",
        "the reason leads, then what is still to make")
end

tests["craft bar: no Smelt all away from the Mining window, and no row for a recipe the bags cannot make"] = function(t)
    if not has(t) then return end
    local c = start({ profession = 164 })
    c.fire("TRADE_SKILL_SHOW")
    local w = window(c)
    if w == nil then return t.ok(false, "no window") end
    t.ok(part(w, "start") ~= nil, "Create all is there")
    t.eq(part(w, "smelt"), nil, "Smelt all is Mining only")
    t.ok(part(w, "count:3100") ~= nil, "the buckle stands: five ore, two a craft")
    t.eq(part(w, "count:3101"), nil, "six ore a craft, five held: no row")
end

tests["craft bar: closing the window stops the run"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    if window(c) == nil then return t.ok(false, "no window") end
    t.eq(c.kitChange(B().ID, "count:" .. TIN, 0), true)
    t.eq(c.kitChange(B().ID, "count:" .. SILVER, 0), true)
    t.eq(c.kitChange(B().ID, "count:" .. GOLD, 0), true)
    t.eq(c.kitClick(B().ID, "start"), true)
    t.eq(#c.crafts, 1)
    t.eq(c.kitClose(B().ID), true, "the window takes the close")
    t.eq(c.repeatStops, 1, "the run is stopped")
end

tests["craft bar: the plain panel carries the bar when the kit cannot draw"] = function(t)
    if not has(t) then return end
    local c = start({ kitFails = math.huge })
    c.fire("TRADE_SKILL_SHOW")
    local h = panel(c)
    t.ok(h ~= nil and h.shown(), "the plain panel shows")
    if h == nil then return end
    t.eq(prow(h, "start").label, "Create all", "Create all at the top of the plain panel too")
    t.eq(prow(h, "all").label, "All: on", "All starts on")
    t.eq(prow(h, "count:" .. COPPER).value, 5, "copper at what the bags cover")
    t.eq(prow(h, "count:" .. TIN).value, 3)
    t.eq(prow(h, "count:" .. HEAVY), nil, "covered none: no row on the plain panel either")
    t.eq(prow(h, "count:" .. MYSTERY), nil, "not read: no row")
    t.eq(h.press("all"), true)
    t.eq(prow(h, "all").label, "All: off", "the toggle tells its new state")
    t.eq(h.press("start"), false, "All off and nothing set by hand: Create all stands dimmed")
    t.eq(#c.crafts, 0, "nothing is made")
    t.eq(h.press("count:" .. COPPER, 2), true)
    t.eq(h.press("start"), true)
    t.eq(c.crafts, { { id = COPPER, n = 2 } }, "the recipe set by hand, at its count")
end

return tests
