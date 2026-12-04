-------------------------------------------------------------------------------
-- Flow - Nav/MapPaths.lua
-- The paths you've walked, on the world map (0.35.553).
--
-- "I'm really struggling to see the pathing working. And I think what would be
-- so cool is if we started to actually show the paths on the map. Make it a
-- toggle, and then I can see it, and I want to see it all converging."
--
-- Flow learns where you walk (Nav.lua: trail points, the joins between them,
-- how often each was walked) and joins tracks walked close together into one
-- path (N.Converge). This draws that network on the world map: each join a
-- line, bold where you walk often, faint where you went once. A switch in the
-- map's top left corner (with the route and flight master switches) and a
-- setting (Finding your way) turn it on; it's off until you want it.
-- /flow paths: how many points and joins, the last tidy; /flow paths tidy.
-------------------------------------------------------------------------------

local _, ns = ...
local P = {}
ns.mapPaths = P

P.MAX_LINES = 6000          -- lines drawn at most (the least walked go first; 0.35.570: was 2500, and Kalimdor's
                            -- 4500 joins lost the paths walked once, the Barrens and Ashenvale)
P.THIN, P.BOLD = 1.0, 5     -- line thickness on screen: walked once, walked very often
P.SURE = 10                 -- walks along it before a path is drawn at its strongest
P.FAINT, P.STRONG = 0.22, 1 -- opacity: walked once, walked P.SURE times or more

function P.On() return ns.db and ns.db.nav and ns.db.nav.mapPaths == true end

