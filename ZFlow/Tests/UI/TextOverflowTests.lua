local _, ns = ...

-- The text-overflow audit (White's ask, 2026-12-02): the places a window
-- hands long game text to a single-line kit part, where the text paints
-- past the space it was given. Each fix is module-side: prose wraps
-- (DealsPanel), or the text is cut at a word end with the whole text on
-- hover (the SettingsOptions.Short / TaxiMark shape). The budgets come
-- from the kit theme's own sizes (UI/Kit/Theme.lua: pad 12, gap 8,
-- gapSmall 4, icon 20, controlColumn 200) and the client's row/line
-- drawing in Core/Client.lua, at a planning 6.4 px per label character
-- (GameFontHighlight) -- the arithmetic stands in each module's comment.
-- Made-up names at the real lengths the game reaches. Not tested in game.

local tests = {}

local DP = ns.DealsPanel
local B = ns.BuffStrip
local RL = ns.RouteList
local RT = ns.RouteTracker
local SL = ns.SellList
local PD = ns.ProfDock

local function byKey(kids, key)
    for _, p in ipairs(kids or {}) do
        if p.key == key then return p end
    end
    return nil
end

-- ---------------------------------------------------------------- DealsPanel

local VENDOR = { id = 2589, name = "Linen Cloth", kind = "vendor", qty = 3, cost = 30, gain = 90, limit = 40 }

