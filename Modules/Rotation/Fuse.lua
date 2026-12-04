-------------------------------------------------------------------------------
-- Flow - Rotation/Fuse.lua
-- A sparkle that runs round the target button while its spell is ready
-- (0.35.488).
--
-- "I see that animation pop up every now and then that goes around the
-- icons, and I like it. It makes me want to do something like a glittering
-- that kind of moves around it, or like a sparkle, or maybe a fuse. Kind of
-- like that more magical look."
--
-- Three small sparks chase each other round the edge of the target button's
-- picture, the first the brightest, like a fuse burning round it. They mean
-- one thing: what the button shows can be pressed now. So they're there only
-- while the spell isn't greyed out (enough mana, rage or energy, usable), your
-- target isn't out of range (then the red flash shows instead) and Flow isn't
-- holding the spell back. Flow Settings, Your easy key, turns them off.
-------------------------------------------------------------------------------

local _, ns = ...
local F = {}
ns.fuse = F

F.PERIOD = 1.8                      -- seconds for one lap (the target button)
-- The self button's lap is longer (0.35.521): "The sparkle going around the
-- easy button should be at a different speed, so that way they don't align
-- or sync up." At the same speed the two kept the same step for good; at
-- 1.8 and 2.3 seconds one gains on the other, and they only meet again
-- after about 40 seconds.
F.SELF_PERIOD = 2.3
-- Pure: seconds for one lap of a button's sparks.
function F.PeriodFor(isSelf) return isSelf and F.SELF_PERIOD or F.PERIOD end
F.SPARKS = { { 0, 18, 1 }, { 0.045, 13, 0.6 }, { 0.09, 9, 0.35 } }   -- how far behind the first (of a lap), size, brightness
F.COLOR = { 1, 0.9, 0.55 }
F.TEXTURE = "Interface\\Cooldown\\star4"

function F.On() return not (ns.db and ns.db.settings and ns.db.settings.fuse == false) end

-- Pure: a point on the edge of a w x h box, `phase` (0..1) of the way round
-- from the top left corner, clockwise. -> x (from the left), y (down from the top)
function F.Point(phase, w, h)
    phase = (phase or 0) % 1
    local d = phase * 2 * (w + h)
    if d <= w then return d, 0 end
    d = d - w
    if d <= h then return w, d end
    d = d - h
    if d <= w then return w - d, h end
    return 0, h - (d - w)
end

-- The two buttons (0.35.517). "The little sparkles ... are synchronized ...
-- the one on the bottom goes clockwise, and I was thinking when it's docked
-- the top one should go counterclockwise. Then they kind of run together at
-- the bottom, and then one goes up, one goes down."
--   docked: the target button's sparks go counterclockwise, starting along
--     its bottom edge while the self button's go clockwise along its top
--     edge, the edge they share: side by side there, then apart.
--   not docked: both clockwise, the self button's half a lap behind, so the
--     two never sit at the same corner.
-- Pure: a point going the other way round: up the right side from the bottom.
function F.PointBack(phase, w, h)
    local x, y = F.Point(phase, w, h)
    return x, h - y
end
-- Pure: which way and how far behind a button's sparks run.
--   isSelf: the self button's; docked: the two are joined
--   -> back (counterclockwise), shift (of a lap)
function F.Lane(isSelf, docked)
    if docked then return not isSelf, 0 end
    return false, isSelf and 0.5 or 0
end

-- Pure: how far round the first spark is at a moment.
function F.Phase(now, period)
    period = period or F.PERIOD
    return ((now or 0) % period) / period
end

-- Pure: do the sparks run? tint: the picture's ("grey", "red" or nil: as it
-- is); far: out of range; kind: the suggestion's.
function F.Shows(tint, far, kind, on)
    if on == false then return false end
    return tint == nil and far ~= true and kind ~= "held"
end

-- loose: for a secure button (the self button, 0.35.505: "the sparkle on the
-- target easy button looks great, make the self one use the same thing").
-- Nothing is added to a secure button itself: the sparks' frame is the
-- screen's, pinned to the button, and follows it (shown, strata, alpha). It
-- isn't made in a fight (nil then: the sparks start after it).
local function build(icon, loose)
    if loose and InCombatLockdown and InCombatLockdown() then return nil end
    local f = CreateFrame("Frame", nil, loose and UIParent or icon)
    f:SetAllPoints(icon)
    if loose then
        f.host = icon
        f:EnableMouse(false)
    else
        f:SetFrameLevel((icon.cd and icon.cd:GetFrameLevel() or icon:GetFrameLevel()) + 1)
    end
    f.sparks = {}
    for i, sp in ipairs(F.SPARKS) do
        local t = f:CreateTexture(nil, "OVERLAY")
        t:SetTexture(F.TEXTURE)
        t:SetBlendMode("ADD")
        t:SetVertexColor(F.COLOR[1], F.COLOR[2], F.COLOR[3], sp[3])
        t:SetSize(sp[2], sp[2])
        f.sparks[i] = t
    end
    f:SetScript("OnUpdate", function(self) F.Place(self, GetTime()) end)
    f:Hide()
    icon.fuse = f
    return f
end

-- Puts the sparks where they are at `now`.
function F.Place(f, now)
    -- (A loose one follows its button: gone when it's gone, as faint as it is, just above it.)
    local host = f.host
    if host then
        if not host:IsVisible() then f:Hide() return end
        if f.strata ~= host:GetFrameStrata() then f.strata = host:GetFrameStrata(); f:SetFrameStrata(f.strata) end
        local level = host:GetFrameLevel() + 9
        if f.level ~= level then f.level = level; f:SetFrameLevel(level) end
        local alpha = host:GetAlpha()
        if f.alpha ~= alpha then f.alpha = alpha; f:SetAlpha(alpha) end
    end
    local w, h = f:GetWidth(), f:GetHeight()
    if not (w and h) or w <= 0 or h <= 0 then return end
    local BB = ns.buffButton
    local back, shift = F.Lane(f.host ~= nil, BB ~= nil and BB.Docked ~= nil and BB.Docked() and true or false)
    local phase = F.Phase(now, F.PeriodFor(f.host ~= nil)) + shift
    local point = back and F.PointBack or F.Point
    for i, t in ipairs(f.sparks) do
        local x, y = point(phase - F.SPARKS[i][1], w, h)
        t:ClearAllPoints()
        t:SetPoint("CENTER", f, "TOPLEFT", x, -y)
    end
    f.phase = phase
end

-- Brings an icon's sparks up to date. -> are they running?
function ns.PaintFuse(icon, show, loose)
    local f = icon and icon.fuse
    if not (icon and show) then
        if f and f:IsShown() then f:Hide() end
        return false
    end
    f = f or build(icon, loose)
    if not f then return false end
    if not f:IsShown() then
        F.Place(f, GetTime())
        f:Show()
    end
    return true
end

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck({
        group = "combat.rotation",
        window = "buttons", label = "Sparks round the target and self buttons when ready",
        tip = "Three small sparks run round the edge of the target button while what it shows can be pressed now: not greyed out for mana, rage or energy, and your target in range. "
            .. "Out of range, the red flash shows instead. The self button has them while what it shows is worth pressing now (not while it's faded).",
        get = function() return F.On() end,
        set = function(on)
            ns.db.settings = ns.db.settings or {}
            ns.db.settings.fuse = on and true or false
        end,
    })
end
