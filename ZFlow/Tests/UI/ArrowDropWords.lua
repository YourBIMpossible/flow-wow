local _, ns = ...

-- Parity row A2-12 (lead section 794): a quest step with no place (words
-- only) also says which creatures dropped what it needs (UI/Arrow.lua
-- Arrow.DropWords, through Nav/DropLines.lua). A stand-in lines module is put
-- on ns.Nav for each test and the one there before is put back. The pure
-- part only: the hook in the arrow's source reads the store and the item
-- names, which these tests do not drive. Not tested in game.

local tests = {}

local function withLines(standIn, fn)
    local saved = ns.Nav.DropLines
    ns.Nav.DropLines = standIn
    local ok, err = pcall(fn)
    ns.Nav.DropLines = saved
    if not ok then error(err, 0) end
end

-- Answers one line per creature in the book that dropped the item asked for.
local function fakeLines()
    local L = { asked = {} }
    function L.Rows(book, itemName, nameOf)
        L.asked[#L.asked + 1] = itemName
        local out = {}
        for _, e in pairs(book) do
            if nameOf(e.item) == itemName then out[#out + 1] = { name = e.name, npc = e.npc } end
        end
        return out
    end
    function L.Lines(rows, levelOf, rateOf)
        L.rateOf = rateOf
        local out = {}
        for i, r in ipairs(rows) do
            local name = r.name
            if type(levelOf) == "function" then name = name .. " (" .. tostring(levelOf(r.npc)) .. ")" end
            out[i] = name .. " drops it"
        end
        return out
    end
    return L
end

local BOOK = { [1] = { name = "Wolf", item = 5, npc = 299 } }
local function nameOf(key) if key == 5 then return "Stringy Wolf Meat" end return nil end
local function worded()
    return { quest = 33, objective = 1, label = "Wolves", detail = "Stringy Wolf Meat: 0/6", still = true,
             lines = { "Wolves", "Stringy Wolf Meat: 0/6", "No place known." } }
end

tests["drop words: a words-only step gets the drop lines after its own"] = function(t)
    local L = fakeLines()
    withLines(L, function()
        local step = worded()
        local out = ns.Arrow.DropWords(step, BOOK, nameOf)
        t.eq(L.asked, { "Stringy Wolf Meat" }, "the objective's item")
        t.eq(out.lines, { "Wolves", "Stringy Wolf Meat: 0/6", "No place known.", "Wolf drops it" })
        t.eq(#step.lines, 3, "the step handed in is not changed")
    end)
end

tests["drop words: a step with a place, a why line or no module is as before"] = function(t)
    withLines(fakeLines(), function()
        local placed = worded()
        placed.place = { map = 1, x = 0.5, y = 0.5 }
        t.ok(ns.Arrow.DropWords(placed, BOOK, nameOf) == placed, "a step with a place")
        local why = { still = true, lines = { "no directions" }, why = true }
        t.ok(ns.Arrow.DropWords(why, BOOK, nameOf) == why, "the why line has no quest")
        local none = worded()
        t.ok(ns.Arrow.DropWords(none, {}, nameOf) == none, "nothing recorded: no lines")
    end)
    withLines(nil, function()
        local step = worded()
        t.ok(ns.Arrow.DropWords(step, BOOK, nameOf) == step, "no lines module")
    end)
end

tests["drop words: a lines module that fails leaves the step as it was"] = function(t)
    local broken = fakeLines()
    function broken.Rows() error("lines broke") end
    withLines(broken, function()
        local step = worded()
        t.ok(ns.Arrow.DropWords(step, BOOK, nameOf) == step)
    end)
end

-- The level reader (Nav/MobLevel.lua ML.From) is handed on to the lines.
tests["drop words: a level reader is handed on to the lines"] = function(t)
    withLines(fakeLines(), function()
        local asked = {}
        local function levelOf(npc)
            asked[#asked + 1] = npc
            return 7
        end
        local out = ns.Arrow.DropWords(worded(), BOOK, nameOf, levelOf)
        t.eq(asked, { 299 }, "asked of the creature in the row")
        t.eq(out.lines[4], "Wolf (7) drops it")
        local plain = ns.Arrow.DropWords(worded(), BOOK, nameOf, nil)
        t.eq(plain.lines[4], "Wolf drops it", "no reader: no level")
        local odd = ns.Arrow.DropWords(worded(), BOOK, nameOf, "not a function")
        t.eq(odd.lines[4], "Wolf drops it", "an odd reader is not handed on")
    end)
end

-- Arrow.DropLevels: the reader from the player's own Questie, or nil.
tests["drop words: the level reader comes from the client's Questie, or is nil"] = function(t)
    local saved = ns.Nav.MobLevel
    local ok, err = pcall(function()
        local got = {}
        ns.Nav.MobLevel = { From = function(db) got[#got + 1] = db; return function() return 3, 4 end end }
        local db = { name = "QuestieDB" }
        local client = { questieModule = function(name) if name == "QuestieDB" then return db end return nil end }
        local levelOf = ns.Arrow.DropLevels(client)
        t.eq(type(levelOf), "function")
        t.ok(got[1] == db, "asked with the client's QuestieDB")
        t.eq(ns.Arrow.DropLevels({ questieModule = function() error("no questie") end }), nil, "a client that fails")
        t.eq(ns.Arrow.DropLevels({}), nil, "a client without the read")
        t.eq(ns.Arrow.DropLevels(nil), nil, "no client")
        ns.Nav.MobLevel = { From = function() error("broke") end }
        t.eq(ns.Arrow.DropLevels(client), nil, "a reader that fails")
        ns.Nav.MobLevel = { From = function() return "odd" end }
        t.eq(ns.Arrow.DropLevels(client), nil, "an odd answer")
        ns.Nav.MobLevel = nil
        t.eq(ns.Arrow.DropLevels(client), nil, "no level module")
    end)
    ns.Nav.MobLevel = saved
    if not ok then error(err, 0) end
end

-- FLOW-PARITY A2-12 (b): the rate reader (Nav/DropLines.lua RateFor) is
-- handed on to the lines; anything that is not a function is left out.
-- Red before the code: DropWords took no fifth value.
tests["drop words: the rate reader is handed to the lines, or nothing"] = function(t)
    local L = fakeLines()
    withLines(L, function()
        local function rateOf() return 12 end
        ns.Arrow.DropWords(worded(), BOOK, nameOf, nil, rateOf)
        t.ok(L.rateOf == rateOf, "the reader reaches the lines")
        ns.Arrow.DropWords(worded(), BOOK, nameOf, nil, "x")
        t.eq(L.rateOf, nil, "not a function: left out")
    end)
end

return tests
