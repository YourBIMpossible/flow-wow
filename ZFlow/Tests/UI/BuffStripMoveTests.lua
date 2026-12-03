local _, ns = ...

-- fix-movestrip (owner fault, 2026-12-02): "The buffs or cooldowns look
-- better, but I can't move it at all." The strip's half of that fault.
-- The strip is a kit window, and a kit window is dragged by the band
-- the client builds on it — but only when the tree it is handed asks
-- to move. The strip never said so: it inherited the kit's default,
-- and the fake's c.kitDrag told onMoved whatever the tree said, so
-- the ask could have gone missing and every test would still have
-- passed — the fake recorded an intention, not the contract. These
-- tests pin the contract: the module states the ask in its own spec,
-- the tree the client holds says it, and a drag on a window whose
-- tree does not ask to move is refused, as the real client refuses
-- it (it builds no drag bar there). Over the fake client; none of
-- this was looked at in game.

local B = ns.BuffStrip
local tests = {}

local function start(t)
    if type(ns.offline) ~= "table" or type(ns.offline.addon) ~= "function" then
        t.skip("no whole add-on offline")
        return nil
    end
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setSaved(ns.id.charDB, {})
    c.setScreen(1024, 768)
    c.setFrameRect(B.FRAME, { l = 20, r = 250, b = 640, t = 740 })
    c.setClass("MAGE")
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return c, addon
end

tests["buff strip move: the module states its drag ask in the window spec"] = function(t)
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
    local addon = ns.offline.addon(c)
    -- The booted add-on runs in its own namespace, so the wrap goes
    -- on ITS Kit.Window, before the first tick builds the strip;
    -- keep the specs the module hands it for its own window.
    local specs = {}
    local orig = addon.Kit.Window
    addon.Kit.Window = function(spec)
        if type(spec) == "table" and spec.id == B.ID then specs[#specs + 1] = spec end
        return orig(spec)
    end
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.setPlayerBuffs({ ["Arcane Intellect"] = 1500 })
    c.advance(B.EVERY + 0.1, 2)
    t.ok(#specs > 0, "the strip built its window")
    if #specs == 0 then return end
    t.eq(specs[1].movable, true,
        "the spec says the strip can be dragged: the ask is the module's own, not a default it inherits")
end

tests["buff strip move: the held tree says it can be dragged, and a drag keeps the place"] = function(t)
    local c, addon = start(t)
    if not c then return end
    c.setPlayerBuffs({ ["Arcane Intellect"] = 1500 })
    c.advance(B.EVERY + 0.1, 2)
    local w = c.kitWindows()[B.ID]
    t.ok(w ~= nil, "the strip's window stands")
    if not w then return end
    t.eq(w.movable, true,
        "the tree the client holds asks to move, as the fake records it and the real client reads it")
    t.eq(c.kitDrag(B.ID, { "TOPLEFT", "BOTTOMLEFT", 300, 500 }), true, "dragged")
    t.eq(addon.store:get("account", B.PATH).point, { "TOPLEFT", "BOTTOMLEFT", 300, 500 }, "saved")
end

tests["fake kitWindow: a window whose tree does not ask to move cannot be dragged"] = function(t)
    local c = ns.make.fakeClient()
    if type(c.kitWindow) ~= "function" then
        t.ok(false, "the fake answers kitWindow")
        return
    end
    local moves = 0
    local function onMoved() moves = moves + 1 end
    local still = ns.Kit.Window({ id = "MoveStill", title = "Still", movable = false,
        children = { { kind = "header", title = "Things" } } })
    t.ok(still ~= nil, "a tree that says it cannot move")
    if not still then return end
    local h = c.kitWindow("MoveStill", still, { onMoved = onMoved })
    t.ok(h ~= nil, "a handle for the still window")
    if not h then return end
    h.show(true)
    t.eq(c.kitDrag("MoveStill", { "TOPLEFT", "TOPLEFT", 10, -10 }), false,
        "no drag: the real client builds no drag bar on a window that does not ask to move")
    t.eq(moves, 0, "and onMoved is not told")
    local free = ns.Kit.Window({ id = "MoveFree", title = "Free", movable = true,
        children = { { kind = "header", title = "Things" } } })
    t.ok(free ~= nil, "a tree that asks to move")
    if not free then return end
    local h2 = c.kitWindow("MoveFree", free, { onMoved = onMoved })
    t.ok(h2 ~= nil, "a handle for the movable window")
    if not h2 then return end
    h2.show(true)
    t.eq(c.kitDrag("MoveFree", { "TOPLEFT", "TOPLEFT", 10, -10 }), true,
        "a window that asks to move still drags")
    t.eq(moves, 1, "and its onMoved is told")
end

tests["buff strip soon line: the action line fits its row and reads whole"] = function(t)
    local rows = B.Rows(nil, { ["Arcane Intellect"] = 30 }, nil, nil)
    local kids = B.Children(rows, nil, "down")
    t.eq(#kids, 2, "a soon row is a line and its bar")
    if #kids == 0 then return end
    t.eq(kids[1].sub, B.SOON_TEXT, "the line under the name is the action line, as written")
    t.eq(type(B.SUB_ROOM), "number", "the module counts the sub-line's room")
    if type(B.SUB_ROOM) ~= "number" then return end
    t.ok(#B.SOON_TEXT <= B.SUB_ROOM,
        "the action line fits that room, so the drawer cannot cut it (owner screenshot: 'Cast it a…')")
    t.ok(B.SOON_TEXT:find("Runs out soon", 1, true) ~= nil, "it still says the buff runs out soon")
    t.ok(B.SOON_TEXT:find("Cast", 1, true) ~= nil, "and it still says to cast it")
end

tests["buff strip soon line: a longer action line is cut at a word end, whole on hover"] = function(t)
    if type(B.SUB_ROOM) ~= "number" then
        t.ok(false, "the module counts the sub-line's room")
        return
    end
    local saved = B.SOON_TEXT
    B.SOON_TEXT = "Runs out soon. Cast it again right away."
    local rows = B.Rows(nil, { ["Arcane Intellect"] = 30 }, nil, nil)
    local kids = B.Children(rows, nil, "down")
    B.SOON_TEXT = saved
    if #kids == 0 then
        t.ok(false, "a soon row stands")
        return
    end
    local line = kids[1]
    t.ok(line.sub ~= "Runs out soon. Cast it again right away.",
        "a line past the room is not handed over whole, to be cut mid-word by the drawer")
    t.ok(#line.sub <= B.SUB_ROOM, "it is cut to the room")
    t.eq(line.sub:sub(-3), "...", "the cut says so, at a word end")
    t.eq(line.tooltip, "Runs out soon. Cast it again right away.", "the whole line stands on hover")
end

return tests
