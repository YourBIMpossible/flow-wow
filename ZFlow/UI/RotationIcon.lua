local _, ns = ...

-- The rotation icon's readings (WOW-ROTATION-ICON, G27 core): what the
-- spell the rotation driver suggests is called, how it is marked, and
-- the words that stood under it.
--
-- Fault 10 restoration, slice 1: RETIRED as a placed window. The icon
-- used to stand at its own saved place (rotationIcon.layout) showing
-- the next spell and casting nothing, while the Flow button stood
-- apart from it — two of the "three separate whole buttons" the owner
-- faulted. The suggestion's picture now stands on the Flow button
-- itself as its face (Rotation/FlowButton.lua, FB.FaceSpec), so this
-- module makes no window, reads no place and draws nothing. What
-- stays is the pure readings other modules were already written
-- against: I.Spell, I.Mark, I.Words, I.Caption, I.CooldownText,
-- I.Texture, I.Item, I.NothingToSuggest, I.OnButton, I.Tip — the
-- modifier queue (UI/RotationQueue.lua) reads the place through
-- I.Row until its own slice re-points it at the button. api.handle()
-- answers nil: the two modules that drew on the icon — the cast edge
-- (Rotation/CastEdge.lua) and the pulse (Rotation/Pulse.lua) — draw
-- nothing without it, which for the cast edge changes nothing today:
-- its surface on the icon handle was a client need that never landed
-- outside the test fake.
--
-- Not tested in game.
local I = {}
ns.RotationIcon = I

local D = ns.RotationDriver

I.NAME = "rotationIcon"
I.SETTING = "rotationIcon.layout"
I.PATH = "layout.rotationIcon"
I.SIZE = 48 -- authored
I.DEFAULT_POINT = { "CENTER", "CENTER", 0, -160 } -- authored: below the middle

-- The spell name of a driver view, or nil when it suggests nothing. A kept
-- (stale) view is still the driver's view: the driver says so in its line.
function I.Spell(view)
    if type(view) ~= "table" then return nil end
    local s = view.suggestion
    if type(s) ~= "table" then return nil end
    local spell = s.spell
    if type(spell) ~= "string" or spell == "" then return nil end
    return spell
end

