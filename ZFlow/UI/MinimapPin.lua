local _, ns = ...

-- MinimapPin (G43): a pin on the minimap at the waypoint the player set
-- (Nav/Waypoint.lua, char "state.nav"). Where the pin goes is worked out by
-- N.MinimapPin (Nav/MinimapPin.lua); this module reads the client, asks
-- that, and moves one pin. It only shows: nothing is clicked, targeted or
-- moved for the player, and nothing is saved or printed. The waypoint is
-- read, never made, changed or cleared here.
--
-- CLIENT NEED, both. On a client without them the module does nothing.
--   client.minimap() -> { size, radius, rotates, square } or nil
--     size     how wide the minimap frame is, in its own units
--     radius   yards from the middle to the edge at the zoom now. Only
--              what the client itself says: no table of yards per zoom
--              step lives in this addon. Not known: nil, and no pin.
--     rotates  true or false: the minimap turns with the player
--     square   true for a square minimap, else nil
--   client.minimapPin(spec) -> handle or nil
--     spec = { name, size, r, g, b }: one small mark on the minimap,
--     hidden when made. It takes no mouse. Slice 4: (r, g, b) is the
--     pin's colour (Pin.Colour); the handle's colour(r, g, b) retints
--     it as the colour changes, and hollow(on) is told when the pin
--     sits on the character icon (the client draws the solid dot
--     until a ring texture is named — a gap named in the client).
--     handle.place(x, y, edge)  shows it, its middle x to the right and y
--                               up from the middle of the minimap; edge is
--                               true when the place is off the minimap
--     handle.hide()
--
--   FLOW-PARITY A2-23: with no waypoint set, the pin shows where the quest
--   arrow points now, its step of any kind (the arrow's Heading, UI/
--   Arrow.lua), as legacy Flow's pin sits at the arrow's point
--   (Modules/Nav/MinimapPin.lua P:Update, :384-408). Your waypoint first.
--   MinimapPin.Target(waypoint, heading, followed) -> place, source
--     | nil, Pin.NONE (pure). source "waypoint" (yours, or a party member
--     you follow: followed true, as Flow :397-398) or "step"; the report
--     carries it so the drawing lane can colour the pin.
--   MinimapPin.Update(client, store, state[, heading[, followed[, shade]]])
--     -> report
--     state: a table kept between looks (the handle is made once).
--     shade (slice 4): { palette, byDistance }, the arrow's settings.
--     report = { shown = true, x, y, edge, distance, source, r, g, b,
--                pin = { x, y, edge, look, r, g, b }, ring = { { x, y }... } }
--            or { shown = false, reason }
--       either may carry hoverStep = { x, y, edge } and prof = { x, y, edge }
--       (lead DISPATCH section 1010 M1, M3, M4: Pin.Shape, Pin.Spot below)
--       reason: "no waypoint", "no pin frame", or a reason of N.MinimapPin
--       extra.area = { points = places, yards } (lead DISPATCH, the area
--       OUTLINE; Flow drawAreaMini, Modules/Nav/MinimapPin.lua :218-271):
--       the places on this map, from the minimap's middle, grouped within
--       3 rings' reach, each place a ring of yards (AREA_YARDS) and each
--       group outlined (Nav/AreaShape.lua). area = { outline... }, each
--       { { x, y }... }, drawn closed, one client.minimapStrip each, at
--       most AREA_STRIPS; places past radius + r left out, each outline
--       clipped to the round minimap, as Flow.
--       The look reads the places from mobHopStep's Area; prof has its
--       own pin (A2-23 wiring, section 1023).
--   MinimapPin.Declare(k) -> api    declares the module and its setting
--     Pin.SETTING (on at first; lead section 519 slice 2): off, the pin is
--     hidden and no look reads the client; the report's reason is Pin.OFF.
--     Only this pin: the arrow and the world map are not touched.
--     api.last()    the report of the last look, nil before the first
--     api.update()  looks now; nil before the module has started
--   ns.use(MinimapPin.NAME) -> { Last = api.last }
--
-- Not tested in game: both client reads are asked for, not yet there.

local Pin = ns.MinimapPin or {}
ns.MinimapPin = Pin

