-- The window kit's skin (the owner's art pass, 2026-12-02): the plan for
-- drawing one kit element — a window's frame, its title strip, a card,
-- a button, the window ground — from the add-on's own baked textures
-- (ZFlow/Art/Kit*.tga, made by tools/make-kit-art.py). The theme
-- (UI/Kit/Theme.lua, Kit.look.skin) names each element's texture and
-- the geometry of its sheet; this file works out the pieces: which
-- texture, where the piece stands, how big it is drawn, and which part
-- of the sheet it shows. The client draws the pieces; the kit's model
-- (UI/Kit.lua) is untouched by them, so a window's parts, words and
-- behaviour are the same with the art as without it.
--
-- Pure: no client and no kernel.
--
--   Skin.Path(name) -> "Interface\\AddOns\\<addon>\\Art\\<name>" | nil
--     The game path of one of the add-on's art files (no extension, as
--     the arrow's art is named in Core/Client.lua). nil for no name.
--   Skin.Pieces(look, what, w, h) -> { piece ... } | nil
--     what: "frame" | "title" | "card" | "button" | "ground".
--     A piece: { tex, x, y, w, h, l, r, t, b, layer, alpha } — x and y
--     from the element's top left, y downward in game pixels (the
--     painter anchors TOPLEFT with (x, -y), as its card drawing does);
--     l, r, t, b the piece's texcoords in its sheet (a corner on the
--     right or the bottom is its left or top twin mirrored: l > r or
--     t > b); layer the draw layer the piece stands on; alpha 1 but
--     for the ground, which keeps the theme fill's own alpha.
--     nil — the element keeps the flat form the painter draws today —
--     when the look names no skin for the element, when the element is
--     not one of the five, or when w or h is not a size the pieces fit:
--     a frame or a card smaller than its corners, a button narrower
--     than its caps, a title no wider than the frame's band. The title
--     plan also needs the frame's entry: its band says where the strip
--     stands. Nothing here raises.
local _, ns = ...

local Skin = ns.KitSkin or {}
ns.KitSkin = Skin

local function addonName()
    local id = ns.id
    if type(id) == "table" and type(id.addon) == "string" and id.addon ~= "" then
        return id.addon
    end
    return nil
end

function Skin.Path(name)
    if type(name) ~= "string" or name == "" then return nil end
    local addon = addonName()
    if addon == nil then return nil end
    return "Interface\\AddOns\\" .. addon .. "\\Art\\" .. name
end

local function isSize(v)
    if type(v) ~= "number" then return false end
    if v ~= v then return false end
    return v > 0
end

-- The theme's entry for one element, or nil when the look names none.
local function entry(look, what)
    if type(look) ~= "table" then return nil end
    local skin = look.skin
    if type(skin) ~= "table" then return nil end
    local e = skin[what]
    if type(e) ~= "table" then return nil end
    if type(e.tex) ~= "string" or e.tex == "" then return nil end
    return e
end

local function piece(tex, x, y, w, h, l, r, t, b, layer, alpha)
    return { tex = tex, x = x, y = y, w = w, h = h,
        l = l, r = r, t = t, b = b, layer = layer, alpha = alpha }
end

-- A nine-slice plan from one square sheet (the frame, a card): four
-- corners, four edges and — when centre is true — the middle. `out` is
-- how far the drawing stands outside the element's own rect (the
-- frame's shadow); a card's is 0. The order is the reading order:
-- top-left corner, top edge, top-right corner, left edge, centre,
-- right edge, bottom-left corner, bottom edge, bottom-right corner
-- (no centre: the right edge is the fifth piece).
local function nine(e, w, h, out, centre, layer)
    if not isSize(e.texSize) or not isSize(e.slice) or not isSize(e.scale) then return nil end
    local corner = e.slice * e.scale
    if w < 2 * corner or h < 2 * corner then return nil end
    if w <= 2 * (corner - out) or h <= 2 * (corner - out) then return nil end
    local tex = Skin.Path(e.tex)
    if tex == nil then return nil end
    local sl = e.slice / e.texSize
    local mid = 1 - sl
    local ix, iy = corner - out, corner - out
    local mw, mh = w - 2 * ix, h - 2 * iy
    local out2 = {}
    out2[#out2 + 1] = piece(tex, -out, -out, corner, corner, 0, sl, 0, sl, layer, 1)
    out2[#out2 + 1] = piece(tex, ix, -out, mw, corner, sl, mid, 0, sl, layer, 1)
    out2[#out2 + 1] = piece(tex, w - ix, -out, corner, corner, 1, mid, 0, sl, layer, 1)
    out2[#out2 + 1] = piece(tex, -out, iy, corner, mh, 0, sl, sl, mid, layer, 1)
    if centre then
        out2[#out2 + 1] = piece(tex, ix, iy, mw, mh, sl, mid, sl, mid, layer, 1)
    end
    out2[#out2 + 1] = piece(tex, w - ix, iy, corner, mh, 1, mid, sl, mid, layer, 1)
    out2[#out2 + 1] = piece(tex, -out, h - iy, corner, corner, 0, sl, 1, mid, layer, 1)
    out2[#out2 + 1] = piece(tex, ix, h - iy, mw, corner, sl, mid, 1, mid, layer, 1)
    out2[#out2 + 1] = piece(tex, w - ix, h - iy, corner, corner, 1, mid, 1, mid, layer, 1)
    return out2
end

local function framePlan(look, e, w, h)
    if type(e.out) ~= "number" or e.out ~= e.out or e.out < 0 then return nil end
    return nine(e, w, h, e.out, false, "BORDER")
end

local function titlePlan(look, e, w, h)
    local frame = entry(look, "frame")
    if frame == nil then return nil end
    if not isSize(frame.band) then return nil end
    if w <= 2 * frame.band then return nil end
    local tex = Skin.Path(e.tex)
    if tex == nil then return nil end
    return { piece(tex, frame.band, 0, w - 2 * frame.band, h, 0, 1, 0, 1, "BORDER", 1) }
end

local function buttonPlan(look, e, w, h)
    if not isSize(e.texW) or not isSize(e.cap) or not isSize(e.scale) then return nil end
    local cap = e.cap * e.scale
    if w <= 2 * cap then return nil end
    local tex = Skin.Path(e.tex)
    if tex == nil then return nil end
    local cf = e.cap / e.texW
    local mid = 1 - cf
    return {
        piece(tex, 0, 0, cap, h, 0, cf, 0, 1, "BACKGROUND", 1),
        piece(tex, cap, 0, w - 2 * cap, h, cf, mid, 0, 1, "BACKGROUND", 1),
        piece(tex, w - cap, 0, cap, h, 1, mid, 0, 1, "BACKGROUND", 1),
    }
end

local function groundPlan(look, e, w, h)
    local tex = Skin.Path(e.tex)
    if tex == nil then return nil end
    local alpha = 1
    local color = look.color
    if type(color) == "table" and type(color.fill) == "table" and type(color.fill[4]) == "number" then
        alpha = color.fill[4]
    end
    return { piece(tex, 0, 0, w, h, 0, 1, 0, 1, "BACKGROUND", alpha) }
end

function Skin.Pieces(look, what, w, h)
    if not isSize(w) or not isSize(h) then return nil end
    local e = entry(look, what)
    if e == nil then return nil end
    if what == "frame" then return framePlan(look, e, w, h) end
    if what == "title" then return titlePlan(look, e, w, h) end
    if what == "card" then return nine(e, w, h, 0, true, "BACKGROUND") end
    if what == "button" then return buttonPlan(look, e, w, h) end
    if what == "ground" then return groundPlan(look, e, w, h) end
    return nil
end
