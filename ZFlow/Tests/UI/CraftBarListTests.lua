local _, ns = ...

-- Tests for the craft bar's list, choice and views (UI/CraftBar.lua;
-- owner, 2026-12-02, from his screenshot of the bar: a flat list of
-- every learned recipe, most with a count of 0, on the old panel's
-- dated surface). The owner's words are the spec:
--   * recipes he cannot make (makeable count 0) are not listed;
--   * "Create all" stands at the very top;
--   * below it, only the recipes the materials maths says he can make;
--   * an "All" checkbox, on by default, covers the listed recipes for
--     Create all, and the - / + steppers stay.
-- These are the pure halves: B.List (which recipes stand, at what
-- count), B.Chosen (what Create all will make), B.View (the kit
-- window's parts) and B.Plain (the plain panel's rows behind it).
-- B.NextLine and B.StopLine compose the finish and stop lines, and
-- they run ahead of the player (owner's guidance rule, 2026-12-02):
-- a finish names what can be made next, a stop names the reason and
-- what is still to make -- neither repeats what was already made.
-- The module's behaviour is in Tests/UI/CraftBarTests.lua.
-- Every recipe, item and count here is made up.
-- Offline: made-up reads only. Not tested in game.
-- Red before the code: B.List, B.Chosen, B.View and B.Plain do not
-- exist yet, so every test here fails.

local tests = {}

local function B() return ns.CraftBar end
local function has(t)
    t.eq(type(B()), "table", "ns.CraftBar")
    return type(B()) == "table"
end

local COPPER, TIN, HEAVY, MYSTERY, IRON = 2657, 3304, 2663, 2662, 2661
local RECIPES = {
    { id = COPPER, name = "Copper Bar", learned = true },
    { id = TIN, name = "Tin Bar", learned = true },
    { id = HEAVY, name = "Heavy Bar", learned = true },
    { id = MYSTERY, name = "Mystery Bar", learned = true },
    { id = IRON, name = "Iron Bar", learned = false },
}
-- What the bags cover: copper 5, tin 3, heavy 0 (six ore a bar, five
-- held), mystery not read at all, iron 5 but not learned.
local COVERED = { [COPPER] = 5, [TIN] = 3, [HEAVY] = 0, [IRON] = 5 }
local function coveredOf(id) return COVERED[id] end

local function keyed(children, key)
    for _, part in ipairs(children or {}) do
        if part.key == key then return part end
    end
    return nil
end

local function indexOf(children, key)
    for i, part in ipairs(children or {}) do
        if part.key == key then return i end
    end
    return nil
end

local function model(over)
    local m = { prof = "Mining", all = true, canCreate = true, smelt = true,
        onStart = function() end, onStop = function() end, onSmelt = function() end,
        onAll = function() end,
        rows = B().List(RECIPES, coveredOf, {}) }
    for _, r in ipairs(m.rows) do r.onCount = function() end end
    for k, v in pairs(over or {}) do m[k] = v end
    return m
end

-- ------------------------------------------------------------------ list
tests["craft bar list: only learned recipes the bags cover stand, at the covered count"] = function(t)
    if not has(t) then return end
    local rows = B().List(RECIPES, coveredOf, {})
    t.eq(#rows, 2, "two recipes can be made")
    t.eq(rows[1], { id = COPPER, name = "Copper Bar", count = 5, max = 5, covered = 5, set = false },
        "copper at what the bags cover")
    t.eq(rows[2], { id = TIN, name = "Tin Bar", count = 3, max = 3, covered = 3, set = false },
        "tin at what the bags cover")
end

tests["craft bar list: a count of zero and a count not read are both left out"] = function(t)
    if not has(t) then return end
    local rows = B().List(RECIPES, coveredOf, {})
    for _, r in ipairs(rows) do
        t.ok(r.id ~= HEAVY, "covered 0: no row")
        t.ok(r.id ~= MYSTERY, "not read: no row")
        t.ok(r.id ~= IRON, "not learned: no row")
    end
    t.eq(B().List(nil, coveredOf, {}), {}, "no recipes read")
    t.eq(B().List(RECIPES, nil, {}), {}, "no covered read")
end

tests["craft bar list: a count the player set stands, marked as set"] = function(t)
    if not has(t) then return end
    local rows = B().List(RECIPES, coveredOf, { [COPPER] = 2 })
    t.eq(rows[1].count, 2, "the set count, not the covered one")
    t.eq(rows[1].set, true, "marked as the player's own")
    t.eq(rows[2].set, false, "an untouched row is not marked")
end

tests["craft bar list: a set count is capped by what the bags cover, and floored at zero"] = function(t)
    if not has(t) then return end
    local rows = B().List(RECIPES, coveredOf, { [COPPER] = 99, [TIN] = -3 })
    t.eq(rows[1].count, 5, "99 asked, 5 covered: 5")
    t.eq(rows[2].count, 0, "below zero: 0")
    t.eq(rows[2].set, true, "a row set to nothing still stands, at zero")
end

-- ---------------------------------------------------------------- chosen
tests["craft bar chosen: with All on, every listed row above zero is made"] = function(t)
    if not has(t) then return end
    local rows = B().List(RECIPES, coveredOf, { [TIN] = 0 })
    t.eq(B().Chosen(rows, true), { { id = COPPER, name = "Copper Bar", count = 5 } },
        "copper only: tin was set to zero")
    t.eq(B().Chosen(rows, true), B().Picks(rows), "the old picks, unchanged")
end

tests["craft bar chosen: with All off, only the rows the player set are made"] = function(t)
    if not has(t) then return end
    local rows = B().List(RECIPES, coveredOf, { [COPPER] = 2 })
    t.eq(B().Chosen(rows, false), { { id = COPPER, name = "Copper Bar", count = 2 } },
        "the set row only; the untouched one is left out")
    t.eq(B().Chosen(rows, nil), B().Chosen(rows, false), "no All read: as off")
    local zeroed = B().List(RECIPES, coveredOf, { [COPPER] = 0 })
    t.eq(B().Chosen(zeroed, false), {}, "a row set to zero is left out too")
    t.eq(B().Chosen(nil, true), {}, "no rows")
end

-- ------------------------------------------------------------------ view
tests["craft bar view: Create all stands at the very top, then All, then the rows"] = function(t)
    if not has(t) then return end
    local v = B().View(model())
    t.eq(v.id, B().ID, "the kit window's id")
    t.eq(v.fit, true, "the window stands as tall as its parts")
    t.ok(type(v.title) == "string" and v.title:find(": Mining", 1, true) ~= nil, "titled with the profession")
    local first = v.children[1]
    t.eq(first.kind, "button", "the first part is a button")
    t.eq(first.key, "start")
    t.eq(first.text, "Create all", "Create all at the very top")
    t.eq(first.enabled, true, "there is something to create")
    local allRow = keyed(v.children, "allRow")
    t.ok(allRow ~= nil, "the All row stands")
    if allRow then
        t.eq(allRow.label, "All")
        t.eq(allRow.control.kind, "checkbox", "a checkbox, as the owner asked")
        t.eq(allRow.control.key, "allBox")
        t.eq(allRow.control.checked, true, "on by default")
    end
    t.ok(indexOf(v.children, "start") < indexOf(v.children, "allRow"), "Create all above All")
    t.ok(indexOf(v.children, "allRow") < indexOf(v.children, "row:" .. COPPER), "All above the rows")
    t.ok(keyed(v.children, "smelt") ~= nil, "Mining's Smelt all stands")
end

tests["craft bar view: a status line stands above Create all, and only then"] = function(t)
    if not has(t) then return end
    local v = B().View(model({ line = "Stopped: your bags are full. Still to make: Copper Bar x5." }))
    t.eq(v.children[1].kind, "line", "the status line first")
    t.eq(v.children[1].text, "Stopped: your bags are full. Still to make: Copper Bar x5.")
    t.eq(v.children[2].key, "start", "Create all under it")
    local bare = B().View(model())
    t.eq(bare.children[1].key, "start", "no status: Create all is first")
end

tests["craft bar view: the rows are steppers capped at what the bags cover"] = function(t)
    if not has(t) then return end
    local v = B().View(model())
    local row = keyed(v.children, "row:" .. COPPER)
    t.ok(row ~= nil, "copper's row stands")
    if row then
        t.eq(row.label, "Copper Bar")
        t.eq(row.control.kind, "number", "a number control: the kit's stepper")
        t.eq(row.control.key, "count:" .. COPPER)
        t.eq(row.control.value, 5)
        t.eq(row.control.min, 0, "down to nothing")
        t.eq(row.control.max, 5, "never past what the bags cover")
    end
    t.eq(keyed(v.children, "row:" .. HEAVY), nil, "covered 0: no row in the view")
    t.eq(keyed(v.children, "row:" .. MYSTERY), nil, "not read: no row in the view")
end

tests["craft bar view: Create all is dimmed when nothing would be made"] = function(t)
    if not has(t) then return end
    local v = B().View(model({ canCreate = false }))
    t.eq(keyed(v.children, "start").enabled, false)
end

tests["craft bar view: All off shows the box unticked"] = function(t)
    if not has(t) then return end
    local v = B().View(model({ all = false }))
    t.eq(keyed(v.children, "allRow").control.checked, false)
end

tests["craft bar view: while a run is going the steppers are off and Stop stands"] = function(t)
    if not has(t) then return end
    local v = B().View(model({ going = true, waiting = true, line = "Making Copper Bar: 0 of 5" }))
    t.eq(v.children[1].key, "status", "the run's line first")
    local next = keyed(v.children, "start")
    t.ok(next ~= nil, "the next recipe's button stands")
    if next then t.eq(next.text, "Create next", "it asks the next recipe, in plain words") end
    t.ok(keyed(v.children, "stop") ~= nil, "Stop stands")
    t.eq(keyed(v.children, "allRow"), nil, "no All row during a run")
    t.eq(keyed(v.children, "smelt"), nil, "no Smelt all during a run")
    t.eq(keyed(v.children, "row:" .. COPPER).enabled, false, "the rows are off while it runs")
    local going = B().View(model({ going = true, waiting = false, line = "Making Copper Bar: 1 of 5" }))
    t.eq(keyed(going.children, "start"), nil, "a repeat still going: no next button yet")
    t.ok(keyed(going.children, "stop") ~= nil, "Stop still stands")
end

-- ----------------------------------------------------------------- lines
tests["craft bar lines: the finish line names what can be made next, never what was made"] = function(t)
    if not has(t) then return end
    local rows = B().List(RECIPES, coveredOf, {})
    t.eq(B().NextLine(rows), "You can make now: Copper Bar x5.",
        "the first recipe that stands, at its count")
    local zeroed = B().List(RECIPES, coveredOf, { [COPPER] = 0 })
    t.eq(B().NextLine(zeroed), "You can make now: Tin Bar x3.",
        "a row set to zero is passed over for one still ticked")
    local allZero = B().List(RECIPES, coveredOf, { [COPPER] = 0, [TIN] = 0 })
    t.eq(B().NextLine(allZero), "You can make now: Copper Bar x5.",
        "every row set to zero: the first names what the bags cover for it")
    t.eq(B().NextLine({}), "Nothing more can be made from your bags right now.", "no rows stand")
    t.eq(B().NextLine(nil), "Nothing more can be made from your bags right now.", "no rows read")
end

tests["craft bar lines: the stop line gives the reason, then what is still to make"] = function(t)
    if not has(t) then return end
    local q = { rows = { { id = COPPER, name = "Copper Bar", count = 5, made = 2 } }, at = 1 }
    t.eq(B().StopLine(q, "click"), "Stopped: you stopped it. Still to make: Copper Bar x3.",
        "what is left, not what was made")
    t.eq(B().StopLine(q, "missing", "Copper Ore"),
        "Stopped: not enough Copper Ore. Still to make: Copper Bar x3.",
        "the missing reagent is named: what to get next")
    t.eq(B().StopLine(q, "station", "needs a forge"),
        "Stopped: needs a forge. Still to make: Copper Bar x3.",
        "the game's own station reason stands")
    local done = { rows = { { id = COPPER, name = "Copper Bar", count = 5, made = 5 } }, at = 1 }
    t.eq(B().StopLine(done, "click"), "Stopped: you stopped it.",
        "nothing left to make: the reason alone")
    t.eq(B().StopLine(nil, "combat"), "Stopped: you are in combat.",
        "no queue read: the reason alone")
end

-- ----------------------------------------------------------------- plain
tests["craft bar plain: the plain panel carries the same top and the same rows"] = function(t)
    if not has(t) then return end
    local rows = B().Plain(model())
    t.eq(rows[1].kind, "button")
    t.eq(rows[1].key, "start")
    t.eq(rows[1].label, "Create all", "Create all at the very top here too")
    t.eq(rows[2].key, "all")
    t.eq(rows[2].label, "All: on", "the plain panel says the box's state in words")
    local off = B().Plain(model({ all = false }))
    t.eq(off[2].label, "All: off")
    local found
    for _, r in ipairs(rows) do if r.key == "count:" .. COPPER then found = r end end
    t.ok(found ~= nil, "copper's stepper row stands")
    if found then
        t.eq(found.kind, "number")
        t.eq(found.value, 5)
        t.eq(found.min, 0)
        t.eq(found.max, 5, "capped at what the bags cover")
    end
    local going = B().Plain(model({ going = true, waiting = true, line = "Making Copper Bar: 0 of 5" }))
    t.eq(going[1].kind, "info", "the run's line first")
    t.eq(going[2].label, "Create next")
    t.eq(going[3].key, "stop")
end

return tests
