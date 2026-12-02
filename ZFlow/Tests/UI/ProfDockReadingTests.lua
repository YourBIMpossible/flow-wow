local _, ns = ...

-- Fault 20 (owner-reported 2026-12-01): the Professions window's header
-- read his Blacksmithing skill (132 / 225) while the Next step block
-- said "Z-Flow has not read your Blacksmithing skill yet. Close this
-- window and open it again.", and reopening never cleared it. The two
-- reads: the header stands on the open window's own reading, which
-- build() also hands to the plan; the plan's "no reading" fires when
-- the SAVED recipe book has not landed — RecipeBook saves it a settle
-- after the window opens, and the panel never drew again. These tests
-- pin the panel's side: while the reading is outstanding the block
-- says so honestly (never that the skill is unread, never "reopen"),
-- and when the reading lands the block fills in on its own.
-- Every recipe, item and skill here is made up.
-- Offline: the reads are the fake client's, not the game's. Not tested in game.

local tests = {}

local function D() return ns.ProfDock end
local function has(t)
    t.eq(type(D()), "table", "ns.ProfDock")
    return type(D()) == "table"
end

local SKILL_BLAME = "Z-Flow has not read your Blacksmithing skill yet."
local STILL_READING = "Z-Flow has not read your Blacksmithing recipes yet."

local function start()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, { learned = { recipeColors = {} } })
    c.setScreen(1024, 768)
    c.setFrameRect("TradeSkillFrame", { l = 20, r = 404, b = 400, t = 760 })
    c.setItemInfo({ [1] = { name = "Test Ore", quality = 1 }, [2] = { name = "Test Bar", quality = 1 },
        [5] = { name = "Test Flux", quality = 1 }, [60] = { name = "Test Belt", quality = 2 } })
    c.setBagItems({ { item = 2, count = 4 }, { item = 5, count = 2 }, { item = 1, count = 5 } })
    c.setRecipes({ profession = 164, name = "Blacksmithing", skill = 132, max = 225, recipes = {
        { id = 11, name = "Test Belt", learned = true, difficulty = "optimal",
            icon = "Interface\\Icons\\TestBelt" },
    } })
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

tests["prof dock reading: while the recipe reading is outstanding the block does not blame the skill"] = function(t)
    if not has(t) then return end
    local c = start()
    c.fire("TRADE_SKILL_SHOW")
    local w = window(c)
    local bar = part(w, "skillBar")
    t.ok(bar ~= nil, "the header's skill bar stands")
    if bar then t.eq(bar.text, "132 / 225", "the header read the skill from the open window") end
    local next = part(w, "next")
    t.ok(next ~= nil, "the next step block stands")
    if next then
        t.eq(next.text, STILL_READING, "the block says the recipes are not read yet")
        t.ok(next.text ~= SKILL_BLAME, "never that the skill is unread: the header just read it")
        t.ok(type(next.sub) ~= "string" or not next.sub:find("Close this window"),
            "never tells the player to reopen")
    end
end

tests["prof dock reading: when the reading lands the block fills in without a reopen"] = function(t)
    if not has(t) then return end
    local c = start()
    -- The window's recipe can be read: its schematic is the fake's answer
    -- to the recipe read, as in the recipe book's own tests.
    c.setRecipeSchematic(11, { makes = 60, yield = 1, mats = { [2] = 2, [5] = 1 } })
    c.fire("TRADE_SKILL_SHOW")
    local before = part(window(c), "next")
    t.ok(before ~= nil and before.text == STILL_READING, "the reading is outstanding at first")
    c.advance(5, 20)
    local savedChar = c.saved(ns.id.charDB)
    local book = savedChar and savedChar.learned and savedChar.learned.facts
        and savedChar.learned.facts.recipeBook
    t.ok(type(book) == "table" and book["Test Belt"] ~= nil, "the recipe reading landed in the saved book")
    local after = part(window(c), "next")
    t.ok(after ~= nil, "the block still stands")
    if after then
        t.eq(after.text, "Make 1 Test Belt", "the step filled in on its own, no reopen")
    end
    t.eq(window(c).shown, true, "the panel never closed")
end

tests["prof dock reading: a reading that never lands keeps the honest line"] = function(t)
    if not has(t) then return end
    local c = start()
    -- No schematic seeded: the recipe read cannot read this recipe, so
    -- the saved book never lands.
    c.fire("TRADE_SKILL_SHOW")
    c.advance(10, 20)
    local next = part(window(c), "next")
    t.ok(next ~= nil, "the block still stands")
    if next then
        t.eq(next.text, STILL_READING, "still the recipes line, word for word")
        t.ok(type(next.sub) ~= "string" or not next.sub:find("Close this window"),
            "and still no reopen instruction")
    end
    t.eq(window(c).shown, true, "the panel never closed")
end

tests["prof dock reading: the still-reading reason in the pure view"] = function(t)
    if not has(t) then return end
    local step = D().Next(nil, "still reading", nil, { prof = "Blacksmithing" }, nil)
    t.eq(step.empty, true)
    t.eq(step.why, "still reading")
    t.eq(step.text, STILL_READING)
    t.eq(step.sub, "This fills in on its own once the reading lands; no need to reopen the window.")
end

return tests
