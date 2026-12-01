local _, ns = ...

-- C-32 (the bag strip, the drawing half): the "Keep gear for:" strip
-- docked under the bag window, drawn from Gear/KeepDock.lua's state
-- (ns.use("gearKeepDock")): api.State() says whether it shows, where
-- it stands, and each role's tick; a click goes back through
-- api.Click(role, on), which writes the tick as the Flow Seller's
-- does (SellList.SaveTick, char state.gear.keepFor). The mechanics
-- (following the bags, the switch, combat, the pack's roles) are
-- Zen's (Gear/KeepDock.lua, Tests/Gear/KeepDock.lua); these tests
-- cover the drawing: the parts, the place, the faded state, the
-- compact words. Fake client, the real class packs. Not seen in game.
--
-- Red before the code: the drawing first stood on its own reads;
-- batch 9 landed Gear/KeepDock with the interface above, and the
-- drawing was rebuilt on it. Against the old drawing these tests
-- fail (Dock took a bag anchor, Children took a keep-for block,
-- combat left the ticks clickable).

local KS = ns.KeepStrip
local tests = {}

local WIDE = { frame = "ContainerFrameCombinedBags", l = 100, r = 800, b = 100, t = 500 }
local NARROW = { frame = "ContainerFrame1", l = 600, r = 900, b = 100, t = 300, moneyBottom = 104 }
local MOVED = { frame = "ContainerFrame1", l = 200, r = 500, b = 40, t = 240, moneyBottom = 44 }

-- A player of the given class, with the dock mechanics declared as
-- the addon declares them. opts: keep (the switch as saved), ticks
-- (the saved keepFor table).
local function boot(class, opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    local account = {}
    if opts.keep ~= nil then account.settings = { gear = { keepOffspec = opts.keep } } end
    local char = {}
    if opts.ticks ~= nil then char.state = { gear = { keepFor = opts.ticks } } end
    c.setSaved(ns.id.accountDB, account)
    c.setSaved(ns.id.charDB, char)
    c.setClass(class)
    c.setLevel(10)
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    ns.Reservations.Declare(k)
    ns.SellList.Declare(k)
    ns.GearOffSpec.Declare(k)
    ns.GearKeepDock.Declare(k)
    local api = nil
    if type(KS) == "table" and type(KS.Declare) == "function" then api = KS.Declare(k) end
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, api
end

local function rec(c)
    local wins = c.kitWindows()
    if type(wins) ~= "table" then return nil end
    return wins.keepStrip
end

local function partOf(r, key)
    if type(r) ~= "table" or type(r.parts) ~= "table" then return nil end
    for _, p in ipairs(r.parts) do
        if p.key == key then return p end
    end
    return nil
end

local function partAt(r, i)
    if type(r) ~= "table" or type(r.parts) ~= "table" then return nil end
    return r.parts[i]
end

-- A dock state as GearKeepDock.State gives it, for a paladin.
local STATE_PAL = {
    shown = true, label = "Keep gear for:", greyed = false, readOnly = false,
    place = { l = 100, r = 800, t = 100, b = 80, under = "ContainerFrameCombinedBags" },
    rows = {
        { role = "dps", name = "Retribution", checked = false, enabled = true },
        { role = "heal", name = "Holy", checked = false, enabled = true },
        { role = "tank", name = "Protection", checked = false, enabled = true },
    },
}

tests["keep strip: the module and its builders exist"] = function(t)
    t.eq(type(KS), "table", "ns.KeepStrip exists")
    if type(KS) ~= "table" then return end
    t.eq(type(KS.Declare), "function", "KeepStrip.Declare exists")
    t.eq(type(KS.Children), "function", "KeepStrip.Children exists")
    t.eq(type(KS.Dock), "function", "KeepStrip.Dock exists")
    t.eq(type(KS.ShortRule), "function", "KeepStrip.ShortRule exists")
end

tests["keep strip: the dock point stands under the bag window, at its place and height"] = function(t)
    if type(KS) ~= "table" or type(KS.Dock) ~= "function" then return t.ok(false, "no KeepStrip.Dock") end
    local point, width, height = KS.Dock(STATE_PAL)
    t.eq(point, { "TOPLEFT", "BOTTOMLEFT", 100, 100 }, "the top-left at the place's top-left")
    t.eq(width, 700, "the place's full width")
    t.eq(height, 20, "the place's own height")
    t.eq(KS.Dock(nil), nil, "no state, no dock")
    t.eq(KS.Dock({ shown = false }), nil, "a hidden state has no place")
    t.eq(KS.Dock({ shown = true, place = { l = 10, r = 10, t = 30, b = 10 } }), nil, "a place of no width")
    t.eq(KS.Dock({ shown = true, place = { l = 10, r = 90, t = 10, b = 30 } }), nil, "a place of no height")
    t.eq(KS.Dock({ shown = true, place = { l = 10, r = 90, t = "top", b = 10 } }), nil, "a broken place")
end

tests["keep strip: names shorten by rule, never by a nickname list"] = function(t)
    if type(KS) ~= "table" or type(KS.ShortRule) ~= "function" then return t.ok(false, "no KeepStrip.ShortRule") end
    t.eq(KS.ShortRule("Feral (Cat)"), "Cat", "the word in brackets is the telling one")
    t.eq(KS.ShortRule("Feral (Bear)"), "Bear", "the other bracket word")
    t.eq(KS.ShortRule("Arms / Fury"), "Arms", "else the first word")
    t.eq(KS.ShortRule("Protection"), "Protection", "a single word stands")
    t.eq(KS.ShortRule("Restoration"), "Restoration", "a single long word stands")
end

tests["keep strip: children carry the state's label and one tick per row, in order"] = function(t)
    if type(KS) ~= "table" or type(KS.Children) ~= "function" then return t.ok(false, "no KeepStrip.Children") end
    local kids = KS.Children(STATE_PAL, 700, ns.Packs.PALADIN, nil)
    t.eq(#kids, 4, "the label and three ticks")
    t.eq(kids[1].kind, "line", "the label is a line")
    t.eq(kids[1].text, "Keep gear for:", "the label is the state's own words")
    t.eq(kids[2].kind, "checkbox", "a tick is a checkbox")
    t.eq(kids[2].key, "keep.dps", "the first tick's key, as the sell list's")
    t.eq(kids[2].label, "Retribution", "the first tick is named for its role")
    t.eq(kids[3].label, "Holy", "the second tick")
    t.eq(kids[4].label, "Protection", "the third tick")
    t.eq(kids[2].checked, false, "an unticked row renders unticked")
    t.eq(kids[2].enabled, true, "an enabled row renders usable")
end

tests["keep strip: a ticked row renders ticked; a row the state disables renders off"] = function(t)
    if type(KS) ~= "table" or type(KS.Children) ~= "function" then return t.ok(false, "no KeepStrip.Children") end
    local state = {
        shown = true, label = "Keep gear for:", greyed = false, readOnly = true,
        place = { l = 100, r = 800, t = 100, b = 80 },
        rows = {
            { role = "dps", name = "Retribution", checked = false, enabled = false },
            { role = "tank", name = "Protection", checked = true, enabled = false },
        },
    }
    local kids = KS.Children(state, 700, ns.Packs.PALADIN, nil)
    t.eq(kids[3].checked, true, "the ticked row is ticked")
    t.eq(kids[2].checked, false, "the unticked row is unticked")
    t.eq(kids[2].enabled, false, "a disabled row renders off (read-only, as in combat)")
    t.eq(kids[3].enabled, false, "the ticked row is off too")
    t.eq(kids[1].kind, "line", "read-only alone does not fade the label")
end

tests["keep strip: while the switch is off the strip stands faded and its ticks are off"] = function(t)
    if type(KS) ~= "table" or type(KS.Children) ~= "function" then return t.ok(false, "no KeepStrip.Children") end
    local state = {
        shown = true, label = "Keep gear for:", greyed = true, readOnly = true,
        place = { l = 100, r = 800, t = 100, b = 80 },
        rows = {
            { role = "dps", name = "Retribution", checked = false, enabled = false },
            { role = "tank", name = "Protection", checked = true, enabled = false },
        },
    }
    local kids = KS.Children(state, 700, ns.Packs.PALADIN, nil)
    t.eq(kids[1].kind, "fadedLine", "the label is drawn faded")
    t.eq(kids[2].enabled, false, "a tick cannot be used")
    t.eq(kids[3].enabled, false, "the other tick cannot be used")
    t.eq(kids[3].checked, true, "the saved tick still shows as ticked")
end

tests["keep strip: a narrow strip shortens the label and the names by rule"] = function(t)
    if type(KS) ~= "table" or type(KS.Children) ~= "function" then return t.ok(false, "no KeepStrip.Children") end
    local state = {
        shown = true, label = "Keep gear for:", greyed = false, readOnly = false,
        place = { l = 600, r = 900, t = 100, b = 80 },
        rows = {
            { role = "dps", name = "Feral (Cat)", checked = false, enabled = true },
            { role = "heal", name = "Restoration", checked = false, enabled = true },
            { role = "tank", name = "Feral (Bear)", checked = false, enabled = true },
        },
    }
    local kids = KS.Children(state, 300, ns.Packs.DRUID, nil)
    t.eq(kids[1].text, "Keep for:", "the label shortens")
    t.eq(kids[2].label, "Cat", "the bracket word stands for the dps role")
    t.eq(kids[3].label, "Restoration", "a single word stands as it is")
    t.eq(kids[4].label, "Bear", "the bracket word stands for the tank role")
    local wide = KS.Children(state, 700, ns.Packs.DRUID, nil)
    t.eq(wide[1].text, "Keep gear for:", "a wide strip keeps the full label")
    t.eq(wide[2].label, "Feral (Cat)", "a wide strip keeps the full name")
end

tests["keep strip: no bag window, no strip; a bag window docks it"] = function(t)
    local _, c, api = boot("PALADIN")
    if api == nil then return t.ok(false, "no api from Declare") end
    api.Refresh()
    local r = rec(c)
    t.ok(r == nil or r.shown ~= true, "no strip while no bag window shows")
    c.setBagAnchor(WIDE)
    api.Refresh()
    r = rec(c)
    t.ok(r ~= nil, "the strip is drawn once a bag window shows")
    if r == nil then return end
    t.eq(r.shown, true, "the strip is shown")
    t.eq(r.point, { "TOPLEFT", "BOTTOMLEFT", 100, 100 }, "docked at the window's bottom-left")
    t.eq(r.width, 700, "as wide as the window")
    t.eq(r.height, 20, "the dock's own height")
    local label = partAt(r, 1)
    t.eq(label.text, "Keep gear for:", "the label stands at its left")
    t.eq(partOf(r, "keep.dps").text, "Retribution", "the first tick's name")
    t.eq(partOf(r, "keep.heal").text, "Holy", "the second tick's name")
    t.eq(partOf(r, "keep.tank").text, "Protection", "the third tick's name")
    t.eq(api.Shown(), true, "the api says shown")
end

tests["keep strip: the strip goes away with the bag window"] = function(t)
    local _, c, api = boot("PALADIN")
    if api == nil then return t.ok(false, "no api from Declare") end
    c.setBagAnchor(WIDE)
    api.Refresh()
    t.eq(rec(c).shown, true, "shown with the bags")
    c.setBagAnchor(nil)
    api.Refresh()
    t.eq(rec(c).shown, false, "hidden when the bag window goes")
    t.eq(api.Shown(), false, "the api says hidden")
end

tests["keep strip: a class with a single role has no strip"] = function(t)
    local _, c, api = boot("MAGE")
    if api == nil then return t.ok(false, "no api from Declare") end
    c.setBagAnchor(WIDE)
    api.Refresh()
    local r = rec(c)
    t.ok(r == nil or r.shown ~= true, "nothing to choose: no strip")
end

tests["keep strip: a bag redraw moves the strip with the window"] = function(t)
    local _, c, api = boot("PALADIN")
    if api == nil then return t.ok(false, "no api from Declare") end
    c.setBagAnchor(NARROW)
    api.Refresh()
    t.eq(rec(c).point, { "TOPLEFT", "BOTTOMLEFT", 600, 100 }, "docked at the backpack")
    c.setBagAnchor(MOVED)
    c.fireBagRedraw()
    local r = rec(c)
    t.eq(r.point, { "TOPLEFT", "BOTTOMLEFT", 200, 40 }, "the strip followed the window")
    t.eq(r.width, 300, "and takes its width")
end

tests["keep strip: ticking writes the tick; unticking the last one hands back to the switch"] = function(t)
    local k, c, api = boot("PALADIN")
    if api == nil then return t.ok(false, "no api from Declare") end
    c.setBagAnchor(WIDE)
    api.Refresh()
    t.eq(c.kitClick("keepStrip", "keep.tank"), true, "the tank tick is clickable")
    t.eq(k.store:get("char", "state.gear.keepFor"), { tank = true }, "the tick was saved")
    t.eq(c.kitClick("keepStrip", "keep.tank"), true, "the tank tick is clickable again")
    local after = k.store:get("char", "state.gear.keepFor")
    t.ok(after == nil or next(after) == nil, "unticking the last tick clears the ticks")
end

tests["keep strip: while the switch is off a tick click writes nothing"] = function(t)
    local k, c, api = boot("PALADIN", { keep = false })
    if api == nil then return t.ok(false, "no api from Declare") end
    c.setBagAnchor(WIDE)
    api.Refresh()
    local r = rec(c)
    t.eq(r.shown, true, "the strip still stands, faded")
    t.eq(c.kitClick("keepStrip", "keep.tank"), false, "a faded tick cannot be clicked")
    t.eq(k.store:get("char", "state.gear.keepFor"), nil, "nothing was written")
end

tests["keep strip: in combat the strip draws, its ticks are off, and a click writes nothing"] = function(t)
    local k, c, api = boot("PALADIN")
    if api == nil then return t.ok(false, "no api from Declare") end
    c.setBagAnchor(WIDE)
    c.setCombat(true)
    api.Refresh()
    t.eq(rec(c).shown, true, "the strip draws in combat")
    t.eq(c.kitClick("keepStrip", "keep.tank"), false, "a tick is off in combat (the dock's read-only)")
    t.eq(k.store:get("char", "state.gear.keepFor"), nil, "and the click writes nothing")
    c.setCombat(false)
    api.Refresh()
    t.eq(c.kitClick("keepStrip", "keep.tank"), true, "out of combat the tick is clickable")
    t.eq(k.store:get("char", "state.gear.keepFor"), { tank = true }, "and the tick is saved")
end

tests["keep strip: a narrow bag shortens the words in the drawn strip"] = function(t)
    local _, c, api = boot("DRUID")
    if api == nil then return t.ok(false, "no api from Declare") end
    c.setBagAnchor(NARROW)
    api.Refresh()
    local r = rec(c)
    t.eq(partAt(r, 1).text, "Keep for:", "the label is shortened")
    t.eq(partOf(r, "keep.dps").text, "Cat", "the dps name is shortened by rule")
    t.eq(partOf(r, "keep.tank").text, "Bear", "the tank name is shortened by rule")
    t.eq(partOf(r, "keep.heal").text, "Restoration", "the heal name stands")
end

return tests