tests["overflow: the deals panel's prose lines wrap inside its 320 window"] = function(t)
    local kids = DP.Parts({ VENDOR }, ns.Prices.Coin, 1000, 2000)
    local last = byKey(kids, "lastread")
    t.ok(last ~= nil, "the last-search line stands")
    t.eq(last and last.wrap, true, "the last-search line wraps instead of painting past the window")
    local tip = byKey(kids, "deal1tip1")
    t.ok(tip ~= nil and #tip.text > 60, "the advice line is a full sentence: " .. tostring(tip and #tip.text))
    t.eq(tip and tip.wrap, true, "the advice line wraps")
    local empty = DP.Parts({}, ns.Prices.Coin)
    t.eq(empty[1].wrap, true, "the no-deals line wraps")
    local deal = byKey(kids, "deal1")
    t.eq(deal and deal.wrap, nil, "the deal row itself is not a prose line: unchanged")
end

-- ---------------------------------------------------------------- BuffStrip

tests["overflow: a long buff name is cut to the strip, the whole name on hover"] = function(t)
    local timed = B.Children({ { name = "Greater Blessing of Salvation", left = 300, full = 600 } }, {}, "down")
    local line = timed[1]
    t.eq(line and line.kind, "line")
    t.ok(line and #line.text <= 19, "a timed name fits beside its time: " .. tostring(line and line.text))
    t.ok(line and line.text:sub(-3) == "...", "cut, with the dots")
    t.eq(line and line.tooltip, "Greater Blessing of Salvation", "the whole name on hover")
    local aura = B.Children({ { name = "Consecrated Sharpening Stone" } }, {}, "down")
    local faded = aura[1]
    t.ok(faded and #faded.text <= 22, "an aura's name fits beside its 'on': " .. tostring(faded and faded.text))
    t.eq(faded and faded.tooltip, "Consecrated Sharpening Stone")
    local gone = B.Children({ { name = "Greater Blessing of Might", gone = true } }, {}, "down")
    local grow = gone[1]
    t.ok(grow and #grow.text <= 12, "a gone buff's name fits beside 'Cast it again.': " .. tostring(grow and grow.text))
    t.eq(grow and grow.tooltip, "Greater Blessing of Might")
    local short = B.Children({ { name = "Devotion Aura", left = 300, full = 600 } }, {}, "down")
    t.eq(short[1] and short[1].text, "Devotion Aura", "a name that fits stands whole")
    t.eq(short[1] and short[1].tooltip, nil, "and needs no hover")
end

-- ---------------------------------------------------------------- RouteList

local LONG_QUEST = "The Battle for Arathi Basin's Lost Supply Lines" -- 47, at the top of a real title's reach

tests["overflow: a long route-list step is cut to the 300 window, the whole step on hover"] = function(t)
    local rows = { { text = LONG_QUEST, sub = "Boars slain: 2/8", n = 1, dist = "100 yd",
        place = { map = 1, x = 0.5, y = 0.5 } } }
    local kids = RL.Children(rows, 0, 0, nil, nil, nil, function() end)
    local line = byKey(kids, "stop1")
    t.ok(line ~= nil, "the numbered stop stands")
    t.ok(line and #line.text <= 30, "the numbered step fits: " .. tostring(line and line.text))
    t.ok(line and line.text:sub(-3) == "...", "cut, with the dots")
    t.ok(line and line.tooltip ~= nil and line.tooltip:find(LONG_QUEST, 1, true) ~= nil,
        "the whole step on hover")
    t.ok(line and line.tooltip ~= nil and line.tooltip:find(RL.TIP, 1, true) ~= nil,
        "and the click hint still stands under it")
    local held = RL.Children({ { text = LONG_QUEST, sub = "x", held = "not complete" } }, 0, 0, nil, nil, nil, nil)
    local heldLine = byKey(held, "held1")
    t.ok(heldLine and #heldLine.text <= 38, "a held step fits its wider room: " .. tostring(heldLine and heldLine.text))
    local short = RL.Children({ { text = "Boar Trouble", sub = "x", n = 1, dist = "10 yd" } }, 0, 0, nil, nil, nil, nil)
    t.eq(byKey(short, "stop1") and byKey(short, "stop1").text, "1. Boar Trouble", "a step that fits stands whole")
end

-- ---------------------------------------------------------------- RouteTracker

tests["overflow: a long tracker label is cut to the window, its count kept"] = function(t)
    local rows = { { label = LONG_QUEST, levelTag = " [55]", count = "3/8", detail = "Boars slain: 3/8",
        dist = "100 yd", current = true, place = { map = 1, x = 0.5, y = 0.5 } } }
    local kids = RT.Children(rows, nil, 0, nil, function() end)
    local line = byKey(kids, "current")
    t.ok(line ~= nil, "the current row stands")
    t.ok(line and #line.text <= 49, "the label fits the 420 window: " .. tostring(line and line.text))
    t.ok(line and line.text:sub(-3) == "3/8", "the count is kept, the title is what is cut")
    t.ok(line and line.tooltip ~= nil and line.tooltip:find(LONG_QUEST, 1, true) ~= nil,
        "the whole label on hover")
    local narrow = RT.Children(rows, nil, 0, nil, function() end, nil, nil, 320)
    local nline = byKey(narrow, "current")
    t.ok(nline and #nline.text <= 33, "a narrower saved window cuts further: " .. tostring(nline and nline.text))
    t.ok(nline and nline.text:sub(-3) == "3/8", "the count is still kept")
end

tests["overflow: the tracker's quest-item line is cut beside its long note"] = function(t)
    local line = RT.ItemLine({ id = 7001, name = "The Skull of Impending Doom and Gloom", count = 2, quality = 2 })
    t.ok(line ~= nil, "the quest-item line stands")
    t.ok(line and #line.name <= 16, "the name fits beside the note and count: " .. tostring(line and line.name))
    t.ok(line and line.name:sub(-3) == "...", "cut, with the dots")
    t.eq(line and line.item, 7001, "the item itself still on hover, where the whole name shows")
    local plain = RT.ItemLine({ id = 7002, name = "Kobold Candle", quality = 1 })
    t.eq(plain and plain.name, "Kobold Candle", "a name that fits stands whole")
end

-- ---------------------------------------------------------------- SellList item lines

tests["overflow: a long item name is cut in the item line, the item's hover keeps it whole"] = function(t)
    local line = SL.ItemLine({ key = "item:1", name = "Formula: Enchant Bracer - Superior Strength", count = 3 }, {})
    -- fix-selllist's rule (SellList.CutName): cut at a word end inside
    -- SellList.NAME_MOST, no dots; the verdict moved to the sub line.
    t.ok(line and #line.name <= SL.NAME_MOST, "the name fits its line: " .. tostring(line and line.name))
    t.ok(line and line.name ~= "Formula: Enchant Bracer - Superior Strength", "cut")
    t.ok(line and line.name:sub(-3) ~= "...", "cut at a word end, no dots")
    local plain = SL.ItemLine({ key = "item:2", name = "Linen Cloth", count = 1 }, {})
    t.eq(plain and plain.name, "Linen Cloth", "a name that fits stands whole")
end

-- ---------------------------------------------------------------- ProfDock goal

tests["overflow: the goal row's label fits beside its number control"] = function(t)
    local model = { prof = "Alchemy", skill = 300, max = 300, rows = {}, width = 384,
        goal = { name = "Enchant Bracer - Superior Strength", count = 5,
            onChange = function() end, rows = {} } }
    local kids = PD.View(model).children
    local row = byKey(kids, "goalCount")
    t.ok(row ~= nil and row.kind == "row", "the goal count row stands")
    t.ok(row and #row.label <= 26, "the label fits at the dock's own width: " .. tostring(row and row.label))
    t.eq(row and row.tooltip, "Make Enchant Bracer - Superior Strength", "the whole label on hover")
    local wide = PD.View({ prof = "Alchemy", skill = 300, max = 300, rows = {}, width = 480,
        goal = { name = "Enchant Bracer - Superior Strength", count = 5,
            onChange = function() end, rows = {} } }).children
    local wrow = byKey(wide, "goalCount")
    t.ok(wrow and #wrow.label <= 38, "a wider dock gives the label more room: " .. tostring(wrow and wrow.label))
    local short = PD.View({ prof = "Alchemy", skill = 300, max = 300, rows = {}, width = 384,
        goal = { name = "Major Healing Potion", count = 5, onChange = function() end, rows = {} } }).children
    local srow = byKey(short, "goalCount")
    t.eq(srow and srow.label, "Make Major Healing Potion", "a label that fits stands whole")
    t.eq(srow and srow.tooltip, nil, "and needs no hover")
end

tests["overflow: the goal line's label fits at the dock's least width"] = function(t)
    local kids = PD.View({ prof = "Alchemy", skill = 300, max = 300, rows = {}, width = 320,
        goal = { name = "Enchant Bracer - Superior Strength", count = 5, rows = {} } }).children
    local line = byKey(kids, "goalCount")
    t.ok(line ~= nil and line.kind == "line", "the read-only goal line stands")
    t.ok(line and #line.text <= 38, "the label fits beside its count: " .. tostring(line and line.text))
    t.eq(line and line.tooltip, "Make Enchant Bracer - Superior Strength", "the whole label on hover")
end

return tests
