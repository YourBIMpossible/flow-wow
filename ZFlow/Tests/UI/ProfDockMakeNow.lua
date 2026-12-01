local _, ns = ...

-- FLOW-PARITY E-53 (lead section 1115; Zen-3's runner-up, from-zen RESULTS
-- ~:13409-13416; Flow Modules/Crafting/CraftHint.lua b657e6e5:497-530): the
-- professions panel says, under a "make" step, how many the bags let you
-- make now (Items/CraftHint.lua MakeNow, read off one plan, so it agrees
-- with the rows); and when nothing here gives a skill point, a done line
-- and the route's next step. Look only: no Make button, nothing crafts.
-- Our own words. Made-up recipes and items.
-- Fails before: CraftHint had no caller; the panel had no such lines.
local tests = {}
local function D() return ns.ProfDock end

local NAMES = { [2] = "Test Bar", [51] = "Test Nail" }
local BOOK = { ["Test Nail"] = { profession = "Blacksmithing", makes = 51, yield = 1, mats = { [2] = 1 } } }
local function input()
    return { prof = "Blacksmithing", skill = 50, max = 75, book = BOOK, bags = { [2] = 3 }, bank = {},
        name = function(item) return NAMES[item] end }
end

local function keyed(view, key)
    for _, part in ipairs(view.children) do if part.key == key then return part end end
    return nil
end

local function textOf(part)
    if part == nil then return nil end
    return part.text
end

local function plainHas(model, text)
    for _, l in ipairs(D().Plain(model)) do
        if l.text == text then return true end
    end
    return false
end

tests["prof dock E-53: how many the bags make now, read off the plan"] = function(t)
    if type(D().MakeNow) ~= "function" then return t.ok(false, "no ProfDock.MakeNow") end
    local step = { kind = "craft", recipe = "Test Nail", item = 51, count = 5 }
    t.eq(D().MakeNow(step, input()), 3, "3 bars: 3 of the 5")
    local one = input()
    one.bags = {}
    t.eq(D().MakeNow(step, one), 0, "no bars: none")
    local unread = input()
    unread.bags = nil
    t.eq(D().MakeNow(step, unread), nil, "bags not read: not said")
    t.eq(D().MakeNow({ kind = "take_bank", item = 2, count = 1 }, input()), nil, "not a make step")
    t.eq(D().MakeNow({ kind = "craft", recipe = "Unknown", count = 1 }, input()), nil, "a recipe not in the book")
    t.eq(D().MakeNowLine(3), "Your bags make 3 of these now")
    t.eq(D().MakeNowLine(0), "Your bags make none of these yet")
    t.eq(D().MakeNowLine(nil), nil)
end

tests["prof dock E-53: the make-now line stands under the next step, in the panel and the plain lines"] = function(t)
    if type(D().MakeNow) ~= "function" then return t.ok(false, "no ProfDock.MakeNow") end
    local model = { prof = "Blacksmithing", skill = 50, max = 75, rows = {}, makeNow = 3,
        next = D().Next({ { kind = "craft", recipe = "Test Nail", item = 51, count = 5 } }, nil, nil, input()) }
    local view = D().View(model)
    local part = keyed(view, "makeNow")
    t.ok(part ~= nil, "a make-now line")
    t.eq(textOf(part), D().MakeNowLine(3))
    t.ok(plainHas(model, D().MakeNowLine(3)), "in the plain lines too")
    for _, p in ipairs(view.children) do
        t.ok(p.kind ~= "footer" and p.kind ~= "button", "no button: look only")
    end
    t.ok(view.height >= D().Height({}, {}, { bar = true }) + D().LINE_HEIGHT, "room for the line")
end

tests["prof dock E-53: nothing gives a point here: done, then the route's next step"] = function(t)
    if type(D().Done) ~= "function" then return t.ok(false, "no ProfDock.Done") end
    t.eq(D().Done("Blacksmithing", 50, "Boars"), { text = "Done for now: Blacksmithing is 50", sub = "Next: Boars" })
    t.eq(D().Done("Blacksmithing", 50, nil), { text = "Done for now: Blacksmithing is 50" })
    t.eq(D().Done(nil, 50, "Boars"), nil, "the profession not known: no line")
    t.eq(D().Done("Blacksmithing", nil, "Boars"), nil, "the skill not read: no line")
    local model = { prof = "Blacksmithing", skill = 50, max = 75, rows = {},
        next = D().Next({}, "no recipe", nil, input()), done = D().Done("Blacksmithing", 50, "Boars") }
    local view = D().View(model)
    t.eq(textOf(keyed(view, "done")), "Done for now: Blacksmithing is 50")
    t.eq(textOf(keyed(view, "doneNext")), "Next: Boars")
    t.ok(plainHas(model, "Done for now: Blacksmithing is 50"), "in the plain lines")
    t.ok(plainHas(model, "Next: Boars"))
    for _, s in ipairs({ D().MakeNowLine(3), D().Done("Blacksmithing", 50, "Boars").text }) do
        t.ok(not s:find("Flow", 1, true), "our own words: " .. s)
    end
end

tests["prof dock E-53: the done line only when the plan has nothing to make"] = function(t)
    if type(D().DoneFor) ~= "function" then return t.ok(false, "no ProfDock.DoneFor") end
    local i = input()
    t.eq(D().DoneFor(D().Next({}, "no recipe", nil, i), i, "Boars"),
        { text = "Done for now: Blacksmithing is 50", sub = "Next: Boars" })
    t.eq(D().DoneFor(D().Next({}, "no reading", nil, i), i, "Boars"), nil, "the skill not read: the reason only")
    t.eq(D().DoneFor(D().Next({ { kind = "craft", recipe = "Test Nail", count = 1 } }, nil, nil, i), i, "Boars"), nil,
        "something to make: no done line")
end

-- Twin's N1 on 2b25e110 (lead section 1118): the line counts what is made;
-- with the recipe's yield read, crafts times yield; with it not read, "some",
-- never a number guessed from 1.
-- Fails before: an unread yield was taken as 1 and a number was said.
tests["prof dock E-53 r2: a yield not read says some, never a number"] = function(t)
    if type(D().MakeNow) ~= "function" then return t.ok(false, "no ProfDock.MakeNow") end
    local step = { kind = "craft", recipe = "Test Nail", item = 51, count = 5 }
    local two = input()
    two.book = { ["Test Nail"] = { profession = "Blacksmithing", makes = 51, yield = 2, mats = { [2] = 1 } } }
    t.eq(D().MakeNow(step, two), 6, "3 crafts of 2 each")
    local unread = input()
    unread.book = { ["Test Nail"] = { profession = "Blacksmithing", makes = 51, mats = { [2] = 1 } } }
    t.eq(D().MakeNow(step, unread), "some", "the yield not read")
    unread.bags = {}
    t.eq(D().MakeNow(step, unread), 0, "none is none, whatever the yield")
    t.eq(D().MakeNowLine("some"), "Your bags make some of these now")
end

return tests