Pin.NAME = "minimapPin"
Pin.SETTING = "nav.waypointPin"
Pin.LABEL = "Show your waypoint or the next step on the minimap"
Pin.HELP = "Puts a dot on the minimap for a waypoint you set yourself or, without one, the step the arrow points at, so you can see it without opening the map."
Pin.OFF = "turned off"
Pin.NONE = "no waypoint"   -- nothing to pin: no waypoint, and the arrow points nowhere
-- FLOW-PARITY A1-14 (lead sections 1068, 1071; Flow Modules/Nav/Nav.lua
-- b657e6e5:4547-4575 N:ShowCorpse, the pin at :4568-4570): while you run
-- back as a ghost, the one pin sits on your corpse, before your waypoint
-- and the arrow's step, in the arrow's corpse red (Nav/RouteColor.lua
-- "corpse"), its words UI/Arrow.lua's CORPSE_LABEL. Pin.CorpseOf reads the
-- spot: only as a ghost (UnitIsGhost) with a spot on the player's map, as
-- Flow's (:4550-4552). MyBuddy's c91de094 made a second pin; not carried.
Pin.CORPSE = "corpse"
Pin.EVERY = 0.1        -- seconds between looks. A first guess.
Pin.SIZE = 12          -- how wide the pin is. A first guess.
Pin.ON_ICON = 6        -- the pin's middle this close (minimap units) to
                       -- the minimap's middle sits on the character
                       -- icon: half the pin. A first guess (slice 4).

local N = ns.Nav

-- The arrow's here distance (N.AT_POINT): ArrowView loads before
-- this file and the value is a constant, so it is read once here.
local at = 24
if N and N.AT_POINT then at = N.AT_POINT end

-- One read of the client; nil when it has no such read. An error is not
-- caught: the kernel counts it against the module.
local function ask(client, read, ...)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    return client[read](...)
end

-- A2-23, data side (lead section 975 item 4): the words for the pin's
-- hover, Flow's step-type icon on hover (Modules/Nav/MinimapPin.lua). The
-- arrow says its step's kind and label (StepKind, a LEAD NEED in
-- UI/Arrow.lua: family, stepName); the pin is told them through
-- handle.info(kind, label), the drawing lane's (a MUSE NEED). Only for the
-- arrow's step, only when both are known, and only when they changed.
-- Nothing happens without StepKind or handle.info.
--   Pin.StepOf(arrow) -> { kind, label } or nil
--   Pin.Info(handle, state, kind, label) -> true when the pin was told
--   Pin.Unsay(handle, state) -> true when words the pin had were cleared
--     (handle.info(nil, nil)): your waypoint has no step words, and a
--     hidden pin keeps none (Twin N2 on a114). Nothing when none were said.
function Pin.StepOf(arrow)
    if type(arrow) ~= "table" or type(arrow.StepKind) ~= "function" then return nil end
    local ok, kind, label = pcall(arrow.StepKind)
    if not ok or type(kind) ~= "string" or kind == "" or type(label) ~= "string" or label == "" then return nil end
    return { kind = kind, label = label }
end

function Pin.Info(handle, state, kind, label)
    if type(handle) ~= "table" or type(handle.info) ~= "function" then return false end
    if type(kind) ~= "string" or kind == "" or type(label) ~= "string" or label == "" then return false end
    if type(state) ~= "table" then state = {} end
    local said = kind .. "\0" .. label
    if state.info == said then return false end
    local ok = pcall(handle.info, kind, label)
    if not ok then return false end
    state.info = said
    return true
end

function Pin.Unsay(handle, state)
    if type(state) ~= "table" or state.info == nil then return false end
    state.info = nil
    if type(handle) ~= "table" or type(handle.info) ~= "function" then return false end
    local ok = pcall(handle.info, nil, nil)
    return ok
end

local function hidden(state, reason)
    if state.handle and state.shown then
        state.handle.hide()
    end
    Pin.Unsay(state.handle, state)
    state.shown = false
    -- The profession pin and the area strip go with the main pin.
    if state.profHandle and state.profShown then state.profHandle.hide() end
    state.profShown = false
    Pin.DrawArea(nil, state, nil)
    return { shown = false, reason = reason }
end

-- The pin frame, made once, in the colour of its first look. A client
-- that gives none is not asked again.
local function handleOf(client, state, colour)
    if state.handle or state.tried then return state.handle end
    state.tried = true
    local spec = { name = tostring(ns.id.addon) .. "MinimapPin", size = Pin.SIZE }
    if colour then spec.r, spec.g, spec.b = colour[1], colour[2], colour[3] end
    local h = ask(client, "minimapPin", spec)
    if type(h) == "table" and type(h.place) == "function" and type(h.hide) == "function" then
        state.handle = h
    end
    return state.handle
