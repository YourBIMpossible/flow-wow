local _, ns = ...

-- MinimapRing: the compass ring inside the minimap's rim (the
-- arrow/minimap audit READY, section 5; echo build order item 2,
-- never built until now). A thin ring of its own just inside the
-- minimap's edge, a dot on it for the step the arrow points at in
-- its distance colour, a purple dot for the profession step, and
-- the compass letters N, E, S, W inside the rim at their points.
-- Everything sits INSIDE the rim, clear of the buttons other addons
-- park on the rim itself (the owner's placement rule, from his
-- minimap screenshot of 2026-12-01 20:34 PST). It only shows:
-- nothing is clicked, targeted or moved for the player, and nothing
-- is saved by this module. The places are read, never made.
--
-- The pure math is Nav/MinimapRing.lua (bearings from places on the
-- player's own map, rim points round and square, the letters, the
-- outline). This module reads the client, asks that, and moves the
-- handles. A step on another map has no bearing and no dot, as the
-- minimap pin itself has none. A step the player has arrived at
-- keeps its dot, in the "here" colour (blue, the one colour rule):
-- the way to the middle of its area is still a way. Standing on the
-- very spot, the bearing is gone and the dot goes with it. Your own
-- waypoint gets no dot: the minimap pin already marks its place.
--
-- The setting: nav.minimapRing (account, OFF by default — minimap
-- dressing ships off until the owner has seen it, the bezel
-- precedent, lead section 913). Independent of nav.minimapBezel:
-- the ring draws its own line (one client.minimapStrip) and stands
-- with or without the thin border.
--
-- Client reads and handles, all already on the client but the last:
--   client.minimap() -> { size, radius, rotates, square } or nil
--   client.position() / client.mapSize(map) / client.facing()
--   client.minimapPin(spec) -> handle: the two dots (place, hide,
--     colour), the same handle the minimap pin uses
--   client.minimapStrip(spec) -> handle: the ring's own line
--     (draw, hide), the same handle the area outlines use
--   client.minimapText(spec) -> handle or nil: CLIENT NEED. No call
--     on the client today can put words on the minimap (the pin is
--     textures only, the bezel a border frame, the strip lines).
--     spec = { name, size, r, g, b }: one short text, hidden when
--     made, takes no mouse. handle.place(x, y) shows it, its middle
--     x to the right and y up from the minimap's middle;
--     handle.text(s) sets the words; handle.colour(r, g, b);
--     handle.hide(). Until the lead wires it, the ring ships
--     dots-only behind its setting — the letters are asked for only
--     when the call is there, and nothing errors without it (the
--     audit READY names this choice: dots first, letters follow).
--
--   Ring.Update(client, state, input) -> report
--     state: a table kept between looks (the handles are made once).
--     input = { quest = place, prof = place, corpse = place,
--               palette, byDistance }: the places the look gathered
--               (the arrow's Heading, the profession step's place,
--               your corpse while you run back — the corpse dot
--               stands on the quest dot's handle, in its place, as
--               the minimap pin's one pin does).
--     report = { shown = true, line = bool,
--                quest = { x, y, distance, r, g, b }, questWhy,
--                corpse = { x, y, distance, r, g, b },
--                prof = { x, y, distance, r, g, b }, profWhy,
--                letters = { { letter, x, y }, ... } }
--            or { shown = false, reason }: "minimap unknown", or
--               Ring.OFF / "stopped" from the module's own hides.
--     A dot that cannot stand is nil in the report, its why beside
--     it ("other map", "on the spot", "facing unknown",
--     "no pin frame"); the rest of the ring still stands.
--   Ring.HideAll(state[, reason]) -> { shown = false, reason }
--   Ring.Declare(k, diag) -> api    api.last(), api.Refresh()
--   ns.use(Ring.NAME) -> { Last = api.last }
--
-- Not tested in game.

local Ring = {}
ns.MinimapRing = Ring

Ring.NAME = "minimapRing"
Ring.SETTING = "nav.minimapRing"
Ring.OFF = "turned off"
Ring.EVERY = 0.1        -- seconds between looks, as the pin's. A first guess.
Ring.DOT = 10           -- how wide a dot is. A first guess.
Ring.DOT_INSET = 15     -- the dots' ring this far inside the rim:
                        -- half the dot, the letters' band, a margin.
Ring.LETTER_INSET = 7   -- the letters' ring this far inside the rim.
Ring.LETTER_SIZE = 12   -- the letters' size in their spec. A first guess.
Ring.SEGMENTS = 24      -- the round line's segments (the strip handle
                        -- takes at most 32 points; 24 and the closing
                        -- point leave room).
