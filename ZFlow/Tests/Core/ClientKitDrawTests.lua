-- Lead section 408: the kit parts the drawer had no drawing for (card,
-- grid, bar, fadedLine), the minimap pin's hollow ring, the cooldown
-- face's label and the info bar's tiles. The real client over a
-- hand-built environment; every frame, texture and text is a recording
-- stub. No game client is involved.
-- Red before the code: the four kinds drew nothing (no text of theirs is
-- shown), h.hollow left the disc, the face had no label and the bar had
-- no h.tiles.
local _, ns = ...

local K = ns.Kit

-- opts.stringHeight: what GetStringHeight answers (default 12).
local function gameEnv(opts)
    opts = opts or {}
    local env = { made = {}, UIParent = {}, UISpecialFrames = {}, GameFontNormalSmall = {} }
    local function region(kind, parent, template, name)
        local r = { kind = kind, parent = parent, template = template, name = name, scripts = {}, shown = true }
        function r:SetScript(script, fn) self.scripts[script] = fn end
        function r:GetScript(script) return self.scripts[script] end
        function r:HookScript(script, fn) self.scripts[script] = fn end
        function r:Show() self.shown = true end
        function r:Hide() self.shown = false end
        function r:IsShown() return self.shown end
        function r:SetText(s) self.text = s end
        function r:GetText() return self.text end
        function r:SetTextColor(...) self.textColor = { ... } end
        function r:SetVertexColor(...) self.vertex = { ... } end
        function r:SetTexture(v)
            self.texture = v
            return true
        end
        function r:SetColorTexture(...) self.color = { ... } end
        function r:SetSize(w, h) self.width, self.height = w, h end
        function r:SetWidth(w) self.width = w end
        function r:SetHeight(h) self.height = h end
        function r:GetWidth() return self.width end
        function r:GetHeight() return self.height end
        function r:GetStringHeight() return opts.stringHeight or 12 end
        function r:SetPoint(...) self.points = self.points or {}; self.points[#self.points + 1] = { ... } end
        function r:ClearAllPoints() self.points = nil end
        function r:GetPoint() return "TOPLEFT", env.UIParent, "TOPLEFT", 30, -40 end
        function r:EnableMouse(on) self.mouse = on end
        function r:CreateTexture(_, layer)
            local tx = region("Texture", self)
            tx.layer = layer
            return tx
        end
        function r:SetFrameLevel(n) self.level = n end
        function r:GetFrameLevel() return self.level or 5 end
        function r:CreateFontString(_, _, font)
            local fs = region("FontString", self)
            fs.font = font
            return fs
        end
        env.made[#env.made + 1] = r
        return r
    end
    function env.CreateFrame(kind, name, parent, template)
        local f = region(kind, parent, template, name)
        if name ~= nil and env[name] == nil then env[name] = f end
        return f
    end
    function env.InCombatLockdown() return false end
    env.Minimap = region("Frame", nil, nil, "Minimap")
    return env
end

local function saying(env, text)
    for _, r in ipairs(env.made) do
        if r.kind == "FontString" and r.shown and r.text == text then return r end
    end
    return nil
end

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for i = 1, 3 do
        if math.abs((a[i] or 0) - (b[i] or 0)) > 1e-6 then return false end
    end
    return true
end

local function window(t, env, children)
    local c = ns.make.client(env)
    t.eq(type(c.kitWindow), "function", "the client answers kitWindow")
    if type(c.kitWindow) ~= "function" then return nil end
    local tree, why = K.Window({ id = "KitDraw", title = "Draw", children = children })
    t.ok(type(tree) == "table", "the tree: " .. tostring(why))
    if type(tree) ~= "table" then return nil end
    local failed
    local h = c.kitWindow("KitDraw", tree, { name = "KitDrawFrame", failed = function(e) failed = e end })
    t.ok(type(h) == "table", "a handle: " .. tostring(failed))
    return h
end

local tests = {}

tests["kit draw: a card shows its title and second line, is tinted in its tone, and its block is the click"] = function(t)
    local env = gameEnv()
    local clicks = 0
    local h = window(t, env, {
        { kind = "card", text = "Herbalism 120", sub = "Next: Kingsblood", tone = "good",
          tooltip = "Why", onClick = function() clicks = clicks + 1 end },
        { kind = "card", text = "Locked card", enabled = false, onClick = function() clicks = clicks + 10 end },
    })
    if h == nil then return end
    local title = saying(env, "Herbalism 120")
    t.ok(title ~= nil, "the card's title is drawn")
    t.ok(saying(env, "Next: Kingsblood") ~= nil, "its second line")
    if title == nil then return end
    local card = title.parent
    t.eq(card.height, K.look.size.cardMin, "a card is cardMin high")
    local tinted = false
    for _, r in ipairs(env.made) do
        if r.kind == "Texture" and r.parent == card and r.shown and same(r.color, K.look.color.good)
            and r.color[4] == 0.15 then tinted = true end
    end
    t.ok(tinted, "the block is tinted in the good tone")
    t.eq(type(card.scripts.OnMouseUp), "function", "the whole block takes the click")
    if type(card.scripts.OnMouseUp) == "function" then card.scripts.OnMouseUp(card, "LeftButton") end
    t.eq(clicks, 1, "told once")
    local off = saying(env, "Locked card")
    t.ok(off ~= nil and same(off.textColor, K.look.color.textOff), "a card that is off is drawn off")
    t.eq(off and off.parent.scripts.OnMouseUp, nil, "and takes no click")
end

tests["kit draw: a wrapped card is as tall as its text"] = function(t)
    local env = gameEnv({ stringHeight = 60 })
    local h = window(t, env, { { kind = "card", text = "A long tip that wraps", wrap = true } })
    if h == nil then return end
    local title = saying(env, "A long tip that wraps")
    t.ok(title ~= nil, "drawn")
    if title == nil then return end
    t.eq(title.parent.height, 60 + 2 * K.look.size.cardPad, "the text and its padding")
end

tests["kit draw: a grid lays its cards in rows of columns, each the same width"] = function(t)
    local env = gameEnv()
    local h = window(t, env, { { kind = "grid", columns = 2, children = {
        { kind = "card", text = "One" }, { kind = "card", text = "Two" }, { kind = "card", text = "Three" },
    } } })
    if h == nil then return end
    local a, b, c3 = saying(env, "One"), saying(env, "Two"), saying(env, "Three")
    t.ok(a ~= nil and b ~= nil and c3 ~= nil, "all three cards are drawn")
    if a == nil or b == nil or c3 == nil then return end
    t.eq(a.parent.width, b.parent.width, "equal widths")
    t.eq(a.parent.width, c3.parent.width, "the lone card in the last row is as wide")
    t.ok(a.parent ~= b.parent, "each its own block")
    local x1 = a.parent.points[1][4]
    local x2 = b.parent.points[1][4]
    t.eq(x2 - x1, a.parent.width + K.look.size.gridGap, "the second column one card and a gap along")
    t.eq(c3.parent.points[1][4], x1, "the third card starts the next row")
end

tests["kit draw: a bar fills its share of a recessed track in its tone, the label over it"] = function(t)
    local env = gameEnv()
    local h = window(t, env, {
        { kind = "bar", text = "Skill 75 / 150", value = 75, max = 150, tone = "warn" },
        { kind = "bar", text = "Empty bar", value = 0, max = 10 },
    })
    if h == nil then return end
    local label = saying(env, "Skill 75 / 150")
    t.ok(label ~= nil, "the label is drawn")
    if label == nil then return end
    local well = label.parent
    t.eq(well.height, K.look.size.barHeight, "the track is barHeight high")
    local fill, inset
    for _, r in ipairs(env.made) do
        if r.kind == "Texture" and r.parent == well and r.shown then
            if same(r.color, K.look.color.warn) then fill = r end
            if same(r.color, K.look.color.inset) and r.color[4] == K.look.color.inset[4] then inset = r end
        end
    end
    t.ok(inset ~= nil, "the track is recessed: the inset colour")
    t.ok(fill ~= nil, "the fill is in the warn tone")
    if fill ~= nil then
        t.eq(fill.width, math.floor((well.width - 2 * K.look.size.edge) * 0.5), "half the track")
    end
    local empty = saying(env, "Empty bar")
    t.ok(empty ~= nil, "the empty bar's label")
    if empty == nil then return end
    for _, r in ipairs(env.made) do
        if r.kind == "Texture" and r.parent == empty.parent and r.shown then
            t.ok(not same(r.color, K.look.color.accent), "a bar at 0 shows no fill")
        end
    end
end

tests["kit draw: a faded line is a line in the dim text"] = function(t)
    local env = gameEnv()
    local h = window(t, env, {
        { kind = "line", text = "Plain line" },
        { kind = "fadedLine", text = "Faded line", sub = "Under it" },
    })
    if h == nil then return end
    local plain, faded = saying(env, "Plain line"), saying(env, "Faded line")
    t.ok(plain ~= nil and faded ~= nil, "both drawn")
    if plain == nil or faded == nil then return end
    t.ok(same(plain.textColor, K.look.color.text), "the line in the text colour")
    t.ok(same(faded.textColor, K.look.color.textDim), "the faded line in the dim text")
    local sub = saying(env, "Under it")
    t.ok(sub ~= nil and same(sub.textColor, K.look.color.textOff), "its second line softer still")
end

tests["minimap pin: hollow swaps to the ring in the same colour and back to the disc"] = function(t)
    local env = gameEnv()
    local c = ns.make.client(env)
    local h = c.minimapPin({ size = 12, r = 0.2, g = 0.8, b = 0.4 })
    t.ok(type(h) == "table", "a pin")
    if type(h) ~= "table" then return end
    local tex
    for _, r in ipairs(env.made) do if r.kind == "Texture" then tex = r end end
    t.eq(tex.texture, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "a disc to start")
    h.hollow(true)
    t.eq(tex.texture, "Interface\\AddOns\\" .. ns.id.addon .. "\\Art\\ArrowRing", "the ring once hollow")
    t.ok(same(tex.vertex, { 0.2, 0.8, 0.4 }), "in the pin's colour")
    h.colour(1, 0, 0)
    h.hollow(false)
    t.eq(tex.texture, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "the disc again")
    t.ok(same(tex.vertex, { 1, 0, 0 }), "keeping the last colour")
end

tests["minimap pin: a soft spec is a cloud under the pins, at its alpha, never hollow"] = function(t)
    local env = gameEnv()
    local c = ns.make.client(env)
    local pin = c.minimapPin({ size = 12, r = 1, g = 1, b = 1 })
    local h = c.minimapPin({ size = 22, r = 0.76, g = 0.64, b = 0.45, soft = true, alpha = 0.22 })
    t.ok(type(pin) == "table" and type(h) == "table", "both drawn")
    if type(h) ~= "table" then return end
    local texes, frames = {}, {}
    for _, r in ipairs(env.made) do
        if r.kind == "Texture" then texes[#texes + 1] = r elseif r.parent == env.Minimap then frames[#frames + 1] = r end
    end
    local plain, cloud = texes[1], texes[2]
    t.eq(cloud.layer, "BACKGROUND", "the cloud on the bottom layer")
    t.eq(plain.layer, "OVERLAY", "a pin stays on top")
    t.eq(frames[2].level, env.Minimap:GetFrameLevel(), "the cloud at the minimap's own level")
    t.eq(frames[1].level, nil, "a pin's level untouched")
    t.eq(cloud.texture, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "a filled disc")
    t.ok(same(cloud.vertex, { 0.76, 0.64, 0.45, 0.22 }), "the spec's colour at its alpha")
    t.ok(same(plain.vertex, { 1, 1, 1, 1 }), "a pin stays solid")
    h.hollow(true)
    t.eq(cloud.texture, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "no ring on a cloud")
end

tests["cooldown face: a label under the face, dimmed on asking"] = function(t)
    local env = gameEnv()
    local c = ns.make.client(env)
    local h = c.cooldownFace({ size = 38, label = "Cooldowns" })
    t.ok(type(h) == "table", "a face")
    if type(h) ~= "table" then return end
    local label = saying(env, "Cooldowns")
    t.ok(label ~= nil, "the label is drawn")
    t.eq(type(h.labelDim), "function", "the face can dim it")
    if label == nil or type(h.labelDim) ~= "function" then return end
    local lit = label.textColor
    h.labelDim(true)
    t.ok(not same(label.textColor, lit), "dimmed")
    h.labelDim(false)
    t.ok(same(label.textColor, lit), "lit again")
    local env2 = gameEnv()
    local c2 = ns.make.client(env2)
    c2.cooldownFace({ size = 38 })
    for _, r in ipairs(env2.made) do
        t.ok(r.kind ~= "FontString" or r.text == nil, "no label asked, none drawn")
    end
end

tests["info bar: tiles draw each metric's icon, value and label, and give way to the text when empty"] = function(t)
    local env = gameEnv()
    local c = ns.make.client(env)
    local h = c.infoBar({ width = 300, height = 20 })
    t.ok(type(h) == "table" and type(h.tiles) == "function", "a bar that draws tiles")
    if type(h) ~= "table" or type(h.tiles) ~= "function" then return end
    h.setText("1.23g  |  Bags 12")
    local text = saying(env, "1.23g  |  Bags 12")
    h.tiles({ { id = "gold", icon = "Interface\\Icons\\INV_Misc_Coin_01", text = "1.23g", label = "Gold", available = true },
              { id = "bags", icon = "Interface\\Icons\\INV_Misc_Bag_08", text = "Not available", label = "Free bag slots",
                available = false } }, "strip")
    t.ok(saying(env, "1.23g") ~= nil, "the first value")
    t.ok(saying(env, "Gold") ~= nil, "its label")
    t.ok(saying(env, "Free bag slots") ~= nil, "the second label")
    t.eq(text.shown, false, "the one text gives way to the tiles")
    local icons = 0
    for _, r in ipairs(env.made) do
        if r.kind == "Texture" and r.shown and r.texture == "Interface\\Icons\\INV_Misc_Coin_01" then icons = icons + 1 end
    end
    t.eq(icons, 1, "the gold icon is drawn once")
    local gold, label = saying(env, "1.23g"), saying(env, "Gold")
    t.ok(not same(gold.textColor, label.textColor), "the label in a quieter tone than the value")
    h.tiles({ { id = "gold", text = "7c", label = "Gold", available = true } }, "box")
    t.eq(saying(env, "Free bag slots"), nil, "a tile no longer asked for is hidden")
    h.tiles({}, "strip")
    t.eq(text.shown, true, "no tiles: the text again")
    t.eq(saying(env, "7c"), nil, "and no tile shows")
end

-- Lead section 957 (Muse's Your Buffs delta 2+3): a window with no title
-- draws no title strip or close button; flow lays the parts out.
local function bare(t, env, spec)
    local c = ns.make.client(env)
    spec.id = "KitFlow"
    local tree, why = K.Window(spec)
    t.ok(type(tree) == "table", "the tree: " .. tostring(why))
    if type(tree) ~= "table" then return nil end
    local failed
    local h = c.kitWindow("KitFlow", tree, { name = "KitFlowFrame", failed = function(e) failed = e end })
    t.ok(type(h) == "table", "a handle: " .. tostring(failed))
    if type(h) ~= "table" then return nil end
    return h, env.KitFlowFrame, tree
end

-- The part's own frame: the one standing straight in the content frame.
local function block(fs, f)
    local r = fs
    while r ~= nil and r.parent ~= nil and r.parent.parent ~= f do r = r.parent end
    return r
end

local function bodyOf(env, f)
    for _, r in ipairs(env.made) do
        if r.kind == "Frame" and r.parent == f and r.shown and r.points and r.points[1]
            and r.points[1][1] == "TOPLEFT" and r.points[1][4] == K.look.size.pad
            and r.points[2] and r.points[2][1] == "BOTTOMRIGHT" then return r end
    end
    return nil
end

local function lines(...)
    local out = {}
    for i, text in ipairs({ ... }) do out[i] = { kind = "line", key = "l" .. i, text = text } end
    return out
end

tests["kit draw: a window with no title has no title strip or close button, its parts at the top padding"] = function(t)
    local env = gameEnv()
    local size = K.look.size
    local h, f = bare(t, env, { closable = true, width = 220, height = 100, children = lines("One") })
    if h == nil then return end
    t.eq(saying(env, "x"), nil, "no close button")
    local body = bodyOf(env, f)
    t.ok(body ~= nil, "the content frame")
    if body == nil then return end
    t.eq(body.points[1][5], -size.pad, "the parts start at the top padding")
    for _, r in ipairs(env.made) do
        if r.kind == "FontString" and r.parent == f and r.shown then t.ok(false, "no title text on the frame") end
    end
    -- The titled form keeps its strip.
    local env2 = gameEnv()
    local h2 = window(t, env2, lines("One"))
    if h2 == nil then return end
    local body2 = bodyOf(env2, env2.KitDrawFrame)
    t.eq(body2 and body2.points[1][5], -(size.title + size.pad), "a titled window keeps the title room")
end

tests["kit draw: flow right lays the parts side by side and the window fits them"] = function(t)
    local env = gameEnv()
    local size = K.look.size
    local h, f, tree = bare(t, env, { flow = "right", width = 220, height = 300, children = lines("One", "Two", "Three") })
    if h == nil then return end
    local a, b, c3 = saying(env, "One"), saying(env, "Two"), saying(env, "Three")
    t.ok(a ~= nil and b ~= nil and c3 ~= nil, "all three drawn")
    if a == nil or b == nil or c3 == nil then return end
    local w = 220 - 2 * size.pad
    local xa, xb, xc = block(a, f).points[1][4], block(b, f).points[1][4], block(c3, f).points[1][4]
    t.eq(xa, 0, "the first at the left")
    t.eq(xb - xa, w + size.gap, "the next one part and a gap along")
    t.eq(xc - xb, w + size.gap, "and the third")
    t.eq(block(b, f).points[1][5], 0, "all on the top line")
    t.eq(f.width, 2 * size.pad + 3 * w + 2 * size.gap, "the window is as wide as the row")
    t.ok(f.height < 300, "and as tall as its tallest part, not the height asked")
    local wide = f.width
    t.ok(h.update(tree), "drawn again")
    t.eq(f.width, wide, "a redraw keeps the same width")
end

tests["kit draw: a stack in sideways flow is one tile, its bar under its line"] = function(t)
    local env = gameEnv()
    local size = K.look.size
    local function tile(n, text)
        return { kind = "stack", key = "tile" .. n, children = {
            { kind = "line", key = "l" .. n, text = text },
            { kind = "bar", key = "b" .. n, text = text .. " left", value = 5, max = 10, share = 0.5 },
        } }
    end
    local h, f = bare(t, env, { flow = "right", width = 220, height = 300, children = { tile(1, "One"), tile(2, "Two") } })
    if h == nil then return end
    local a, ab, b = saying(env, "One"), saying(env, "One left"), saying(env, "Two")
    t.ok(a ~= nil and ab ~= nil and b ~= nil, "both tiles drawn")
    if a == nil or ab == nil or b == nil then return end
    local w = 220 - 2 * size.pad
    t.eq(block(b, f).points[1][4] - block(a, f).points[1][4], w + size.gap, "the tiles stand side by side")
    t.eq(block(ab, f).points[1][4], block(a, f).points[1][4], "the bar in the line's column")
    t.ok(block(ab, f).points[1][5] < block(a, f).points[1][5], "the bar under its line")
    t.eq(f.width, 2 * size.pad + 2 * w + size.gap, "two tiles wide, not four parts")
end

tests["kit draw: flow left runs the parts from the right"] = function(t)
    local env = gameEnv()
    local h, f = bare(t, env, { flow = "left", width = 220, height = 100, children = lines("One", "Two") })
    if h == nil then return end
    local a, b = saying(env, "One"), saying(env, "Two")
    if a == nil or b == nil then return t.ok(false, "both drawn") end
    t.ok(block(a, f).points[1][4] > block(b, f).points[1][4], "the first part stands at the right")
    t.eq(block(b, f).points[1][4], 0, "the last at the left")
end

tests["kit draw: flow up draws in the order given, stacked, as down does"] = function(t)
    for _, flow in ipairs({ "up", "down" }) do
        local env = gameEnv()
        local h, f = bare(t, env, { flow = flow, width = 220, height = 100, children = lines("One", "Two") })
        if h == nil then return end
        local a, b = saying(env, "One"), saying(env, "Two")
        if a == nil or b == nil then return t.ok(false, "both drawn") end
        t.eq(block(a, f).points[1][5], 0, flow .. ": the first part on top")
        t.ok(block(b, f).points[1][5] < 0, flow .. ": the next below it")
        t.eq(block(a, f).points[1][4], block(b, f).points[1][4], flow .. ": in one column")
        t.eq(f.width, 220, flow .. ": the width stays")
    end
end

return tests
