local _, ns = ...

-- Your Buffs, the owner's form (2026-11-28): "I do not want a
-- header I just need rows that draw down as the time draws
-- down. With options in any direction the user chooses based
-- on their UI preference." So: no title bar on the window and
-- no standing line that says what the strip is — the rows are
-- the strip. And a direction the player picks: down (rows run
-- downward, as today), up (rows run upward from where the
-- strip stands), right or left (rows run sideways — the kit
-- carries the choice on the window as `flow`; the sideways
-- drawing itself is the client's, named as a CLIENT NEED in
-- the READY). The kit's window title becomes optional to make
-- a headerless window possible at all. Red before the code:
-- the kit refuses a window with no title, the strip still
-- builds one, and there is no direction anywhere.

local B = ns.BuffStrip
local K = ns.Kit
local tests = {}

local ICONS = { ["Test Intellect"] = "tex.intellect", ["Test Ward"] = "tex.ward" }
local ROWS = {
    { name = "Test Intellect", left = 750, full = 1500, soon = false },
    { name = "Test Ward", soon = false },
}

tests["buff flow: a kit window needs no title, and carries its flow"] = function(t)
    local bare = K.Window({ id = "Bare", children = { { kind = "line", text = "x" } } })
    t.ok(bare ~= nil, "a window with no title builds: no header")
    t.eq(bare and bare.title, nil)
    local flowed = K.Window({ id = "Bare", flow = "up", children = {} })
    t.eq(flowed and flowed.flow, "up", "the chosen direction stands on the window")
    t.eq(K.Window({ id = "Bare", flow = "sideways", children = {} }), nil, "a direction that is not one is refused")
    local titled = K.Window({ id = "Bare", title = "T", children = {} })
    t.eq(titled and titled.title, "T", "a title still stands where one is given")
end

tests["buff flow: up runs the rows upward, the bar under its own row"] = function(t)
    local down = B.Children(ROWS, ICONS, "down")
    t.eq(down[1].text, "Test Intellect")
    t.eq(down[2].kind, "bar")
    t.eq(down[3].text, "Test Ward")
    local up = B.Children(ROWS, ICONS, "up")
    t.eq(up[1].text, "Test Ward", "the last buff stands first: the rows run up")
    t.eq(up[2].text, "Test Intellect")
    t.eq(up[3].kind, "bar", "the bar stays under its own row")
    local side = B.Children(ROWS, ICONS, "right")
    t.eq(side[1].text, "Test Intellect", "sideways keeps the order: the drawing turns it")
end

tests["buff flow: the height holds no title bar and no standing line"] = function(t)
    t.eq(B.HEAD, nil, "the title bar's room is gone")
    t.eq(B.ABOUT, nil, "no standing line says what the strip is: the rows are the strip")
    t.eq(B.Height({}), B.PAD, "an empty strip is its own padding only")
    t.ok(type(B.PAD) == "number" and B.PAD < 34, "less room than the headered window took")
    local timed = B.Height({ { name = "A", left = 10, soon = false } })
    t.eq(timed, B.PAD + B.ROW + B.BAR)
end

tests["buff flow: docked upward, the strip grows up from under the frame"] = function(t)
    local rect = { l = 20, r = 250, b = 640, t = 740 }
    t.eq(B.Dock(rect, 1024, 768, 94, "up"), { "BOTTOMLEFT", "BOTTOMLEFT", 20, 640 - B.GAP - 94 },
        "anchored by its bottom: new rows stand above")
    t.eq(B.Dock(rect, 1024, 768, 94, "down"), { "TOPLEFT", "BOTTOMLEFT", 20, 640 - B.GAP }, "down as today")
    t.eq(B.Dock(rect, 1024, 768, 94), { "TOPLEFT", "BOTTOMLEFT", 20, 640 - B.GAP }, "no direction: down")
end

tests["buff flow: the strip the module builds has no header"] = function(t)
    if type(ns.offline) ~= "table" or type(ns.offline.addon) ~= "function" then
        t.skip("no whole add-on offline")
        return
    end
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, {})
    c.setScreen(1024, 768)
    c.setFrameRect(B.FRAME, { l = 20, r = 250, b = 640, t = 740 })
    c.setClass("MAGE")
    local trees = {}
    local draw = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        trees[#trees + 1] = tree
        return draw(id, tree, extra)
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    local before = #addon.problems:list()
    c.setPlayerBuffs({ ["Arcane Intellect"] = 1500 })
    c.advance(B.EVERY + 0.1, 2)
    local tree = trees[#trees]
    t.ok(tree ~= nil, "the strip drew")
    if not tree then return end
    t.eq(tree.title, nil, "no title: no header")
    t.eq(tree.closable, false, "no close button on a headerless strip")
    t.eq(tree.flow, "down", "the direction stands on the window")
    for _, p in ipairs(tree.children) do
        t.ok(p.key ~= "about", "no standing line in the rows")
    end
    t.eq(#addon.problems:list(), before, "no problem recorded")
end

return tests
