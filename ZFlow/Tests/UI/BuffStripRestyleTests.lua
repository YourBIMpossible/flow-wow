local _, ns = ...

-- Your Buffs restyle (owner, 2026-12-01): he pointed at ElkBuffBars as
-- the visual he wants — clean icon + name + draining bar rows, NO heavy
-- frame — and called the strip's stone kit frame "disgusting", its top
-- row clipped at the frame's top edge. His settled form (2026-11-27/28)
-- stands: minimal, NO header, rows that draw down as the time draws
-- down, growth direction the user chooses.
--
-- The strip's module side of that form: the window it asks the kit for
-- carries NO frame at all — BuffStrip.BARE stands on the tree as
-- `bare`, beside the title it already does not give. The kit today
-- drops nothing and the client today draws a fill and a border for
-- every kit window regardless; honouring `bare` in c.kitWindow is the
-- CLIENT NEED named in this slice's READY. These tests pin the ask on
-- the tree the module hands over, the first row standing fully inside
-- the strip's own height (fault 4's clip, kept from fix-buttons-r3),
-- the bar draining with the time left, no bar for a buff with no end
-- (ElkBuffBars draws no timer bar for a permanent aura), and the
-- chosen direction standing on the window with its rows in its order.
-- Offline only: not seen in game.

local B = ns.BuffStrip
local tests = {}

local function boot(t, buffs, settings)
    if type(ns.offline) ~= "table" or type(ns.offline.addon) ~= "function" then
        t.skip("no whole add-on offline")
        return nil, nil
    end
    local c = ns.make.fakeClient()
    local saved = { layout = { arrowIntroSeen = true } }
    if settings ~= nil then saved.settings = settings end
    c.setSaved(ns.id.accountDB, saved)
    c.setSaved(ns.id.charDB, {})
    c.setScreen(1024, 768)
    c.setFrameRect(B.FRAME, { l = 20, r = 250, b = 640, t = 740 })
    c.setClass("MAGE")
    local trees = {}
    local draw = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        if id == B.ID then trees[#trees + 1] = tree end
        return draw(id, tree, extra)
    end
    ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.setPlayerBuffs(buffs)
    c.advance(B.EVERY + 0.1, 2)
    return c, trees[#trees]
end

tests["buff restyle: the strip asks for no frame at all"] = function(t)
    t.eq(B.BARE, true, "the strip's form is the frameless one")
    local _, tree = boot(t, { ["Arcane Intellect"] = 1500, ["Frost Armor"] = math.huge })
    if tree == nil then return end
    t.eq(tree.bare, true, "the tree handed to the client says: no frame, no fill, no border")
    t.eq(tree.title, nil, "no title: no header")
    t.eq(tree.closable, false, "no close button")
    t.eq(tree.fit, true, "the height still fits the rows on every draw (fault 4)")
    for _, p in ipairs(tree.children) do
        t.ok(p.kind ~= "header", "no header part among the rows")
    end
end

tests["buff restyle: the first row stands fully inside the strip, at its true top"] = function(t)
    local _, tree = boot(t, { ["Arcane Intellect"] = 1500, ["Frost Armor"] = math.huge })
    if tree == nil then return end
    local first = tree.children[1]
    t.ok(first ~= nil, "the strip has rows")
    if first == nil then return end
    t.eq(first.kind, "line", "the first part drawn is the first buff's row, not a frame piece")
    t.eq(first.key, "buff1")
    t.eq(first.text, "Arcane Intellect", "the soonest buff stands first")
    -- The height the module asks for is the height its rows need
    -- (fix-buttons-r3's arithmetic against the kit drawer): the top
    -- row is never clipped by the strip's own height.
    t.eq(tree.height, B.PAD + 2 * B.ROW + B.BAR, "one timed row and one aura row, fully covered")
    t.eq(tree.height, B.Height({ { name = "A", left = 10 }, { name = "B" } }),
        "the asked height is BuffStrip.Height for those rows")
end

tests["buff restyle: a timed buff's bar drains as its time draws down"] = function(t)
    local kids = B.Children({
        { name = "Test Intellect", left = 375, full = 1500, soon = false },
    }, { ["Test Intellect"] = "tex.intellect" })
    t.eq(kids[1].kind, "line")
    t.eq(kids[1].icon, "tex.intellect", "the buff's own icon on its row")
    t.eq(kids[1].text, "Test Intellect")
    t.eq(kids[2].kind, "bar", "the bar under its row")
    t.eq(kids[2].value, 375, "what is left")
    t.eq(kids[2].max, 1500, "of the longest time seen")
    local tree = ns.Kit.Window({ id = B.ID, children = kids })
    t.ok(tree ~= nil, "the kit takes it")
    if tree then
        local share
        ns.Kit.Each(tree, function(p) if p.kind == "bar" and share == nil then share = p.share end end)
        t.eq(share, 0.25, "the kit's fill follows what is left: a quarter full")
    end
end

tests["buff restyle: a buff with no end shows its row and no timer bar"] = function(t)
    local kids = B.Children({
        { name = "Test Ward", soon = false },
    }, { ["Test Ward"] = "tex.ward" })
    t.eq(#kids, 1, "the row, and nothing else: no bar for a permanent aura")
    t.eq(kids[1].kind, "fadedLine")
    t.eq(kids[1].icon, "tex.ward")
    t.eq(kids[1].right, B.ON)
end

tests["buff restyle: the chosen direction stands on the frameless window"] = function(t)
    local _, tree = boot(t, { ["Arcane Intellect"] = 1500, ["Frost Armor"] = math.huge },
        { combat = { buffStripDirection = "up" } })
    if tree == nil then return end
    t.eq(tree.flow, "up", "the direction the player picked stands on the window")
    t.eq(tree.bare, true, "frameless in every direction")
    t.eq(tree.children[1].text, "Frost Armor", "up: the last row stands first, the rows run upward")
    t.eq(tree.children[2].text, "Arcane Intellect", "then the timed buff's row")
    t.eq(tree.children[3].kind, "bar", "its bar under it, even running up")
end

return tests
