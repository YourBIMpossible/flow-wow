local _, ns = ...

-- F-21: the login intro's name block, drawn as a Kit file
-- (UI/Kit/IntroName.lua; the look in MUSE-TO-CLAUDE-F21-INTRO-LOOK.md,
-- agreed by the lead in CLAUDE-TO-MUSE-F21-NAME-KIT-YES.md). The lead
-- wires UI/Arrow.lua to it: one maker on the arrow's holder, a handle
-- with show(name, title, status, alpha) called every frame, status(text)
-- for the status line alone, and hide(). The holder is the client's
-- surface (a CLIENT NEED in Core/Client.lua): scale() and width() reads,
-- fontString(layer, font, height) and softTexture(layer) factories. The
-- fake holder below records every call, so the caching rule is testable:
-- a show() with the same texts touches no font strings.
-- Red before the code: there is no IntroName file.
local IN = ns.IntroName
local tests = {}

-- A recording holder. A text element measures 10px per letter, whatever
-- its font: enough to make the widest line move between the lines.
local function fakeHolder(scale, width)
    local h = { made = {}, scaleV = scale or 1, widthV = width or 56 }
    function h.scale() return h.scaleV end
    function h.width() return h.widthV end
    function h.fontString(layer, font, height)
        local el = { kind = "text", layer = layer, font = font, height = height,
            text = nil, texts = 0, points = 0, shown = false }
        function el.setText(s) el.texts = el.texts + 1; el.text = s end
        function el.setColour(r, g, b) el.colour = { r, g, b } end
        function el.setAlpha(a) el.alpha = a end
        function el.setPoint(dx, dy) el.points = el.points + 1; el.point = { dx, dy } end
        function el.setFont(f, ht) el.font, el.height = f, ht end
        function el.show(on)
            if on then el.shown = true else el.shown = false end
        end
        function el.width() return #(el.text or "") * 10 end
        h.made[#h.made + 1] = el
        return el
    end
    function h.softTexture(layer)
        local el = { kind = "soft", layer = layer, sizes = 0, points = 0, shown = false }
        function el.setColour(r, g, b) el.colour = { r, g, b } end
        function el.setAlpha(a) el.alpha = a end
        function el.setSize(w, ht) el.sizes = el.sizes + 1; el.size = { w, ht } end
        function el.setPoint(dx, dy) el.points = el.points + 1; el.point = { dx, dy } end
        function el.show(on)
            if on then el.shown = true else el.shown = false end
        end
        h.made[#h.made + 1] = el
        return el
    end
    return h
end

local function textCalls(h)
    local n = 0
    for i = 1, #h.made do n = n + (h.made[i].texts or 0) end
    return n
end

tests["intro name: the handle answers show, status and hide; a holder missing its surface is refused"] = function(t)
    t.ok(IN ~= nil, "the file stands")
    if not IN then return end
    local handle = IN.Make(fakeHolder())
    t.eq(type(handle), "table", "a handle comes back")
    if type(handle) ~= "table" then return end
    t.eq(type(handle.show), "function", "show")
    t.eq(type(handle.status), "function", "status")
    t.eq(type(handle.hide), "function", "hide")
    t.eq(IN.Make(nil), nil, "no holder: no handle")
    t.eq(IN.Make({}), nil, "a holder with no surface: no handle")
end

tests["intro name: the layout is the agreed look, back to front"] = function(t)
    if not IN then return t.ok(false, "not loaded") end
    local lay = IN.Layout("FLOW", "Z-Flow 1.0", "3 spells known", 1, 56,
        { name = 40, title = 90, status = 120 })
    t.eq(lay.nameH, 28, "the name's height is half the arrow's width")
    t.eq(lay.gap, 7, "the block clears the arrow's top by a quarter of the name's height")
    t.eq(lay.height, 63, "name + title + status at line spacing: about two name-heights")
    -- The backing: the widest line + 24 wide, the block + 12 tall, black.
    t.eq(lay.backing.w, 144, "the widest line (the status) + 24")
    t.eq(lay.backing.h, 75, "the block's height + 12")
    t.eq({ lay.backing.r, lay.backing.g, lay.backing.b }, { 0, 0, 0 }, "black")
    t.eq(lay.backing.alpha, 0.35, "at 0.35: felt, not seen")
    t.eq(lay.backing.soft, true, "the feathered disc family, no hard edge")
    -- Three copies of the name, deepest first: 1px down and right per
    -- copy at scale 1, the deepest in the ground colour, the middle in
    -- gold at half, the face in the brand gold.
    t.eq(#lay.copies, 3, "two depth copies and the face")
    t.eq({ lay.copies[1].dx, lay.copies[1].dy }, { 2, lay.copies[3].dy - 2 }, "the deepest: two steps down and right")
    t.eq({ lay.copies[2].dx, lay.copies[2].dy }, { 1, lay.copies[3].dy - 1 }, "the middle: one step")
    t.eq({ lay.copies[3].dx, lay.copies[3].dy }, { 0, lay.nameY }, "the face stands on the name's place")
    local theme = ns.KitTheme
    t.eq({ lay.copies[1].r, lay.copies[1].g, lay.copies[1].b },
        { theme.color.fill[1], theme.color.fill[2], theme.color.fill[3] }, "the deepest in the ground colour")
    t.eq({ lay.copies[3].r, lay.copies[3].g, lay.copies[3].b },
        { theme.color.gold[1], theme.color.gold[2], theme.color.gold[3] }, "the face in the brand gold")
    t.eq(lay.copies[2].r, theme.color.gold[1] / 2, "the middle in gold dimmed to half")
    t.eq(lay.copies[2].g, theme.color.gold[2] / 2, "the middle in gold dimmed to half")
    -- The block stacks name, title, status, the status lowest, nearest
    -- the arrow; every line centred.
    t.ok(lay.nameY > lay.titleY and lay.titleY > lay.statusY, "name over title over status")
    t.eq(lay.title.dx, 0, "the title centred")
    t.eq(lay.status.dx, 0, "the status centred")
    t.eq(lay.statusY - lay.lineH / 2, 56 / 2 + lay.gap, "the block's bottom edge is the gap above the arrow's top")
end

tests["intro name: every size follows the arrow's scale"] = function(t)
    if not IN then return t.ok(false, "not loaded") end
    local lay = IN.Layout("FLOW", "T", "S", 2, 112, { name = 80, title = 20, status = 30 })
    t.eq(lay.nameH, 56, "half the doubled arrow")
    t.eq(lay.copies[1].dx, 4, "the steps double with the scale")
    t.eq(lay.backing.w, 80 + 48, "the widest line + 24 at scale")
    t.eq(lay.backing.h, lay.height + 24, "the block + 12 at scale")
end

tests["intro name: show makes the six elements once, backing first, and sets each text once"] = function(t)
    if not IN then return t.ok(false, "not loaded") end
    local h = fakeHolder()
    local handle = IN.Make(h)
    handle.show("FLOW", "Z-Flow 1.0", "3 spells known", 0.5)
    t.eq(#h.made, 6, "the backing, three name copies, the title, the status")
    t.eq(h.made[1].kind, "soft", "the backing is made first: it stands behind everything")
    for i = 2, 6 do t.eq(h.made[i].kind, "text", "element " .. i .. " is a font string") end
    t.eq(h.made[2].text, "FLOW", "the deepest copy carries the name")
    t.eq(h.made[3].text, "FLOW", "the middle copy carries the name")
    t.eq(h.made[4].text, "FLOW", "the face carries the name")
    t.eq(h.made[5].text, "Z-Flow 1.0", "then the title")
    t.eq(h.made[6].text, "3 spells known", "then the status")
    t.eq(textCalls(h), 5, "each text set exactly once")
    for i = 1, 6 do t.eq(h.made[i].shown, true, "element " .. i .. " shown") end
    t.eq(h.made[4].alpha, 0.5, "the face takes the show's alpha")
    t.eq(h.made[2].alpha, 0.5, "the depth copies take the same alpha as the face")
    t.eq(h.made[1].alpha, 0.35 * 0.5, "the backing fades with the block: its 0.35 times the alpha")
    t.eq(h.made[4].height, 28, "the name's font height is half the arrow's width")
end

tests["intro name: the same show again touches no font strings; only the alpha moves"] = function(t)
    if not IN then return t.ok(false, "not loaded") end
    local h = fakeHolder()
    local handle = IN.Make(h)
    handle.show("FLOW", "Z-Flow 1.0", "3 spells known", 0.5)
    local points = {}
    for i = 1, 6 do points[i] = h.made[i].points end
    handle.show("FLOW", "Z-Flow 1.0", "3 spells known", 0.9)
    t.eq(#h.made, 6, "nothing is made twice")
    t.eq(textCalls(h), 5, "no text is set again")
    for i = 1, 6 do t.eq(h.made[i].points, points[i], "element " .. i .. " is not placed again") end
    t.eq(h.made[4].alpha, 0.9, "the face's alpha follows the new show")
    t.eq(h.made[1].alpha, 0.35 * 0.9, "the backing's alpha follows too")
    handle.show("FLOW", "Z-Flow 1.0", "3 spells known", 1.4)
    t.eq(h.made[4].alpha, 1, "an alpha above 1 is held at 1")
    handle.show("FLOW", "Z-Flow 1.0", "3 spells known", -0.5)
    t.eq(h.made[4].alpha, 0, "an alpha below 0 is held at 0")
end

tests["intro name: a changed name re-sets only the name copies"] = function(t)
    if not IN then return t.ok(false, "not loaded") end
    local h = fakeHolder()
    local handle = IN.Make(h)
    handle.show("FLOW", "Z-Flow 1.0", "3 spells known", 1)
    handle.show("FLOW!", "Z-Flow 1.0", "3 spells known", 1)
    t.eq(h.made[2].texts, 2, "the deepest copy re-set")
    t.eq(h.made[3].texts, 2, "the middle copy re-set")
    t.eq(h.made[4].texts, 2, "the face re-set")
    t.eq(h.made[5].texts, 1, "the title untouched")
    t.eq(h.made[6].texts, 1, "the status untouched")
end

tests["intro name: status(text) moves the status line alone, and the backing follows the widest line"] = function(t)
    if not IN then return t.ok(false, "not loaded") end
    local h = fakeHolder()
    local handle = IN.Make(h)
    handle.show("FLOW", "Z-Flow 1.0", "ok", 1)
    local sizes = h.made[1].sizes
    handle.status("ok")
    t.eq(h.made[6].texts, 1, "the same status again: not re-set")
    handle.status("a much longer status line")
    t.eq(h.made[6].texts, 2, "the status re-set")
    t.eq(h.made[6].text, "a much longer status line")
    t.eq(h.made[2].texts, 1, "the name copies untouched")
    t.eq(h.made[5].texts, 1, "the title untouched")
    t.ok(h.made[1].sizes > sizes, "the backing is re-sized for the new widest line")
    t.eq(h.made[1].size[1], 25 * 10 + 24, "the backing spans the status + 24")
    -- A show with that same status does not set it again.
    handle.show("FLOW", "Z-Flow 1.0", "a much longer status line", 0.5)
    t.eq(h.made[6].texts, 2, "show agrees with what status() left")
end

tests["intro name: status before the first show is kept for it"] = function(t)
    if not IN then return t.ok(false, "not loaded") end
    local h = fakeHolder()
    local handle = IN.Make(h)
    handle.status("early")
    t.eq(#h.made, 0, "nothing is made before the first show")
    handle.show("FLOW", "Z-Flow 1.0", "early", 1)
    t.eq(h.made[6].text, "early", "the first show draws it")
    t.eq(h.made[6].texts, 1, "set once, by the show")
end

tests["intro name: hide hides every element, and a later show reopens without re-setting texts"] = function(t)
    if not IN then return t.ok(false, "not loaded") end
    local h = fakeHolder()
    local handle = IN.Make(h)
    handle.show("FLOW", "Z-Flow 1.0", "ok", 1)
    handle.hide()
    for i = 1, 6 do t.eq(h.made[i].shown, false, "element " .. i .. " hidden") end
    handle.show("FLOW", "Z-Flow 1.0", "ok", 0.5)
    for i = 1, 6 do t.eq(h.made[i].shown, true, "element " .. i .. " shown again") end
    t.eq(textCalls(h), 5, "no text was set again across the hide")
    t.eq(#h.made, 6, "nothing was made again")
end

tests["intro name: a scale change re-places the block without re-setting texts"] = function(t)
    if not IN then return t.ok(false, "not loaded") end
    local h = fakeHolder(1, 56)
    local handle = IN.Make(h)
    handle.show("FLOW", "Z-Flow 1.0", "ok", 1)
    local facePoint = h.made[4].point
    h.scaleV, h.widthV = 2, 112
    handle.show("FLOW", "Z-Flow 1.0", "ok", 1)
    t.eq(textCalls(h), 5, "no text re-set for a scale change")
    t.ok(h.made[4].points > 1, "the face is placed again")
    t.eq(h.made[4].point[2], facePoint[2] * 2, "the block rises with the doubled arrow")
    t.eq(h.made[4].height, 56, "the name's font height doubles")
end

return tests
