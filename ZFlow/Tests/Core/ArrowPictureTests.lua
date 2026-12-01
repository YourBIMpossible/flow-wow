-- FLOW-PARITY B-28: h.picture on the real client's arrow (Core/Client.lua
-- c.arrow) over a stub environment that records every call, and on the
-- fake. Flow b657e6e5 Modules/Nav/TravelIcon.lua drew a round 38 icon at
-- 0.85 with a ring in the route's colour, taking no mouse. First guess,
-- not seen in game on 16001. Red before the code.
-- B-28 r2 (lead section 1132, N1): Flow keeps the arrow, at half size, to
-- the right of the picture (TravelIcon.lua N.ShowTravel: SetScale(0.5),
-- LEFT of the arrow on the picture's RIGHT, 6 apart). So the picture is on
-- its own frame on the placed frame, and the holder is made small and put
-- beside it. Red before the code.
local _, ns = ...

local function stub(kind, noMask)
    local o = { kind = kind, calls = {} }
    return setmetatable(o, { __index = function(_, name)
        if name == "CreateMaskTexture" and noMask then return nil end
        return function(self, ...)
            self.calls[#self.calls + 1] = { name = name, ... }
            if name == "CreateTexture" or name == "CreateFontString" or name == "CreateMaskTexture" then
                local child = stub(name)
                local made = rawget(self, "made") or {}
                rawset(self, "made", made)
                made[#made + 1] = child
                return child
            end
            return nil
        end
    end })
end

local SPEC = { name = "TestArrow", size = 56, art = 64, artPath = "x\\",
               halo = { 70, 30, -9 }, beam = { 22, 44 },
               beamUp = { 0, 1, 0, 0.75 }, beamDown = { 0, 1, 0.75, 0 } }

local function arrow(noMask)
    local made = {}
    local e = { UIParent = stub("UIParent") }
    e.CreateFrame = function(kind, name, parent)
        local f = stub(kind, noMask)
        f.name, f.parent = name, parent
        made[#made + 1] = f
        return f
    end
    local h = ns.make.client(e).arrow(SPEC)
    -- made[1] the placed frame, [2] the holder, [3] the text frame, [4] the
    -- text's hit button; the
    -- picture's frame is the next one made, at the first picture.
    return h, made
end

local function last(o, name)
    local found = nil
    for _, cl in ipairs(o.calls) do
        if cl.name == name then found = cl end
    end
    return found
end

-- The textures the picture's frame made.
local function extra(made)
    local out = {}
    local box = made[5]
    if box == nil then return out end
    for _, o in ipairs(rawget(box, "made") or {}) do
        if o.kind == "CreateTexture" then out[#out + 1] = o end
    end
    return out
end

-- The one of them given this texture.
local function given(made, texture)
    for _, o in ipairs(extra(made)) do
        local set = last(o, "SetTexture")
        if set and set[1] == texture then return o end
    end
    return nil
end

local T = {}

T["arrow picture: none is made until one is asked for"] = function(t)
    local h, made = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    t.eq(#made, 4, "no picture frame yet")
    t.eq(#rawget(made[2], "made"), 8, "and nothing more on the holder")
end

T["arrow picture: the picture is on its own frame, centred, at Flow's size and strength"] = function(t)
    local h, made = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    h.picture(136222)
    local box = made[5]
    if not box then return t.ok(false, "no picture frame") end
    t.eq(box.parent, made[1], "on the placed frame")
    local at = last(box, "SetPoint")
    t.eq(at[1], "CENTER")
    t.eq(at[2], made[1])
    t.eq(last(box, "SetSize")[1], 38)
    local pic = given(made, 136222)
    if not pic then return t.ok(false, "no texture given the picture") end
    local size = last(pic, "SetSize")
    t.eq(size[1], 38)
    t.eq(size[2], 38)
    t.eq(last(pic, "SetAlpha")[1], 0.85)
    t.eq(last(pic, "SetPoint")[1], "CENTER")
    t.eq(last(pic, "SetPoint")[2], box)
    t.ok(last(pic, "Show") ~= nil, "shown")
    t.eq(#extra(made), 2, "the picture and its ring")
    t.eq(#rawget(made[2], "made"), 8, "nothing more on the holder")
end

T["arrow picture: the arrow is half size to the right of the picture; nil puts it back"] = function(t)
    local h, made = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    t.eq(h.picture(136222), true, "the arrow is beside it")
    local holder, box = made[2], made[5]
    if not box then return t.ok(false, "no picture frame") end
    t.eq(last(holder, "SetScale")[1], 0.5)
    local at = last(holder, "SetPoint")
    t.eq({ at[1], at[3], at[4], at[5] }, { "LEFT", "RIGHT", 6, 0 })
    t.eq(at[2], box)
    t.ok(last(box, "Show") ~= nil)
    t.eq(h.picture(136222), true, "the same again says the same")
    t.eq(h.picture(nil), false)
    t.eq(last(holder, "SetScale")[1], 1)
    at = last(holder, "SetPoint")
    t.eq({ at[1], at[3], at[4], at[5] }, { "CENTER", "CENTER", 0, 0 })
    t.eq(at[2], made[1])
    t.eq(box.calls[#box.calls].name, "Hide")
end

T["arrow picture: the arrow's scale is the picture's, and is kept under it"] = function(t)
    local h, made = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    h.scale(2)
    h.picture(136222)
    local holder, box = made[2], made[5]
    if not box then return t.ok(false, "no picture frame") end
    t.eq(last(box, "SetScale")[1], 2)
    t.eq(last(holder, "SetScale")[1], 1, "half of 2")
    h.scale(1.5)
    t.eq(last(box, "SetScale")[1], 1.5)
    t.eq(last(holder, "SetScale")[1], 0.75)
    h.picture(nil)
    t.eq(last(holder, "SetScale")[1], 1.5)
end

T["arrow picture: a second picture uses the same textures; nil takes it down"] = function(t)
    local h, made = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    h.picture(136222)
    h.picture("Interface\\Icons\\INV_Misc_Rune_01")
    t.eq(#made, 5)
    t.eq(#extra(made), 2)
    local pic = given(made, "Interface\\Icons\\INV_Misc_Rune_01")
    t.ok(pic ~= nil, "the same texture, the new picture")
    h.picture(nil)
    if not made[5] then return t.ok(false, "no picture frame") end
    t.eq(made[5].calls[#made[5].calls].name, "Hide")
end

T["arrow picture: the same picture again touches nothing"] = function(t)
    local h, made = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    h.picture(136222)
    local pic = given(made, 136222)
    if not pic then return t.ok(false, "no texture given the picture") end
    local n, m = #pic.calls, #made[2].calls
    h.picture(136222)
    t.eq(#pic.calls, n)
    t.eq(#made[2].calls, m)
    h.picture(nil)
    m = #made[2].calls
    h.picture(nil)
    t.eq(#made[2].calls, m, "down, and told down again")
end

T["arrow picture: an odd picture is taken as none"] = function(t)
    local h, made = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    t.eq(h.picture({}), false)
    h.picture(true)
    h.picture("")
    h.picture(0)
    t.eq(#made, 4)
end

T["arrow picture: a client with no mask still shows the picture"] = function(t)
    local h, made = arrow(true)
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    h.picture(136222)
    t.ok(given(made, 136222) ~= nil)
end

T["arrow picture: the fake records what it was given, and says the arrow is beside it"] = function(t)
    local h = ns.make.fakeClient().arrow({})
    if type(h.picture) ~= "function" then return t.ok(false, "no fake h.picture") end
    t.eq(h.pictureIs, nil)
    t.eq(h.picture(7), true)
    t.eq(h.pictureIs, 7)
    t.eq(h.picture(nil), false)
    t.eq(h.pictureIs, nil)
end

return T
