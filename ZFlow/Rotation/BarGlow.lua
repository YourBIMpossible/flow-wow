local _, ns = ...

-- The bar glow (FLOW-PARITY D-06, lead section 1156): the spell the
-- rotation suggests glows on the action bar button that holds it, so the
-- player sees which button the suggestion is. Compared with Flow b657e6e5
-- Modules/Rotation/Display.lua: the glow shown on the buttons holding the
-- suggestion :403-412 and put away :381-387; render :814-890 clears it
-- when there is no suggestion or the icon is held back (:816-829) and
-- moves it only when the suggestion changes (:879-887); the buttons are
-- searched out of combat (:301-336, :970, :979). Flow has no setting of
-- its own for the glow: it follows the icon. Colour: Flow's one pulse
-- colour (ns.pulse.COLOR, :408), here Rotation/Pulse.lua P.COLOR.
--
-- It only looks: the client's c.glowSpellButton draws a frame of ours over
-- the button. Nothing is cast, pressed or bound.
--
-- The glow is shown while "Suggest the next spell" (D.SETTING) is on, the
-- driver suggests a spell, and the rotation icon is not held back (a new
-- player's stage, UI/Reveal.lua; a pet battle or a vehicle, as
-- UI/RotationIcon.lua). Otherwise it is put away.
--
-- A spell on no shown button (the call answers nil) is not asked again
-- every tick: it is asked again when the suggestion changes, the bars
-- change, or a fight ends (in a fight the client makes no new glow).
--
--   B.Spell(view, on, held) -> spell name or nil   pure
--   B.Declare(k) -> api;  api.glowing() the spell glowing now, or nil
--
-- Not tested in game: c.glowSpellButton's game names are first guesses.

ns.BarGlow = {}
local B = ns.BarGlow

local D = ns.RotationDriver

B.NAME = "barGlow"
B.COLOR = ns.Pulse.COLOR
-- The bars may hold the spell now, or a glow can be made now.
B.AGAIN = { "ACTIONBAR_SLOT_CHANGED", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD" }

function B.Spell(view, on, held)
    if on ~= true or held == true then return nil end
    if type(view) ~= "table" or type(view.suggestion) ~= "table" then return nil end
    local spell = view.suggestion.spell
    if type(spell) ~= "string" or spell == "" then return nil end
    return spell
end

local function says(client, name)
    local fn = client[name]
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn)
    return ok and v == true
end

function B.Declare(k)
    local api = {}
    local shown = nil   -- the spell glowing now
    local missed = nil  -- the spell last asked that glowed on no button
    local said = false
    function api.glowing() return shown end

    k:Module({
        name = B.NAME,
        needs = { "client", "bus", D.NAME },
        provides = { Glowing = api.glowing },
        start = function(ctx)
            local client = ctx.client

            local function call(spell)
                if type(client.glowSpellButton) ~= "function" then
                    if not said then
                        said = true
                        k.problems:add(B.NAME, "client", "the client has no bar glow; no button glows")
                    end
                    return nil
                end
                local ok, n
                if spell == nil then
                    ok, n = pcall(client.glowSpellButton, nil)
                else
                    ok, n = pcall(client.glowSpellButton, spell, B.COLOR)
                end
                if ok then return n end
                return nil
            end

            local function held()
                local R = ns.Reveal
                if type(R) == "table" and type(R.Open) == "function" and R.Open(k, "icon") == false then
                    return true
                end
                return says(client, "petBattle") or says(client, "vehicle")
            end

            ctx.bus:on(B.NAME, D.EVENT, function(view)
                local spell = B.Spell(view, k.settings:get(D.SETTING) == true, held())
                if spell == nil then
                    missed = nil
                    if shown ~= nil then
                        shown = nil
                        call(nil)
                    end
                    return
                end
                if spell == shown or spell == missed then return end
                local n = call(spell)
                -- A call puts the glows before it away, so a miss leaves none.
                if type(n) == "number" and n > 0 then
                    shown, missed = spell, nil
                else
                    shown, missed = nil, spell
                end
            end)
            for _, event in ipairs(B.AGAIN) do
                ctx.bus:on(B.NAME, event, function() missed = nil end)
            end
        end,
    })
    return api
end

ns.barGlow = B.Declare(ns)
