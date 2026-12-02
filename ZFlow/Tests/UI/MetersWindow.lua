local _, ns = ...

-- D-33, the window: Rotation/Meters.lua has the data (the game's threat
-- and damage-meter reads, sorted by its own pure core) and says it by the
-- word only; its file says the window is Muse's. This file tests the
-- window's parts and its module surface (Open, Close, Shown, Parts) on
-- the fake client: two lists, Threat and Damage per second, the top two
-- and you, a bar under each readable row, a hidden row said as hidden
-- with no bar, a missing read said in the meters' own words.
--
-- Fails before the change: ns.MetersWindow is nil.

local MW = ns.MetersWindow
local M = ns.Meters
local tests = {}

local THREAT = {
    { name = "Tank", value = 100, me = false },
    { name = "Zen Tao", value = 87, me = true },
    { name = "Mage", value = 40, me = false },
}
local DPS = {
    { name = "Mage", value = 1523, me = false },
    { name = "Zen Tao", value = 1200, me = true },
}

local function byKey(kids, key)
    for _, p in ipairs(kids or {}) do
        if p.key == key then return p end
    end
    return nil
end

local function start()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local api = MW.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, api
end

tests["meters window: the parts are the two lists, a bar under each readable row"] = function(t)
    if type(MW) ~= "table" then return t.ok(false, "no UI/MetersWindow.lua") end
    local kids = MW.Parts(THREAT, DPS, true)
    t.eq(byKey(kids, "threatHead").text, M.THREAT, "the threat list's heading is the meters' own word")
    t.eq(byKey(kids, "dpsHead").text, M.DPS, "the damage list's heading")
    local first = byKey(kids, "threat1")
    t.eq(first and first.kind, "stack", "a row is a line over its bar")
    t.eq(first and first.children[1].text, "Tank", "the row's name")
    t.eq(first and first.children[2].value, 100, "the bar carries the value")
    t.eq(first and first.children[2].max, 100, "the biggest value in the list is the bars' top")
    local mine = byKey(kids, "threat2")
    t.ok(mine and mine.children[1].text:find("(you)", 1, true) ~= nil, "your row says it is you")
    local dpsFirst = byKey(kids, "dps1")
    t.eq(dpsFirst and dpsFirst.children[2].max, 1523, "the damage bars top out at their own list's biggest")
    t.eq(dpsFirst and dpsFirst.children[2].text, "1.5k", "the amount in the meters' short form")
    t.ok(ns.Kit.Window({ id = "metersWindow", title = "x", children = kids }) ~= nil, "the kit takes the parts")
end

tests["meters window: only the meters' rows stand (the top two and you)"] = function(t)
    if type(MW) ~= "table" then return t.ok(false, "no UI/MetersWindow.lua") end
    local many = {}
    for i = 1, 6 do many[i] = { name = "P" .. i, value = 100 - i, me = i == 6 } end
    local kids = MW.Parts(many, {}, true)
    t.ok(byKey(kids, "threat3") ~= nil, "three rows stand")
    t.eq(byKey(kids, "threat4"), nil, "and no fourth")
    t.ok(byKey(kids, "threat3").children[1].text:find("(you)", 1, true) ~= nil,
        "you hold the last row though your value is the smallest")
end

tests["meters window: a hidden row is said as hidden and carries no bar"] = function(t)
    if type(MW) ~= "table" then return t.ok(false, "no UI/MetersWindow.lua") end
    local kids = MW.Parts({ { name = "Tank", value = 5, me = false, hidden = true } }, {}, true)
    local row = byKey(kids, "threat1")
    t.eq(row and row.kind, "line", "a plain line, not a stack")
    t.eq(row and row.right, M.HIDDEN, "said as hidden, never a guessed number")
end

tests["meters window: a missing read and an empty list are said in the meters' own words"] = function(t)
    if type(MW) ~= "table" then return t.ok(false, "no UI/MetersWindow.lua") end
    local kids = MW.Parts(nil, {}, true)
    t.eq(byKey(kids, "threatNone").text, M.NO_READ:format("threat"), "no threat read on this client")
    t.eq(byKey(kids, "dpsNone").text, "  no fight on the damage meter now.", "an empty damage list, as the word says it")
end

tests["meters window: not in a group and no dummy: the one not-shown line"] = function(t)
    if type(MW) ~= "table" then return t.ok(false, "no UI/MetersWindow.lua") end
    local kids = MW.Parts(THREAT, DPS, false)
    t.eq(#kids, 1)
    t.eq(kids[1].text, M.NOT_SHOWN)
end

tests["meters window module: Open draws the window from the fake's reads; Close and Shown agree"] = function(t)
    if type(MW) ~= "table" then return t.ok(false, "no UI/MetersWindow.lua") end
    local _, c, api = start()
    c.setGrouped(true)
    c.setGroupThreat(THREAT)
    c.setDamageMeter(DPS)
    t.eq(api.Shown(), false, "closed before it is opened")
    t.eq(api.Open(), true, "the window opens in a group")
    local win = c.kitWindows()[MW.ID]
    t.ok(win and win.shown == true, "the fake drew it, shown")
    t.eq(api.Shown(), true)
    api.Close()
    t.eq(api.Shown(), false, "and Close closes it")
end

tests["meters window module: solo with no dummy target, Open says the meters are not shown"] = function(t)
    if type(MW) ~= "table" then return t.ok(false, "no UI/MetersWindow.lua") end
    local _, c, api = start()
    c.setGrouped(false)
    local kids = api.Parts()
    t.eq(kids and kids[1] and kids[1].text, M.NOT_SHOWN, "the parts are the not-shown line")
end

return tests
