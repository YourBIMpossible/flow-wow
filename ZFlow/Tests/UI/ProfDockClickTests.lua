local _, ns = ...

-- The Professions panel's own clicks (owner, 2026-12-01: "nothing
-- happens when I click on the suggested creation... that window
-- should be interactive and have shortcuts to what I need to do").
-- Two clicks, both documented, both the player's own:
--   * FLOW-PARITY E-54 (upstream Modules/Crafting/CraftHint.lua: the
--     suggestion's "Make N" button): a Make button under the Next
--     step crafts the step's recipe — c.craftRecipe asked only from
--     the click, once, its count the crafts the bags cover now,
--     capped at the step's own count (lead section 234).
--   * Lead section 449 (and upstream's list rows, CraftHint.lua's
--     upRow): a recipe row's click shows that recipe in the game's
--     own profession window — a selection, never a craft. It rides on
--     c.selectRecipe, a client call that does not exist yet (CLIENT
--     NEED in the ready note): while the client has no such call the
--     rows stay plain lines, exactly as before.
-- Every recipe, item and price here is made up.
-- Offline: the reads are the fake client's, not the game's. Not tested in game.

local tests = {}

local function D() return ns.ProfDock end
local function has(t)
    t.eq(type(D()), "table", "ns.ProfDock")
    return type(D()) == "table"
end

local NAMES = { [1] = "Test Ore", [2] = "Test Bar", [3] = "Test Cloth", [4] = "Test Thread",
    [50] = "Test Buckle", [51] = "Test Nail" }
local PRICES = { [2] = 100, [3] = 10, [4] = 5 }
local BOOK = {
    ["Test Buckle"] = { profession = "Blacksmithing", makes = 50, mats = { [2] = 2 } },
    ["Test Nail"] = { profession = "Blacksmithing", makes = 51, mats = { [2] = 1 } },
    ["Test Old Rod"] = { profession = "Blacksmithing", makes = 52, mats = { [2] = 1 } },
}
local COLOURS = {
    ["Test Buckle"] = { optimal = { lo = 45, hi = 55 } },
    ["Test Nail"] = { medium = { lo = 48, hi = 60 } },
    ["Test Old Rod"] = { trivial = { lo = 40, hi = 60 } },
}

local function input(over)
    local i = {
        prof = "Blacksmithing", skill = 50, max = 75,
        book = BOOK, colours = COLOURS,
        bags = {}, bank = {},
        price = function(item) return PRICES[item] end,
        name = function(item) return NAMES[item] end,
    }
    for k, v in pairs(over or {}) do i[k] = v end
    return i
end

local function keyed(view, key)
    for _, part in ipairs(view.children) do
        if part.key == key then return part end
    end
    return nil
end

-- ------------------------------------------------------------ make count
tests["prof dock clicks: the crafts the bags cover, capped at the step's own count"] = function(t)
    if not has(t) then return end
    local step = { kind = "craft", recipe = "Test Buckle", item = 50, count = 3 }
    t.eq(D().MakeCrafts(step, input({ bags = { [2] = 5 } })), 2, "the bags cap it: 5 bars, 2 a craft")
    t.eq(D().MakeCrafts({ kind = "craft", recipe = "Test Buckle", item = 50, count = 1 },
        input({ bags = { [2] = 9 } })), 1, "the step's own count caps it")
    t.eq(D().MakeCrafts({ kind = "craft", recipe = "Test Buckle", item = 50 },
        input({ bags = { [2] = 9 } })), 4, "no count on the step: what the bags cover")
    t.eq(D().MakeCrafts(step, input({ bags = { [2] = 1 } })), 0, "short of one craft: none")
    t.eq(D().MakeCrafts(step, input()), 0, "empty bags: none")
end

tests["prof dock clicks: no count is invented for a step that is not a craft of a known recipe"] = function(t)
    if not has(t) then return end
    t.eq(D().MakeCrafts({ kind = "gather", item = 1, count = 5 }, input({ bags = { [2] = 9 } })), nil,
        "a gather step crafts nothing")
    t.eq(D().MakeCrafts({ kind = "craft", recipe = "Test Unlisted", item = 99, count = 2 },
        input({ bags = { [2] = 9 } })), nil, "a recipe the book does not hold")
    t.eq(D().MakeCrafts(nil, input()), nil, "no step")
    t.eq(D().MakeCrafts({ kind = "craft", recipe = "Test Buckle" }, nil), nil, "no input")
end

-- ------------------------------------------------------------- the button
tests["prof dock clicks: the Make button stands under the next step when its click is attached"] = function(t)
    if not has(t) then return end
    local i = input()
    local click = function() end
    local next = D().Next({ { kind = "craft", recipe = "Test Buckle", item = 50, count = 3 } }, nil, nil, i)
    next.onMake, next.makeCount = click, 2
    local v = D().View({ prof = "Blacksmithing", rows = {}, next = next })
    local button = keyed(v, "make")
    t.ok(button ~= nil, "the button stands")
    if button then
        t.eq(button.kind, "button", "a button, the form a click takes in this window")
        t.eq(button.text, "Make 2", "it says how many the click makes")
        t.eq(button.onClick, click, "the click is the one the module attached")
    end
    local smeltNext = D().Next({ { kind = "craft", recipe = "Test Buckle", item = 50, count = 3 } }, nil, nil, i)
    smeltNext.onMake, smeltNext.makeCount = click, 2
    local smelt = D().View({ prof = "Mining", rows = {}, next = smeltNext })
    t.eq(keyed(smelt, "make").text, "Smelt 2", "in the Mining window the button says Smelt, as the step does")
    local bare = D().View({ prof = "Blacksmithing", rows = {}, next = D().Next({}, "no recipe", nil, i) })
    t.eq(keyed(bare, "make"), nil, "no click attached: no button stands")
    t.eq(v.height - bare.height, D().LINE_HEIGHT, "the window stands one line taller for the button")
end

-- -------------------------------------------------------------- row select
tests["prof dock clicks: a recipe row carries the show-in-window click only when one is attached"] = function(t)
    if not has(t) then return end
    local i = input({ bags = { [2] = 5 } })
    local rows = D().Rows(i)
    local click = function() end
    rows[1].onSelect = click
    local v = D().View({ prof = "Blacksmithing", rows = rows,
        next = D().Next({}, "no materials", nil, i) })
    local row = keyed(v, "row1")
    t.eq(row.onClick, click, "the row carries the click the module attached")
    t.ok(type(row.tooltip) == "string" and row.tooltip:find(D().SELECT_HINT, 1, true) ~= nil,
        "and its hover says what the click does")
    local bare = D().View({ prof = "Blacksmithing", rows = D().Rows(i),
        next = D().Next({}, "no materials", nil, i) })
    t.eq(keyed(bare, "row1").onClick, nil, "no click attached: the row stays a line of text")
end

-- ------------------------------------------------- the whole add-on, faked
-- The ReadingTests fixture: the recipe reading lands a settle after
-- the window opens, and the plan's craft step fills in.
local function startBelt(bags)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, { learned = { recipeColors = {} } })
    c.setScreen(1024, 768)
    c.setFrameRect("TradeSkillFrame", { l = 20, r = 404, b = 400, t = 760 })
    c.setItemInfo({ [1] = { name = "Test Ore", quality = 1 }, [2] = { name = "Test Bar", quality = 1 },
        [5] = { name = "Test Flux", quality = 1 }, [60] = { name = "Test Belt", quality = 2 } })
    c.setBagItems(bags)
    c.setRecipes({ profession = 164, name = "Blacksmithing", skill = 132, max = 225, recipes = {
        { id = 11, name = "Test Belt", learned = true, difficulty = "optimal",
            icon = "Interface\\Icons\\TestBelt" },
    } })
    c.setRecipeSchematic(11, { makes = 60, yield = 1, mats = { [2] = 2, [5] = 1 } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return c, addon
end

local function window(c) return c.kitWindows()[D().ID] end

local function part(w, key)
    if type(w) ~= "table" then return nil end
    for _, p in ipairs(w.parts) do if p.key == key then return p end end
    return nil
end

tests["prof dock clicks: clicking Make asks the one craft, once, from the click"] = function(t)
    if not has(t) then return end
    local c = startBelt({ { item = 2, count = 4 }, { item = 5, count = 2 }, { item = 1, count = 5 } })
    c.fire("TRADE_SKILL_SHOW")
    c.advance(5, 20)
    t.eq(part(window(c), "next").text, "Make 1 Test Belt", "the suggested creation stands")
    t.eq(#c.crafts, 0, "nothing is crafted before the click")
    t.eq(c.kitClick(D().ID, "make"), true, "the Make button takes the click")
    t.eq(c.crafts, { { id = 11, n = 1 } },
        "one ask: the step's recipe, the step's count (the bags covered more)")
end

tests["prof dock clicks: with nothing to make, no Make button stands"] = function(t)
    if not has(t) then return end
    local c = startBelt({})
    c.fire("TRADE_SKILL_SHOW")
    c.advance(5, 20)
    t.eq(part(window(c), "make"), nil, "the bags make none of it: no button")
    t.eq(c.kitClick(D().ID, "make"), false, "and nothing to click")
    t.eq(#c.crafts, 0, "nothing is crafted")
end

tests["prof dock clicks: a refused craft asks nothing and breaks nothing"] = function(t)
    if not has(t) then return end
    local c = startBelt({ { item = 2, count = 4 }, { item = 5, count = 2 } })
    c.fire("TRADE_SKILL_SHOW")
    c.advance(5, 20)
    c.setCombat(true)
    t.eq(c.kitClick(D().ID, "make"), true, "the button still takes the click")
    t.eq(#c.crafts, 0, "in combat the client refuses: no craft is recorded")
    c.setCombat(false)
    c.setCraftFails("noCall")
    t.eq(c.kitClick(D().ID, "make"), true, "a client with no craft call takes the click too")
    t.eq(#c.crafts, 0, "and still nothing is crafted or raised")
end

-- The ProfDockTests fixture: the saved book and colours are read at
-- once, so the rows stand as soon as the window opens.
local function startRows(select)
    local c = ns.make.fakeClient()
    local selected = {}
    if select then
        -- The client call of the CLIENT NEED, stood in for here the
        -- way the fake's own setters stand in for the game's reads.
        c.selectRecipe = function(id)
            selected[#selected + 1] = id
            return true
        end
    else
        -- The fake client has the call (lead wiring); without it here.
        c.selectRecipe = nil
    end
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, { learned = {
        facts = { profSkill = { Blacksmithing = { skill = 50, max = 75 } }, recipeBook = BOOK },
        recipeColors = COLOURS,
    } })
    c.setScreen(1024, 768)
    c.setFrameRect("TradeSkillFrame", { l = 20, r = 404, b = 400, t = 760 })
    c.setItemInfo({ [50] = { name = "Test Buckle", quality = 2 }, [51] = { name = "Test Nail", quality = 1 },
        [2] = { name = "Test Bar", quality = 1 } })
    c.setBagItems({ { item = 2, count = 5 } })
    c.setRecipes({ profession = 164, name = "Blacksmithing", skill = 50, max = 75, recipes = {
        { id = 11, name = "Test Buckle", learned = true, difficulty = "optimal",
            icon = "Interface\\Icons\\TestBuckle" },
        { id = 12, name = "Test Nail", learned = true, difficulty = "medium" },
    } })
    ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return c, selected
end

tests["prof dock clicks: a row click shows that recipe in the game's window"] = function(t)
    if not has(t) then return end
    local c, selected = startRows(true)
    c.fire("TRADE_SKILL_SHOW")
    t.eq(c.kitClick(D().ID, "row1"), true, "the first row takes the click")
    t.eq(selected, { 11 }, "the first row's recipe is the one shown")
    t.eq(c.kitClick(D().ID, "row2"), true, "the second row takes the click")
    t.eq(selected, { 11, 12 }, "each row shows its own recipe")
    t.eq(#c.crafts, 0, "showing a recipe crafts nothing")
end

tests["prof dock clicks: without the select call the rows stay plain lines"] = function(t)
    if not has(t) then return end
    local c = startRows(false)
    c.fire("TRADE_SKILL_SHOW")
    t.eq(part(window(c), "row1").onClick, nil, "no call on the client: no click on the row")
    t.eq(c.kitClick(D().ID, "row1"), false, "the row is a line of text, as before")
    t.eq(c.kitClick(D().ID, "row2"), false, "the second row too")
end

return tests
