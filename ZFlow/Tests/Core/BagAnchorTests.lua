-- FLOW-PARITY C-32 (c), lead section 1135: client.bagAnchor() and the
-- fake's kept bag-redraw callbacks. bagAnchor gives the bag window's place
-- for the keep strip: { frame, l, r, b, t, moneyBottom, bankerTabTop } or
-- nil when no bag window shows. The frames are the ones the bag marks
-- read. First guess, not seen in game on 16001. Red before the code.
local _, ns = ...

local function frame(name, l, r, b, t, shown)
    local f = {}
    function f:IsVisible() return shown ~= false end
    function f:GetEffectiveScale() return 1 end
    function f:GetLeft() return l end
    function f:GetRight() return r end
    function f:GetBottom() return b end
    function f:GetTop() return t end
    function f:GetName() return name end
    function f:GetPoint() return "CENTER" end
    return f
end

local function client(frames)
    local e = { UIParent = frame("UIParent", 0, 1000, 0, 800) }
    for k, v in pairs(frames) do e[k] = v end
    return ns.make.client(e)
end

local T = {}

T["bag anchor: no bag window is nil"] = function(t)
    local c = client({})
    if type(c.bagAnchor) ~= "function" then return t.ok(false, "no c.bagAnchor") end
    t.eq(c.bagAnchor(), nil)
    c = client({ ContainerFrame1 = frame("ContainerFrame1", 1, 2, 3, 4, false) })
    t.eq(c.bagAnchor(), nil, "a hidden backpack")
end

T["bag anchor: the combined bags come before the backpack"] = function(t)
    local c = client({ ContainerFrameCombinedBags = frame("ContainerFrameCombinedBags", 600, 900, 100, 500),
                       ContainerFrame1 = frame("ContainerFrame1", 700, 900, 100, 300) })
    if type(c.bagAnchor) ~= "function" then return t.ok(false, "no c.bagAnchor") end
    t.eq(c.bagAnchor(), { frame = "ContainerFrameCombinedBags", l = 600, r = 900, b = 100, t = 500 })
end

T["bag anchor: the backpack alone, with its money line"] = function(t)
    local bag = frame("ContainerFrame1", 700, 900, 100, 300)
    bag.MoneyFrame = frame("ContainerFrame1MoneyFrame", 710, 890, 104, 120)
    local c = client({ ContainerFrame1 = bag })
    if type(c.bagAnchor) ~= "function" then return t.ok(false, "no c.bagAnchor") end
    t.eq(c.bagAnchor(), { frame = "ContainerFrame1", l = 700, r = 900, b = 100, t = 300, moneyBottom = 104 })
end

T["bag anchor: a hidden or raising money line is left out"] = function(t)
    local bag = frame("ContainerFrame1", 700, 900, 100, 300)
    bag.MoneyFrame = frame("m", 710, 890, 104, 120, false)
    local c = client({ ContainerFrame1 = bag })
    if type(c.bagAnchor) ~= "function" then return t.ok(false, "no c.bagAnchor") end
    t.eq(c.bagAnchor().moneyBottom, nil)
    bag.MoneyFrame = { IsVisible = function() error("no") end }
    t.eq(c.bagAnchor().moneyBottom, nil)
    t.eq(c.bagAnchor().frame, "ContainerFrame1")
end

T["bag anchor: the fake gives what it was set"] = function(t)
    local c = ns.make.fakeClient()
    if type(c.bagAnchor) ~= "function" or type(c.setBagAnchor) ~= "function" then
        return t.ok(false, "no fake bagAnchor")
    end
    t.eq(c.bagAnchor(), nil)
    c.setBagAnchor({ frame = "ContainerFrame1", l = 1, r = 2, b = 3, t = 4, moneyBottom = 5 })
    local got = c.bagAnchor()
    t.eq(got, { frame = "ContainerFrame1", l = 1, r = 2, b = 3, t = 4, moneyBottom = 5 })
    got.l = 99
    t.eq(c.bagAnchor().l, 1, "a copy each time")
    c.setBagAnchor(nil)
    t.eq(c.bagAnchor(), nil)
end

T["bag redraw: the fake keeps every callback and fires them in order"] = function(t)
    local c = ns.make.fakeClient()
    if type(c.fireBagRedraw) ~= "function" then return t.ok(false, "no c.fireBagRedraw") end
    local said = {}
    t.eq(c.onBagRedraw(function() said[#said + 1] = "a" end), true)
    t.eq(c.onBagRedraw(function() said[#said + 1] = "b" end), true)
    t.eq(c.onBagRedraw("x"), nil, "not a function")
    t.eq(c.fireBagRedraw(), 2)
    t.eq(said, { "a", "b" })
end

T["bag redraw: one callback raising does not stop the next"] = function(t)
    local c = ns.make.fakeClient()
    if type(c.fireBagRedraw) ~= "function" then return t.ok(false, "no c.fireBagRedraw") end
    local n = 0
    c.onBagRedraw(function() error("boom") end)
    c.onBagRedraw(function() n = n + 1 end)
    c.fireBagRedraw()
    t.eq(n, 1)
end

return T