-- Pure: how a join looks by how often it was walked (w: the less walked end).
-- -> thickness (screen units), opacity
function P.Look(w)
    w = math.max(1, tonumber(w) or 1)
    -- (0.35.570: "the more confidence we get in the path, maybe the more prominent it becomes ...
    -- kind of faded if it was just like one pass. But if we walked along an area like 10 times ...
    -- we start to make that more apparent.")
    local k = math.min(1, math.log(w) / math.log(P.SURE))   -- 1 walk: 0; P.SURE or more: 1
    return P.THIN + (P.BOLD - P.THIN) * k, P.FAINT + (P.STRONG - P.FAINT) * k
end

-- Pure: the joins of a network, each once ({ a, b, w }), the most walked first,
-- at most `max`.
function P.Joins(g, max)
    local out = {}
    for a, list in pairs(g.adj or {}) do
        for _, b in ipairs(list) do
            if a < b then
                local wa, wb = (g.w and g.w[a]) or 1, (g.w and g.w[b]) or 1
                out[#out + 1] = { a, b, math.min(wa, wb) }
            end
        end
    end
    table.sort(out, function(x, y)
        if x[3] ~= y[3] then return x[3] > y[3] end
        if x[1] ~= y[1] then return x[1] < y[1] end
        return x[2] < y[2]
    end)
    if max and #out > max then for i = #out, max + 1, -1 do out[i] = nil end end
    return out
end

-- Pure: is the map shown another one than the paths were drawn for?
function P.MapChanged(drawnFor, now) return drawnFor ~= nil and now ~= nil and drawnFor ~= now end

-- The continent a map lies on (the trails are kept by continent).
local contCache = {}
function P.ContOf(mapID)
    if not mapID then return nil end
    if contCache[mapID] ~= nil then return contCache[mapID] or nil end
    local cont
    if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local ok, c = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(0.5, 0.5))
        if ok then cont = c end
    end
    contCache[mapID] = cont or false
    return cont
end
local function graphOf(cont)
    local all = ns.db and ns.db.nav and ns.db.nav.graphs
    if not (all and cont) then return nil end
    return all[cont] or all[tostring(cont)]
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
local host, lines, nLines = nil, {}, 0

-- (0.35.670) The frame level for the paths: one over the map's explored-area overlay (the lowest pins), so
-- every other pin is drawn over them. -> level, how it was found (for the log)
P.PIN_UNDER = "PIN_FRAME_LEVEL_MAP_EXPLORATION"
function P.UnderPins(c)
    local base = c and c.GetFrameLevel and c:GetFrameLevel() or 1
    local m = WorldMapFrame and WorldMapFrame.GetPinFrameLevelsManager and WorldMapFrame:GetPinFrameLevelsManager()
    local ok, level = pcall(function() return m and m.GetValidFrameLevel and m:GetValidFrameLevel(P.PIN_UNDER) end)
    if ok and tonumber(level) then return level + 1, "over the explored areas, under the pins" end
    return base + 2, "the map's own level (the game gave no pin levels)"
end
local proj = { key = nil, x = {}, y = {} }   -- each point on the map shown (kept until the map or the trails change)
local function hideAll()
    for i = 1, nLines do lines[i]:Hide() end
    nLines = 0
end
P._HideAll = hideAll

-- Each point's place on the map (0..1, or beyond it), worked out once per map and network.
local function project(g, cont, mapID)
    local key = table.concat({ mapID, tostring(cont), #g.x, (ns.nav.graphVersion and ns.nav.graphVersion[cont]) or 0 }, ":")
    if proj.key == key then return proj end
    proj.key, proj.x, proj.y = key, {}, {}
    if not (C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return proj end
    for i = 1, #g.x do
        local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, CreateVector2D(g.x[i], g.y[i]), mapID)
        if ok and pos then proj.x[i], proj.y[i] = pos:GetXY() end
    end
    return proj
end
local function inside(x, y) return x and y and x >= -0.02 and x <= 1.02 and y >= -0.02 and y <= 1.02 end

-- (0.35.634) The paths made clean (PathClean.lua) instead of the trails as walked: "I would expect us
-- to ... create the walkways ... We want the optimal paths between things." On by default; Flow
-- Settings turns it back to the trails as walked.
-- (0.35.644: off unless you turn it on: "the new paths is way worse, go back to what we originally had".)
function P.CleanOn() return (ns.db and ns.db.nav and ns.db.nav.mapPathsClean == true) and true or false end
P.KEPT_THICK, P.KEPT_ALPHA = 3, 0.95     -- a way between places
P.OTHER_THICK, P.OTHER_ALPHA = 1.5, 0.4  -- a path no trip between two places takes (0.35.641: was 1.2, 0.22: "a bit too much clean up")
-- Pure: how a clean join looks. -> thickness, opacity
function P.CleanLook(e)
    if e.keep then
        local thick, alpha = P.Look(e.w)
        return math.max(P.KEPT_THICK, thick), math.max(P.KEPT_ALPHA, alpha)
    end
    return P.OTHER_THICK, P.OTHER_ALPHA
end
local cproj = { key = nil, pts = {} }   -- each clean join's points on the map shown
local function line()
    nLines = nLines + 1
    local l = lines[nLines]
    if not l then l = host:CreateLine(nil, "ARTWORK"); lines[nLines] = l end
    return l
end
local function drawClean(clean, cont, mapID, c, M)
    local key = table.concat({ mapID, tostring(cont), clean.at or 0, #clean.e }, ":")
    if cproj.key ~= key then
        cproj.key, cproj.pts = key, {}
        for n, e in ipairs(clean.e) do
            local pts = {}
            for i = 1, #e.pts, 2 do
                local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, CreateVector2D(e.pts[i], e.pts[i + 1]), mapID)
                if ok and pos then pts[#pts + 1], pts[#pts + 2] = pos:GetXY() else pts = nil break end
            end
            cproj.pts[n] = pts
        end
    end
    local w, h, scale = c:GetWidth(), c:GetHeight(), M.CanvasScale()
    local col = ns.theme.walked or { 1, 0.95, 0.8 }
    -- (The faint ones first, so the ways between places lie on top.)
    for pass = 1, 2 do
        for n, e in ipairs(clean.e) do
            local pts = cproj.pts[n]
            if pts and ((pass == 2) == (e.keep == true)) then
                local thick, alpha = P.CleanLook(e)
                for i = 1, #pts - 3, 2 do
                    local ax, ay, bx, by = pts[i], pts[i + 1], pts[i + 2], pts[i + 3]
                    if (inside(ax, ay) or inside(bx, by)) and nLines < P.MAX_LINES then
                        local l = line()
                        l:SetThickness(thick / scale)
                        l:SetColorTexture(col[1], col[2], col[3], alpha)
                        l:SetStartPoint("TOPLEFT", c, ax * w, -ay * h)
                        l:SetEndPoint("TOPLEFT", c, bx * w, -by * h)
                        l:Show()
                    end
                end
            end
        end
    end
end

-- Draws the walked paths of the map shown. -> how many lines, or nil (off, or no map)
function P.Draw()
    local M = ns.mapOverlay
    local c = M and M.Canvas and M.Canvas()
    if not (c and WorldMapFrame and WorldMapFrame:IsShown() and P.On()) then hideAll() return nil end
    local mapID = WorldMapFrame:GetMapID()
    local cont = P.ContOf(mapID)
    local g = graphOf(cont)
    if not (g and g.x and #g.x > 1) then hideAll() return 0 end
    if not host then
        host = CreateFrame("Frame", nil, c)
        host:SetAllPoints(c)
        host:EnableMouse(false)
    end
    -- (0.35.670) In the map's own layer, just over the explored areas and under every pin: "these paths are on
    -- top of all the icons ... is there a way for us to get that under the icons". They were a strata above
    -- the whole map, over the town icons, Questie's and the flight masters. (Flow's route stays on top.)
    host:SetFrameStrata(c:GetFrameStrata())
    local level, how = P.UnderPins(c)
    host:SetFrameLevel(level)
    if P.levelHow ~= how then P.levelHow = how; ns:Log("paths", string.format("drawn at frame level %d (%s; the map's canvas is %d)", level, how, c:GetFrameLevel())) end
    local clean = P.CleanOn() and ns.pathClean and ns.pathClean.Of(cont)
    if clean and clean.e and #clean.e > 0 then
        local old = nLines
        nLines = 0
        drawClean(clean, cont, mapID, c, M)
        for i = nLines + 1, old do lines[i]:Hide() end
        P.shown = { lines = nLines, points = #g.x, cont = cont, map = mapID, clean = true }
        return nLines
    end
    local pr = project(g, cont, mapID)
    local w, h, scale = c:GetWidth(), c:GetHeight(), M.CanvasScale()
    local col = ns.theme.walked or { 1, 0.95, 0.8 }
    local old = nLines
    nLines = 0
    -- (0.35.649: back to how it was before 0.35.634, "go back to the original pathing data and how you
    -- were drawing it": each join a line, bold where walked often.)
    for _, j in ipairs(P.Joins(g)) do
        local ax, ay, bx, by = pr.x[j[1]], pr.y[j[1]], pr.x[j[2]], pr.y[j[2]]
        if ax and bx and (inside(ax, ay) or inside(bx, by)) then
            nLines = nLines + 1
            local l = lines[nLines]
            if not l then l = host:CreateLine(nil, "ARTWORK"); lines[nLines] = l end
            local thick, alpha = P.Look(j[3])
            l:SetThickness(thick / scale)
            l:SetColorTexture(col[1], col[2], col[3], alpha)
            l:SetStartPoint("TOPLEFT", c, ax * w, -ay * h)
            l:SetEndPoint("TOPLEFT", c, bx * w, -by * h)
            l:Show()
            if nLines >= P.MAX_LINES then break end
        end
    end
    for i = nLines + 1, old do lines[i]:Hide() end
    P.shown = { lines = nLines, points = #g.x, cont = cont, map = mapID }
    return nLines
end

-------------------------------------------------------------------------------
-- The switch in the map's corner (third, under the route's and the flight masters')
-------------------------------------------------------------------------------
local button
-- The icon (0.35.641: "can we also improve the pathing icon?"): a trail winding across the ground in
-- footsteps (a dashed S), from a small dot where you set out to a bigger one where it leads, in the
-- walked colour. It was three tracks running into one line.
P.ICON_STEPS = 14
-- Pure: points along the icon's S (shares of the button, from its middle; y up). -> { { x, y } }
function P.IconTrail(n)
    n = n or P.ICON_STEPS
    local p0, p1, p2, p3 = { -0.30, -0.27 }, { 0.42, -0.30 }, { -0.42, 0.30 }, { 0.30, 0.27 }
    local out = {}
    for i = 0, n do
        local t = i / n
        local a, b, c, d = (1 - t) ^ 3, 3 * (1 - t) ^ 2 * t, 3 * (1 - t) * t ^ 2, t ^ 3
        out[#out + 1] = { a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1], a * p0[2] + b * p1[2] + c * p2[2] + d * p3[2] }
    end
    return out
end
function P.Button()
    if button then return button end
    if not WorldMapFrame then return nil end
    local b = CreateFrame("Button", "FlowMapPathsToggle", WorldMapFrame)
    b:SetSize(32, 32)
    b:SetFrameStrata("HIGH")
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
    b.edge = {}
    b.marks = {}
    for i = 1, P.ICON_STEPS do b.marks[i] = b:CreateLine(nil, "ARTWORK") end
    b.from = b:CreateTexture(nil, "ARTWORK"); b.from:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    b.to = b:CreateTexture(nil, "ARTWORK"); b.to:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    ns.theme:HoverGlow(b)
    function b:Draw()
        local on = P.On()
        local look = ns.theme.ToggleLook(on, self:IsMouseOver(), ns.theme.walked)
        self.look = look
        local M = ns.mapOverlay
        if M and M.PaintToggle then M.PaintToggle(self, look) end
        local w, h = self:GetWidth(), self:GetHeight()
        local ink = look.ink
        local alpha = on and 1 or 0.55
        -- (Centred on the round ground: the game's recipe sits it a pixel right of the middle.)
        local ox = w / 32
        local pts = P.IconTrail(P.ICON_STEPS)
        for i = 1, P.ICON_STEPS do
            local l, a, c = self.marks[i], pts[i], pts[i + 1]
            -- Every other step: footsteps, not a drawn line.
            l:SetShown(i % 2 == 1)
            l:SetThickness(2.2)
            l:SetStartPoint("CENTER", self, a[1] * w + ox, a[2] * h)
            l:SetEndPoint("CENTER", self, c[1] * w + ox, c[2] * h)
            l:SetColorTexture(ink[1], ink[2], ink[3], alpha)
        end
        local s, e = pts[1], pts[#pts]
        self.from:SetSize(4, 4); self.from:ClearAllPoints(); self.from:SetPoint("CENTER", self, "CENTER", s[1] * w + ox, s[2] * h)
        self.to:SetSize(7, 7); self.to:ClearAllPoints(); self.to:SetPoint("CENTER", self, "CENTER", e[1] * w + ox, e[2] * h)
        self.from:SetVertexColor(ink[1], ink[2], ink[3], alpha * 0.8)
        self.to:SetVertexColor(ink[1], ink[2], ink[3], alpha)
    end
    b:SetScript("OnClick", function(self)
        P.Set(not P.On())
        self:Draw()
        if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
    end)
    b:SetScript("OnEnter", function(self)
        self:Draw()
        ns.Tip(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Paths you've walked: " .. (P.On() and "shown" or "hidden"))
        GameTooltip:AddLine("Where you walk, Flow learns a line; tracks walked close together join into one path in their middle "
            .. "(the busier one pulls harder). Bold: walked often. Faint: walked once. The arrow follows these paths.", 1, 1, 1, true)
        if P.CleanOn() then
            GameTooltip:AddLine("Made clean: one road where tracks run side by side, wanders off it gone. Bright: the ways between places you go; faint: the rest.", 0.8, 0.8, 0.8, true)
        end
        local cont = WorldMapFrame and P.ContOf(WorldMapFrame:GetMapID())
        local g = graphOf(cont)
        if g and g.x then
            local joins = #P.Joins(g)
            GameTooltip:AddLine(string.format("This continent: %d points, %d joins; tracks join within %d yd.", #g.x, joins, ns.nav.JoinRadius()),
                0.8, 0.8, 0.8, true)
            if g.tidy then
                GameTooltip:AddLine(string.format("Last tidied %s: %d points -> %d.", date("%d %b %H:%M", g.tidy.at or 0), g.tidy.before or 0, g.tidy.after or 0),
                    0.8, 0.8, 0.8, true)
            end
        end
        GameTooltip:AddLine("Click to " .. (P.On() and "hide" or "show") .. " them.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self:Draw(); GameTooltip:Hide() end)
    button = b
    return b
end

function P.Set(on)
    ns.db.nav.mapPaths = on and true or false
    P.last = nil
    if button then button:Draw() end
    if on then pcall(P.Draw) else hideAll() end
end

-- The map's tick: the switch in its corner, and the lines kept up.
function P.Tick()
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
    local b = P.Button()
    local M = ns.mapOverlay
    if b and not b.placed and M and M.PlaceCorner then b.placed = M.PlaceCorner(b, 3); b:Draw() end
    if not P.On() then
        if nLines > 0 then hideAll() end
        P.last = nil
        return
    end
    local c = M and M.Canvas and M.Canvas()
    local mapID = WorldMapFrame:GetMapID()
    local cont = P.ContOf(mapID)
    local g = graphOf(cont)
    local key = table.concat({ tostring(mapID), c and math.floor(c:GetWidth()) or 0, M and M.CanvasScale and string.format("%.3f", M.CanvasScale()) or 0,
        g and #g.x or 0, (ns.nav.graphVersion and ns.nav.graphVersion[cont]) or 0,
        tostring(P.CleanOn()), ns.pathClean and ns.pathClean.gen or 0 }, ":")   -- (0.35.634: the clean paths, once made)
    if key == P.last then return end
    P.last = key
    P.Draw()
end
P.Tick = ns.perf and ns.perf.Wrap and ns.perf.Wrap("world map (walked paths)", P.Tick) or P.Tick

ns:OnLoad(function(saved)
    saved.nav = saved.nav or {}
    local acc = 0
    local driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", function(_, dt)
        -- (0.35.570) Another map: the old one's paths go at once, and the new one's are drawn on
        -- the next frame ("it takes it a few seconds for the trails to disappear ... seeing the
        -- old paths on the new map, that looks really bad").
        if P.shown and WorldMapFrame and WorldMapFrame:IsShown() and P.MapChanged(P.shown.map, WorldMapFrame:GetMapID()) then
            hideAll()
            P.shown, P.last = nil, nil
            acc = math.huge
            return
        end
        acc = acc + dt
        if acc < ((ns.Lite and ns.Lite()) and 2 or 0.5) then return end   -- lite: every 2 s
        acc = 0
        if WorldMapFrame and WorldMapFrame:IsShown() then pcall(P.Tick) end
    end)
end)

-------------------------------------------------------------------------------

function P.Lines()
    local out = { "Flow paths: what you've walked, joined into paths (tracks within " .. ns.nav.JoinRadius() .. " yd join)" }
    local all = ns.db and ns.db.nav and ns.db.nav.graphs or {}
    local conts = {}
    for cont in pairs(all) do conts[#conts + 1] = cont end
    table.sort(conts, function(a, b) return tostring(a) < tostring(b) end)
    for _, cont in ipairs(conts) do
        local g = all[cont]
        if type(g) == "table" and g.x then
            local most = 0
            for i = 1, #g.x do most = math.max(most, (g.w and g.w[i]) or 1) end
            out[#out + 1] = string.format("  continent %s: %d points, %d joins, most walked %dx, %d new since the last tidy%s", tostring(cont), #g.x,
                #P.Joins(g), most, g.added or 0,
                g.tidy and string.format("; last tidy %s, %d -> %d (within %d yd)", date("%d %b %H:%M", g.tidy.at or 0), g.tidy.before or 0, g.tidy.after or 0, g.tidy.radius or 0) or "")
        end
    end
    out[#out + 1] = "  on the world map: " .. (P.On() and "shown" or "hidden") .. (P.shown and string.format(" (%d lines last drawn)", P.shown.lines) or "")
    out[#out]   = out[#out] .. (P.CleanOn() and ", made clean" or ", as walked")
    for _, l in ipairs(ns.pathClean and ns.pathClean.Lines() or {}) do out[#out + 1] = l end
    return out
end
ns.commands.paths = function(arg)
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    if arg == "on" or arg == "off" then
        P.Set(arg == "on")
        ns:Print("walked paths on the world map: " .. (P.On() and "shown" or "hidden"))
        return
    end
    if arg == "clean" then   -- (0.35.634) make the clean paths again now
        local N = ns.nav
        local p = N and N:PlayerPos()
        local PCl = ns.pathClean
        if PCl and p and PCl.Start(p.cont, "asked for") then ns:Print("making the clean paths of this continent again: a moment.")
        else ns:Print("already making them, or nothing walked here yet.") end
        return
    end
    if arg == "tidy" then
        if InCombatLockdown() then ns:Print("after the fight.") return end
        local all = ns.db.nav.graphs or {}
        local n = 0
        for cont in pairs(all) do
            local ok, st = pcall(ns.nav.ConvergeInPlace, cont)
            if ok and st then
                n = n + 1
                ns:Print(string.format("continent %s: %d points -> %d", tostring(cont), st.before, st.after))
            end
        end
        if n == 0 then ns:Print("nothing walked yet to tidy.") end
        P.last = nil
        return
    end
    for i, l in ipairs(P.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
    print("  /flow paths on | off | tidy | clean")
end

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "travel.map", label = "Show the paths you've walked on the world map",
        tip = "The same as the third Flow switch in the world map's top left corner: every path Flow learned from your walking, "
            .. "bold where you walk often. Tracks walked close together join into one (how close: \"Walked tracks join within\").",
        get = P.On, set = P.Set }
end
if ns.settings and ns.settings.AddCheck then
    -- (0.35.634) Off: the trails as walked, every track and every wander.
    ns.settings:AddCheck{ group = "travel.map", label = "Draw the walked paths made clean (roads)",
        tip = "Off as it comes: your trails as walked, each run smoothed. On: the world map draws your walked paths as roads: tracks side by side as one, wanders off them gone, "
            .. "and the ways between places you go (your steps, the NPCs Flow knows, flight masters) bright; the rest faint. "
            .. "Off: every track as you walked it. The arrow follows your trails either way. /flow paths clean makes them again now.",
        get = P.CleanOn,
        set = function(on) ns.db.nav.mapPathsClean = on and true or nil; P.last = nil; if P.On() then pcall(P.Draw) end end }
end
