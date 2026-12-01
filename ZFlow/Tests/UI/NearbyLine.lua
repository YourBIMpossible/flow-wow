local _, ns = ...

-- The gather line under the route rows (E-64's tracker half;
-- the drawing of the design Muse drafted 2026-11-26 and the
-- lead cleared to build 2026-11-29): the text is NN.Line's own
-- words, the hover lists every kind and count plus the line
-- that says the spots are recorded ones, and when there is
-- nothing near, no line and no space for it. Red before the
-- code: RouteTracker knows no gather line.

local RT = ns.RouteTracker
local NN = ns.Nav and ns.Nav.NearbyNodes
local tests = {}

local COUNTS = {
    { name = "Iron Deposit", prof = "Mining", count = 3 },
    { name = "Kingsblood", prof = "Herbalism", count = 2 },
    { name = "Copper Vein", prof = "Mining", count = 1 },
    { name = "Peacebloom", prof = "Herbalism", count = 1 },
}

tests["nearby line: the line is NN.Line's text, in the tracker's plain colour"] = function(t)
    local line = RT.GatherLine(COUNTS)
    t.ok(line ~= nil, "a line is built")
    if not line then return end
    t.eq(line.kind, "line")
    t.eq(line.text, NN.Line(COUNTS), "the data half's words, not reworded")
    t.eq(line.text, "Gather near you: Iron Deposit x3, Kingsblood x2, Copper Vein x1, and 1 more")
    t.eq(line.tone, nil, "no tone: the tracker's normal text colour, never purple")
    t.eq(line.key, "gather")
end

tests["nearby line: the hover lists every kind, and says the spots are recorded"] = function(t)
    local line = RT.GatherLine(COUNTS)
    t.ok(line ~= nil and type(line.tooltip) == "string", "a tooltip stands")
    if not line then return end
    t.ok(line.tooltip:find("Iron Deposit x3", 1, true) ~= nil, "the first kind")
    t.ok(line.tooltip:find("Peacebloom x1", 1, true) ~= nil, "the kind past the line's cap of three is listed too")
    t.ok(line.tooltip:find("may not be there right now", 1, true) ~= nil,
        "the recorded-spots words: nothing implies a node is there now")
end

local MARKED = {
    { name = "Iron Deposit", prof = "Mining", count = 3 },
    { name = "Kingsblood", prof = "Herbalism", count = 2, up = true },
    { name = "Copper Vein", prof = "Mining", count = 1 },
}

tests["nearby line E-63 dim: the marked kind's entry stands faded, its words kept"] = function(t)
    local rows = { { label = "Step one" }, { label = "Step two" } }
    local kids = RT.Children(rows, nil, 0, nil, function() end, MARKED)
    local gather, faded, foot = nil, nil, nil
    for i, p in ipairs(kids) do
        if p.key == "gather" then gather = i end
        if p.key == "gatherSkill" then faded = i end
        if p.kind == "footer" then foot = i end
    end
    t.ok(gather ~= nil, "the gather line stands for the kinds that are not marked")
    t.ok(faded ~= nil, "the marked kind's entry stands as its own part")
    if not gather or not faded then return end
    t.eq(kids[gather].kind, "line", "the unmarked kinds keep the plain line")
    t.eq(kids[gather].text, "Gather near you: Iron Deposit x3, Copper Vein x1",
        "the unmarked kinds' words, as NN.Line says them")
    t.eq(kids[faded].kind, "fadedLine", "the marked kind's entry is in the kit's faded text")
    t.eq(kids[faded].text, "Kingsblood x2" .. NN.UP, "the entry's words kept, +skill mark and all")
    t.ok(gather < faded, "the faded entry stands under the gather line")
    t.ok(foot ~= nil and faded < foot, "and above the footer")
end

tests["nearby line E-63 dim: the gather line's own words still carry the mark"] = function(t)
    local line = RT.GatherLine(MARKED)
    t.ok(line ~= nil, "a line is built")
    if not line then return end
    t.eq(line.text, NN.Line(MARKED), "NN.Line's words exactly as they ship, +skill included")
    t.eq(line.text, "Gather near you: Iron Deposit x3, Kingsblood x2 +skill, Copper Vein x1")
end

tests["nearby line E-63 dim: every kind marked, the whole gather row is faded"] = function(t)
    local all = {
        { name = "Kingsblood", prof = "Herbalism", count = 2, up = true },
        { name = "Peacebloom", prof = "Herbalism", count = 1, up = true },
    }
    local rows = { { label = "Step one" } }
    local kids = RT.Children(rows, nil, 0, nil, function() end, all)
    local gather, extra = nil, false
    for _, p in ipairs(kids) do
        if p.key == "gather" then gather = p end
        if p.key == "gatherSkill" then extra = true end
    end
    t.ok(gather ~= nil, "the gather row stands")
    if not gather then return end
    t.eq(gather.kind, "fadedLine", "the whole row faded when every entry is marked")
    t.eq(gather.text, NN.Line(all), "the row's words are NN.Line's, unchanged")
    t.eq(extra, false, "no second faded part: the row itself carries it")
end

tests["nearby line E-63 dim: nothing marked, the row is exactly as today"] = function(t)
    local rows = { { label = "Step one" }, { label = "Step two" } }
    local kids = RT.Children(rows, nil, 0, nil, function() end, COUNTS)
    local faded = false
    for _, p in ipairs(kids) do
        if p.kind == "fadedLine" then faded = true end
    end
    t.eq(faded, false, "no faded part stands when nothing is marked")
end

tests["nearby line: nothing near, no line"] = function(t)
    t.eq(RT.GatherLine(nil), nil)
    t.eq(RT.GatherLine({}), nil)
    t.eq(RT.GatherLine("junk"), nil)
end

tests["nearby line: it stands under the route rows, above the footer"] = function(t)
    local rows = { { label = "Step one" }, { label = "Step two" } }
    local kids = RT.Children(rows, nil, 0, nil, function() end, COUNTS)
    local at, foot = nil, nil
    for i, p in ipairs(kids) do
        if p.key == "gather" then at = i end
        if p.kind == "footer" then foot = i end
    end
    t.ok(at ~= nil, "the gather line is among the parts")
    t.ok(foot ~= nil and at < foot, "above the footer (where the custom-route bar will stand)")
    t.eq(kids[at - 1].key, "next1", "directly under the last route row")
    local bare = RT.Children(rows, nil, 0, nil, function() end, nil)
    local found = false
    for _, p in ipairs(bare) do if p.key == "gather" then found = true end end
    t.eq(found, false, "no counts: no line, and no space left for it")
end

return tests
