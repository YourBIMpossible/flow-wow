-- UI/Kit/Skin.lua (the owner's art pass, 2026-12-02): the window kit's
-- baked art. The kit's model (UI/Kit.lua) and its theme (UI/Kit/Theme.lua)
-- name a set of our own texture files under ZFlow/Art — a window frame
-- with shaded, bevelled edges and rounded corners, a title strip, a card
-- face, a button face and a window ground — and Skin.Pieces works out,
-- for one element of a window, the pieces the painter is asked to draw:
-- which texture, where, how big, and which part of the texture. Pure:
-- no client and no kernel. A theme that names no skin — or leaves one
-- element unnamed — answers nil: the painter then draws the flat form it
-- draws today, so a window is never broken by missing art.
-- Fails before the skin: ns.KitSkin is absent, so every test fails its
-- first check ("ns.KitSkin answers Path and Pieces").
local _, ns = ...

local Skin = ns.KitSkin
local Kit = ns.Kit

local function has(t)
    local ok = type(Skin) == "table" and type(Skin.Path) == "function" and type(Skin.Pieces) == "function"
    t.ok(ok, "ns.KitSkin answers Path and Pieces")
    return ok
end

local function look()
    return ns.Kit.look
end

local function allTex(pieces, tex)
    for i = 1, #pieces do
        if pieces[i].tex ~= tex then return false end
    end
    return true
end

local function inUnit(pieces)
    for i = 1, #pieces do
        local p = pieces[i]
        if p.l < 0 or p.l > 1 or p.r < 0 or p.r > 1 or p.t < 0 or p.t > 1 or p.b < 0 or p.b > 1 then
            return false
        end
    end
    return true
end

return {
    ["kit skin: paths are the add-on's own art folder"] = function(t)
        if not has(t) then return end
        t.eq(Skin.Path("KitFrame"), "Interface\\AddOns\\ZFlow\\Art\\KitFrame")
        t.eq(Skin.Path("KitCard"), "Interface\\AddOns\\ZFlow\\Art\\KitCard")
        t.eq(Skin.Path(""), nil, "no name, no path")
        t.eq(Skin.Path(nil), nil)
        t.eq(Skin.Path(7), nil)
    end,

    ["kit skin: the theme names the whole art set"] = function(t)
        if not has(t) then return end
        local skin = look().skin
        t.ok(type(skin) == "table", "the theme has a skin table")
        if type(skin) ~= "table" then return end
        for _, what in ipairs({ "frame", "title", "card", "button", "ground" }) do
            local e = skin[what]
            t.ok(type(e) == "table" and type(e.tex) == "string" and e.tex ~= "",
                what .. " names its texture")
        end
        -- The frame the art was rendered for is the theme's corner: the
        -- two may not drift apart in silence.
        t.eq(skin.frame.radius, look().size.corner, "the frame's corner is the theme's corner")
        t.eq(skin.button.down, "KitButtonDown", "the button's pressed face is named beside it")
        t.ok(skin.frame.slice < skin.frame.texSize / 2, "the frame's slice fits its sheet")
        t.ok(skin.card.slice < skin.card.texSize / 2, "the card's slice fits its sheet")
    end,

    ["kit skin: a window frame plan asks for the frame art in nine pieces"] = function(t)
        if not has(t) then return end
        local L = look()
        local pieces = Skin.Pieces(L, "frame", 420, 480)
        t.ok(type(pieces) == "table", "a frame plan comes back")
        if type(pieces) ~= "table" then return end
        t.eq(#pieces, 8, "eight pieces: four corners and four edges; the middle is the ground's")
        t.ok(allTex(pieces, Skin.Path(L.skin.frame.tex)), "every piece is the frame texture")
        t.ok(inUnit(pieces), "every texcoord is inside the sheet")
        local out, corner = L.skin.frame.out, L.skin.frame.slice * L.skin.frame.scale
        t.eq(pieces[1].x, -out, "the top-left corner starts outside the window: the shadow")
        t.eq(pieces[1].y, -out)
        t.eq(pieces[1].w, corner, "a corner is drawn at the sheet's scale")
        t.eq(pieces[2].x, corner - out, "the top edge starts where the corner's straight run starts")
        t.eq(pieces[2].w, 420 - 2 * (corner - out), "and runs to the far corner's straight run")
        t.eq(pieces[3].x, 420 - (corner - out), "the top-right corner ends at the window's right edge, plus its shadow")
        t.eq(pieces[3].l > pieces[3].r, true, "the right corners are the left ones mirrored")
    end,

    ["kit skin: the title plan is one strip inside the frame's band"] = function(t)
        if not has(t) then return end
        local L = look()
        local pieces = Skin.Pieces(L, "title", 420, L.size.title)
        t.ok(type(pieces) == "table", "a title plan comes back")
        if type(pieces) ~= "table" then return end
        t.eq(#pieces, 1, "one strip")
        t.eq(pieces[1].tex, Skin.Path(L.skin.title.tex))
        t.eq(pieces[1].x, L.skin.frame.band, "the strip starts inside the frame's band")
        t.eq(pieces[1].w, 420 - 2 * L.skin.frame.band, "and ends inside the other")
        t.eq(pieces[1].h, L.size.title, "the strip is the title bar's height")
    end,

    ["kit skin: a card plan asks for the card art in nine pieces"] = function(t)
        if not has(t) then return end
        local L = look()
        local pieces = Skin.Pieces(L, "card", 200, 80)
        t.ok(type(pieces) == "table", "a card plan comes back")
        if type(pieces) ~= "table" then return end
        t.eq(#pieces, 9, "nine pieces")
        t.ok(allTex(pieces, Skin.Path(L.skin.card.tex)), "every piece is the card texture")
        t.ok(inUnit(pieces), "every texcoord is inside the sheet")
        t.eq(pieces[1].x, 0, "a card casts no shadow: its corner is on its own corner")
        t.eq(pieces[1].y, 0)
        local corner = L.skin.card.slice * L.skin.card.scale
        t.eq(pieces[2].x, corner, "the top edge starts after the corner")
        t.eq(pieces[2].w, 200 - 2 * corner, "and runs to the other corner")
        t.eq(pieces[5].x, corner, "the centre fills between the edges")
        t.eq(pieces[5].w, 200 - 2 * corner)
        t.eq(pieces[5].h, 80 - 2 * corner)
    end,

    ["kit skin: a button plan is three pieces, caps and a middle"] = function(t)
        if not has(t) then return end
        local L = look()
        local pieces = Skin.Pieces(L, "button", 120, L.size.button)
        t.ok(type(pieces) == "table", "a button plan comes back")
        if type(pieces) ~= "table" then return end
        t.eq(#pieces, 3, "a left cap, a middle and a right cap")
        t.ok(allTex(pieces, Skin.Path(L.skin.button.tex)), "every piece is the button texture")
        local cap = L.skin.button.cap * L.skin.button.scale
        t.eq(pieces[1].w, cap, "the left cap is the sheet's cap, drawn at its scale")
        t.eq(pieces[2].x, cap)
        t.eq(pieces[2].w, 120 - 2 * cap, "the middle stretches between the caps")
        t.ok(pieces[2].l < pieces[2].r, "the middle reads its texcoords left to right")
        t.ok(pieces[3].l > pieces[3].r, "the right cap is the left one mirrored")
        t.eq(pieces[1].h, L.size.button, "the face is the button's height")
    end,

    ["kit skin: the ground plan covers the window at the fill's own alpha"] = function(t)
        if not has(t) then return end
        local L = look()
        local pieces = Skin.Pieces(L, "ground", 420, 480)
        t.ok(type(pieces) == "table", "a ground plan comes back")
        if type(pieces) ~= "table" then return end
        t.eq(#pieces, 1, "one piece")
        t.eq(pieces[1].tex, Skin.Path(L.skin.ground.tex))
        t.eq(pieces[1].x, 0)
        t.eq(pieces[1].y, 0)
        t.eq(pieces[1].w, 420)
        t.eq(pieces[1].h, 480)
        t.eq(pieces[1].alpha, L.color.fill[4], "the ground keeps the window's see-through")
    end,

    ["kit skin: no skin in the theme, no plan — the flat form stands"] = function(t)
        if not has(t) then return end
        for _, what in ipairs({ "frame", "title", "card", "button", "ground" }) do
            t.eq(Skin.Pieces({}, what, 420, 480), nil, what .. ": an empty look names nothing")
            t.eq(Skin.Pieces(nil, what, 420, 480), nil, what .. ": no look at all")
            t.eq(Skin.Pieces({ skin = {} }, what, 420, 480), nil, what .. ": a skin with no elements")
        end
        local partial = { skin = { frame = look().skin.frame }, size = look().size, color = look().color }
        t.ok(Skin.Pieces(partial, "frame", 420, 480) ~= nil, "the named element still plans")
        t.eq(Skin.Pieces(partial, "card", 200, 80), nil, "the unnamed one does not")
        t.eq(Skin.Pieces(look(), "window", 420, 480), nil, "an element the skin does not know")
    end,

    ["kit skin: a size too small or not a size asks for nothing, and errors nowhere"] = function(t)
        if not has(t) then return end
        local L = look()
        t.eq(Skin.Pieces(L, "frame", 40, 40), nil, "a frame smaller than its corners")
        t.eq(Skin.Pieces(L, "card", 20, 20), nil, "a card smaller than its corners")
        t.eq(Skin.Pieces(L, "button", 20, 22), nil, "a button narrower than its caps")
        t.eq(Skin.Pieces(L, "frame", 0, 480), nil, "no width")
        t.eq(Skin.Pieces(L, "frame", 420, -1), nil, "a negative height")
        t.eq(Skin.Pieces(L, "frame", "wide", 480), nil, "a word for a width")
        t.eq(Skin.Pieces(L, "frame", nil, nil), nil, "no size at all")
        t.eq(Skin.Pieces(L, "card", 200, 0 / 0), nil, "a NaN height")
    end,

    ["kit skin: the window model is untouched by the skin"] = function(t)
        if not has(t) then return end
        local function nop() end
        local tree, why = Kit.Window({
            id = "SkinDemo", title = "Skin demo",
            children = {
                { kind = "header", title = "Things", search = { onText = nop } },
                { kind = "line", text = "A row of things", sub = "Under it" },
                { kind = "card", text = "A card", sub = "Its second line" },
                { kind = "button", text = "Do it", onClick = nop },
                { kind = "footer", text = "The end" },
            },
        })
        t.ok(tree ~= nil, "the demo window checks: " .. tostring(why))
        if tree == nil then return end
        local seen = {}
        Kit.Each(tree, function(part)
            seen[#seen + 1] = part.kind .. "|" .. part.path .. "|" .. tostring(Kit.TextOf(part))
        end)
        t.eq(seen, {
            "header|1|Things",
            "line|2|A row of things",
            "card|3|A card",
            "button|4|Do it",
            "footer|5|The end",
        }, "the same parts, in the same order, with the same words as before the art pass")
        t.eq(tree.width, 420, "the window keeps its size")
        t.eq(tree.title, "Skin demo", "and its title")
    end,
}
