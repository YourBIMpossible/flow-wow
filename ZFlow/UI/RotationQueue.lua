local _, ns = ...

-- The modifier deck (S13): chained off the Flow button, one small
-- icon for each modifier + the key (Shift, Ctrl, Alt, Ctrl + Shift)
-- with the spell that press casts in the form you are in. The one whose
-- modifier is down is edged green; the one that casts what is suggested
-- is edged gold: hold that modifier. Each icon carries its spell's
-- cooldown sweep and seconds, like the button's face (slice 1).
--
-- The icons are pictures; the clicking is done by secure overlays the
-- client puts on them (named in slice 4's client needs), fed by the
-- same plan the Flow button's key frame holds. The deck itself
-- presses nothing and binds nothing. It is on screen in a fight, with
-- an enemy targeted, or while a modifier is held, and only while
-- "Suggest the next spell" and its own setting are on. A slot whose
-- spell the client gives no texture for is not drawn.
--
-- The deck stands where the Flow button stands, at the button's size:
-- it chained off the rotation icon until the fault 10 restoration
-- retired the icon as a placed window (slice 1); the icon module is
-- still read for what a view suggests (I.Spell).
--
-- The key plan comes from the view the driver emits. In a fight the keys
-- in that view are a refusal with no plan, so the last plan seen is kept.
--
-- Not tested in game: client.slotIcon and client.modifiers are first guesses.
local U = {}
ns.RotationQueue = U

local Q = ns.Queue
local D = ns.RotationDriver
local I = ns.RotationIcon
-- ns.FlowButton and ns.Cooldowns load after this file (manifest
-- order), so they are read where they are used, never upvalued here.

U.NAME = "rotationQueue"
U.SETTING = "rotationQueue.enabled"
U.MOD_EVENT = "MODIFIER_STATE_CHANGED"
U.COLOR = { advised = { 1, 0.82, 0 } }
-- F-23: the held mark is good, the theme's (blue with the colour-blind
-- setting). It is a bare mark on an icon with no room for a word.
U.TONE = { held = "good" }

-- r, g, b of a slot state for this store's setting; nil for no mark.
function U.Colour(state, store)
    local r, g, b = ns.KitTheme.Tone(U.TONE[state], store)
    if r then return r, g, b end
    local c = U.COLOR[state]
    if c == nil then return nil end
    return c[1], c[2], c[3]
end

-- true only when the client has this read and it answers true.
local function says(client, name)
    local fn = client[name]
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn)
    return ok and v == true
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

-- A deck icon's cooldown sweep and seconds, after the face's own
-- contract (slice 1): the sweep while the spell is on its own
-- cooldown, the bare seconds in the middle, both cleared when it is
-- ready; an unreadable cooldown leaves the icon as it was. The
-- handle grows the two calls with the client piece (slice 4's client
-- needs); a handle without them is left alone.
local function slotFace(client, h, name)
    if type(h.spell) ~= "function" then return end
    local CD = ns.Cooldowns
    if type(CD) ~= "table" or type(CD.Text) ~= "function" then return end
    local id = nil
    if type(name) == "string" and name ~= "" and type(client.spellId) == "function" then
        local ok, got = pcall(client.spellId, name)
        if ok and type(got) == "number" then id = got end
    end
    if id == nil then
        pcall(h.spell, nil)
        if type(h.seconds) == "function" then pcall(h.seconds, nil) end
        return
    end
    if type(client.spellCooldown) ~= "function" then return end
    local ok, on = pcall(client.spellCooldown, id)
    if not ok then return end
    if on == true then
        pcall(h.spell, id)
        if type(h.seconds) == "function" then
            local left = nil
            if type(client.spellCooldownLeft) == "function" then
                local okL, got = pcall(client.spellCooldownLeft, id)
                if okL then left = got end
            end
            pcall(h.seconds, CD.Text(left))
        end
    elseif on == false then
        pcall(h.spell, nil)
        if type(h.seconds) == "function" then pcall(h.seconds, nil) end
    end
end

