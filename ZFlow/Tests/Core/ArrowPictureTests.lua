-- FLOW-PARITY B-28: h.picture on the real client's arrow (Core/Client.lua
-- c.arrow) over a stub environment that records every call, and on the
-- fake. Flow b657e6e5 Modules/Nav/TravelIcon.lua drew a round 38 icon at
-- 0.85 with a ring in the route's colour, taking no mouse. First guess,
-- not seen in game on 16001. Red before the code.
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
    return h, made[2]   -- the holder: the first child frame made
end

local function last(o, name)
    local found = nil
    for _, cl in ipairs(o.calls) do
        if cl.name == name then found = cl end
    end
    return found
end

-- The textures the holder made after the arrow's own eight.
local function extra(holder)
    local out = {}
    for i, o in ipairs(rawget(holder, "made") or {}) do
        if i > 8 and o.kind == "CreateTexture" then out[#out + 1] = o end
    end
    return out
end

-- The one of them given this texture.
local function given(holder, texture)
    for _, o in ipairs(extra(holder)) do
        local set = last(o, "SetTexture")
        if set and set[1] == texture then return o end
    end
    return nil
end

local T = {}

T["arrow picture: none is made until one is asked for"] = function(t)
    local h, holder = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    t.eq(#extra(holder), 0)
end

T["arrow picture: the picture is put on the holder, centred, at Flow's size and strength"] = function(t)
    local h, holder = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    h.picture(136222)
    local pic = given(holder, 136222)
    if not pic then return t.ok(false, "no texture given the picture") end
    local size = last(pic, "SetSize")
    t.eq(size[1], 38)
    t.eq(size[2], 38)
    t.eq(last(pic, "SetAlpha")[1], 0.85)
    local at = last(pic, "SetPoint")
    t.eq(at[1], "CENTER")
    t.eq(at[2], holder, "on the holder, so it grows with the arrow's scale")
    t.ok(last(pic, "Show") ~= nil, "shown")
    t.eq(#extra(holder), 2, "the picture and its ring")
end

T["arrow picture: a second picture uses the same textures; nil takes it down"] = function(t)
    local h, holder = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    h.picture(136222)
    h.picture("Interface\\Icons\\INV_Misc_Rune_01")
    t.eq(#extra(holder), 2)
    local pic = given(holder, "Interface\\Icons\\INV_Misc_Rune_01")
    t.ok(pic ~= nil, "the same texture, the new picture")
    h.picture(nil)
    for _, o in ipairs(extra(holder)) do
        t.eq(o.calls[#o.calls].name, "Hide")
    end
end

T["arrow picture: the same picture again touches nothing"] = function(t)
    local h, holder = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    h.picture(136222)
    local pic = given(holder, 136222)
    local n = #pic.calls
    h.picture(136222)
    t.eq(#pic.calls, n)
    h.picture(nil)
    n = #pic.calls
    h.picture(nil)
    t.eq(#pic.calls, n, "down, and told down again")
end

T["arrow picture: an odd picture is taken as none"] = function(t)
    local h, holder = arrow()
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    h.picture({})
    h.picture(true)
    h.picture("")
    h.picture(0)
    t.eq(#extra(holder), 0)
end

T["arrow picture: a client with no mask still shows the picture"] = function(t)
    local h, holder = arrow(true)
    if type(h.picture) ~= "function" then return t.ok(false, "no h.picture") end
    h.picture(136222)
    t.ok(given(holder, 136222) ~= nil)
end

T["arrow picture: the fake records what it was given"] = function(t)
    local h = ns.make.fakeClient().arrow({})
    if type(h.picture) ~= "function" then return t.ok(false, "no fake h.picture") end
    t.eq(h.pictureIs, nil)
    h.picture(7)
    t.eq(h.pictureIs, 7)
    h.picture(nil)
    t.eq(h.pictureIs, nil)
end

return T