end

-- Slice 4 (A2-23): the pin's colour by source, from the one contract
-- (Nav/RouteColor.lua): your waypoint in the waypoint colour; the
-- arrow's step in its distance colour at the pin's yards, "here"
-- under N.AT_POINT (the arrow's own rule). nil when the contract is
-- not loaded (the pin then keeps the client's fallback colour).
function Pin.Colour(source, distance, palette, byDistance)
    local RC = ns.RouteColor
    if type(RC) ~= "table" or type(RC.Of) ~= "function" then return nil end
    if source == Pin.CORPSE then
        local r, g, b = RC.Of({ state = "corpse" }, distance, palette)
        return r, g, b
    end
    if source == "waypoint" then
        local r, g, b = RC.Of({ family = "waypoint" }, nil, palette)
        return r, g, b
    end
    if source == "step" then
        local state = "zone"
        if type(distance) == "number" and distance < at then state = "here" end
        local r, g, b = RC.Of({ state = state }, distance, palette, byDistance)
        return r, g, b
    end
    return nil
end

local function placed(p)
    return type(p) == "table" and p.map ~= nil and type(p.x) == "number" and type(p.y) == "number"
        and p.x == p.x and p.y == p.y
end

-- A1-14: the corpse spot, or nil (alive, not released, no spot on this map,
-- or not read).
function Pin.CorpseOf(client)
    if ask(client, "ghost") ~= true then return nil end
    local spot = ask(client, "corpse")
    if not placed(spot) then return nil end
    local zone = ask(client, "zone")
    local cont = nil
    if type(zone) == "table" then cont = zone.cont end
    return { cont = cont, map = spot.map, x = spot.x, y = spot.y }
end

function Pin.Target(waypoint, heading, followed, corpse)
    if placed(corpse) then return corpse, Pin.CORPSE end
    if placed(waypoint) then return waypoint, "waypoint" end
    if placed(heading) then
        if followed == true then return heading, "waypoint" end
        return heading, "step"
    end
    return nil, Pin.NONE
end

-- Lead section 749: Nav/Follow.lua's Step reads the party (client.party)
-- on every call. The pin asks it at most every FOLLOW_EVERY seconds, and in
-- a fight (or a fight not known) not at all: the answer it holds stands
-- (nothing held: not followed). memo is the pin's own table; now the
-- client's clock (nil: asked each look); read() -> truthy when following.
Pin.FOLLOW_EVERY = 0.5
function Pin.Followed(memo, now, fight, read)
    if type(memo) ~= "table" then memo = {} end
    if fight ~= false then return memo.value == true end
    if type(now) == "number" and type(memo.at) == "number" and now - memo.at < Pin.FOLLOW_EVERY then
        return memo.value == true
    end
    local ok, v = pcall(read)
    memo.value = false
    if ok and v then memo.value = true end
    memo.at = now
    return memo.value
end

-- Lead DISPATCH section 1010 M1: the pin's look in the report, for the
-- drawing lane (Flow's ring in view, dot at the rim: Modules/Nav/
-- MinimapPin.lua :17-39, :403). out.pin = { x, y, edge, look, r, g, b };
-- out.ring = the ring's marks, { x, y } each, from the minimap's middle
-- (none at the rim). The flat x, y, edge stay for old readers.
function Pin.Shape(out)
    local look = N.MinimapPinLook(out.edge)
    out.pin = { x = out.x, y = out.y, edge = out.edge, look = look, r = out.r, g = out.g, b = out.b }
    out.ring = {}
    if look == "ring" then
        for i, p in ipairs(N.MinimapRingPoints(N.MINIMAP_RING_DOTS, N.MINIMAP_RING_RADIUS)) do
            out.ring[i] = { x = out.x + p.x, y = out.y + p.y }
        end
    end
    return out
end

local function update(client, store, state, heading, followed, shade, step, corpse)
    if type(state) ~= "table" then state = {} end
    local W = N.Waypoint
    local slot
    if type(store) == "table" and type(store.get) == "function" then
        slot = store:get(W.SCOPE, W.PATH)
    end
    local target, source = Pin.Target(W.Get(slot), heading, followed, corpse)
    if not target then return hidden(state, source) end

    local seen = ask(client, "minimap")
    local mini
    if type(seen) == "table" then
        mini = {
            size = seen.size, radius = seen.radius,
            rotates = seen.rotates, square = seen.square,
            inset = Pin.SIZE / 2,
        }
    end
    local pin, why = N.MinimapPin(target, {
        position = ask(client, "position"),
        size = ask(client, "mapSize", target.map),
        facing = ask(client, "facing"),
    }, mini)
    if not pin then return hidden(state, why) end

    -- Slice 4: the pin's colour by source; the frame is made in it and
    -- retinted when it changes, and told hollow on the character icon.
    local palette, byDistance
    if type(shade) == "table" then palette, byDistance = shade.palette, shade.byDistance end
    local r, g, b = Pin.Colour(source, pin.distance, palette, byDistance)
    local colour
    if r then colour = { r, g, b } end
    local handle = handleOf(client, state, colour)
    if not handle then return hidden(state, "no pin frame") end
    handle.place(pin.x, pin.y, pin.edge)
    if colour then
        local prev = state.colour
        if prev and (prev[1] ~= r or prev[2] ~= g or prev[3] ~= b)
            and type(handle.colour) == "function" then
            handle.colour(r, g, b)
        end
        state.colour = colour
    end
    if type(handle.hollow) == "function" then
        handle.hollow(pin.x * pin.x + pin.y * pin.y <= Pin.ON_ICON * Pin.ON_ICON)
    end
    -- A2-23: the arrow's step words, for the hover (not for your waypoint).
    -- A1-14: the corpse's words are the arrow's own. Anything else (your
    -- waypoint, a step with no words) clears the words the pin had.
    if source == "step" and type(step) == "table" then
        Pin.Info(handle, state, step.kind, step.label)
    elseif source == Pin.CORPSE and type(ns.Arrow) == "table" then
        Pin.Info(handle, state, Pin.CORPSE, ns.Arrow.CORPSE_LABEL)
    else
        Pin.Unsay(handle, state)
    end
    state.shown = true
    local out = { shown = true, x = pin.x, y = pin.y, edge = pin.edge, distance = pin.distance,
        source = source, r = r, g = g, b = b }
    Pin.Shape(out)
    Pin.Marks(handle, out)
    return out
end

-- A2-23 wiring (lead DISPATCH section 1023): the look drawn through the
-- client's handles. In view the pin is a ring: h.marks gets the ring's
-- raw offsets from the pin's own middle ({ [1] = dx, [2] = dy } each);
-- at the rim, or on a handle that has no marks, the marks are cleared
-- and the dot is back. A handle without marks keeps its dot.
Pin.MARK = 3           -- how wide one ring mark is. A first guess.
Pin.AREA_WIDTH = 2     -- the area strip's line. A first guess.
Pin.AREA_ALPHA = 0.6   -- the area strip's alpha. A first guess.
Pin.AREA_YARDS = 45    -- yards round each place, as Flow's minimap area
Pin.AREA_STRIPS = 4    -- outlines drawn at most. A first guess.

function Pin.Marks(handle, out)
    if type(handle) ~= "table" or type(handle.marks) ~= "function" then return end
    local points = {}
    local look
    if type(out) == "table" and type(out.pin) == "table" then look = out.pin.look end
    if look == "ring" then
        for i, p in ipairs(N.MinimapRingPoints(N.MINIMAP_RING_DOTS, N.MINIMAP_RING_RADIUS)) do
            points[i] = { p.x, p.y }
        end
    end
    handle.marks(points, Pin.MARK, out.r, out.g, out.b)
end

-- The profession place's own pin (a second client.minimapPin, its own
-- name), in the profession colour; hidden when there is no place. Made
-- once; a client that gives none is not asked again.
local function profHandle(client, state)
    if state.profHandle or state.profTried then return state.profHandle end
    state.profTried = true
    local spec = { name = tostring(ns.id.addon) .. "MinimapProf", size = Pin.SIZE }
    local RC = ns.RouteColor
    if type(RC) == "table" and type(RC.Of) == "function" then
        spec.r, spec.g, spec.b = RC.Of({ family = "profession" })
    end
    local h = ask(client, "minimapPin", spec)
    if type(h) == "table" and type(h.place) == "function" and type(h.hide) == "function" then
        state.profHandle = h
    end
    return state.profHandle
end

function Pin.DrawProf(client, state, prof)
    if type(prof) ~= "table" then
        if state.profHandle and state.profShown then state.profHandle.hide() end
        state.profShown = false
        return
    end
    local h = profHandle(client, state)
    if not h then return end
    h.place(prof.x, prof.y, prof.edge)
    state.profShown = true
end

-- The area outlines: closed strips (client.minimapStrip), their points
-- from the minimap's middle, one strip for each outline, made as needed.
-- A slot the client gave no strip is not asked again; the other slots
-- still are (Lazy N1).
local function stripOf(client, state, i)
    state.strips = state.strips or {}
    state.stripTried = state.stripTried or {}
    if state.strips[i] or state.stripTried[i] then return state.strips[i] end
    local name = tostring(ns.id.addon) .. "MinimapArea"
    if i > 1 then name = name .. i end
    local spec = { name = name, width = Pin.AREA_WIDTH, alpha = Pin.AREA_ALPHA }
    local h = ask(client, "minimapStrip", spec)
    if type(h) == "table" and type(h.draw) == "function" and type(h.hide) == "function" then
        state.strips[i] = h
    else
        state.stripTried[i] = true
    end
    return state.strips[i]
end

function Pin.DrawArea(client, state, area)
    if type(state) ~= "table" then return end
    if type(area) ~= "table" then area = {} end
    state.stripShown = state.stripShown or {}
    state.stripKey = state.stripKey or {}
    for i = 1, Pin.AREA_STRIPS do
        local outline = area[i]
        if type(outline) == "table" and #outline >= 2 then
            local h = stripOf(client, state, i)
            if h then
                local points, sig = {}, {}
                for j, p in ipairs(outline) do
                    points[j] = { p.x, p.y }
                    sig[j] = string.format("%.1f,%.1f", p.x, p.y)
                end
                points[#points + 1] = { outline[1].x, outline[1].y }
                -- A2-23: the same outline already on show is not drawn again.
                local key = table.concat(sig, ";")
                if not (state.stripShown[i] and state.stripKey[i] == key) then
                    h.draw(points)
                    state.stripKey[i] = key
                end
                state.stripShown[i] = true
            end
        else
            local h
            if state.strips then h = state.strips[i] end
            if h and state.stripShown[i] then h.hide() end
            state.stripShown[i] = false
            state.stripKey[i] = nil
        end
    end
end

-- The area's outlines in minimap units, as Flow's drawAreaMini (Modules/
-- Nav/MinimapPin.lua :218-271): each place on this map within the
-- minimap's radius + r (not held at the rim), grouped and outlined (Nav/
-- AreaShape.lua), each outline clipped to the round minimap. r is the
-- place's yards on the minimap, at least Pin.AREA_MIN_R (Flow's
-- math.max(3, ...)). nil when there is none.
Pin.AREA_MIN_R = 3
function Pin.Area(client, area)
    local AS = N.AreaShape
    if type(area) ~= "table" or type(area.points) ~= "table" or type(AS) ~= "table" then return nil end
    local seen = ask(client, "minimap")
    if type(seen) ~= "table" or type(seen.size) ~= "number" or type(seen.radius) ~= "number"
        or seen.radius <= 0 then return nil end
    local yards = Pin.AREA_YARDS
    if type(area.yards) == "number" and area.yards > 0 then yards = area.yards end
    local half = seen.size / 2
    local r = math.max(Pin.AREA_MIN_R, yards * half / seen.radius)
    local reach = (half + r) * (half + r)
    local here = {
        position = ask(client, "position"),
        facing = ask(client, "facing"),
    }
    local mini = { size = seen.size, radius = seen.radius, rotates = seen.rotates, clamp = false }
    local spots = {}
    for _, place in ipairs(area.points) do
        if placed(place) then
            here.size = ask(client, "mapSize", place.map)
            local spot = N.MinimapPin(place, here, mini)
            if spot and spot.x * spot.x + spot.y * spot.y < reach then
                spots[#spots + 1] = { x = spot.x, y = spot.y }
            end
        end
    end
    local out = {}
    for _, hull in ipairs(AS.Outline(spots, r, 3 * r)) do
        local clipped = AS.Clip(hull, half)
        if clipped and #out < Pin.AREA_STRIPS then out[#out + 1] = clipped end
    end
    if #out == 0 then return nil end
    return out
end

-- A2-23: the current route step's area, as the place list Update takes,
-- read through UI/RouteArea.lua's Points so the rule lives in one spot.
-- The list is kept and handed back while its points stay the same (by a
-- signature of the points). This cache is Z-Flow's own: Flow keeps no
-- point list. Flow's signature/lastSig (Modules/Nav/MinimapPin.lua
-- b657e6e5:328-345) is a redraw gate on position, facing, zoom and goal;
-- its counterpart here is DrawArea's stripKey, which skips redrawing an
-- unchanged strip.
function Pin.AreaOf(cache, cur)
    local RA = ns.RouteArea
    local points
    if type(RA) == "table" and type(RA.Points) == "function" then
        local ok, v = pcall(RA.Points, cur)
        if ok then points = v end
    end
    if type(points) ~= "table" then
        cache.sig, cache.area = nil, nil
        return nil
    end
    local parts = {}
    for i, p in ipairs(points) do
        if type(p) == "table" then
            parts[i] = tostring(p.map) .. ":" .. tostring(p.x) .. ":" .. tostring(p.y)
        else
            parts[i] = "?"
        end
    end
    local sig = table.concat(parts, "|")
    if sig ~= cache.sig then
        local area = {}
        for i, p in ipairs(points) do area[i] = p end
        cache.sig, cache.area = sig, area
    end
    return cache.area