-- Lead section 340: the tooltip lines. fix-button-tooltips (owner
-- 2026-12-02): composed as an ARRAY of short lines, like the buttons'
-- FB.TipLines — the old I.Tip built one sentence ("Rotation icon. Shows
-- the next spell, X; it casts nothing. Click the Flow button to cast.")
-- and the client drew it as one line. The icon carries no move or size
-- help (it never did) and none is added. spell: the spell shown, or nil.
function I.TipLines(spell)
    local lines = { "Rotation icon — the next spell" }
    if type(spell) == "string" and spell ~= "" then
        lines[#lines + 1] = "Next: " .. spell
    end
    lines[#lines + 1] = "It casts nothing; click Flow to cast."
    return lines
end

-- The icon's mark for a driver view: "far" when the suggestion is the
-- out of range step, else nil.
function I.Mark(view)
    if type(view) ~= "table" or type(view.suggestion) ~= "table" then return nil end
    -- Lead section 243: a look-only suggestion (for another player) is
    -- marked, so the player sees the key will not cast it.
    if view.suggestion.look == true then return "look" end
    return view.suggestion.step == "farOpener" and "far" or nil
end

-- P-PARTY: the caption under the icon for a look-only suggestion (for
-- another player, Rotation/Group.lua): "<spell> on <name>", or "<spell>
-- on <party unit>" when no name was read; nil for anything else (no
-- caption). Shown live only: the name is never saved or logged.
function I.Words(view)
    if type(view) ~= "table" then return nil end
    local s = view.suggestion
    if type(s) ~= "table" or s.look ~= true then return nil end
    local spell = I.Spell(view)
    if not spell then return nil end
    local who = s.member
    if type(who) ~= "string" or who == "" then who = s.unit end
    if type(who) ~= "string" or who == "" then return spell end
    return spell .. " on " .. who
end

-- Lead section 409 item 2: true when the Flow button shows this view's
-- spell or item itself (Rotation/FlowButton.lua api.picture), and the icon
-- adds no mark (out of range, or a spell for another player).
function I.OnButton(view)
    if I.Mark(view) ~= nil then return false end
    local fb = ns.flowButton
    if type(fb) ~= "table" or type(fb.picture) ~= "function" then return false end
    local ok, shown = pcall(fb.picture, view)
    if not ok or shown == nil then return false end
    local spell = I.Spell(view)
    if spell ~= nil then
        if shown == spell then return true end
        local A = ns.cast and ns.cast.ATTACK
        return type(A) == "table" and A[shown] == true and A[spell] == true
    end
    local item = I.Item(view)
    return item ~= nil and shown == "item:" .. item
end

-- G27: below this many seconds left the text is not shown, so the global
-- cooldown after every cast does not flash a number under the icon.
I.MIN_LEFT = 1.5

-- The cooldown text for seconds left: "8s" up to a minute, then "2m",
-- rounded up (the spell is not ready at 7.2). nil when left is not a
-- finite number above I.MIN_LEFT.
function I.CooldownText(left)
    if type(left) ~= "number" or left ~= left or left == math.huge or left <= I.MIN_LEFT then return nil end
    if left <= 60 then return math.ceil(left) .. "s" end
    return math.ceil(left / 60) .. "m"
end

-- The Well Fed countdown's line (BuffFood.WellFedView): its own seconds,
-- not a cooldown; a part second counts up.
I.WELL_FED_IN = "Well Fed in %ds"

-- The line under the icon for a view and the suggested spell's seconds
-- left: the look-only words first (I.Words), then the Well Fed countdown,
-- else the cooldown text, else nil.
function I.Caption(view, left)
    local words = I.Words(view)
    if words then return words end
    if type(view) == "table" and type(view.suggestion) == "table"
        and view.suggestion.step == "wellFed" then
        local n = view.suggestion.countdown
        if type(n) ~= "number" or n ~= n or n <= 0 then return nil end
        return I.WELL_FED_IN:format(math.ceil(n))
    end
    if not I.Spell(view) then return nil end
    return I.CooldownText(left)
end

-- The texture the client gives for a spell by name, or nil.

local refused = setmetatable({}, { __mode = "k" })

-- The layout row on kernel k, declared the first time it is asked for; nil
-- when the kernel refused it (asked once, one problem).
function I.Row(k)
    local row = k.settings:row(I.SETTING)
    if row or refused[k] then return row end
    row = k:Setting({
        key = I.SETTING, scope = "account", type = "table", path = I.PATH,
        label = "Rotation icon position", group = "combat.rotation", synonyms = { "rotation", "icon", "position", "move" }, keepOnResetAll = true,
        help = "Where the suggested-spell icon stands. Resetting puts it back.",
    })
    if not row then
        refused[k] = true
        k.problems:add(I.NAME, "row", "the layout row was refused; the icon's place is not kept")
    end
    return row
end

-- Lead section 294: the line said once a session when the icon is on, a
-- fight is under way and there is nothing to suggest, so an empty icon is
-- not a silent one. Only for a real "nothing" (Twin review 17:11, F1): the
-- class pack read, no suggestion, no earlier reading kept after a failed
-- read, and a live enemy targeted. A suggestion whose picture was not read,
-- or no enemy yet, is a missing read or a wait, not "nothing".
I.EMPTY = "next spell: nothing to suggest in this fight yet"
I.EMPTY_HOW = "; the spells this character knows give no suggestion here. Type the slash command with diag to see why."

-- true only when the driver's view says there is nothing to suggest and an
-- enemy is targeted (see I.EMPTY).
function I.NothingToSuggest(client, view)
    if type(view) ~= "table" or view.pack ~= true or view.stale == true then return false end
    if I.Spell(view) ~= nil then return false end
    if type(client) ~= "table" or type(client.target) ~= "function" then return false end
    local ok, tg = pcall(client.target)
    return ok and type(tg) == "table" and tg.exists == true and tg.hostile == true and tg.dead == false
end

-- The texture the client gives for a spell by name, or nil.
local function texture(client, spell)
    if type(client.spellId) ~= "function" or type(client.spellTexture) ~= "function" then return nil end
    local okId, id = pcall(client.spellId, spell)
    if not okId or type(id) ~= "number" then return nil end
    local ok, tex = pcall(client.spellTexture, id)
    if not ok then return nil end
    if type(tex) == "number" and tex > 0 then return tex end
    if type(tex) == "string" and tex ~= "" then return tex end
    return nil
end

-- Section 226 (CF-30): the item id of a driver view that suggests an item
-- (Well Fed food), or nil.
function I.Item(view)
    if type(view) ~= "table" or type(view.suggestion) ~= "table" then return nil end
    local id = view.suggestion.itemId
    if type(id) ~= "number" or id <= 0 or id % 1 ~= 0 then return nil end
    return id
end

-- The icon's texture for a driver view: the spell's, else the item's, as
-- the client gives it; nil when it gives none.
function I.Texture(client, view)
    local spell = I.Spell(view)
    if spell then return texture(client, spell) end
    local item = I.Item(view)
    if not item or type(client.itemTexture) ~= "function" then return nil end
    local ok, tex = pcall(client.itemTexture, item)
    if not ok then return nil end
    if type(tex) == "number" and tex > 0 then return tex end
    if type(tex) == "string" and tex ~= "" then return tex end
    return nil
end

function I.Declare(k)
    local api = {}
    -- Retired (slice 1): there is no window to hand out. The cast edge
    -- and the pulse read this and draw nothing, as they did whenever
    -- the icon had not been made.
    function api.handle() return nil end

    -- The section 294 line, kept: the rotation switched on, in a fight,
    -- an enemy targeted and nothing to suggest says so once a session
    -- instead of staying silent. It was the icon's line; the icon is
    -- gone, the case is not.
    local saidEmpty = false
    k:Module({
        name = I.NAME,
        needs = { "client", "store", "bus", D.NAME },
        -- No window is made and nothing is drawn. The layout row is
        -- still declared: the modifier queue reads the place through
        -- it (UI/RotationQueue.lua mainPoint) until the queue's own
        -- slice re-points it at the Flow button, and a saved place
        -- must keep reading until then.
        start = function(ctx)
            I.Row(k)
            ctx.bus:on(I.NAME, D.EVENT, function(view)
                local client = ctx.client
                if saidEmpty then return end
                if k.settings:get(D.SETTING) ~= true then return end
                if not I.NothingToSuggest(client, view) then return end
                if type(client.inCombat) ~= "function" then return end
                if client.inCombat() ~= true then return end
                if type(client.print) ~= "function" then return end
                saidEmpty = true
                pcall(client.print, ns.id.title .. ": " .. I.EMPTY .. I.EMPTY_HOW)
            end)
        end,
        stop = function() end,
    })
    return api
end

-- The addon's own icon: declared when this file loads, made at login.
ns.rotationIcon = I.Declare(ns)