Ring.LINE_WIDTH = 2     -- the ring line's width, as the area strips'.
Ring.LINE_ALPHA = 0.6   -- and its alpha, as theirs.

local N = ns.Nav

-- One read of the client; nil when it has no such read.
local function ask(client, read, ...)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    return client[read](...)
end

local function placed(p)
    return type(p) == "table" and p.map ~= nil and type(p.x) == "number" and type(p.y) == "number"
        and p.x == p.x and p.y == p.y
end

-- The letters' colour: the kit theme's edge colour, the bezel's own
-- source (ns.MinimapBezel.Colour). nil when the theme gives none;
-- the letter spec then carries no colour and the client keeps its.
function Ring.LetterColour()
    local BZ = ns.MinimapBezel
    if type(BZ) ~= "table" or type(BZ.Colour) ~= "function" then return nil end
    local ok, col = pcall(BZ.Colour)
    if ok and type(col) == "table" then return col end
    return nil
end

-- A dot's colour from the one contract, through the minimap pin's
-- own reading of it (ns.MinimapPin.Colour): the step at its
-- distance, "here" in its area; the corpse in the arrow's red.
local function colourOf(source, distance, input)
    local Pin = ns.MinimapPin
    if type(Pin) ~= "table" or type(Pin.Colour) ~= "function" then return nil end
    local r, g, b = Pin.Colour(source, distance, input.palette, input.byDistance)
    if r then return { r, g, b } end
    return nil
end

local function dotHandle(client, state, key, suffix, colour)
    if state[key] or state[key .. "Tried"] then return state[key] end
    state[key .. "Tried"] = true
    local spec = { name = tostring(ns.id.addon) .. suffix, size = Ring.DOT }
    if colour then spec.r, spec.g, spec.b = colour[1], colour[2], colour[3] end
    local h = ask(client, "minimapPin", spec)
    if type(h) == "table" and type(h.place) == "function" and type(h.hide) == "function" then
        state[key] = h
    end
    return state[key]
end

local function placeDot(client, state, key, suffix, point, colour)
    local h = dotHandle(client, state, key, suffix, colour)
    if not h then return false end
    h.place(point.x, point.y, false)
    if colour then
        local prev = state[key .. "Colour"]
        local changed = false
        if prev then
            if prev[1] ~= colour[1] then changed = true end
            if prev[2] ~= colour[2] then changed = true end
            if prev[3] ~= colour[3] then changed = true end
        end
        if changed and type(h.colour) == "function" then
            h.colour(colour[1], colour[2], colour[3])
        end
        state[key .. "Colour"] = colour
    end
    state[key .. "Shown"] = true
    return true
end

local function hideDot(state, key)
    local h = state[key]
    if h and state[key .. "Shown"] then h.hide() end
    state[key .. "Shown"] = false
end

-- The ring's line: one strip handle, made once; a client that gives
-- none is not asked again.
local function stripHandle(client, state)
    if state.strip or state.stripTried then return state.strip end
    state.stripTried = true
    local spec = { name = tostring(ns.id.addon) .. "MinimapRingLine",
        width = Ring.LINE_WIDTH, alpha = Ring.LINE_ALPHA }
    local h = ask(client, "minimapStrip", spec)
    if type(h) == "table" and type(h.draw) == "function" and type(h.hide) == "function" then
        state.strip = h
    end
    return state.strip
end

local function letterHandle(client, state, i, letter, colour)
    state.letters = state.letters or {}
    state.letterTried = state.letterTried or {}
    if state.letters[i] or state.letterTried[i] then return state.letters[i] end
    state.letterTried[i] = true
    local spec = { name = tostring(ns.id.addon) .. "MinimapRing" .. letter, size = Ring.LETTER_SIZE }
    if colour then spec.r, spec.g, spec.b = colour.r, colour.g, colour.b end
    local h = ask(client, "minimapText", spec)
    if type(h) == "table" and type(h.place) == "function" and type(h.hide) == "function" then
        state.letters[i] = h
    end
    return state.letters[i]
