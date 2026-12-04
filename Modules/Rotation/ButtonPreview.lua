-------------------------------------------------------------------------------
-- Flow - Rotation/ButtonPreview.lua
-- Hold Ctrl: all your Flow buttons, as they are (0.35.577; real ones since 0.35.584).
--
-- "It'd be nice if there was a way to pull up the Flow easy buttons ...
-- holds Control ... drag and drop wherever." Then (0.35.584): "Control is
-- actually a modifier, and so the user will be using that to cast. And so
-- showing this like movement mode where everything's kind of mock is not
-- ideal ... show them actual ... with the real spells that they can cast
-- right now ... if they let go, after a few seconds it just fades away, maybe
-- 2 or 3 seconds."
--
-- Out of a fight, while you hold Ctrl, every Flow button shows, even one
-- hidden because it has nothing to do now: the target button with what its
-- key casts at the pull, the self button with its next buff. They're the real
-- buttons (Ctrl + their key casts as always; Ctrl + drag moves them). Let go
-- and a button with nothing to do goes again after PV.LINGER seconds.
-- Flow Settings, General and Appearance turns it off.
-------------------------------------------------------------------------------

local _, ns = ...
local PV = {}
ns.buttonPreview = PV

PV.LINGER = 2.5   -- seconds the buttons stay after you let go of Ctrl

function PV.On() return not (ns.db and ns.db.buttonsPreview == false) end

-- Pure: are the buttons shown? down: Ctrl is held; upFor: seconds since you let go (nil: not let go).
function PV.Showing(down, upFor)
    if down then return true end
    return upFor ~= nil and upFor < PV.LINGER
end

-- What button 1 shows while it would be hidden: what its key casts at the pull.
function PV.TargetStep()
    local E = ns.rotation
    local def = E and E.Definition and E:Definition()
    local ok, spell = pcall(function() return def and def.pullLock and def.pullLock(nil, E) end)
    if not (ok and spell) then return nil end
    return { spell = spell, kind = "damage", reason = "What your key casts at the pull (shown while you hold Ctrl)", preview = true }
end

PV.active = false
local upFor
local function begin()
    PV.active = true
    -- The secure buttons hidden with nothing to do: shown (out of a fight only), and their move handles.
    local J = ns.buttons
    local count = J and J.Count() or 1
    local main = _G.FlowCastButton
    if main and not main:IsShown() then main:Show() end
    local selfBtn = _G.FlowBuffButton
    if count >= 2 and selfBtn and not selfBtn:IsShown() and ns.buffButton and ns.buffButton.On and ns.buffButton.On() then selfBtn:Show() end
    if ns.RefreshMoveHandles then pcall(ns.RefreshMoveHandles) end
end
local function finish()
    PV.active = false
    upFor = nil
    -- (Their own ticks hide the ones with nothing to do: Cast.lua, Display.lua, BuffButton.lua.)
end
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, dt)
    if InCombatLockdown() then
        if PV.active then finish() end
        return
    end
    local down = PV.On() and ns.MoveKeyDown and ns.MoveKeyDown()
    if down then
        upFor = nil
        if not PV.active then begin() end
    elseif PV.active then
        upFor = (upFor or 0) + dt
        if not PV.Showing(false, upFor) then finish() end
    end
end)
PV._Begin, PV._Finish = begin, finish   -- (tests)

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "general.windows", window = "buttons", label = "Hold Ctrl: show all your Flow buttons",
        note = "(even one with nothing to do now; Ctrl + drag moves it)",
        tip = "Out of a fight, while you hold Ctrl every Flow button shows, the real ones: the target button with what its key casts at the pull, "
            .. "the self button with its next buff. Ctrl + drag moves a button, Ctrl + wheel sizes it. Let go and a button with nothing to do goes again a moment later.",
        get = function() return PV.On() end,
        set = function(on) ns.db.buttonsPreview = on and true or false end }
end
