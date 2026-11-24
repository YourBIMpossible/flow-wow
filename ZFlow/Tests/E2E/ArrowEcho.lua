local _, ns = ...
-- The profession arrow as an echo of the quest arrow, end to end (lead
-- section 476): the whole add-on on a fake client, through the real entry.
-- A waypoint to the north is the quest arrow's step; a saved Mining trainer
-- is the profession step. The player sees one arrow and, behind it, the
-- same arrow in purple: tucked under it while both point about the same
-- way, slid straight down below it when they do not. Never a third arrow.
-- The quest arrow keeps its colours by distance; the echo goes from dim
-- purple far away to bright purple near.
-- Look only: nothing trains, buys or moves the player. Made-up rows.
-- Offline test only: Needs game test.
local tests = {}
local N = ns.Nav

local HERE = 1411

-- The map is 1000 by 500 yards; the player stands in its middle, the
-- waypoint 100 yards north. tx, ty: where the trainer stands.
local function start(tx, ty, px, py)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true }, learned = { places = { npcs = {
        ["Test Trainer"] = { map = HERE, x = tx, y = ty, trains = { Mining = true },
                             factions = { Horde = true }, seen = 10 },
    } } } })
    c.setSaved(ns.id.charDB, { learned = { facts = { profSkill = { Mining = { skill = 75, max = 75 } } } } })
    c.setScreen(1024, 768); c.setZone(1, HERE); c.setFacing(0); c.setFaction("Horde")
    c.setPosition(HERE, px or 0.5, py or 0.5); c.setMapSize(HERE, 1000, 500)
    c.setWaypoint(HERE, 0.5, 0.3)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

-- The problems the run added, but for the two this bare fake client always
-- has (no cast read, no spell tooltip hook): they are not the arrows'.
local function problems(addon)
    local n = 0
    for _, pr in ipairs(addon.problems:list()) do
        if pr.owner ~= "read" and pr.owner ~= "tooltip" then n = n + (pr.count or 1) end
    end
    return n
end