function U.Declare(k)
    local slots
    local api = {}
    function api.handles() return slots end

    local function hideAll()
        if not slots then return end
        for _, h in ipairs(slots) do
            h.setTexture(nil)
            h.mark(nil)
            h.show(false)
        end
    end

    k:Module({
        name = U.NAME,
        needs = { "client", "store", "bus", D.NAME, I.NAME },
        settings = { {
            key = U.SETTING, scope = "account", type = "bool", default = true,
            label = "Click the icons beside the Flow button to cast",
            help = "Small icons chained off the Flow button: what Shift, Ctrl, Alt and Ctrl + Shift with your Flow key cast, each with its cooldown sweep and seconds. Click an icon to cast its spell, or hold its modifier with the Flow key. The advised one is edged gold, the held one green. Off, the icons go away.",
            group = "combat.rotation", synonyms = { "rotation", "modifier", "shift", "ctrl", "alt", "icons", "click", "deck", "cast" },
        } },
        start = function(ctx)
            local client = ctx.client
            local FB = ns.FlowButton
            local plan, stealthForm, lastView, placed, side

            if type(client.slotIcon) ~= "function" then
                k.problems:add(U.NAME, "frame", "the client has no slot icon; the modifier queue is not shown")
                return
            end
            local made = {}
            for i, slot in ipairs(Q.ORDER) do
                local h = client.slotIcon({
                    name = ns.id.framePrefix .. "RotationQueue" .. i, size = Q.SIZES[i], label = Q.LABEL[slot],
                })
                if not h then
                    k.problems:add(U.NAME, "frame", "the client made no slot icon; the modifier queue is not shown")
                    return
                end
                made[i] = h
            end
            slots = made
            hideAll()
            if type(client.modifiers) ~= "function" then
                k.problems:add(U.NAME, "modifiers",
                    "the client has no modifier read; the held modifier is not marked")
            end

            local function held()
                if type(client.modifiers) ~= "function" then return nil end
                local ok, ctrl, shift, alt = pcall(client.modifiers)
                if not ok then return nil end
                return Q.HeldMod(ctrl, shift, alt)
            end
            local function form(snapshot)
                if type(snapshot.form) == "number" then return snapshot.form end
                if type(client.form) ~= "function" then return nil end
                local ok, n = pcall(client.form)
                return ok and type(n) == "number" and n or nil
            end
            -- The Flow button's own size: its saved scale, else the
            -- one-time import's, else 1 — the same reading the button
            -- itself makes (Rotation/FlowButton.lua's flowScale).
            local function buttonSize()
                local St = nil
                if type(ns.Import) == "table" then St = ns.Import.Stored end
                local scale = nil
                if type(St) == "table" then
                    scale = St.Scale(k.settings:get(FB.SCALE))
                    if scale == nil then
                        local ok, layout = pcall(ctx.store.get, ctx.store, "account", "layout")
                        if ok then scale = St.RotationScale(layout) end
                    end
                end
                if scale == nil then scale = 1 end
                return math.floor(FB.SIZE * scale + 0.5)
            end
            -- Where the Flow button stands: where the player left it,
            -- else its default. Also the screen size, or nils when not
            -- known.
            local function buttonPoint()
                local w, h
                if type(client.screen) == "function" then
                    local ok, sw, sh = pcall(client.screen)
                    if ok then w, h = sw, sh end
                end
                local St = nil
                if type(ns.Import) == "table" then St = ns.Import.Stored end
                local saved = nil
                if type(St) == "table" then saved = St.Point(k.settings:get(FB.LAYOUT)) end
                local size = buttonSize()
                local point = ns.Nav.ClampPoint(saved, size, w, h)
                    or ns.Nav.ClampPoint(FB.DEFAULT_POINT, size, w, h)
                    or FB.DEFAULT_POINT
                return point, w, h
            end
            -- Puts the slots beside the Flow button; only when the
            -- button or its size has moved. In a fight the side they
            -- run to stays the one they had (as Flow froze it): they
            -- do not jump across the button mid-fight. A run that
            -- would leave the screen goes to the other side, and each
            -- slot is kept on the screen.
            local function place(inCombat)
                local point, w, h = buttonPoint()
                local size = buttonSize()
                if not (inCombat == true and side) then side = Q.Side(point, size, w) end
                side = Q.FitSide(point, size, side, w)
                local mark = table.concat({ tostring(point[1]), tostring(point[2]),
                    tostring(point[3]), tostring(point[4]), tostring(size), side, tostring(w), tostring(h) }, "|")
                if mark == placed then return true end
                local points = Q.Clamp(Q.Place(point, size, side), w, h)
                if not points then return false end
                for i, slot in ipairs(slots) do slot.place(points[i]) end
                placed = mark
                return true
            end

            local function draw(view)
                lastView = view
                if type(view) ~= "table" then
                    plan, stealthForm = nil, nil
                    hideAll()
                    return
                end
                if type(view.keys) == "table" and type(view.keys.plan) == "table" then
                    plan, stealthForm = view.keys.plan, view.keys.stealthForm
                end
                if k.settings:get(D.SETTING) ~= true or k.settings:get(U.SETTING) ~= true
                    or says(client, "petBattle") or says(client, "vehicle") then
                    hideAll()
                    return
                end
                local snapshot = type(view.snapshot) == "table" and view.snapshot or {}
                local row = Q.Row(plan, form(snapshot), snapshot.stealthed, stealthForm)
                local mod = held()
                if not row or not Q.Shows(snapshot.inCombat, snapshot.hostile, mod) or not place(snapshot.inCombat) then
                    hideAll()
                    return
                end
                for i, e in ipairs(Q.Slots(row, I.Spell(view), mod)) do
                    local h = slots[i]
                    local tex = e.spell and texture(client, e.spell) or nil
                    if tex and h.setTexture(tex) then
                        local r, g, b = nil, nil, nil
                        if e.state then r, g, b = U.Colour(e.state, ctx.store) end
                        if r then h.mark(r, g, b) else h.mark(nil) end
                        slotFace(client, h, e.spell)
                        h.show(true)
                    else
                        h.setTexture(nil)
                        h.mark(nil)
                        slotFace(client, h, nil)
                        h.show(false)
                    end
                end
            end

            ctx.bus:on(U.NAME, D.EVENT, draw)
            -- A modifier pressed or let go between two ticks of the driver:
            -- draw the last view again so the green edge follows the hand.
            client.listen(U.MOD_EVENT, function()
                if not slots then return end
                local ok, err = pcall(draw, lastView)
                if not ok then k.fault(U.NAME, err) end
            end)
        end,
        stop = function()
            hideAll()
        end,
    })
    return api
end

-- The queue of the addon itself: declared when this file loads, made at login.
ns.rotationQueue = U.Declare(ns)
