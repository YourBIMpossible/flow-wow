-- The minimap pin's marks and the minimap strip (A2-23, Twin's need, lead
-- section 1017): h.marks on the minimapPin handle and client.minimapStrip,
-- on the real boundary with a stand-in for the client's globals, and on
-- the fake. No game client is involved; every call is a first guess not
-- seen in game.
local _, ns = ...

local function mapEnv(opts)
    opts = opts or {}
    local env = { frames = {} }
    env.Minimap = {}
    -- The minimap is a frame: it has CreateLine where frames have it.
    if not opts.noLines then
        function env.Minimap:CreateLine() error("the strip draws on its own frame") end
    end
    function env.CreateFrame(kind, name, parent)
        if opts.noFrames then error("no frames") end
        local f = { kind = kind, name = name, parent = parent, shown = true, textures = {}, lines = {} }
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        function f:SetSize(w, h) self.w, self.h = w, h end
        function f:SetAllPoints(to) self.all = to end
        function f:EnableMouse(on) self.mouse = on end
        function f:ClearAllPoints() self.point = nil end
        function f:SetPoint(...) self.point = { ... } end
        function f:SetAlpha(a) self.alpha = a end
        function f:CreateTexture(_, layer)
            local x = { layer = layer, shown = true }
            function x:SetAllPoints() end
            function x:SetTexture(path) self.path = path; return true end
            function x:SetVertexColor(r, g, b, a) self.colour = { r, g, b, a } end
            function x:SetSize(w, h) self.w, self.h = w, h end
            function x:ClearAllPoints() self.point = nil end
            function x:SetPoint(...) self.point = { ... } end
            function x:Show() self.shown = true end
            function x:Hide() self.shown = false end
            self.textures[#self.textures + 1] = x
            return x
        end
        if not opts.noLines then
            function f:CreateLine(_, layer)
                local l = { layer = layer, shown = true }
                function l:SetThickness(n) self.thick = n end
                function l:SetColorTexture(r, g, b, a) self.colour = { r, g, b, a } end
                function l:SetStartPoint(...) self.from = { ... } end
                function l:SetEndPoint(...) self.to = { ... } end
                function l:Show() self.shown = true end
                function l:Hide() self.shown = false end
                self.lines[#self.lines + 1] = l
                return l
            end
        end
        env.frames[#env.frames + 1] = f
        return f
    end
    return env
end

local function shownOf(list)
    local n = 0
    for _, x in ipairs(list) do
        if x.shown then n = n + 1 end
    end
    return n
end

return {
    ["client minimap pin marks: one small disc per point, the dot hidden"] = function(t)
        local env = mapEnv()
        local h = ns.make.client(env).minimapPin({ size = 12, r = 1, g = 1, b = 1 })
        if type(h.marks) ~= "function" then return t.ok(false, "no h.marks") end
        local f = env.frames[1]
        local dot = f.textures[1]
        t.eq(h.marks({ { 6, 0 }, { 0, 6 }, { -6, 0 } }, 3, 0.2, 0.4, 0.6), 3)
        t.eq(dot.shown, false, "the dot gives way to the marks")
        t.eq(#f.textures, 4)
        local m = f.textures[2]
        t.eq({ m.w, m.h }, { 3, 3 })
        t.eq({ m.point[1], m.point[3], m.point[4], m.point[5] }, { "CENTER", "CENTER", 6, 0 })
        t.ok(m.point[2] == f, "from the pin's own middle")
        t.eq({ m.colour[1], m.colour[2], m.colour[3] }, { 0.2, 0.4, 0.6 })
    end,

    ["client minimap pin marks: fewer points hide the spare marks; nil gives the dot back"] = function(t)
        local env = mapEnv()
        local h = ns.make.client(env).minimapPin({ size = 12 })
        if type(h.marks) ~= "function" then return t.ok(false, "no h.marks") end
        local f = env.frames[1]
        h.marks({ { 6, 0 }, { 0, 6 }, { -6, 0 } }, 3, 1, 1, 1)
        t.eq(h.marks({ { 6, 0 } }, 3, 1, 1, 1), 1)
        t.eq(#f.textures, 4, "marks are kept, not made again")
        t.eq(shownOf(f.textures), 1)
        t.eq(h.marks(nil), 0)
        t.eq(f.textures[1].shown, true, "the dot is back")
        t.eq(shownOf(f.textures), 1)
    end,

    ["client minimap pin marks: a point that is not two numbers is left out"] = function(t)
        local env = mapEnv()
        local h = ns.make.client(env).minimapPin({ size = 12 })
        if type(h.marks) ~= "function" then return t.ok(false, "no h.marks") end
        t.eq(h.marks({ { 6, 0 }, { "a", 1 }, { 0 / 0, 1 }, 7 }, 3, 1, 1, 1), 1)
        t.eq(h.marks({}, 3, 1, 1, 1), 0, "no points: the dot stays")
        t.eq(env.frames[1].textures[1].shown, true)
    end,

    ["client minimap strip: nil without a minimap, frames or lines"] = function(t)
        local mk = ns.make.client
        if type(mk(mapEnv()).minimapStrip) ~= "function" then return t.ok(false, "no minimapStrip") end
        t.eq(mk({}).minimapStrip({}), nil)
        t.eq(mk(mapEnv({ noFrames = true })).minimapStrip({}), nil)
        t.eq(mk(mapEnv({ noLines = true })).minimapStrip({}), nil)
    end,

    ["client minimap strip: a client with no lines gets no frame made"] = function(t)
        local env = mapEnv({ noLines = true })
        t.eq(ns.make.client(env).minimapStrip({}), nil)
        t.eq(#env.frames, 0, "no frame left behind")
    end,

    ["client minimap marks and strip: a point at infinity is left out, and 32 points at most"] = function(t)
        local env = mapEnv()
        local c = ns.make.client(env)
        local h = c.minimapPin({ size = 12 })
        local s = c.minimapStrip({})
        if type(h.marks) ~= "function" or s == nil then return t.ok(false, "no marks or strip") end
        local inf = math.huge
        t.eq(h.marks({ { 1, 1 }, { inf, 0 }, { 0, -inf }, { 2, 2 } }, 3, 1, 1, 1), 2, "marks: infinity out")
        t.eq(s.draw({ { 1, 1 }, { inf, 0 }, { 0, -inf }, { 2, 2 } }), 1, "strip: infinity out")
        local many = {}
        for i = 1, 40 do many[i] = { i, i } end
        t.eq(h.marks(many, 3, 1, 1, 1), 32, "marks: 32 at most")
        t.eq(s.draw(many), 31, "strip: 32 points, 31 pieces")
        local fake = ns.make.fakeClient()
        local fh = fake.minimapPin({ size = 12 })
        local fs = fake.minimapStrip({})
        t.eq(fh.marks({ { 1, 1 }, { inf, 0 } }, 3, 1, 1, 1), 1, "fake marks: infinity out")
        t.eq(fh.marks(many, 3, 1, 1, 1), 32, "fake marks: 32 at most")
        t.eq(fs.draw(many), 31, "fake strip: 31 pieces")
        t.eq(fs.draw({ { 1, 1 }, { 0, -inf } }), 0, "fake strip: infinity out")
    end,

    ["client minimap strip: draw joins the points from the minimap's middle; hide hides"] = function(t)
        local env = mapEnv()
        local c = ns.make.client(env)
        if type(c.minimapStrip) ~= "function" then return t.ok(false, "no minimapStrip") end
        local h = c.minimapStrip({ width = 2, r = 0.9, g = 0.8, b = 0.1, alpha = 0.5 })
        local f = env.frames[1]
        t.ok(f.parent == env.Minimap)
        t.eq({ f.shown, f.mouse }, { false, false })
        t.eq(h.draw({ { 0, 0 }, { 10, 0 }, { 10, 20 } }), 2)
        t.eq(f.shown, true)
        local l = f.lines[2]
        t.eq({ l.from[1], l.from[3], l.from[4] }, { "CENTER", 10, 0 })
        t.eq({ l.to[1], l.to[3], l.to[4] }, { "CENTER", 10, 20 })
        t.ok(l.from[2] == f)
        t.eq(l.thick, 2)
        t.eq(l.colour, { 0.9, 0.8, 0.1, 0.5 })
        t.eq(h.draw({ { 0, 0 }, { 5, 5 } }), 1)
        t.eq(#f.lines, 2, "lines are kept, not made again")
        t.eq(shownOf(f.lines), 1)
        h.hide()
        t.eq(f.shown, false)
    end,

    ["client minimap strip: under two good points draws nothing and hides"] = function(t)
        local env = mapEnv()
        local c = ns.make.client(env)
        if type(c.minimapStrip) ~= "function" then return t.ok(false, "no minimapStrip") end
        local h = c.minimapStrip({})
        h.draw({ { 0, 0 }, { 10, 0 } })
        t.eq(h.draw({ { 0, 0 }, { "x", 1 } }), 0)
        t.eq(env.frames[1].shown, false)
        t.eq(h.draw(nil), 0)
    end,

    ["fake client: the pin's marks and the strip are recorded"] = function(t)
        local c = ns.make.fakeClient()
        local h = c.minimapPin({})
        if type(h.marks) ~= "function" or type(c.minimapStrip) ~= "function" then return t.ok(false, "no fake") end
        t.eq(h.marks({ { 1, 2 } }, 3, 1, 1, 1), 1)
        t.eq(h.marksSet.points, { { 1, 2 } })
        t.eq(h.marks(nil), 0)
        t.eq(h.marksSet, nil)
        local s = c.minimapStrip({ width = 2 })
        t.eq(s.draw({ { 0, 0 }, { 1, 1 } }), 1)
        t.eq({ s.shown, #s.points, c.minimapStrips[1] == s }, { true, 2, true })
        s.hide()
        t.eq(s.shown, false)
    end,
}