local function two(t, c, when, behind)
    local q, p = c.arrows[1], c.arrows[2]
    t.eq(#c.arrows, 2, when .. ": two arrow frames, never a third")
    t.eq(q.shown, true, when .. ": the quest arrow")
    t.eq(p.shown, true, when .. ": the echo")
    t.eq(q.under, false, when .. ": the quest arrow in front")
    t.eq(p.under, behind, when .. ": the echo behind it only while tucked under")
    t.ok(p.lookIs ~= "needle", when .. ": no needle")
    t.eq(q.scaled, 1, when .. ": the quest arrow at full size")
    t.eq(p.scaled, 1, when .. ": the echo the same size")
    t.eq(p.point[3], q.point[3], when .. ": same column")
    return q, p
end

local function purple(t, col, msg)
    t.ok(type(col) == "table" and col[2] < col[1] and col[1] < col[3], msg .. ": purple")
    return col[1] + col[2] + col[3]
end

local function close(t, got, r, g, b, msg)
    local ok = type(got) == "table" and math.abs(got[1] - r) < 0.02 and math.abs(got[2] - g) < 0.02
        and math.abs(got[3] - b) < 0.02
    t.ok(ok, msg)
end

tests["arrow echo: both steps within 30 degrees: the echo is tucked 12 px under the quest arrow"] = function(t)
    -- The trainer 200 yards north and 30 east: about 9 degrees off north.
    local c, addon = start(0.53, 0.1)
    local q, p = two(t, c, "nested", true)
    t.eq(q.point[4] - p.point[4], 12, "12 px down")
    t.ok((p.lines or {})[1] ~= nil, "the profession step is said")
    t.eq(p.textPoint and p.textPoint[1], "TOP", "its lines below it")
    t.eq(q.textPoint and q.textPoint[1], "BOTTOM", "the quest lines above the quest arrow")
    t.eq(problems(addon), 0, "no problem from the arrows")
end

tests["arrow echo: the steps more than 30 degrees apart: the echo slides straight down"] = function(t)
    -- The trainer 300 yards east: 90 degrees off north.
    local c, addon = start(0.8, 0.5)
    local q, p = two(t, c, "slid", false)
    t.eq(q.point[4] - p.point[4], 56 + N.ARROW_GAP, "one arrow and a gap down")
    local qy = q.point[4]
    -- The player turns: the two steps are still 90 degrees apart.
    c.setFacing(2); c.advance(2, 8)
    q, p = two(t, c, "turned", false)
    t.eq(q.point[4], qy, "the quest arrow stays")
    t.eq(q.point[4] - p.point[4], 56 + N.ARROW_GAP, "the echo stays below")
    t.eq(problems(addon), 0, "no problem from the arrows")
end

tests["arrow echo: never three arrows: nested, slid, or with no facing"] = function(t)
    for name, at in pairs({ nested = { 0.53, 0.1, true }, slid = { 0.8, 0.5, false } }) do
        local c, addon = start(at[1], at[2])
        two(t, c, name, at[3])
        c.setFacing(nil); c.advance(2, 8)
        two(t, c, name .. ", no facing", at[3])
        c.setFacing(0); c.advance(2, 8)
        two(t, c, name .. ", facing back", at[3])
        t.eq(problems(addon), 0, "no problem from the arrows")
    end
end

tests["arrow echo: never three arrows once separated, with or without facing"] = function(t)
    -- A real separation: the player drags the echo away from the stack.
    local c, addon = start(0.8, 0.5)
    local FAR = { "CENTER", "CENTER", -300, -200 }
    c.arrows[2].drag(FAR); c.advance(2, 8)
    for _, when in ipairs({ "separated", "separated, no facing", "separated, facing back" }) do
        if when == "separated, no facing" then c.setFacing(nil); c.advance(2, 8) end
        if when == "separated, facing back" then c.setFacing(0); c.advance(2, 8) end
        local q, p = c.arrows[1], c.arrows[2]
        t.eq(#c.arrows, 2, when .. ": two arrow frames, never a third")
        t.eq(q.shown, true, when .. ": the quest arrow")
        t.eq(p.shown, true, when .. ": the profession arrow")
        t.eq(p.point, FAR, when .. ": where the player let it go")
        t.eq(p.under, false, when .. ": not behind anything")
    end
    t.eq(problems(addon), 0, "no problem from the arrows")
end

tests["arrow echo: the quest arrow is coloured by distance as before, the echo dim to bright in purple"] = function(t)
    -- Far: the trainer 400 yards east; the waypoint 100 yards north.
    local c = start(0.9, 0.5)
    local q, p = two(t, c, "far", false)
    local r, g, b = N.ArrowColor("zone", 100)
    close(t, q.drawn.colour, r, g, b, "the quest arrow at 100 yards, as before")
    local far = purple(t, p.drawn.colour, "the echo at 400 yards")
    -- Near: the same trainer from 60 yards; the waypoint is now far.
    c = start(0.9, 0.5, 0.84, 0.5)
    q, p = two(t, c, "near", false)
    local d = math.sqrt(340 * 340 + 100 * 100)
    r, g, b = N.ArrowColor("zone", d)
    close(t, q.drawn.colour, r, g, b, "the quest arrow far away, as before")
    local near = purple(t, p.drawn.colour, "the echo at 60 yards")
    t.ok(near > far + 0.3, "the echo is clearly brighter near than far")
    t.ok(p.faded < 1, "the echo is see-through")
    t.eq(q.faded, 1, "the quest arrow is not")
end

-- Lead section 510 CHANGES-1: at the 30 degree edge the echo does not jump.
-- The trainer stands 31 degrees off the waypoint seen from the middle of the
-- map; a few yards west it is 29. Each move is a full layout round.
tests["arrow echo: two layouts in a row at 29 and 31 degrees: the echo does not jump"] = function(t)
    local TX, TY = 0.603, 0.157
    -- Slid at 31 first: it stays slid at 29 and at 31 again.
    local c, addon = start(TX, TY, 0.5, 0.5)
    local q, p = two(t, c, "31 degrees", false)
    local down = q.point[4] - p.point[4]
    t.eq(down, 56 + N.ARROW_GAP, "slid at 31 degrees")
    c.setPosition(HERE, 0.494, 0.5); c.advance(2, 8)
    q, p = two(t, c, "29 degrees after 31", false)
    t.eq(q.point[4] - p.point[4], down, "still slid at 29 degrees")
    c.setPosition(HERE, 0.5, 0.5); c.advance(2, 8)
    q, p = two(t, c, "31 degrees again", false)
    t.eq(q.point[4] - p.point[4], down, "still slid at 31 degrees")
    t.eq(problems(addon), 0, "no problem from the arrows")
    -- Nested at 29 first: it stays nested at 31.
    c = start(TX, TY, 0.494, 0.5)
    q, p = two(t, c, "29 degrees", true)
    t.eq(q.point[4] - p.point[4], 12, "nested at 29 degrees")
    c.setPosition(HERE, 0.5, 0.5); c.advance(2, 8)
    q, p = two(t, c, "31 degrees after 29", true)
    t.eq(q.point[4] - p.point[4], 12, "still nested at 31 degrees")
end

-- Lead section 510 CHANGES-2: a slid echo is not behind the quest arrow, so
-- the pointer reaches it: its tooltip and its menu, as the stacked
-- profession arrow had. Nested, it is behind and hears no hover or click.
tests["arrow echo: a slid echo has its tooltip and menu; a nested one hears neither"] = function(t)
    local c = start(0.8, 0.5)
    local _, p = two(t, c, "slid", false)
    p.hover(true)
    t.ok(p.tipLines ~= nil and #p.tipLines > 0, "the slid echo shows its tooltip")
    p.hover(false)
    p.click("right")
    t.ok(p.menuItems ~= nil and #p.menuItems > 0, "the slid echo opens its menu")
    c = start(0.53, 0.1)
    _, p = two(t, c, "nested", true)
    p.hover(true)
    t.eq(p.tipLines, nil, "behind: no tooltip")
    p.click("right")
    t.eq(p.menuItems, nil, "behind: no menu")
end

return tests