end

-- Lead DISPATCH section 1010 M3: a second target, the profession step
-- (Nav/ProfStep.lua's step.place), placed by the same N.MinimapPin, as
-- Flow's P:UpdateProf (Modules/Nav/MinimapPin.lua :415-438): only on the
-- map the player is on. Report only: the drawing is the lead's.
--   Pin.Spot(client, place) -> { x, y, edge } or nil
function Pin.Spot(client, place)
    if not placed(place) then return nil end
    local seen = ask(client, "minimap")
    if type(seen) ~= "table" then return nil end
    local spot = N.MinimapPin(place, {
        position = ask(client, "position"),
        size = ask(client, "mapSize", place.map),
        facing = ask(client, "facing"),
    }, { size = seen.size, radius = seen.radius, rotates = seen.rotates,
         square = seen.square, inset = Pin.SIZE / 2 })
    if not spot then return nil end
    return { x = spot.x, y = spot.y, edge = spot.edge }
end

-- extra (section 1010): { prof = the profession step, hover = the place
-- of a step pointed at in a list (Nav/RouteHover.lua's Pointed) }. The
-- report gains prof = { x, y, edge } when that step's place is on this
-- map. M4: a step pointed at beats the arrow's step (your waypoint still
-- comes first): the pin goes there, source "hover", and the report gains
-- hoverStep = { x, y, edge }; the pin's words are the hovered step's
-- kind and label when the place has them; left, the arrow's step is back.
function Pin.Update(client, store, state, heading, followed, shade, step, extra)
    if type(extra) ~= "table" then extra = {} end
    local hover
    -- A1-14: your corpse first; a step pointed at in a list waits.
    local corpse = Pin.CorpseOf(client)
    if placed(extra.hover) and corpse == nil then hover = extra.hover end
    if hover then
        -- The pin's words follow the step pointed at (its kind and label,
        -- when the row gave them); left, the arrow step's come back.
        heading, followed, step = hover, nil, nil
        if type(hover.kind) == "string" and type(hover.label) == "string" then
            step = { kind = hover.kind, label = hover.label }
        end
    end
    local out = update(client, store, state, heading, followed, shade, step, corpse)
    if hover then
        if out.source == "step" then
            out.source = "hover"
        end
        out.hoverStep = Pin.Spot(client, hover)
    end
    if type(extra.prof) == "table" then out.prof = Pin.Spot(client, extra.prof.place) end
    -- The area: its outlines on this map, from the minimap's middle.
    out.area = Pin.Area(client, extra.area)
    if type(state) == "table" then
        Pin.DrawProf(client, state, out.prof)
        Pin.DrawArea(client, state, out.area)
    end
    return out
end

-- Declares the module on kernel k. On a client without the two reads it
-- starts and does nothing: no look is ever taken.
function Pin.Declare(k)
    local api = {}
    local last, look
    local state = {}
    function api.last() return last end
    function api.update()
        if not look then return nil end
        return look()
    end
    k:Setting({ key = Pin.SETTING, scope = "account", type = "bool", default = true,
        label = Pin.LABEL, group = "travel.map", help = Pin.HELP,
        synonyms = { "waypoint", "minimap", "dot", "pin" } })

    -- Off only when the setting says false; a read that fails is not off.
    local function off(s)
        if type(s) ~= "table" or type(s.get) ~= "function" then return false end
        local ok, v = pcall(s.get, s, Pin.SETTING)
        return ok and v == false
    end

    k:Module({
        name = Pin.NAME,
        needs = { "client", "store", "sched", "settings" },
        provides = { Last = api.last },
        start = function(ctx)
            local client = ctx.client
            if type(client.minimap) ~= "function" or type(client.minimapPin) ~= "function" then return end
            look = function()
                if off(ctx.settings) then
                    last = hidden(state, Pin.OFF)
                    return last
                end
                -- A2-23: where the quest arrow points now (its provides).
                local heading
                local arrow = k.use and k.use("arrow")
                if type(arrow) == "table" and type(arrow.Heading) == "function" then
                    local okH, h = pcall(arrow.Heading)
                    if okH then heading = h end
                end
                -- A2-23: the arrow's step kind and label, when it says them.
                local step = Pin.StepOf(arrow)
                -- A party member you point at (Nav/Follow.lua) is a waypoint's
                -- colour; read at most every FOLLOW_EVERY, never in a fight.
                local now, fight
                if type(client.now) == "function" then
                    local okN, v = pcall(client.now)
                    if okN and type(v) == "number" then now = v end
                end
                if type(client.inCombat) == "function" then
                    local okC, v = pcall(client.inCombat)
                    if okC and type(v) == "boolean" then fight = v end
                end
                state.follow = state.follow or {}
                local followed = Pin.Followed(state.follow, now, fight, function()
                    local follow = k.use and k.use("follow")
                    if type(follow) ~= "table" or type(follow.Step) ~= "function" then return false end
                    return type(follow.Step()) == "table"
                end)
                -- Slice 4: the arrow's palette and one-colour setting,
                -- re-read each look, for the pin's colour.
                local shade = {}
                local okP, p = pcall(ctx.settings.get, ctx.settings, "arrow.palette")
                if okP and type(p) == "string" then shade.palette = p end
                local okB, b = pcall(ctx.settings.get, ctx.settings, "arrow.byDistance")
                if okB and b == false then shade.byDistance = false end
                -- M3: the profession step, unless its arrow is off.
                local extra = {}
                local okA, profOn = pcall(ctx.settings.get, ctx.settings, "nav.profArrow")
                if not (okA and profOn == false) then
                    local ps = k.use and k.use(N.PROF_STEP or "profStep")
                    if type(ps) == "table" and type(ps.Step) == "function" then
                        local okS, v = pcall(ps.Step)
                        if okS and type(v) == "table" then extra.prof = v end
                    end
                end
                -- The area of the arrow's objective (Nav/MobHopStep.lua),
                -- only while the arrow points at that step.
                local hs = k.use and k.use("mobHopStep")
                if type(hs) == "table" and type(hs.Area) == "function" and type(heading) == "table" then
                    local okR, pts = pcall(hs.Area, heading)
                    if okR and type(pts) == "table" and #pts > 0 then
                        extra.area = { points = pts, yards = Pin.AREA_YARDS }
                    end
                end
                -- A2-23: with no objective area, the current route step's.
                if extra.area == nil then
                    local tr = k.use and k.use("tripRoute")
                    if type(tr) == "table" and type(tr.Current) == "function" then
                        local okT, cur = pcall(tr.Current)
                        state.areaCache = state.areaCache or {}
                        if okT then
                            local pts = Pin.AreaOf(state.areaCache, cur)
                            if pts then extra.area = { points = pts, yards = Pin.AREA_YARDS } end
                        end
                    end
                end
                -- M4: a step pointed at in a list, when one is.
                local rh = k.use and k.use("routeHover")
                if type(rh) == "table" and type(rh.Pointed) == "function" then
                    local okH, place = pcall(rh.Pointed)
                    if okH then extra.hover = place end
                end
                last = Pin.Update(client, ctx.store, state, heading, followed, shade, step, extra)
                return last
            end
            ctx.sched:every(Pin.NAME, Pin.EVERY, look)
        end,
        stop = function()
            look = nil
            last = hidden(state, "stopped")
            Pin.DrawProf(nil, state, nil)
            Pin.DrawArea(nil, state, nil)
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.minimapPin = Pin.Declare(ns)
