-- The route on the world map, drawn the Z-Flow way: still dashes instead
-- of drifting dots, numbered discs instead of labelled dots, a gold X on
-- the step you're heading to. A look, not a second route: everything that
-- works out the route is Flow's own and untouched (ns.nav.plan, the legs
-- through the gates in N.LegVia, which steps show in N.StopVisible, and
-- MapOverlay's drawing order). MapOverlay works out the same legs[] it
-- always has; when this look is on, this file draws those legs as dashes
-- and MapOverlay's pins become discs (see pin() there). The walked-paths
-- network (MapPaths.lua) is not the route and is not touched.
--
--   The dashes: each leg is split into dashes of DASH of the map's width
--   with GAP between them (Z-Flow's MapRouteLines.lua MRL.Dash, ported
--   as-is). A leg shorter than a dash is one dash; a leg of no length is
--   none. Your own waypoint's leg is NOT dashed: one solid line, as in
--   Z-Flow (it is a direct line to a spot you set yourself, a different
--   thing from the route trail).
--   The discs: 22 across, the step's number written inside, tinted with
--   the colour the pin was already given (see Colours). Nothing is
--   written beside a disc, so there are no labels to push apart: the
--   declutter pass and its leader lines don't run in this look, and the
--   area patches don't draw either. The step's words (its icon, number
--   and quest level, then its details) are in the disc's tooltip, the
--   same tooltip the labelled pin filled.
--   The X: two gold strokes over the step you're heading to, X_HALF a
--   side in shares of the map. Gold is E69F00, Z-Flow's DESTINATION_X --
--   the same hex as Flow's own accent (theme.arrow).
--
-- Colours: Z-Flow's trail asks one contract for every colour (its
-- RouteColor.lua); Flow already has the same contract in pieces, so this
-- look uses Flow's pieces and changes no colour assignment:
--   the leg to your next step and its disc wear the arrow's colour,
--   exactly as MapOverlay's dots and target pin already do (leg.live,
--   resolved below the same way drawDots resolves it; the arrow's colour
--   itself is N.ArrowColor -- the very function Z-Flow's contract wraps
--   -- or the route's colour when "Arrow colour by distance" is off);
--   later legs and discs wear the route's colour (theme.route, the order
--   mode's colour), the profession legs the profession violet
--   (theme.profPointer: purple always means professions, in both);
--   your waypoint is theme.waypoint green. The strengths are the ones
--   both already share: the first leg at 0.8, the rest at 0.45, through
--   the "Path opacity" setting (M.LegAlpha), and pointing at a step
--   still brightens its legs (M.Brighten feeds the same leg.alpha).
--
-- The setting: "Clean trail on the world map" (ns.db.nav.cleanTrail),
-- OFF unless you turn it on -- a new on-screen look is opt-in, the rule
-- Flow's own second button follows (BuffButton.lua: a player who didn't
-- ask isn't surprised by one). While it's on, "Path moves along the
-- route" has nothing to move (the dashes stand still, as Z-Flow's do)
-- and "Path opacity" still sets how strongly the dashes draw. Turning
-- it off brings the dots, labels and patches back exactly as they were:
-- nothing of theirs is changed, only not drawn.
--
-- Not tested in game: neither codebase's map drawing has been verified
-- on screen, and how busy either look reads at a given zoom and stop
-- count can't be settled from code.

local _, ns = ...
local MT = {}
ns.mapTrail = MT

