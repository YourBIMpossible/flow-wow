local _, ns = ...

-- MinimapFrame: the minimap's frame is Z-Flow's own. The stock
-- gold border is hidden and a crafted frame — baked texture art
-- (ZFlow/Art/MinimapFrame.tga, MinimapFrameSquare.tga; generator
-- tools/make-minimap-frame-art.py) — stands in its place: a
-- bevelled two-grey ring with an artifact-gold pinstripe, the
-- compass letters set into its band, and a groove on its inner
-- edge where the dots ride: a dot for the step the arrow points
-- at in its distance colour, a purple dot for the profession
-- step, the corpse dot while you run back. Nothing is drawn
-- across the map itself, and other addons' rim buttons are never
-- touched. It only shows: nothing is clicked, targeted or moved
-- for the player, and nothing is saved by this module.
--
-- This one module is the whole feature. It replaces the compass
-- ring (UI/MinimapRing.lua, a line drawn inside the map — the
-- owner rejected it on sight, 2026-12-02) and the thin-line
-- bezel (UI/MinimapBezel.lua): their settings, nav.minimapRing
-- and nav.minimapBezel, are retired with them (no longer
-- declared; saved values are simply unused). The one setting:
-- nav.minimapFrame (account, ON by default — the owner's
-- direction, 2026-12-02: the minimap dressing he asked for does
-- not hide behind a setting he has to go and find).
--
-- The geometry is the art's (see the generator's header): the
-- frame texture fills a box centred on the minimap with a 14-unit
-- outset on every side; the groove's centre is 197/256 of that
-- box's half, the letter band's centre 219/256. The pure math is
-- Nav/MinimapRing.lua's, as it was for the ring: bearings from
-- places on the player's own map, points round and square. A step
-- on another map has no bearing and no dot. A step the player has
-- arrived at keeps its dot, in the "here" colour. Your own
-- waypoint gets no dot: the minimap pin already marks its place.
--
-- The letters are the game's own font in artifact gold, drawn by
-- the client (c.minimapText) — not part of the texture, so they
-- turn with a rotating minimap, as the dots do.
--
-- Client reads and handles:
--   client.minimap() -> { size, radius, rotates, square } or nil
--   client.position() / client.mapSize(map) / client.facing()
--   client.minimapPin(spec) -> handle: the dots (place, hide,
--     colour), the same handle the minimap pin uses
--   client.minimapText(spec) -> handle: the letters (place, text,
--     colour, hide); without it the letters wait and nothing errors
--   client.minimapFrame(spec) -> handle | nil: CLIENT NEED. No
--     call on the client today can put the frame art up or take
--     the stock frame art down (the bezel's strips are colour
--     fills, not the art file; the pin's texture is a fixed disc).
--     spec = { name, texture }: one art file ("Interface\\AddOns\\
--     <addon>\\Art\\MinimapFrame" or "...MinimapFrameSquare").
--     The handle's frame is a child of the Minimap, centred on
--     it, sized to the minimap's size + 28 (the 14-unit outset),
--     takes no mouse; its one texture fills the frame, on a layer
--     the minimap's own children draw above, as they do above the
--     bezel's frame. handle.show(on) -> true: on hides the stock
--     frame art — MinimapBorder, MinimapBorderTop and
--     MinimapNorthTag, each only when present — having first read
--     which of them were shown, and shows the texture; off hides
--     the texture and puts back exactly what was shown. Until the
--     lead wires it, the module runs guarded: the dots and the
--     letters stand on the stock frame's edge and the report says
--     art = false.
--
--   Frame.Update(client, state, input) -> report
--     state: a table kept between looks (the handles are made once).
--     input = { quest = place, prof = place, corpse = place,
--               palette, byDistance } (the arrow's Heading, the
--               profession step's place, your corpse while you run
--               back — the corpse dot stands on the quest dot's
--               handle, in its place, as the minimap pin's one pin
--               does).
--     report = { shown = true, art = bool,
--                quest = { x, y, distance, r, g, b }, questWhy,
--                corpse = { x, y, distance, r, g, b },
--                prof = { x, y, distance, r, g, b }, profWhy,
--                letters = { { letter, x, y }, ... } }
--            or { shown = false, reason }: "minimap unknown", or
--               Frame.OFF / "stopped" from the module's own hides.
--   Frame.HideAll(state[, reason]) -> { shown = false, reason }
--   Frame.Declare(k, diag) -> api    api.last(), api.Refresh()
--   ns.use(Frame.NAME) -> { Last = api.last }
--
-- Not tested in game.

local Frame = {}
ns.MinimapFrame = Frame

Frame.NAME = "minimapFrame"
Frame.SETTING = "nav.minimapFrame"
Frame.OFF = "turned off"
Frame.EVERY = 0.1       -- seconds between looks, as the pin's. A first guess.
Frame.DOT = 10          -- how wide a dot is. A first guess.
Frame.OUTSET = 14       -- the frame box stands this far out from the
                        -- minimap on every side (the art's margin).
Frame.TRACK = 197 / 256 -- the groove's centre, of the frame box's
                        -- half (the art's own number).
Frame.LETTERS = 219 / 256
                        -- the letter band's centre, the same way.
Frame.LETTER_SIZE = 14  -- the letters' size in their spec. A first guess.
Frame.GOLD = { 230 / 255, 204 / 255, 128 / 255 }
                        -- artifact gold #e6cc80, the letters' colour.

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

-- The art file for a shape: the round frame, or the square one.
function Frame.ArtPath(square)
    local base = "Interface\\AddOns\\" .. tostring(ns.id.addon) .. "\\Art\\MinimapFrame"
    if square == true then return base .. "Square" end
    return base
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
    local spec = { name = tostring(ns.id.addon) .. suffix, size = Frame.DOT }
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

-- The frame art: one handle per shape, made once each; the one for
-- the minimap's current shape stands, the other is taken down.
-- A client without the call is not asked again for that shape.
local function artHandle(client, state, square)
    local key = "artRound"
    if square then key = "artSquare" end
    if state[key] or state[key .. "Tried"] then return state[key] end
    state[key .. "Tried"] = true
    if type(client) ~= "table" or type(client.minimapFrame) ~= "function" then return nil end
    local suffix = "MinimapFrame"
    if square then suffix = "MinimapFrameSquare" end
    local spec = { name = tostring(ns.id.addon) .. suffix, texture = Frame.ArtPath(square) }
    local ok, h = pcall(client.minimapFrame, spec)
    if ok and type(h) == "table" and type(h.show) == "function" then
        state[key] = h
    end
    return state[key]
end

local function showArt(client, state, square)
    -- The other shape's handle is taken down only if it was ever made;
    -- handles are made lazily, for the shape that stands.
    local other = "artRound"
    if not square then other = "artSquare" end
    local otherH = state[other]
    if otherH and state[other .. "Shown"] == true then
        local ok = pcall(otherH.show, false)
        if ok then state[other .. "Shown"] = false end
    end
    local h = artHandle(client, state, square)
    if not h then return false end
    local key = "artRound"
    if square then key = "artSquare" end
    if state[key .. "Shown"] ~= true then
        local ok = pcall(h.show, true)
        if ok then state[key .. "Shown"] = true end
    end
    return state[key .. "Shown"] == true
end

local function hideArt(state)
    local shapes = { "artRound", "artSquare" }
    for _, key in ipairs(shapes) do
        local h = state[key]
        if h and state[key .. "Shown"] == true then
            local ok = pcall(h.show, false)
            if ok then state[key .. "Shown"] = false end
        end
    end
end

local function letterHandle(client, state, i, letter)
    state.letters = state.letters or {}
    state.letterTried = state.letterTried or {}
    if state.letters[i] or state.letterTried[i] then return state.letters[i] end
    state.letterTried[i] = true
    local spec = { name = tostring(ns.id.addon) .. "MinimapFrame" .. letter, size = Frame.LETTER_SIZE,
        r = Frame.GOLD[1], g = Frame.GOLD[2], b = Frame.GOLD[3] }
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

function Frame.HideAll(state, reason)
    if type(state) ~= "table" then state = {} end
    hideDot(state, "questHandle")
    hideDot(state, "profHandle")
    hideLetters(state)
    hideArt(state)
    return { shown = false, reason = reason }
end

-- One dot's standing: the report's entry for it, or nil and the why.
-- which: the report's field — "quest", "corpse" or "prof". slot: the
-- handle it stands on — the corpse shares the quest dot's handle, as
-- the minimap pin's corpse stands on its one pin.
local function standDot(client, state, out, input, mini, dotR, position, facing, which, slot, place)
    local key = slot .. "Handle"
    local suffix = "MinimapFrameQuest"
    if slot == "prof" then suffix = "MinimapFrameProf" end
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

function Frame.Update(client, state, input)
    if type(state) ~= "table" then state = {} end
    if type(input) ~= "table" then input = {} end
    local seen = ask(client, "minimap")
    if type(seen) ~= "table" or type(seen.size) ~= "number" or seen.size <= 0 then
        return Frame.HideAll(state, "minimap unknown")
    end
    local half = seen.size / 2 + Frame.OUTSET
    local dotR = half * Frame.TRACK
    local letR = half * Frame.LETTERS
    if dotR <= 0 or letR <= 0 then
        return Frame.HideAll(state, "minimap unknown")
    end
    local mini = { rotates = seen.rotates, square = seen.square }
    local position = ask(client, "position")
    local facing = ask(client, "facing")
    local out = { shown = true, art = false }

    -- The frame art itself, for the minimap's shape as it stands.
    local square = false
    if seen.square == true then square = true end
    out.art = showArt(client, state, square)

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

    -- The letters, in the frame's band, where the client has the
    -- text surface. Without it they wait, and nothing errors.
    if type(client) == "table" and type(client.minimapText) == "function" then
        local letters = N.MinimapRingLetters(facing, mini, letR)
        if letters then
            state.letterText = state.letterText or {}
            state.letterShown = state.letterShown or {}
            local said = {}
            for i, L in ipairs(letters) do
                local h = letterHandle(client, state, i, L.letter)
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
function Frame.Declare(k, diag)
    local api = {}
    local ctx, look, last
    local state = {}
    function api.last() return last end
    function api.Refresh()
        if not look then return last end
        return look()
    end

    k:Setting({ key = Frame.SETTING, scope = "account", type = "bool", default = true,
        label = "Minimap frame", group = "travel.map",
        help = "Z-Flow's own frame on the minimap instead of the stock gold border: the compass letters in the frame, a dot in its distance colour for the step the arrow points at, and a purple dot for your profession step. Off: the stock frame.",
        synonyms = { "minimap", "compass", "frame", "border", "letters", "dots" } })

    -- Off only when the setting says false; a read that fails is not off.
    local function off(s)
        if type(s) ~= "table" or type(s.get) ~= "function" then return true end
        local ok, v = pcall(s.get, s, Frame.SETTING)
        return ok and v == false
    end

    k:Module({
        name = Frame.NAME,
        needs = { "client", "settings" },
        provides = { Last = api.last },
        ticks = { { every = Frame.EVERY, when = "always", run = function() if look then look() end end } },
        start = function(c)
            ctx = c
            local client = ctx.client
            if type(client) ~= "table" or type(client.minimap) ~= "function"
                or type(client.minimapPin) ~= "function" then return end
            look = function()
                if off(ctx.settings) then
                    last = Frame.HideAll(state, Frame.OFF)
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
                last = Frame.Update(client, state, input)
                return last
            end
            look()
        end,
        stop = function()
            look = nil
            last = Frame.HideAll(state, "stopped")
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.minimapFrame = Frame.Declare(ns, ns.diag)