end

local function hideLetters(state)
    if type(state.letters) ~= "table" then return end
    state.letterShown = state.letterShown or {}
    for i, h in ipairs(state.letters) do
        if h and state.letterShown[i] then h.hide() end
        state.letterShown[i] = false
    end
end

function Ring.HideAll(state, reason)
    if type(state) ~= "table" then state = {} end
    hideDot(state, "questHandle")
    hideDot(state, "profHandle")
    hideLetters(state)
    if state.strip and state.lineShown then state.strip.hide() end
    state.lineShown = false
    state.lineKey = nil
    return { shown = false, reason = reason }
end

-- One dot's standing: the report's entry for it, or nil and the why.
-- which: the report's field — "quest", "corpse" or "prof". slot: the
-- handle it stands on — the corpse shares the quest dot's handle, as
-- the minimap pin's corpse stands on its one pin.
local function standDot(client, state, out, input, mini, dotR, position, facing, which, slot, place)
    local key = slot .. "Handle"
    local suffix = "MinimapRingQuest"
    if slot == "prof" then suffix = "MinimapRingProf" end
    local bearing, distOrWhy = N.MinimapRingBearing(place, {
        position = position, size = ask(client, "mapSize", place.map) })
    if not bearing then
        out[which .. "Why"] = distOrWhy
        hideDot(state, key)
        return
    end
    local point, pointWhy = N.MinimapRingPoint(bearing, facing, mini, dotR)
    if not point then
        out[which .. "Why"] = pointWhy
        hideDot(state, key)
        return
    end
    local colour
    if which == "prof" then
        local RC = ns.RouteColor
        if type(RC) == "table" and type(RC.ProfessionDot) == "function" then
            local r, g, b = RC.ProfessionDot(input.palette)
            if r then colour = { r, g, b } end
        end
    elseif which == "corpse" then
        colour = colourOf("corpse", distOrWhy, input)
    else
        colour = colourOf("step", distOrWhy, input)
    end
    if not placeDot(client, state, key, suffix, point, colour) then
        out[which .. "Why"] = "no pin frame"
        return
    end
    local entry = { x = point.x, y = point.y, distance = distOrWhy }
    if colour then entry.r, entry.g, entry.b = colour[1], colour[2], colour[3] end
    out[which] = entry
end

function Ring.Update(client, state, input)
    if type(state) ~= "table" then state = {} end
    if type(input) ~= "table" then input = {} end
    local seen = ask(client, "minimap")
    if type(seen) ~= "table" or type(seen.size) ~= "number" or seen.size <= 0 then
        return Ring.HideAll(state, "minimap unknown")
    end
    local half = seen.size / 2
    local dotR = half - Ring.DOT_INSET
    local letR = half - Ring.LETTER_INSET
    if dotR <= 0 or letR <= 0 then
        return Ring.HideAll(state, "minimap unknown")
    end
    local mini = { rotates = seen.rotates, square = seen.square }
    local position = ask(client, "position")
    local facing = ask(client, "facing")
    local out = { shown = true, line = false }

    -- The main dot: your corpse while you run back, else the step
    -- the arrow points at. They share the one handle, as the
    -- minimap pin's one pin does.
    if placed(input.corpse) then
        standDot(client, state, out, input, mini, dotR, position, facing, "corpse", "quest", input.corpse)
    elseif placed(input.quest) then
        standDot(client, state, out, input, mini, dotR, position, facing, "quest", "quest", input.quest)
    else
        hideDot(state, "questHandle")
    end

    -- The profession dot, purple always (rule 4: the dot does not ramp).
    if placed(input.prof) then
        standDot(client, state, out, input, mini, dotR, position, facing, "prof", "prof", input.prof)
    else
        hideDot(state, "profHandle")
    end

    -- The ring's own line: fixed to the frame, drawn again only
    -- when its shape or radius changes.
    local outline = N.MinimapRingOutline(mini, dotR, Ring.SEGMENTS)
    if #outline >= 2 then
        local h = stripHandle(client, state)
        if h then
            local key = dotR .. ":" .. #outline
            if seen.square == true then key = "sq:" .. key else key = "rd:" .. key end
            if state.lineKey ~= key then
                local points = {}
                for i, p in ipairs(outline) do points[i] = { p.x, p.y } end
                h.draw(points)
                state.lineKey = key
            end
            state.lineShown = true
            out.line = true
        end
    end

    -- The letters, where the client has the text surface (CLIENT
    -- NEED, above). Without it they wait, and nothing errors.
    if type(client) == "table" and type(client.minimapText) == "function" then
        local letters = N.MinimapRingLetters(facing, mini, letR)
        if letters then
            local colour = Ring.LetterColour()
            state.letterText = state.letterText or {}
            state.letterShown = state.letterShown or {}
            local said = {}
            for i, L in ipairs(letters) do
                local h = letterHandle(client, state, i, L.letter, colour)
                if h then
                    h.place(L.x, L.y)
                    if type(h.text) == "function" and not state.letterText[i] then
                        h.text(L.letter)
                        state.letterText[i] = true
                    end
                    state.letterShown[i] = true
                    said[i] = L
                end
            end
            if #said == 4 then out.letters = said end
        else
            hideLetters(state)
        end
    end
    return out
