-------------------------------------------------------------------------------
-- Flow - Rotation/HealthFade.lua
-- A healing suggestion shows only when you're at 90% health or less (0.35.517).
--
-- "I don't want it to suggest using a bandage or really any healing thing if
-- I'm over 90% health."
--
-- On this game Flow can't do that by looking: your health is hidden from
-- add-ons ("HIDDEN (secret)" in /flow api), so Flow only has its own guess
-- from how long you were hit, and that guess can say "hurt" while your bar is
-- nearly full. What the game does allow is to hand it a rule and let IT
-- look: a curve from your health to a number, given straight to a picture's
-- alpha. Flow never learns the number. So: the picture of a healing
-- suggestion is drawn by the game at full strength at or under 90% health
-- and not at all above it.
--
-- The suggestion is still chosen by Flow's guess (the button is still
-- there, and pressing it still heals); above 90% you just don't see it.
-- Whether this game has those calls isn't known from outside it: each step
-- is tried once and what happened is kept for /flow healthfade (the
-- diagnostics). If it can't be done, nothing changes.
-------------------------------------------------------------------------------

local _, ns = ...
local HF = {}
ns.healthFade = HF

HF.ABOVE = 0.9          -- no healing suggestion shows above this share of your health
HF.state = "not tried yet"
HF.applied, HF.failed = 0, 0

function HF.On() return not (ns.db and ns.db.rotation and ns.db.rotation.healthFade == false) end

-- Pure: the curve's points: 1 (shown) up to `above`, 0 (not shown) past it.
function HF.Points(above)
    above = above or HF.ABOVE
    return { { 0, 1 }, { above, 1 }, { above + 0.001, 0 }, { 1, 0 } }
end

-- Pure: is this suggestion a healing one that should hide when you're nearly
-- full? A bandage, food, or a heal Flow suggests; not the heal that only
-- stands ready on the self button, and not an emergency (a healthstone).
function HF.Wants(s)
    if type(s) ~= "table" or s.standby then return false end
    return s.kind == "heal" or s.kind == "food" or s.bandage == true
end

local curve   -- nil: not tried; false: can't be made
local function build()
    if curve ~= nil then return curve or nil end
    curve = false
    local CU = _G.C_CurveUtil
    if not (CU and CU.CreateCurve) then HF.state = "this game has no curves (C_CurveUtil.CreateCurve)" return nil end
    if not UnitHealthPercent then HF.state = "this game has no UnitHealthPercent" return nil end
    local ok, made = pcall(function()
        local cv = CU.CreateCurve()
        local step = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step
        if cv.SetType and step then cv:SetType(step) end
        for _, pt in ipairs(HF.Points()) do cv:AddPoint(pt[1], pt[2]) end
        return cv
    end)
    if ok and made then
        curve, HF.state = made, "the curve is made"
    else
        HF.state = "the curve couldn't be made: " .. tostring(made)
    end
    return curve or nil
end

-- Puts the rule on a picture (want = true), or takes it off. -> the game took it
function HF.Apply(region, want)
    if not region then return false end
    if not (want and HF.On()) then
        if region.flowHealthFade then
            region.flowHealthFade = nil
            pcall(region.SetAlpha, region, 1)
        end
        return false
    end
    local cv = build()
    if not cv then
        -- (0.35.575) No fade to be had (refused once, or never made): a picture faded before is
        -- shown again, not left see-through (a refusal part-way through left the icon at 0).
        if region.flowHealthFade then
            region.flowHealthFade = nil
            pcall(region.SetAlpha, region, 1)
        end
        return false
    end
    local ok, err = pcall(function()
        region:SetAlpha(UnitHealthPercent("player", true, cv))
    end)
    if ok then
        region.flowHealthFade = true
        HF.applied = HF.applied + 1
        if HF.applied == 1 then HF.state = "working: the game draws a healing suggestion by your health" end
    else
        HF.failed = HF.failed + 1
        HF.state = "the game refused it: " .. tostring(err)
        -- (Once refused, not asked again this session: back to always shown.)
        curve = false
        pcall(region.SetAlpha, region, 1)
        region.flowHealthFade = nil
    end
    return ok
end

-- (0.35.518: "I keep getting these solid color easy buttons." The rule
-- worked, and hid only the picture: what was left was the button's blue
-- ground, its name and its sparks. Now every part of the suggestion wears
-- the rule: the picture, its ground or edge, its name and its key.)
-- Puts the rule on each of these (or takes it off). -> how many the game took
function HF.ApplyAll(regions, want)
    local n = 0
    for _, r in ipairs(regions or {}) do
        if HF.Apply(r, want) then n = n + 1 end
    end
    return n
end
-- Is the rule in force (the game has taken it at least once and not refused since)?
function HF.Working() return HF.On() and curve ~= nil and curve ~= false and HF.applied > 0 end
-- Pure: do the sparks and the glint show on a button whose suggestion is s?
-- Not on a healing one while the game decides whether it's drawn.
function HF.Extras(s, working)
    return not (working and HF.Wants(s))
end

function HF.Lines()
    return { string.format("healing suggestions hidden above %d%% health: %s; %s; set %d time(s), refused %d",
        HF.ABOVE * 100, HF.On() and "on" or "off", tostring(HF.state), HF.applied, HF.failed),
        "  (Flow can't read your health on this game; the game itself fades the picture. /flow healthfade on | off)" }
end
ns.commands.healthfade = function(arg)
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    if arg == "on" or arg == "off" then
        ns.db.rotation = ns.db.rotation or {}
        ns.db.rotation.healthFade = (arg == "on")
    end
    for i, l in ipairs(HF.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
end
if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck({
        group = "combat.rotation",
        window = "buttons", label = "No healing suggestion above 90% health",
        tip = "A bandage, food or heal Flow suggests is only shown while you're at 90% health or less. Flow can't read your health on this game, "
            .. "so the game itself fades the picture; the button still works.",
        get = function() return HF.On() end,
        set = function(on)
            ns.db.rotation = ns.db.rotation or {}
            ns.db.rotation.healthFade = on and true or false
        end,
    })
end
