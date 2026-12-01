local _, ns = ...

-- F-21: the login intro's name block, drawn on the arrow (the look:
-- MUSE-TO-CLAUDE-F21-INTRO-LOOK.md, agreed by the lead in
-- CLAUDE-TO-MUSE-F21-NAME-KIT-YES.md). Zen's timing (N.IntroAt) says
-- how far through the intro we are; UI/Arrow.lua (the lead's) drives
-- this block with the alpha that timing gives. This file is only the
-- drawing: what the block is, where it stands, and how cheaply it can
-- be re-told every frame.
--
-- The block, back to front: a soft backing, the name in three copies
-- (two depth copies under the face), the title line, the status line.
-- It sits above the arrow, its bottom edge clear of the arrow's top
-- by a quarter of the name's height; the arrow itself stands in front
-- of the backing and below the block, and is not this file's.
--
--   IN.Layout(name, title, status, scale, arrowWidth, widths) -> spec
--     The whole block as data: every element's place, size, colour and
--     font, in drawing order. widths is the three lines' measured
--     widths in px ({ name =, title =, status = }), the client's to
--     measure; the backing spans the widest. Pure: no holder, no
--     client. Nil for a scale or arrow width that is not a number
--     above 0.
--   IN.Make(holder) -> handle | nil
--     One maker taking the arrow's holder (below) and returning the
--     handle the lead drives:
--       handle.show(name, title, status, alpha)   alpha 0..1 (Zen's
--         nameAlpha), called every frame while the intro plays. A
--         show with the same texts touches no font strings: the last
--         texts are cached and only what changed is re-set; the
--         alpha is re-told every show, which is cheap and expected.
--       handle.status(text)   the status line alone; it is re-read
--         up to twice a second while the rest stands.
--       handle.hide()         every element hidden; a later show
--         reopens the block without re-setting a text.
--     The six elements are made once, at the first show, in drawing
--     order, and never made again.
--
-- The holder (CLIENT NEED, Core/Client.lua): the arrow's holder frame
-- as a small surface, the only client this file talks to. No globals.
--   holder.scale() -> the arrow's scale (a number above 0)
--   holder.width() -> the arrow's width in px on screen
--   holder.fontString(layer, font, height) -> element | nil
--     A font string on the holder, on draw layer `layer`, in the font
--     object `font` at `height` px. The element answers:
--       setText(s)            setColour(r, g, b)     setAlpha(a)
--       setPoint(dx, dy)      its centre, px from the holder's centre
--       setFont(font, height) told again when the scale changes
--       show(on)              width() -> its text's measured width
--   holder.softTexture(layer) -> element | nil
--     The feathered disc (the minimap clouds' texture,
--     Interface\CharacterFrame\TempPortraitAlphaMask) on `layer`,
--     drawn at the size it is told, so a wide size makes the soft
--     ellipse the look asks for. The element answers:
--       setColour(r, g, b)    setAlpha(a)          setSize(w, h)
--       setPoint(dx, dy)      show(on)
--   Layers: the backing is asked on "BACKGROUND", the texts on
--   "OVERLAY", made deepest first, so the drawing order is the
--   making order. Places are holder-centre offsets in px, y up,
--   already multiplied by the scale holder.scale() answered: the
--   holder must not scale the block's elements a second time.
--
-- Sizes (all from the arrow's scale, so they hold at every scale
-- setting): the name's height is half the arrow's width; the title
-- and status lines are half the name's height, at a spacing of an
-- eighth of it; the depth step is 1px down and right per copy times
-- the scale; the backing is the widest line + 24px wide and the
-- block + 12px tall (both at scale), black at 0.35, fading with the
-- block. Colours from the theme (UI/Kit/Theme.lua): the deepest
-- copy in the window's ground colour (color.fill), the middle in
-- the brand gold (color.gold) dimmed to half, the face in the gold
-- itself; the depth copies take the same alpha as the face, which
-- peaks at 1.0 in the still phase. The title in color.text, the
-- status in color.textDim. Fonts: the name in font.big (the kit's
-- largest title face), the title in font.title, the status in
-- font.label, each at the height the layout gives.
--
-- LOOK ONLY. Nothing here is saved, clicked or read from the game.
-- Not tested in game.

local IN = ns.IntroName or {}
ns.IntroName = IN

IN.BACKING_ALPHA = 0.35   -- the backing's own strength, before the fade
IN.PAD_W = 24             -- px past the widest line, at scale 1
IN.PAD_H = 12             -- px past the block's height, at scale 1
IN.STEP = 1               -- the depth step, px at scale 1
IN.BACKING_LAYER = "BACKGROUND"
IN.TEXT_LAYER = "OVERLAY"

local function isNum(v) return type(v) == "number" and v == v and v > -math.huge and v < math.huge end
local function isPos(v) return isNum(v) and v > 0 end

local function words(v)
    if v == nil then return "" end
    if type(v) == "string" then return v end
    return tostring(v)
end

local function clamp01(a)
    if not isNum(a) then return 1 end
    if a < 0 then return 0 end
    if a > 1 then return 1 end
    return a
end

local function themeColour(name)
    local theme = ns.KitTheme
    if type(theme) ~= "table" or type(theme.color) ~= "table" then return nil end
    local c = theme.color[name]
    if type(c) ~= "table" then return nil end
    return c
end

local function themeFont(name)
    local theme = ns.KitTheme
    if type(theme) ~= "table" or type(theme.font) ~= "table" then return nil end
    local f = theme.font[name]
    if type(f) ~= "string" then return nil end
    return f
end

-- The whole block as data. See the header for the sizes; `widths`
-- entries that are not numbers count as 0 (the line still stands;
-- the backing just cannot span it).
function IN.Layout(name, title, status, scale, arrowWidth, widths)
    if not isPos(scale) or not isPos(arrowWidth) then return nil end
    name, title, status = words(name), words(title), words(status)
    if type(widths) ~= "table" then widths = {} end
    local function widthOf(field)
        local w = widths[field]
        if isNum(w) and w > 0 then return w end
        return 0
    end
    local widest = widthOf("name")
    if widthOf("title") > widest then widest = widthOf("title") end
    if widthOf("status") > widest then widest = widthOf("status") end

    local nameH = arrowWidth / 2
    local lineH = nameH / 2
    local spacing = nameH / 8
    local step = IN.STEP * scale
    local gap = nameH / 4
    local blockH = nameH + lineH * 2 + spacing * 2
    local bottom = arrowWidth / 2 + gap
    local statusY = bottom + lineH / 2
    local titleY = bottom + lineH + spacing + lineH / 2
    local nameY = bottom + blockH - nameH / 2

    local ground = themeColour("fill")
    local gold = themeColour("gold")
    local text = themeColour("text")
    local dim = themeColour("textDim")
    local function rgb(c)
        if type(c) ~= "table" then return 1, 1, 1 end
        return c[1] or 1, c[2] or 1, c[3] or 1
    end
    local gr, gg, gb = rgb(ground)
    local ur, ug, ub = rgb(gold)
    local tr, tg, tb = rgb(text)
    local dr, dg, db = rgb(dim)
    local nameFont = themeFont("big")

    local copies = {
        { text = name, dx = step * 2, dy = nameY - step * 2, r = gr, g = gg, b = gb, font = nameFont, height = nameH },
        { text = name, dx = step, dy = nameY - step, r = ur / 2, g = ug / 2, b = ub / 2, font = nameFont, height = nameH },
        { text = name, dx = 0, dy = nameY, r = ur, g = ug, b = ub, font = nameFont, height = nameH },
    }
    return {
        nameH = nameH, lineH = lineH, gap = gap, height = blockH, widest = widest,
        nameY = nameY, titleY = titleY, statusY = statusY,
        backing = { dx = 0, dy = bottom + blockH / 2, w = widest + IN.PAD_W * scale,
            h = blockH + IN.PAD_H * scale, r = 0, g = 0, b = 0, alpha = IN.BACKING_ALPHA, soft = true },
        copies = copies,
        title = { text = title, dx = 0, dy = titleY, r = tr, g = tg, b = tb, font = themeFont("title"), height = lineH },
        status = { text = status, dx = 0, dy = statusY, r = dr, g = dg, b = db, font = themeFont("label"), height = lineH },
    }
end

-- One maker on the arrow's holder. See the header for the holder's
-- surface and the handle's three calls.
function IN.Make(holder)
    if type(holder) ~= "table" then return nil end
    if type(holder.scale) ~= "function" or type(holder.width) ~= "function"
        or type(holder.fontString) ~= "function" or type(holder.softTexture) ~= "function" then
        return nil
    end
    local handle = {}
    -- The elements, made at the first show: backing, the three name
    -- copies (deepest first), title, status. Any one may be nil when
    -- the client cannot make it; the rest still stand.
    local backing, copies, titleEl, statusEl = nil, nil, nil, nil
    local made = false
    local shown = false
    local lastName, lastTitle, lastStatus = nil, nil, nil
    local lastScale, lastArrow, lastWidest = nil, nil, nil
    local lastBackW, lastBackH = nil, nil

    local function makeText(lay)
        local el = holder.fontString(IN.TEXT_LAYER, lay.font, lay.height)
        if type(el) ~= "table" then return nil end
        if type(el.setColour) == "function" then el.setColour(lay.r, lay.g, lay.b) end
        if type(el.setText) == "function" then el.setText(lay.text) end
        return el
    end

    local function widthOf(el)
        if type(el) ~= "table" or type(el.width) ~= "function" then return 0 end
        local w = el.width()
        if isNum(w) and w > 0 then return w end
        return 0
    end

    local function widths()
        local w = { name = 0, title = 0, status = 0 }
        if copies then
            for i = 1, 3 do
                local cw = widthOf(copies[i])
                if cw > w.name then w.name = cw end
            end
        end
        w.title = widthOf(titleEl)
        w.status = widthOf(statusEl)
        return w
    end

    -- Place every element from a fresh layout, and remember the
    -- layout's signature (scale, arrow width, widest line) so a
    -- later show can tell whether anything it depends on moved.
    local function place(scale, arrow)
        local lay = IN.Layout(lastName, lastTitle, lastStatus, scale, arrow, widths())
        if not lay then return end
        lastScale, lastArrow, lastWidest = scale, arrow, lay.widest
        if backing then
            if lay.backing.w ~= lastBackW or lay.backing.h ~= lastBackH then
                if type(backing.setSize) == "function" then backing.setSize(lay.backing.w, lay.backing.h) end
                lastBackW, lastBackH = lay.backing.w, lay.backing.h
            end
            if type(backing.setPoint) == "function" then backing.setPoint(lay.backing.dx, lay.backing.dy) end
        end
        if copies then
            for i = 1, 3 do
                local el, cl = copies[i], lay.copies[i]
                if el then
                    if type(el.setFont) == "function" then el.setFont(cl.font, cl.height) end
                    if type(el.setPoint) == "function" then el.setPoint(cl.dx, cl.dy) end
                end
            end
        end
        if titleEl then
            if type(titleEl.setFont) == "function" then titleEl.setFont(lay.title.font, lay.title.height) end
            if type(titleEl.setPoint) == "function" then titleEl.setPoint(lay.title.dx, lay.title.dy) end
        end
        if statusEl then
            if type(statusEl.setFont) == "function" then statusEl.setFont(lay.status.font, lay.status.height) end
            if type(statusEl.setPoint) == "function" then statusEl.setPoint(lay.status.dx, lay.status.dy) end
        end
    end

    local function each(fn)
        if backing then fn(backing) end
        if copies then
            for i = 1, 3 do if copies[i] then fn(copies[i]) end end
        end
        if titleEl then fn(titleEl) end
        if statusEl then fn(statusEl) end
    end

    local function alphas(a)
        each(function(el)
            if type(el.setAlpha) == "function" then
                if el == backing then el.setAlpha(IN.BACKING_ALPHA * a) else el.setAlpha(a) end
            end
        end)
    end

    local function readScale()
        local scale = holder.scale()
        if not isPos(scale) then scale = 1 end
        local arrow = holder.width()
        if not isPos(arrow) then
            if lastArrow then arrow = lastArrow else arrow = 56 end
        end
        return scale, arrow
    end

    function handle.show(name, title, status, alpha)
        name, title, status = words(name), words(title), words(status)
        local a = clamp01(alpha)
        local scale, arrow = readScale()
        if not made then
            made = true
            lastName, lastTitle, lastStatus = name, title, status
            local lay = IN.Layout(name, title, status, scale, arrow, {})
            if lay then
                backing = holder.softTexture(IN.BACKING_LAYER)
                if type(backing) ~= "table" then backing = nil end
                if backing and type(backing.setColour) == "function" then
                    backing.setColour(lay.backing.r, lay.backing.g, lay.backing.b)
                end
                copies = { makeText(lay.copies[1]), makeText(lay.copies[2]), makeText(lay.copies[3]) }
                titleEl = makeText(lay.title)
                statusEl = makeText(lay.status)
            end
            place(scale, arrow)
        else
            local dirty = false
            if name ~= lastName then
                lastName = name
                if copies then
                    for i = 1, 3 do
                        if copies[i] and type(copies[i].setText) == "function" then copies[i].setText(name) end
                    end
                end
                dirty = true
            end
            if title ~= lastTitle then
                lastTitle = title
                if titleEl and type(titleEl.setText) == "function" then titleEl.setText(title) end
                dirty = true
            end
            if status ~= lastStatus then
                lastStatus = status
                if statusEl and type(statusEl.setText) == "function" then statusEl.setText(status) end
                dirty = true
            end
            if dirty or scale ~= lastScale or arrow ~= lastArrow then place(scale, arrow) end
        end
        alphas(a)
        if not shown then
            shown = true
            each(function(el) if type(el.show) == "function" then el.show(true) end end)
        end
    end

    function handle.status(text)
        text = words(text)
        if not made then
            -- Nothing stands yet: the first show draws the line from
            -- its own arguments; this only keeps the cache honest.
            lastStatus = text
            return
        end
        if text == lastStatus then return end
        lastStatus = text
        if statusEl and type(statusEl.setText) == "function" then statusEl.setText(text) end
        -- Only the backing can feel a status change: it spans the
        -- widest line. Nothing else is touched.
        local w = widths()
        local widest = w.name
        if w.title > widest then widest = w.title end
        if w.status > widest then widest = w.status end
        if widest ~= lastWidest then
            lastWidest = widest
            local scale = lastScale
            if not isPos(scale) then scale = 1 end
            local backW = widest + IN.PAD_W * scale
            if backing and backW ~= lastBackW then
                if type(backing.setSize) == "function" then backing.setSize(backW, lastBackH) end
                lastBackW = backW
            end
        end
    end

    function handle.hide()
        if not shown then return end
        shown = false
        each(function(el) if type(el.show) == "function" then el.show(false) end end)
    end

    return handle
end