MT.DASH, MT.GAP = 0.02, 0.012   -- in shares of the shown map's width
MT.X_HALF = 0.012               -- the X's half-size, in shares
MT.DISC = 22                    -- a disc's size (the pins' own scale applies)
MT.THICKNESS = 2.5              -- a dash's thickness (MapOverlay's line() uses the same)
MT.X_COLOR = ns.theme and ns.theme.arrow or { 0xE6 / 255, 0x9F / 255, 0, hex = "E69F00" }   -- (Flow's accent, from ns.theme)
MT.MAX_DASHES = 900             -- a pool cap: past it the rest goes undrawn (a full-map leg is some 31 dashes)

-- The look is on: the setting, read the way Flow reads its opt-ins.
function MT.On()
    return ns.db ~= nil and ns.db.nav ~= nil and ns.db.nav.cleanTrail ~= false
end
function MT.SetOn(on)
    if on then ns.db.nav.cleanTrail = true else ns.db.nav.cleanTrail = false end
    if ns.mapOverlay and ns.mapOverlay.PathChanged then ns.mapOverlay.PathChanged() end
end

-- A line split into dashes (pure; Z-Flow's MRL.Dash, ported as-is): dashes
-- of MT.DASH with MT.GAP between them, in shares of the shown map, the
-- last one cut short at the line's end. A line shorter than a dash is one
-- dash; a line of no length is none. -> { { ax, ay, bx, by }, ... }
function MT.Dash(ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local len = math.sqrt(dx * dx + dy * dy)
    if len ~= len or len <= 0 then return {} end
    local out = {}
    local step = MT.DASH + MT.GAP
    local t = 0
    while t < len do
        local e = math.min(t + MT.DASH, len)
        out[#out + 1] = { ax + dx * (t / len), ay + dy * (t / len), ax + dx * (e / len), ay + dy * (e / len) }
        t = t + step
    end
    return out
end

-- The two strokes of an X centred on the point (pure; Z-Flow's MRL.X).
function MT.X(x, y)
    local h = MT.X_HALF
    return { { x - h, y - h, x + h, y + h }, { x - h, y + h, x + h, y - h } }
end

-- The number a disc wears, from the label the pin was given (pure): the
-- label carries the step's type icon and quest level ("[icon] 3 [9]",
-- "!2 [8]" for a pickup); the disc takes the step's own number out of it,
-- the first number that isn't the level in brackets. nil: no number
-- (a waypoint's or a dungeon step's words) -- the disc wears none.
function MT.Number(label)
    local s = tostring(label or "")
    s = s:gsub("|T.-|t", "")            -- the type icon
    s = s:gsub("|c%x%x%x%x%x%x%x%x", "")   -- colour starts
    s = s:gsub("|r", "")
    s = s:gsub("%[%d+%]", "")           -- the quest level
    return s:match("%d+")
end

-- The arrow's colour right now, for the trail to where it points: the
-- route's first step (waypoint false) or your waypoint (true). The same
-- read MapOverlay's own arrowColor makes of Nav's fields.
local function arrowColor(waypoint)
    local N = ns.nav
    if not (N and N.arrowColor) then return nil end
    local wp = false
    if N.arrowWaypoint then wp = true end
    if wp ~= waypoint then return nil end
    return N.arrowColor
end
MT._arrowColor = arrowColor   -- (tests)

-- A leg's colour as drawn (pure but for the arrow read above): a live leg
-- wears the arrow's colour when the arrow points its way, else the
-- leg's own colour -- drawDots' rule, unchanged.
function MT.LegColor(leg)
    if leg.live ~= nil then
        local col = arrowColor(leg.live)
        if col then return col end
    end
    return leg.color
end

-- The dashes drawn: a pool of lines on a frame of our own over the map
-- canvas, at the route host's own level (MapOverlay's host sits at the
-- canvas's level + 1000; the discs are pins above that).
local host, dashLines, nDash = nil, {}, 0
local function dashLine()
    nDash = nDash + 1
    local l = dashLines[nDash]
    if not l then
        l = host:CreateLine(nil, "OVERLAY")
        dashLines[nDash] = l
    end
    return l
end

-- Draw the legs MapOverlay worked out, as dashes. c: the map canvas.
-- legs: { x1, y1, x2, y2, color =, live =, alpha = } in shares of the
-- shown map -- the same legs drawDots takes. A live==true leg (your
-- waypoint's) is drawn solid, not dashed.
function MT.Draw(c, legs)
    if not c then MT:Hide() return end
    if not host then
        host = CreateFrame("Frame", nil, c)
        host:EnableMouse(false)
    end
    host:SetParent(c)
    host:SetAllPoints(c)
    if ns.mapOverlay and ns.mapOverlay.AboveMap then host:SetFrameStrata(ns.mapOverlay.AboveMap()) end
    host:SetFrameLevel(math.min(c:GetFrameLevel() + 1000, 9000))
    local old = nDash
    nDash = 0
    local w, h = c:GetWidth(), c:GetHeight()
    local sc = 1
    if ns.mapOverlay and ns.mapOverlay.CanvasScale then sc = ns.mapOverlay.CanvasScale() end
    local MO = ns.mapOverlay
    for _, leg in ipairs(legs or {}) do
        local col = MT.LegColor(leg)
        if col then
            local a = leg.alpha or 1
            if MO and MO.LegAlpha and MO.PathAlpha then a = MO.LegAlpha(leg.alpha, MO.PathAlpha()) end
            local segs
            if leg.live == true then segs = { { leg[1], leg[2], leg[3], leg[4] } } else segs = MT.Dash(leg[1], leg[2], leg[3], leg[4]) end
            for _, s in ipairs(segs) do
                if nDash >= MT.MAX_DASHES then break end
                local l = dashLine()
                l:SetThickness(MT.THICKNESS / sc)
                l:SetColorTexture(col[1], col[2], col[3], a)
                l:SetStartPoint("TOPLEFT", c, s[1] * w, -s[2] * h)
                l:SetEndPoint("TOPLEFT", c, s[3] * w, -s[4] * h)
                l:Show()
            end
        end
    end
    for i = nDash + 1, old do dashLines[i]:Hide() end
    host:Show()
end

-- Nothing of the look on the map (the look turned off, the route hidden).
function MT:Hide()
    for i = 1, nDash do dashLines[i]:Hide() end
    nDash = 0
    if host then host:Hide() end
end
MT._count = function() return nDash end   -- (tests)

-- The setting's row (Flow Settings, the route group), registered the way
-- the other modules register theirs.
if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "travel.map", label = "Clean trail on the world map (dashes and numbered discs)",
        tip = "The route on the world map drawn the Z-Flow way: the path as still dashes instead of drifting dots, "
            .. "each step a numbered disc (its number inside it) instead of a dot with words beside it, and a gold X "
            .. "on the step you're heading to. The route itself -- which steps, in which order, by which gates -- "
            .. "is worked out exactly as before, and a disc's tooltip says everything its label did. Off (the "
            .. "usual): Flow's dotted path and labels. While it's on, \"Path moves along the route\" has nothing "
            .. "to move; \"Path opacity\" still sets how strongly the dashes draw.",
        get = function() return MT.On() end,
        set = function(on) MT.SetOn(on) end }
end