end

-- Declares the module on kernel k. On a client without the minimap
-- read or the pin handle it starts and does nothing.
function Ring.Declare(k, diag)
    local api = {}
    local ctx, look, last
    local state = {}
    function api.last() return last end
    function api.Refresh()
        if not look then return last end
        return look()
    end

    k:Setting({ key = Ring.SETTING, scope = "account", type = "bool", default = false,
        label = "Compass ring on the minimap", group = "travel.map",
        help = "Draws a ring inside the edge of the minimap with the compass letters N, E, S and W, a dot in its distance colour for the step the arrow points at, and a purple dot for your profession step. Off: no ring.",
        synonyms = { "minimap", "compass", "ring", "letters", "dots" } })

    -- Off only when the setting says false; a read that fails is not off.
    local function off(s)
        if type(s) ~= "table" or type(s.get) ~= "function" then return true end
        local ok, v = pcall(s.get, s, Ring.SETTING)
        return not (ok and v == true)
    end

    k:Module({
        name = Ring.NAME,
        needs = { "client", "settings" },
        provides = { Last = api.last },
        ticks = { { every = Ring.EVERY, when = "always", run = function() if look then look() end end } },
        start = function(c)
            ctx = c
            local client = ctx.client
            if type(client) ~= "table" or type(client.minimap) ~= "function"
                or type(client.minimapPin) ~= "function" then return end
            look = function()
                if off(ctx.settings) then
                    last = Ring.HideAll(state, Ring.OFF)
                    return last
                end
                local input = {}
                -- Where the quest arrow points now (its provides), as
                -- the minimap pin reads it.
                local arrow = k.use and k.use("arrow")
                if type(arrow) == "table" and type(arrow.Heading) == "function" then
                    local okH, h = pcall(arrow.Heading)
                    if okH then input.quest = h end
                end
                -- The profession step's place, unless its arrow is off.
                local okA, profOn = pcall(ctx.settings.get, ctx.settings, "nav.profArrow")
                if not (okA and profOn == false) then
                    local ps = k.use and k.use(N.PROF_STEP or "profStep")
                    if type(ps) == "table" and type(ps.Step) == "function" then
                        local okS, v = pcall(ps.Step)
                        if okS and type(v) == "table" then input.prof = v.place end
                    end
                end
                -- Your corpse while you run back (the pin's own read).
                local Pin = ns.MinimapPin
                if type(Pin) == "table" and type(Pin.CorpseOf) == "function" then
                    input.corpse = Pin.CorpseOf(client)
                end
                -- The arrow's palette and one-colour setting, as the pin reads them.
                local okP, p = pcall(ctx.settings.get, ctx.settings, "arrow.palette")
                if okP and type(p) == "string" then input.palette = p end
                local okB, b = pcall(ctx.settings.get, ctx.settings, "arrow.byDistance")
                if okB and b == false then input.byDistance = false end
                last = Ring.Update(client, state, input)
                return last
            end
            look()
        end,
        stop = function()
            look = nil
            last = Ring.HideAll(state, "stopped")
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.minimapRing = Ring.Declare(ns, ns.diag)
