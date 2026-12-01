-- The minimap pin's hover words (A2-23 and A1-14; Lazy's N1 on a114): the
-- real handle had no h.info, so UI/MinimapPin's Pin.Info told nobody and
-- the pin said nothing under the pointer. On the real boundary with a
-- stand-in for the client's globals, and on the fake. No game client is
-- involved; every call is a first guess not seen in game.
-- Red before the code: h.info was nil on both handles.
local _, ns = ...

local function mapEnv(opts)
    opts = opts or {}
    local env = { frames = {} }
    env.Minimap = {}
    function env.Minimap:GetFrameLevel() return 3 end
    function env.CreateFrame(kind, name, parent)
        local f = { kind = kind, name = name, parent = parent, shown = true, scripts = {}, mouse = nil }
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        function f:SetSize(w, h) self.w, self.h = w, h end
        function f:EnableMouse(on) self.mouse = on end
        function f:SetScript(name2, fn) self.scripts[name2] = fn end
        function f:ClearAllPoints() self.point = nil end
        function f:SetPoint(...) self.point = { ... } end
        function f:SetAlpha(a) self.alpha = a end
        function f:SetFrameLevel(n) self.level = n end
        function f:CreateTexture()
            local x = {}
            function x:SetAllPoints() end
            function x:SetTexture() return true end
            function x:SetVertexColor() end
            return x
        end
        env.frames[#env.frames + 1] = f
        return f
    end
    if not opts.noTip then
        local tip = { lines = {}, shown = false, owner = nil }
        function tip:SetOwner(owner, anchor) self.owner, self.anchor = owner, anchor end
        function tip:ClearLines() self.lines = {} end
        function tip:AddLine(text, r, g, b) self.lines[#self.lines + 1] = { text, r, g, b } end
        function tip:Show() self.shown = true end
        function tip:Hide() self.shown = false; self.owner = nil end
        function tip:IsOwned(f) return self.owner == f end
        env.GameTooltip = tip
    end
    return env
end

return {
    ["client minimap pin info: no words, no mouse; words take the mouse and show on hover"] = function(t)
        local env = mapEnv()
        local h = ns.make.client(env).minimapPin({ size = 12 })
        if type(h.info) ~= "function" then return t.ok(false, "no h.info") end
        local f = env.frames[1]
        t.eq(f.mouse, false, "a pin with no words lets the minimap have the click")
        h.info("corpse", "Your corpse")
        t.eq(f.mouse, true, "a pin with words takes the pointer")
        t.eq(type(f.scripts.OnEnter), "function")
        t.eq(type(f.scripts.OnLeave), "function")
        f.scripts.OnEnter(f)
        local tip = env.GameTooltip
        t.ok(tip.owner == f, "the tooltip is the pin's")
        t.eq(tip.shown, true)
        t.eq(#tip.lines, 1)
        t.eq(tip.lines[1][1], "Your corpse")
        f.scripts.OnLeave(f)
        t.eq(tip.shown, false, "gone when the pointer leaves")
    end,

    ["client minimap pin info: new words while hovered redraw; the last words win"] = function(t)
        local env = mapEnv()
        local h = ns.make.client(env).minimapPin({ size = 12 })
        if type(h.info) ~= "function" then return t.ok(false, "no h.info") end
        local f = env.frames[1]
        h.info("quest", "Kill Boars")
        f.scripts.OnEnter(f)
        h.info("vendor", "Sell junk")
        t.eq(env.GameTooltip.lines[1][1], "Sell junk", "the open tooltip follows the words")
        t.eq(#env.GameTooltip.lines, 1)
    end,

    ["client minimap pin info: nil or empty words clear; the mouse goes back and the tip goes"] = function(t)
        local env = mapEnv()
        local h = ns.make.client(env).minimapPin({ size = 12 })
        if type(h.info) ~= "function" then return t.ok(false, "no h.info") end
        local f = env.frames[1]
        h.info("quest", "Kill Boars")
        f.scripts.OnEnter(f)
        h.info(nil, nil)
        t.eq(f.mouse, false)
        t.eq(env.GameTooltip.shown, false)
        f.scripts.OnEnter(f)
        t.eq(env.GameTooltip.shown, false, "nothing to say, nothing shown")
        h.info("quest", "")
        t.eq(f.mouse, false, "empty words are no words")
    end,

    ["client minimap pin info: hiding the pin takes its tooltip; another frame's tip is left"] = function(t)
        local env = mapEnv()
        local h = ns.make.client(env).minimapPin({ size = 12 })
        if type(h.info) ~= "function" then return t.ok(false, "no h.info") end
        local f = env.frames[1]
        local tip = env.GameTooltip
        h.info("quest", "Kill Boars")
        f.scripts.OnEnter(f)
        h.hide()
        t.eq(tip.shown, false, "a hidden pin leaves no tooltip behind")
        f.scripts.OnEnter(f)
        tip.owner = {}
        f.scripts.OnLeave(f)
        t.eq(tip.shown, true, "a tooltip another frame took is not ours to hide")
    end,

    ["client minimap pin info: a soft cloud never takes the mouse; no tooltip is no error"] = function(t)
        local env = mapEnv()
        local h = ns.make.client(env).minimapPin({ size = 40, soft = true })
        if type(h.info) ~= "function" then return t.ok(false, "no h.info") end
        h.info("quest", "Kill Boars")
        t.eq(env.frames[1].mouse, false, "the cloud sits under everything and says nothing")
        local bare = mapEnv({ noTip = true })
        local h2 = ns.make.client(bare).minimapPin({ size = 12 })
        h2.info("quest", "Kill Boars")
        bare.frames[1].scripts.OnEnter(bare.frames[1])
        h2.hide()
        t.ok(true, "no GameTooltip: nothing breaks")
    end,

    ["fake minimap pin info: the words are recorded as the real handle takes them"] = function(t)
        local c = ns.make.fakeClient({})
        local h = c.minimapPin({ size = 12 })
        if type(h.info) ~= "function" then return t.ok(false, "no h.info") end
        h.info("corpse", "Your corpse")
        t.eq(h.infoSet, { kind = "corpse", label = "Your corpse" })
        t.eq(h.infos, 1)
        h.info(nil, nil)
        t.eq(h.infoSet, nil, "cleared")
        t.eq(h.infos, 2)
    end,
}
