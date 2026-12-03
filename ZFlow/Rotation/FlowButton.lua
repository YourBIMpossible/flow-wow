local _, ns = ...
-- The Flow button and the self button (lead section 285 item 2b, sections
-- 294 and 295), as legacy Flow had them (Modules/Rotation/BuffButton.lua and
-- the main cast button): two buttons on the screen the player clicks.
--
--   Flow button  holds what the rotation suggests now (the plain key part of
--                the driver's attributes: type, spell, unit, item). On with
--                "Keep the rotation on one button" (rotation.keyFrame), which
--                is on by default; with the rotation off it shows a question
--                mark and holds nothing.
--   Self button  holds the first buff the class pack wants that is not on
--                you (unit "player"), and, when no buff spell is due, a
--                buff item from the bags. The owner's total rule
--                (2026-12-01 20:04 PST): every buff that can be put on the
--                player stands here in separate layout — buff spells,
--                seals, shouts, shields and forms alike, well-fed food,
--                elixirs, buff potions, stones and oils. The old N15
--                carve-out (seals, shouts, shields, marks and forms stay
--                on the Flow button) is superseded; Hunter's Mark is no
--                exception but a target debuff, never the player's buff.
--                On with buffButton.enabled, OFF by default since the
--                fault 10 restoration (slice 2), as the original has it
--                (SettingsDefaults.lua:40); while it is off, the Flow
--                button's pick includes this button's pick as well.
--
-- Each button casts only on the player's own click, or a key the player
-- binds to it on the settings page (UI/SettingsKeys.lua). Nothing here
-- clicks, binds or casts. Attributes are type "spell" or "item" only, never
-- a macro. Everything is set through ns.KeyFrame, only while the lock reads
-- a plain false; a change in a fight waits and is set after
-- PLAYER_REGEN_ENABLED. The hover tooltip says in short lines what the
-- button holds, or what is missing (fix-button-tooltips, owner
-- 2026-12-02: the one-line form stretched across the whole screen). Section 297 item 5: no art path is named here;
-- the face is the spell or item icon the client reads, or, with nothing to
-- cast or no icon read, a plain panel drawn with colour only
-- (client.buttonFace), so a missing part never stops the button showing.
--
-- Size and place come from the Flow import (Import/Stored.lua): the Flow
-- button at layout.rotation.frame and scale, the self button at the dock
-- scale. Since slice 6 of the fault 10 restoration the block has ONE
-- place — the Flow button's (flowButton.place): the self button stands
-- docked under it, derived from its place, and its own saved place
-- (layout.buffButton.frame, the old selfButton.place) is no longer read.
-- Before slice 6 a saved choice of buffButton.dock won, and with none
-- saved, a self button the player had given a place of its own stayed
-- there (Recovery R1, lead section 564); both readings are retired.
--
-- Lead section 340: three things on screen, each saying what it is in its
-- tooltip. The rotation icon (UI/RotationIcon.lua) shows the next spell and
-- casts nothing; the Flow button casts on a click; the self button is the
-- buff button, for your self buffs. In a fight the Flow button cannot
-- change: its tooltip says what the click casts and, when the rotation now
-- suggests something else, that it changes after the fight. As the fight
-- starts, a Flow button holding the swing takes the fight spell
-- (RotationDriver view.fight). The grip beside the Flow button (the S29
-- move handle, UI/MoveHandle.lua) moves the block, out of a fight; since
-- slice 6 the self button has no grip of its own and follows the Flow
-- button (it once undocked when moved; slice 2 stopped the undock and
-- slice 6 retired its place).
-- Lead section 305 item 1: nothing drags the secure button itself. It acts
-- on the press down (Core/Client.lua clickRow registers AnyUp and
-- AnyDown), so a drag that starts on it would also cast.
--
-- Fault 10 restoration (owner 2026-12-01), slice 1: the section 340
-- structure above is the thing the owner faulted ("three separate whole
-- buttons"), and it is being dismantled slice by slice. In this slice the
-- Flow button's refresh drives a face spec (FB.FaceSpec/FB.FaceSeconds):
-- the held suggestion's name under the face and a kind-coloured edge,
-- with the cooldown sweep and seconds read for the face — the original's
-- form, where the suggestion's picture is the button's face. The word is
-- set through the face handle's word() today; the edge, sweep and
-- seconds wait on the client surface named in the slice's READY (a
-- CLIENT NEED extending c.buttonFace) and are asked for only through
-- guarded calls until it lands. The rotation icon is retired as a
-- placed window in the same slice (UI/RotationIcon.lua keeps its pure
-- readings only).
--
-- Client needs (Core/Client.lua): clickRow, buttonFace, moveHandle,
-- hoverTip, screen.
-- Not tested in game.
local FB = {}
ns.FlowButton = FB

local D = ns.RotationDriver
local K = ns.KeyFrame

FB.NAME = "flowButton"
FB.SETTING = K.SETTING               -- rotation.keyFrame: the Flow button
FB.LABEL = K.LABEL
FB.SELF_SETTING = "buffButton.enabled"
-- D-12 (lead section 704): the self button also holds a buff item (a stone
-- or oil on your weapon, an elixir, scroll or flask) when no self buff
-- spell is due: Rotation/BuffItemPick.lua. On as made, as legacy Flow.
FB.ITEMS = "buffButton.items"
-- Lead section 305 item 4: the imported legacy buffButton.key, key2 and
-- always (Import/FromFlow.lua, kept under settings.buffButton) are not
-- applied. The add-on binds a key only when the player presses Set key on
-- the settings page (keys.flow, keys.self); binding an imported key at
-- load would be the add-on binding by itself. The player sets them again
-- on that page. always is not mapped: section 294 keeps the self button
-- shown even when it holds nothing, which is what always=true did, so
-- always=false (hide when empty) is not offered. Pinned in
-- Tests/E2E/FlowButton.lua. (buffButton.dock is not mapped either
-- since slice 6: the button always stands docked, so there is no
-- dock choice to carry.)
FB.LAYOUT = "flowButton.place"
FB.PATH = "layout.rotation.frame"
-- F2 (lead section 447 item 3): the Flow button's size setting, as Flow
-- itself had it (Modules/MoveHandle.lua at b657e6e5; Cast.lua:457-461).
-- Fault 22 (owner 2026-12-01): the self button takes the same Ctrl +
-- wheel, saved at its own D-11 paths (api.resizeSelf), not this key.
FB.SCALE = "flowButton.scale"
FB.SCALE_PATH = "layout.rotation.scale"
FB.SCALE_STEP = 0.1                  -- Flow's own ns.SCALE_STEP
FB.FRAME = "FlowButton"
FB.SELF_FRAME = "SelfButton"
FB.SIZE = 52                         -- legacy BuffButton.lua BB.SIZE
FB.DOCK_GAP = 17                     -- legacy DOCK_GAP
FB.DEFAULT_POINT = { "CENTER", "CENTER", 0, -270 } -- authored: well under the rotation icon, not beside it
FB.FLOW_NAME = "Flow button"
FB.ITEM_PENDING = "Item not loaded yet."
FB.SELF_NAME = "Buff button, for your self buffs"
-- Lead section 409 item 4: the word under each button, so the two are told
-- apart without hovering.
FB.FLOW_WORD = "Flow"
FB.SELF_WORD = "Buffs"
FB.SELF_LABEL = "Show the self buff button"
FB.PARTS = { "type", "spell", "unit", "item" }

-- The old N15 list (legacy BuffButton.lua:45-60) — seals, shouts,
-- shields, Hunter's Mark and the forms, kept on the Flow button and
-- never on this one — is GONE (owner's total rule, 2026-12-01 20:05
-- PST, over his screenshot of a seal on the Flow button and this
-- button blank). A seal, shout, shield or form suggested for the
-- player is a self buff like any other; Hunter's Mark stays where the
-- rotation puts it because its unit is the target, not the player —
-- the routing's unit reading, not a name list, keeps it back.

-- The self button's pick: the first buff rule of the list for this fight
-- that is wanted (its own when), known and ready. nil: nothing.
-- s: the driver's snapshot; pack: the class pack. skip: what the Flow
-- button holds ({ spell } or nil): lead section 305 item 2, the two
-- buttons never show the same buff, and the Flow button keeps the
-- rotation's suggestion, so the self button passes it by.
-- mode: the layout mode (FB.ModeOf). In separate mode the pick takes
-- every buff rule, seals, shouts, shields and forms included (the
-- owner's total rule); in combined mode — and when no mode is read —
-- the old N15 reading stands and those names are passed by, because
-- combined is unchanged: the buff function lives inside the Flow
-- button there. The names are the old N15 list, kept for that one
-- reading only; routing (FB.IsSelfPick) no longer consults them.
FB.N15_NAMES = { "^Seal of ", " Shout$", " Shield$", "^Hunter's Mark$", "^Bear Form$",
                 "^Dire Bear Form$", "^Cat Form$", "^Moonkin Form$" }

local function n15Name(name)
    for _, pat in ipairs(FB.N15_NAMES) do
        if name:find(pat) then return true end
    end
    return false
end

function FB.SelfPick(s, pack, skip, mode)
    if type(s) ~= "table" or type(pack) ~= "table" then return nil end
    if s.dead ~= false then return nil end
    local R = ns.Rotation
    if type(R) ~= "table" then return nil end
    if R.OutOfFight(s) and s.resting == true then return nil end
    local lists = type(pack.lists) == "table" and pack.lists or {}
    local list = lists.default
    if s.fightType and type(lists[s.fightType]) == "table" then list = lists[s.fightType] end
    if type(list) ~= "table" then return nil end
    local skipSpell = nil
    if type(skip) == "table" and type(skip.spell) == "string" then skipSpell = skip.spell end
    local function heldBack(name)
        if mode == "separate" then return false end
        return n15Name(name)
    end
    for _, rule in ipairs(list) do
        if type(rule) == "table" and rule.kind == "buff" and type(rule.spell) == "string"
            and rule.spell ~= skipSpell and not heldBack(rule.spell) and R.Knows(s, rule.spell) then
            local wants = true
            if type(rule.when) == "function" then
                local ok, got = pcall(rule.when, s)
                wants = ok and got ~= nil and got ~= false
            end
            if wants and R.Ready(s, rule.spell) == true then
                return { spell = rule.spell, unit = "player" }
            end
        end
    end
    return nil
end

-- The Well Fed food offer, read by the button itself (owner,
-- 2026-12-02 ~22:06 PST: food was on the button "just not
-- consistent"). Until now the button saw food only when the rotation
-- chooser surfaced it, and the food step is last in the chooser's
-- order (Choose.lua R.STEPS): any target worked, heal or list step
-- took the chooser's one suggestion and the food vanished until the
-- state changed again. The snapshot already carries the driver's own
-- food read (snapshot.buffFood: the best Well Fed food in your bags
-- for your role, Driver.lua buffFoodOf), so the button asks it
-- directly, under the food step's own guards (Choose.lua steps.food,
-- the same readings): the setting on, out of a fight, your buffs read,
-- not eating or drinking, mounted and flight path known and no, Well
-- Fed not on you. The pick is the snapshot's food or nothing: the
-- same food, every refresh, while those readings stand.
-- FB.FoodPick(s, mode, skip) -> { item = "item:ID" } or nil. In
-- combined mode nil: the Flow button keeps the chooser's food, as
-- agreed (combined is unchanged). skip: what the Flow button holds —
-- the food already there is never offered twice.
function FB.FoodPick(s, mode, skip)
    if mode == "combined" then return nil end
    if type(s) ~= "table" then return nil end
    if s.foodOn == false then return nil end
    local R = ns.Rotation
    if type(R) ~= "table" or not R.OutOfFight(s) then return nil end
    if type(s.buffs) ~= "table" then return nil end
    if type(ns.BuffFood) ~= "table" then return nil end
    if ns.BuffFood.Eating(s.buffs) then return nil end
    if s.onTaxi ~= false then return nil end
    if s.mounted ~= false then return nil end
    if s.buffs[ns.BuffFood.WELL_FED] then return nil end
    local f = s.buffFood
    if type(f) ~= "table" then return nil end
    if type(f.name) ~= "string" or f.name == "" or type(f.item) ~= "number" then return nil end
    if type(skip) == "table" and skip.item == "item:" .. f.item then return nil end
    return { item = "item:" .. f.item }
end

-- The Flow button's pick: the plain key part of the driver's attributes.
function FB.FlowPick(view)
    if type(view) ~= "table" or type(view.attrs) ~= "table" or view.attrs.ok ~= true then return nil end
    local plan = ns.ClickSlots.Plan(view.attrs.button, nil)
    return plan.key
end

-- The layout choice (Step 1's row): the two buttons apart, or the buff
-- function inside the Flow button. The agreed Step 3 pick was never
-- built into the buttons' picks, so in separate mode the driver's food
-- or buff suggestion landed on the Flow button AND the self button
-- picked the same thing again (the fish on both faces, owner
-- screenshots 2026-12-01). FB.Route below is that pick, kept pure.
FB.MODE_SETTING = "flowButton.layout"

-- The layout mode from the setting's value: only "combined" combines
-- (the same reading Cooldowns.ModeOf gives the faces).
function FB.ModeOf(value)
    if value == "combined" then return "combined" end
    return "separate"
end

-- A spell suggestion of this kind belongs on the self button, not the
-- Flow one: food (the chooser's food step, Choose.lua, is an item in
-- practice). A buff SPELL moves too (fault 3 widened, owner
-- 2026-12-01 19:43 PST, superseding the section 305 item 2 reading):
-- his Buffs button stood blank while the Flow button carried his
-- Blessing of Kings, and the self button's own pick passed that buff
-- by (FB.SelfPick's skip), so it showed nowhere as his to cast. A
-- buff for another unit is not a self buff and does not move: the
-- self button casts on the player only.
FB.SELF_KINDS = { food = true }

-- A pick for the self button: a spell of a self kind, an item of a
-- self kind — food is the only self kind (FB.SELF_KINDS) — or a buff
-- spell for the player (kind "buff": Choose.lua's own word for a buff
-- rule's suggestion). An item of any other kind stays on the Flow
-- button: a gear upgrade the rotation suggests is the Flow button's
-- to hold (Tests/E2E/KeyActions.lua), and so is an emergency item; an
-- item whose kind was not read stays too. (The first cut answered
-- true for ANY item and the gear upgrade left the Flow button in
-- separate mode — the lead's send-back.) No name is held back: seals,
-- shouts, shields and forms suggested for the player are buffs and
-- move like the rest (the owner's total rule, 2026-12-01, over the
-- old N15 list); a buff for another unit — Hunter's Mark on the
-- target among them — does not move, by the unit reading below. A
-- profession suggestion is not a buff: the pick code names no such
-- kind today, and any other kind stays on the Flow button by the
-- same reading.
function FB.IsSelfPick(hold, kind)
    if type(hold) ~= "table" then return false end
    if type(kind) ~= "string" then return false end
    if type(hold.item) == "string" then
        return FB.SELF_KINDS[kind] == true
    end
    if type(hold.spell) ~= "string" then return false end
    if kind == "buff" then
        if type(hold.unit) == "string" and hold.unit ~= "player" then return false end
        return true
    end
    return FB.SELF_KINDS[kind] == true
end

-- FB.TrackPick(snapshot, hold) -> true when the hold is the gathering
-- tracking step the Gather module asks for on this snapshot
-- (Rotation/Gather.lua G.Step: Find Minerals or Find Herbs, out of a
-- fight, with that tracking off). The step is a spell suggestion of
-- kind "buff" on the player — the same shape as a buff spell — but it
-- is not a buff, and FB.Route must not move it: routed, it stood on
-- the self button while the rotation icon showed it too (the two
-- buttons holding the tracking at once), and it passed by G.Self's
-- skip, the guard that keeps the offer single. Asked of the Gather
-- module itself on the driver's own snapshot, so the reading cannot
-- drift from the step the chooser took; a snapshot on which Gather
-- asks for nothing — a tracking already on among them — answers
-- false, so a tracking that is on is never the pick.
function FB.TrackPick(snapshot, hold)
    if type(hold) ~= "table" or type(hold.spell) ~= "string" then return false end
    if type(ns.Gather) ~= "table" or type(ns.Gather.Step) ~= "function" then return false end
    local ok, step = pcall(ns.Gather.Step, snapshot)
    if not ok or type(step) ~= "table" then return false end
    return step.spell == hold.spell
end

-- FB.Route(flowHold, kind, mode) -> flow, self: in combined mode the
-- Flow button keeps the pick, as agreed (the buff function is inside
-- it). In separate mode a self pick moves to the self button and the
-- Flow button holds nothing for it; anything else stays on the Flow
-- button. kind: the driver's suggestion kind for the pick, or nil.
function FB.Route(flowHold, kind, mode)
    if mode == "combined" then return flowHold, nil end
    if FB.IsSelfPick(flowHold, kind) then return nil, flowHold end
    return flowHold, nil
end

-- Fault 10 restoration, slice 1: the face goes on the button. The
-- refresh drives a face spec for the Flow button — the suggestion's
-- name under the face and a coloured edge by the suggestion's kind,
-- the original's colours (Modules/Rotation/Display.lua COLORS: damage
-- green, buff light blue, heal gold, emergency bright gold, held
-- grey). Kinds the original names no colour for (food, control) get
-- no edge. The sweep and the seconds are read from the held spell's
-- own cooldown (FB.FaceSeconds) in the bare format the cooldown faces
-- use (ns.Cooldowns.Text, kept from the agreed spec: bare numbers,
-- items sweep only, nothing at the global cooldown).
FB.EDGE = {
    damage = { 0.2, 1.0, 0.2 },
    buff = { 0.35, 0.75, 1.0 },
    heal = { 1.0, 0.8, 0.2 },
    emergency = { 1.0, 0.85, 0.1 },
    held = { 0.55, 0.55, 0.55 },
}

-- FB.FaceSpec(suggestion, hold) -> { name, edge } | nil: the static
-- part of the face for what the button holds. suggestion: the driver
-- suggestion the hold came from, or nil when none was matched to it.
-- name: the spell's name; for an item hold, the suggestion's item
-- name; for a look suggestion (a spell for another player) the name
-- with its target appended, as the original writes it ("Renew on
-- Zeriah"). edge: FB.EDGE[suggestion.kind], or nil.
function FB.FaceSpec(suggestion, hold)
    if type(hold) ~= "table" then return nil end
    local name = nil
    if type(hold.spell) == "string" then name = hold.spell end
    local edge = nil
    if type(suggestion) == "table" then
        if name == nil and type(hold.item) == "string" and type(suggestion.item) == "string" then
            name = suggestion.item
        end
        if type(suggestion.kind) == "string" then
            local c = FB.EDGE[suggestion.kind]
            if type(c) == "table" then edge = c end
        end
        if name ~= nil and type(hold.spell) == "string" and suggestion.look == true then
            local who = suggestion.member
            if type(who) ~= "string" or who == "" then who = suggestion.unit end
            if type(who) == "string" and who ~= "" then name = name .. " on " .. who end
        end
    end
    if name == nil and edge == nil then return nil end
    return { name = name, edge = edge }
end

-- FB.FaceSeconds(client, hold, suggestion) ->
--   { text, sweepKind, sweepId, sweepOn }: the moving part of the
-- face. For a spell hold: sweepKind "spell" and its id (so the client
-- can draw or clear the sweep), sweepOn true when the spell's own
-- cooldown is running (text: the bare seconds left), false when it
-- was read and is ready; sweepOn stays nil when the cooldown could
-- not be read (in a fight the time is hidden: no sweep, no guess).
-- For an item hold: sweepKind "item", never a text (items sweep
-- only). For the food step (the Well Fed countdown, suggestion.step
-- "wellFed"): the countdown stands in the middle instead, in the
-- same bare format, and there is no sweep of its own.
function FB.FaceSeconds(client, hold, suggestion)
    local out = {}
    if type(hold) ~= "table" then return out end
    local CD = ns.Cooldowns
    if type(suggestion) == "table" and suggestion.step == "wellFed"
        and type(suggestion.countdown) == "number" then
        if type(CD) == "table" and type(CD.Text) == "function" then
            out.text = CD.Text(suggestion.countdown)
        end
        return out
    end
    if type(client) ~= "table" then return out end
    if type(hold.spell) == "string" then
        if type(client.spellId) ~= "function" then return out end
        local okId, id = pcall(client.spellId, hold.spell)
        if not okId or type(id) ~= "number" then return out end
        out.sweepKind, out.sweepId = "spell", id
        if type(client.spellCooldown) == "function" and type(client.spellCooldownLeft) == "function" then
            local okC, on = pcall(client.spellCooldown, id)
            if okC and on == true then
                out.sweepOn = true
                local okL, left = pcall(client.spellCooldownLeft, id)
                if okL and type(CD) == "table" and type(CD.Text) == "function" then
                    out.text = CD.Text(left)
                end
            elseif okC and on == false then
                out.sweepOn = false
            end
        end
        return out
    end
    if type(hold.item) == "string" then
        local id = tonumber(hold.item:match("^item:(%d+)$"))
        if id ~= nil then out.sweepKind, out.sweepId = "item", id end
        return out
    end
    return out
end

-- The rows for one button. e: { spell [, unit] } or { item [, targetSlot] }
-- or nil (shown, holding nothing). targetSlot (D-12): 16 or 17, the weapon
-- hand a stone or oil goes on (the secure item type's target-slot).
function FB.Rows(e)
    local kind, spell, unit, item, slot
    if type(e) == "table" then
        if type(e.item) == "string" then
            kind, item = "item", e.item
            if e.targetSlot == 16 or e.targetSlot == 17 then slot = e.targetSlot end
        elseif type(e.spell) == "string" then
            kind, spell = "spell", e.spell
            if type(e.unit) == "string" then unit = e.unit end
        end
    end
    return {
        { attr = "1:type", value = kind },
        { attr = "1:spell", value = spell },
        { attr = "1:unit", value = unit },
        { attr = "1:item", value = item },
        { attr = "1:target-slot", value = slot },
        { attr = "1:shown", value = true },
        { attr = "0:shown", value = true },
    }
end

function FB.Signature(e)
    if e == nil then return "clear" end
    local out = {}
    for _, row in ipairs(FB.Rows(e.hold)) do out[#out + 1] = row.attr .. "=" .. tostring(row.value) end
    return table.concat(out, "|")
end

local function roundSize(scale)
    return math.floor(FB.SIZE * scale + 0.5)
end

-- Where the docked self button stands: under the Flow button at point,
-- centred, DOCK_GAP below its bottom edge, in the same anchor.
-- Parity row D-11 (lead section 712), as Flow's BuffButton.lua (:580-607)
-- and MoveHandle.lua (:10-19, ns.ClampScale): one step of a tenth a notch
-- (delta 1 or -1), kept between 0.5 and 2 to the nearest twentieth
-- (Import/Stored.lua's own SCALE_MIN, SCALE_MAX and SCALE_GRAIN). Pure.
FB.SCALE_STEP = 0.1
function FB.ScaleStep(now, delta)
    local St = ns.Import.Stored
    if type(now) ~= "number" or now ~= now then now = St.SCALE_DEFAULT end
    if type(delta) ~= "number" or delta ~= delta then delta = 0 end
    local s = now + delta * FB.SCALE_STEP
    s = math.floor(s / St.SCALE_GRAIN + 0.5) * St.SCALE_GRAIN
    return math.max(St.SCALE_MIN, math.min(St.SCALE_MAX, s))
end

function FB.DockPoint(point, flowSize, selfSize)
    if type(point) ~= "table" or type(point[1]) ~= "string" then return nil end
    local x, y = point[3], point[4]
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    local a = point[1]
    if a:find("TOP", 1, true) then
        y = y - flowSize - FB.DOCK_GAP
    elseif a:find("BOTTOM", 1, true) then
        y = y - FB.DOCK_GAP - selfSize
    else
        y = y - flowSize / 2 - FB.DOCK_GAP - selfSize / 2
    end
    if a:find("LEFT", 1, true) then
        x = x + (flowSize - selfSize) / 2
    elseif a:find("RIGHT", 1, true) then
        x = x - (flowSize - selfSize) / 2
    end
    return { point[1], point[2], x, y }
end

-- The hover lines (fix-button-tooltips, owner 2026-12-02 ~20:08 PST):
-- the tip is composed as an ARRAY of short lines, never one string.
-- The old FB.Tip built a single sentence-chain ("Buff button, for your
-- self buffs. Casts X on you when you click it. To move it, hold Ctrl
-- and drag it. Size 80%: hold Ctrl and turn the mouse wheel over it to
-- resize. Both outside fights.") and the client drew it as one line
-- across the whole screen. Line 1 names the button; line 2 says what a
-- click does now; a nothing-held why arrives as lines of its own; the
-- move and resize help are two short lines at the end. Both buttons
-- move (the grip; Ctrl + drag) and resize (Ctrl + wheel), so both
-- carry the help lines.
-- The size as a share: F-34's "the size said on the button" survives
-- only on the self button. The Flow button's size is a Settings row
-- ("Flow button size"), so its hover drops the number; the self
-- button's size has no Settings row — it is saved at the D-11 paths
-- by the Ctrl + wheel gesture alone (fault 22, owner 2026-12-01) — so
-- its hover keeps the one short line. scale: the saved factor, 0.5 to
-- 2; not known reads as full size.
FB.MOVE_LINE = "Ctrl + drag to move"
FB.RESIZE_LINE = "Ctrl + mouse wheel to resize"

function FB.SizeShare(scale)
    if type(scale) ~= "number" or scale ~= scale or scale <= 0 or scale == math.huge then scale = 1 end
    return "Size: " .. math.floor(scale * 100 + 0.5) .. "%"
end

-- why: the nothing-held lines (an array of short lines; a single
-- string still lands as one line). hold: what the button holds, or
-- nil. now: in a fight, the spell the rotation suggests now (nil out
-- of a fight); when the Flow button holds something else, the lines
-- say the button changes after the fight. scale: given, the tip ends
-- with the help lines (and, on the self button, its size line) — the
-- same gating the old size line had. A pending item ends the tip
-- early, as the old line did: no help lines under it.
function FB.TipLines(which, why, hold, now, scale)
    local lines = {}
    if which == "self" then
        lines[#lines + 1] = FB.SELF_WORD .. " — your self buffs"
    else
        lines[#lines + 1] = FB.FLOW_WORD .. " — your next spell"
    end
    if type(hold) ~= "table" then
        if type(why) == "string" then
            if why ~= "" then lines[#lines + 1] = why end
        elseif type(why) == "table" then
            for _, line in ipairs(why) do
                if type(line) == "string" and line ~= "" then lines[#lines + 1] = line end
            end
        end
    else
        if hold.pending then
            lines[#lines + 1] = FB.ITEM_PENDING
            return lines
        end
        local what = hold.spell or hold.item
        lines[#lines + 1] = "Click: " .. tostring(what)
        if which ~= "self" and type(now) == "string" and now ~= what
            and not (ns.cast.ATTACK[now] and ns.cast.ATTACK[what]) then
            lines[#lines + 1] = "Now suggested: " .. now
            lines[#lines + 1] = "This button changes after the fight"
        end
    end
    if scale ~= nil then
        if which == "self" then lines[#lines + 1] = FB.SizeShare(scale) end
        lines[#lines + 1] = FB.MOVE_LINE
        lines[#lines + 1] = FB.RESIZE_LINE
    end
    return lines
end

-- Lead section 340: the Flow button's pick as the fight starts, from the
-- driver's view.fight; nil when the view has none.
function FB.FightPick(view)
    if type(view) ~= "table" or type(view.fight) ~= "table" or view.fight.ok ~= true then return nil end
    local plan = ns.ClickSlots.Plan(view.fight.button, nil)
    return plan.key
end

-- Section 448 (F5): the tooltip's own copy of what the button holds, its
-- item resolved to the display name client.itemInfo gives (a link or an ID
-- in, { name = } out) so the lines read a name, never the raw secure-
-- attribute token ("item:28653") the button is actually set with; FB.TipLines
-- stays pure and unaware of the client. Unresolved (not yet loaded, or no
-- client): the hold is marked pending and FB.TipLines says FB.ITEM_PENDING,
-- never the raw token (section 454).
local function tipHold(client, hold)
    if type(hold) ~= "table" or type(hold.item) ~= "string" then return hold end
    local pending = { item = hold.item, pending = true }
    if type(client) ~= "table" or type(client.itemInfo) ~= "function" then return pending end
    local ok, info = pcall(client.itemInfo, hold.item)
    if not ok or type(info) ~= "table" or type(info.name) ~= "string" or info.name == "" then return pending end
    return { item = info.name }
end

local function texture(client, e)
    if type(e) ~= "table" then return nil end
    if type(e.spell) == "string" then
        if type(client.spellId) ~= "function" or type(client.spellTexture) ~= "function" then return nil end
        local okId, id = pcall(client.spellId, e.spell)
        if not okId or id == nil then return nil end
        local okTex, tex = pcall(client.spellTexture, id)
        if okTex then return tex end
        return nil
    end
    if type(e.item) == "string" and type(client.itemTexture) == "function" then
        local id = tonumber(e.item:match("^item:(%d+)$"))
        if id == nil then return nil end
        local okTex, tex = pcall(client.itemTexture, id)
        if okTex then return tex end
    end
    return nil
end

function FB.Declare(k)
    local api = {}
    local client, store
    local lastView = nil
    local units = {}

    local function lockdown()
        if not client then return nil end
        local ok, v = pcall(function() return client.combatLockdown() end)
        if not ok then return nil end
        return v
    end

    local function raw(name)
        if not store then return nil end
        local ok, v = pcall(store.get, store, "account", name)
        if ok and type(v) == "table" then return v end
        return nil
    end

    local function screen()
        if not client or type(client.screen) ~= "function" then return nil end
        local ok, w, h = pcall(client.screen)
        if not ok then return nil end
        return w, h
    end

    local function setting(key)
        local ok, v = pcall(k.settings.get, k.settings, key)
        if ok then return v end
        return nil
    end

    local St = ns.Import.Stored

    -- F2: the raw 0.5-2 scale factor, live setting first, else the one-time
    -- import value — the same precedence flowPoint() already gives position.
    local function flowScale()
        return St.Scale(setting(FB.SCALE)) or St.RotationScale(raw("layout"))
    end

    local function flowSize()
        return roundSize(flowScale())
    end

    -- The self button's own scale factor: the D-11 saved dock scale,
    -- the same read selfSize rounds and api.resizeSelf steps. (The
    -- button always stands docked since slice 6 of the fault 10
    -- restoration, so the dock scale is the only one.)
    local function selfScale()
        local layout = raw("layout")
        return St.DockScale(layout, St.RotationScale(layout))
    end

    local function selfSize()
        return roundSize(selfScale())
    end

    local function flowPoint()
        local saved = St.Point(setting(FB.LAYOUT))
        if saved then return saved end
        return { FB.DEFAULT_POINT[1], FB.DEFAULT_POINT[2], FB.DEFAULT_POINT[3], FB.DEFAULT_POINT[4] }
    end

    local function clamp(point, size)
        local w, h = screen()
        return ns.Nav.ClampPoint(point, size, w, h, size) or point
    end

    -- The Buffs button's place: derived, always — under where the
    -- Flow button stands on the screen. Its own saved place
    -- (selfButton.place) stopped being read in slice 6 of the fault
    -- 10 restoration: the block has one place, the Flow button's.
    local function selfPoint()
        local fs = flowSize()
        return FB.DockPoint(clamp(flowPoint(), fs), fs, selfSize())
    end

    -- In a fight (the lock not a plain false), the spell the rotation
    -- suggests now; nil out of a fight or with no suggestion.
    local function suggestedNow()
        if lockdown() == false then return nil end
        local v = lastView
        if type(v) ~= "table" or type(v.suggestion) ~= "table" then return nil end
        local spell = v.suggestion.spell
        if type(spell) ~= "string" then return nil end
        return spell
    end

    -- One button: made once, out of a fight; set through a KeyFrame.
    -- scaleKey: F2, the Flow button only (nil for the self button: its
    -- size lives in the store at the D-11 paths, not a settings key).
    -- scaleOf() reads each button's own raw 0.5-2 factor, for its tip;
    -- sizeOf() is the rounded pixel size already used for layout.
    local function unit(which, frame, sizeOf, pointOf, layoutKey, scaleKey, scaleOf)
        local u = { which = which, why = "", hold = nil, wanted = nil, lastTex = nil }
        local row, kf, face, iconSig
        local faceSpec, faceSug, faceSig = nil, nil, nil
        local name = ns.id.framePrefix .. frame
        local madeSaid = false

        function u.made() return row ~= nil end
        function u.status()
            if kf then return kf:status() end
            return nil
        end

        local function plain(on)
            if face then pcall(face.empty, on) end
        end

        -- Lead section 409 item 1: the look of a face set after plain.
        -- nil: the plain face; "picture": dimmed, no "?"; "gone": nothing.
        local function dim(mode)
            if face and type(face.dim) == "function" then pcall(face.dim, mode) end
        end

        -- Recovery R1 (lead section 564): the buff button takes the mouse
        -- whether or not it holds a buff, so its tooltip shows on an empty
        -- one too (legacy BuffButton.lua). Set only while the lock reads a
        -- plain false. The Flow button always takes the mouse.
        local function mouse(on)
            if which ~= "self" or not face or type(face.mouse) ~= "function" then return end
            if lockdown() ~= false then return end
            pcall(face.mouse, on)
        end

        -- The icon of what it holds; the plain face with nothing held, or
        -- no icon read.
        -- Lead section 409 item 1: the self button holding nothing shows
        -- the last buff it held, dimmed, never a "?". Recovery R1 (lead
        -- section 564): having held none it still shows, its plain dark
        -- face and its word. Look only: the click still casts nothing.
        local function icon(e)
            if not row then return end
            local tex = nil
            if e ~= nil then tex = texture(client, e) end
            local mode = nil
            -- Lead section 415: the Flow button too: the last spell dimmed,
            -- or, never having held one, its plain word "Flow"; a held
            -- spell with no icon read shows the word. Never a "?".
            local none = "word"
            if e == nil then
                tex = u.lastTex
                mode = "picture"
                if tex == nil then mode = none end
            end
            mouse(true)
            if tex == nil or type(row.icon) ~= "function" then
                if mode == nil then mode = "word" end
                plain(true)
                dim(mode)
                return
            end
            if tostring(tex) ~= iconSig then
                local ok, given = pcall(row.icon, 1, tex)
                if not ok or given == false then
                    plain(true)
                    if mode ~= nil then mode = none else mode = "word" end
                    dim(mode)
                    return
                end
                iconSig = tostring(tex)
            end
            if e ~= nil then u.lastTex = tex end
            plain(false)
            dim(mode)
        end

        -- Slice 1: the face the refresh specced (FB.FaceSpec), applied
        -- to the Flow button only — the self button's own face
        -- treatment is not this slice's. The word under the button is
        -- the held spell's name while it holds one and the button's
        -- own word again when it holds nothing: h.word is in the
        -- client today. The edge, the sweep and the seconds are a
        -- client surface that is not (named in the slice's READY as a
        -- CLIENT NEED, extending c.buttonFace after c.cooldownFace's
        -- own contract); each is asked for only when the handle has
        -- the method, so without it the button keeps today's look and
        -- nothing errors. Applied on every set/clear and on the
        -- refresh tick (u.faceTick), signed so an unchanged face asks
        -- for nothing twice.
        local function applyFace()
            if which ~= "flow" or not face then return end
            -- The staged reveal (UI/Reveal.lua): the suggestion's
            -- face is what the reveal's "icon" stage holds back for
            -- a new player, as it held the rotation icon back before
            -- the face replaced it. While the stage is held, the
            -- face keeps the plain word and nothing else; the key
            -- itself is not gated. Asked the way the arrow asks
            -- (R.Open: true unless the stage is held).
            local spec = faceSpec
            local heldBack = false
            local R = ns.Reveal
            if type(R) == "table" and type(R.Open) == "function" and R.Open(k, "icon") == false then
                heldBack = true
            end
            if heldBack then spec = nil end
            local name, edge = nil, nil
            if type(spec) == "table" then
                name, edge = spec.name, spec.edge
            end
            local secs = FB.FaceSeconds(client, u.hold, faceSug)
            if heldBack then secs = {} end
            local edgeText = nil
            if edge ~= nil then edgeText = edge[1] .. "," .. edge[2] .. "," .. edge[3] end
            local sig = table.concat({
                tostring(name), tostring(edgeText),
                tostring(secs.text), tostring(secs.sweepKind),
                tostring(secs.sweepId), tostring(secs.sweepOn),
            }, "|")
            if sig == faceSig then return end
            faceSig = sig
            if type(face.word) == "function" then
                local word = name
                if word == nil then word = FB.FLOW_WORD end
                pcall(face.word, word)
            end
            if type(face.edge) == "function" then
                if edge ~= nil then
                    pcall(face.edge, edge[1], edge[2], edge[3])
                else
                    pcall(face.edge, nil)
                end
            end
            if type(face.seconds) == "function" then pcall(face.seconds, secs.text) end
            if secs.sweepKind == "spell" and type(face.spell) == "function" then
                pcall(face.spell, secs.sweepId)
            elseif secs.sweepKind == "item" and type(face.item) == "function" then
                pcall(face.item, secs.sweepId)
            elseif type(face.spell) == "function" then
                pcall(face.spell, nil)
            end
        end

        function u.faceTick()
            applyFace()
        end

        local function after(st)
            if type(st) ~= "table" then return end
            if st.state == "set" then
                u.hold = nil
                if u.wanted then u.hold = u.wanted.hold end
                icon(u.hold)
                applyFace()
            elseif st.state == "cleared" then
                u.hold = nil
                -- The face follows the hold: a cleared button showed
                -- its old picture at full strength, as if it still
                -- held it (the fish on both faces, 2026-12-01).
                -- icon(nil) is the holds-nothing look: the last
                -- picture dimmed, or the plain word.
                icon(nil)
                applyFace()
            elseif st.state == "failed" and not u.failSaid then
                u.failSaid = true
                k.problems:add(FB.NAME, which, "the " .. which .. " button could not be set")
            end
        end

        function u.place()
            if not row then return end
            local size = sizeOf()
            pcall(row.place, clamp(pointOf(), size))
        end

        local function moved(point)
            local p = St.Point(point)
            if not p then return end
            local ok = k.settings:set(layoutKey, p)
            -- Fault 10 restoration, slice 2: a drag saves the place
            -- only. It used to also switch the self button's dock off;
            -- the original's moved() never undocked (FlowButton.lua:
            -- 1041-1048). Since slice 6 only the Flow button has a
            -- grip at all: this runs for it alone.
            if ok then u.place() end
            if which == "flow" and units.self then units.self.place() end
        end

        -- F2: Ctrl + wheel over the button. delta is the raw wheel step
        -- from the client (positive: away from the player, Flow's own
        -- "bigger" direction). Clamped to St's own half-to-double range,
        -- rounded to its own 5% grain — the same sanitizing an imported
        -- size already gets. One way to size (Lazy F2, lead section 551):
        -- the row is resized to the rounded pixel size, as it was made;
        -- nothing scales it on top, so the anchor and the clamp stay true.
        local function resized(delta)
            if not row or type(row.resize) ~= "function" then return end
            if type(delta) ~= "number" or delta == 0 then return end
            if not scaleKey then
                -- Fault 22 (owner 2026-12-01): the self button takes
                -- the same gesture. Its size is not a settings key:
                -- api.resizeSelf steps it and saves it at the D-11
                -- dock path (layout.buffButton.dockScale); the row is
                -- then resized to the rounded pixel size and placed,
                -- as the Flow button's is.
                if which ~= "self" then return end
                local step = -1
                if delta > 0 then step = 1 end
                if api.resizeSelf(step) then
                    pcall(row.resize, selfSize())
                    u.place()
                end
                return
            end
            local step = delta > 0 and FB.SCALE_STEP or -FB.SCALE_STEP
            local new = St.Scale(scaleOf() + step)
            if not new then return end
            local ok = k.settings:set(scaleKey, new)
            if not ok then return end
            local okSize, applied = pcall(row.resize, roundSize(new))
            if okSize and applied then u.place() end
        end

        local function ensure()
            if row then return true end
            if not client or type(client.clickRow) ~= "function" then return false end
            if lockdown() ~= false then return false end
            local ok, made = pcall(client.clickRow, { name = name, count = 1, size = sizeOf(), gap = 0 })
            if not ok or type(made) ~= "table" or type(made.set) ~= "function" then
                if not madeSaid then
                    madeSaid = true
                    k.problems:add(FB.NAME, which, "the client made no secure button; the " .. which .. " button is not shown")
                end
                return false
            end
            row = made
            u.place()
            if type(client.buttonFace) == "function" then
                local word = FB.FLOW_WORD
                if which == "self" then word = FB.SELF_WORD end
                local okFace, got = pcall(client.buttonFace, { button = name .. "1", label = word })
                if okFace and type(got) == "table" and type(got.empty) == "function" then face = got end
            end
            plain(true)
            dim("word")
            mouse(true)
            local size = sizeOf()
            -- Lead section 409 item 3: the grip's yellow bar is drawn only
            -- while the mouse is over it or the button (quiet). Only a
            -- unit with a place of its own gets the grip's save: since
            -- slice 6 that is the Flow button alone — the Buffs button
            -- keeps the wheel (resized) and moves with the block.
            local attach = { target = name, width = size, height = size,
                resized = resized, quiet = true }
            if layoutKey ~= nil then attach.save = moved end
            ns.MoveHandle.Attach(k, client, attach)
            if type(client.hoverTip) == "function" then
                -- The lines form is the composition (FB.TipLines); the
                -- text form is the same lines joined for the client
                -- generation that reads only spec.text. The lines form
                -- of client.hoverTip is the CLIENT NEED in
                -- fix-button-tooltips' READY: once the client draws
                -- spec.lines itself, it prefers them.
                local function lines()
                    local hold = tipHold(client, u.hold)
                    if which == "flow" then return FB.TipLines(which, u.why, hold, suggestedNow(), scaleOf()) end
                    return FB.TipLines(which, u.why, hold, nil, scaleOf())
                end
                local function text()
                    return table.concat(lines(), "\n")
                end
                pcall(client.hoverTip, { frame = name .. "1", text = text, lines = lines })
            end
            kf = K.New({ button = ns.ClickSlots.Button(row), lockdown = lockdown,
                         rows = function(plan) return FB.Rows(plan.hold) end, signature = FB.Signature })
            return true
        end

        -- on: the setting; hold: what to hold or nil; why: the lines when
        -- nothing is held. spec/sug (slice 1, the Flow button): the
        -- face spec for the hold and the suggestion it came from.
        function u.want(on, hold, why, spec, sug)
            u.why = why
            faceSpec, faceSug = spec, sug
            if not on then
                u.wanted = nil
                if kf then after(kf:want(nil)) end
                return
            end
            if not ensure() then return end
            u.wanted = { hold = hold }
            after(kf:want(u.wanted))
        end

        function u.try()
            if kf then after(kf:try(true)) end
        end

        return u
    end

    units.flow = unit("flow", FB.FRAME, flowSize, flowPoint, FB.LAYOUT, FB.SCALE, flowScale)
    units.self = unit("self", FB.SELF_FRAME, selfSize, selfPoint, nil, nil, selfScale)

    -- D-11: the self button's size, one step (delta 1 or -1), saved
    -- where the Flow import keeps the docked size:
    -- layout.buffButton.dockScale. Out of a fight only: true when
    -- saved.
    function api.resizeSelf(delta)
        if lockdown() ~= false or not store then return false end
        local layout = raw("layout")
        local now = St.DockScale(layout, St.RotationScale(layout))
        local ok, done = pcall(store.set, store, "account", "layout.buffButton.dockScale", FB.ScaleStep(now, delta))
        if not ok or done ~= true then return false end
        if units.self then units.self.place() end
        return true
    end

    function api.made() return units.flow.made() end
    function api.selfMade() return units.self.made() end
    function api.status() return { flow = units.flow.status(), self = units.self.status() } end
    -- Lead section 340: the spell or item the Flow button holds now (set on
    -- the button), or nil: off, not made, or holding nothing.
    -- Lead section 409 item 2: the spell or item whose picture the Flow
    -- button shows after this driver view: out of a fight what it is about
    -- to hold, in one what it holds. nil: off, not made, or nothing.
    function api.picture(view)
        if setting(FB.SETTING) ~= true or not units.flow.made() then return nil end
        local h = units.flow.hold
        if lockdown() == false then h = FB.FlowPick(view) end
        if type(h) ~= "table" then return nil end
        return h.spell or h.item
    end
    function api.held()
        if setting(FB.SETTING) ~= true or not units.flow.made() then return nil end
        local h = units.flow.hold
        if type(h) ~= "table" then return nil end
        return h.spell or h.item
    end

    local function pack()
        if not client or type(client.class) ~= "function" then return nil end
        local ok, class = pcall(client.class)
        if not ok or type(ns.Packs) ~= "table" then return nil end
        return ns.Packs[class]
    end

    local function refresh()
        if not client then return end
        local view = lastView
        local rotationOn = setting(D.SETTING) == true
        local live = rotationOn and type(view) == "table" and view.pack == true
        if lockdown() ~= false then
            units.flow.try()
            units.self.try()
            units.flow.faceTick()
            return
        end
        -- The nothing-held whys are line arrays (fix-button-tooltips):
        -- the tooltip composes lines, so the words are written as the
        -- lines they will be, each short.
        local flowWhy = { "The rotation is off.", "Turn it on in Settings (Combat).", "This button holds what it suggests." }
        local selfWhy = { "The rotation is off.", "Turn it on in Settings (Combat).", "This button holds a missing buff." }
        local flowHold, selfHold = nil, nil
        local matched = nil
        local faceSug = nil
        if live then
            flowHold = FB.FlowPick(view)
            flowWhy = { "Nothing to cast now.", "The rotation has no suggestion yet." }
            -- The layout pick (FB.Route): in separate mode a food or
            -- buff suggestion is the self button's, not the Flow
            -- button's; in combined mode it stays on the Flow button.
            -- The suggestion's kind rides on view.suggestion; the plain
            -- key part FlowPick returns has lost it, so it is read here
            -- for the pick the Flow button took: a spell by its name, an
            -- item by its name or by its "item:<id>" text.
            local kind = nil
            if type(view.suggestion) == "table" and type(flowHold) == "table" then
                local sug = view.suggestion
                if type(flowHold.spell) == "string" and sug.spell == flowHold.spell then
                    kind = sug.kind
                    matched = sug
                elseif type(flowHold.item) == "string" then
                    if sug.item == flowHold.item then
                        kind = sug.kind
                        matched = sug
                    elseif type(sug.itemId) == "number"
                        and flowHold.item == "item:" .. sug.itemId then
                        kind = sug.kind
                        matched = sug
                    end
                end
            end
            faceSug = matched
            -- The gathering tracking step is never routed (FB.TrackPick):
            -- read with no routing kind, it stays on the Flow button,
            -- and the self button's track offer still comes through
            -- G.Self below, whose skip keeps it off a button that
            -- already holds it.
            if kind == "buff" and FB.TrackPick(view.snapshot, flowHold) then kind = nil end
            local mode = FB.ModeOf(setting(FB.MODE_SETTING))
            -- Fault 10 restoration, slice 2: while the buff button is
            -- off there is no second button to route to, so the routing
            -- reads as combined — a buff or food suggestion stays on
            -- the Flow button, as on the original's one button.
            local selfOn = setting(FB.SELF_SETTING) == true
            local routeMode = mode
            if not selfOn then routeMode = "combined" end
            local routed
            flowHold, routed = FB.Route(flowHold, kind, routeMode)
            if flowHold == nil and type(routed) == "table" then
                flowWhy = { "Nothing to cast now.", "The buff is on the Buffs button." }
            end
            local shown = nil
            if setting(FB.SETTING) == true then
                shown = flowHold
                if shown == nil then shown = routed end
            end
            -- A routed buff spell IS the self button's hold: the
            -- rotation chose it, so the button's own pick does not pass
            -- it by for the next buff (fault 3 widened: with the skip
            -- alone, the suggested buff showed on neither button as
            -- the player's to cast — it sat on the Flow button while
            -- the Buffs button stood blank). A routed item (the fish)
            -- keeps the order below: a due buff spell first, then the
            -- routed pick, then tracking, then a buff item.
            if type(routed) == "table" and type(routed.spell) == "string" then
                selfHold = routed
            else
                local okPick, pick = pcall(FB.SelfPick, view.snapshot, pack(), shown, mode)
                if okPick then selfHold = pick end
                -- No self buff spell due: the routed pick takes the self
                -- button (the fish is the case in hand).
                if selfHold == nil then selfHold = routed end
                -- Well Fed food, from the snapshot's own food read
                -- (FB.FoodPick): the button no longer waits for the
                -- chooser to surface its last step, so the food stands
                -- whenever Well Fed is missing and a buff food is
                -- carried — target or no target (owner, 2026-12-02
                -- ~22:06 PST: food was there "just not consistent").
                if selfHold == nil then
                    local okFood, food = pcall(FB.FoodPick, view.snapshot, mode, shown)
                    if okFood then selfHold = food end
                end
                -- D-12: no self buff spell and no food: a buff item from
                -- the bags (Rotation/BuffItemPick.lua — a stone or oil
                -- for the weapon first, then an elixir, flask or
                -- scroll), with the setting not off. This stands ahead
                -- of the tracking offer below: a weapon buff's only path
                -- here was behind it, and the tracking offer fills
                -- exactly the idle states where a weapon buff is due,
                -- so the stone or oil effectively never stood (owner,
                -- 2026-12-02 ~22:06 PST: "The weapon buffs aren't even
                -- on the buff button").
                if selfHold == nil and setting(FB.ITEMS) ~= false and type(ns.BuffItemPick) == "table" then
                    local okRead, items, ctx = pcall(ns.BuffItemPick.Read, client)
                    if okRead and type(items) == "table" then
                        -- Never the item the other button already holds:
                        -- the unguarded pick is how the fish sat on both.
                        local held = flowHold
                        if held == nil then held = routed end
                        local okItem, item = pcall(ns.BuffItemPick.Pick, items, ctx, held)
                        if okItem and type(item) == "table" then selfHold = item end
                    end
                end
                -- Recovery R2, last: the gathering tracking that is off
                -- (Rotation/Gather.lua G.Self; its guards hold). Tracking
                -- is not a buff (the owner's routing rule), so it stands
                -- only when no buff of any kind is due.
                if selfHold == nil and type(ns.Gather) == "table" then
                    local okTrack, track = pcall(ns.Gather.Self, view.snapshot, shown)
                    if okTrack then selfHold = track end
                end
            end
            -- Slice 2: the buff button off and the Flow button holding
            -- nothing — the buff button's pick stands on the Flow
            -- button instead, with the buff edge (the original's one
            -- button took both picks).
            if not selfOn and flowHold == nil and type(selfHold) == "table" then
                flowHold = selfHold
                faceSug = { spell = selfHold.spell, item = selfHold.item, kind = "buff" }
            end
            selfWhy = { "Nothing to cast now.", "Every buff you know is up.", "Missing buffs show here: spells,", "seals, shouts, forms, food,", "elixirs, flasks, scrolls,", "stones, oils." }
        end
        local flowFace = nil
        if live then flowFace = FB.FaceSpec(faceSug, flowHold) end
        units.flow.want(setting(FB.SETTING) == true, flowHold, flowWhy, flowFace, faceSug)
        units.self.want(setting(FB.SELF_SETTING) == true, selfHold, selfWhy)
        units.flow.faceTick()
    end

    local function onView(view)
        lastView = view
        refresh()
    end

    -- Lead section 340: the fight starts. Handled while the lock is still a
    -- plain false (a first guess, not seen in game): a Flow button holding
    -- Attack takes the fight spell now, as a second click on Attack would
    -- toggle the swing off and the lock keeps the button from changing.
    local function fightStarts()
        if not client or lockdown() ~= false or setting(FB.SETTING) ~= true then return end
        local h = units.flow.hold
        if type(h) ~= "table" or type(h.spell) ~= "string" or ns.cast.ATTACK[h.spell] ~= true then return end
        local pick = FB.FightPick(lastView)
        if pick == nil then return end
        units.flow.want(true, pick, units.flow.why, FB.FaceSpec(nil, pick), nil)
    end

    k:Module({
        name = FB.NAME,
        needs = { "client", "store", "bus", D.NAME },
        settings = { {
            key = FB.SELF_SETTING, scope = "account", type = "bool", default = false,
            label = FB.SELF_LABEL, group = "combat",
            synonyms = { "buff", "self", "button", "buff button", "self buff" },
            help = "A second button that holds a buff you are missing, cast on you when you click it. Off by default, as in the original Flow: while it is off, the Flow button holds the buffs itself. On, every buff you can put on yourself comes here instead: buff spells, seals, shouts and forms, and buff items from your bags. Set outside fights only. It binds no key and presses nothing for you.",
        }, {
            key = FB.ITEMS, scope = "account", type = "bool", default = true,
            label = "Buff items on the self button", group = "combat",
            synonyms = { "stone", "oil", "elixir", "scroll", "flask", "buff button", "self" },
            help = "When no buff spell is due, the self button holds a sharpening stone, weightstone or oil for your weapon, or an elixir, scroll or flask whose buff is not on you, from your bags. Out of fights only; you click it. Nothing is bought.",
        }, {
            key = FB.LAYOUT, scope = "account", type = "table", path = FB.PATH,
            label = "Flow button position", group = "combat", synonyms = { "flow", "button", "position", "move" },
            keepOnResetAll = true,
            help = "Where the Flow button stands. Drag the grip on its left to move it, outside fights. Resetting puts it back.",
        }, {
            key = FB.SCALE, scope = "account", type = "number", path = FB.SCALE_PATH, default = 1,
            label = "Flow button size", group = "combat",
            synonyms = { "flow", "button", "size", "scale", "resize", "bigger", "smaller" },
            keepOnResetAll = true,
            help = "How big the Flow button is, half to double size. Hold Ctrl and turn the mouse wheel over it to resize, outside fights. Resetting puts it back.",
        } },
        start = function(ctx)
            client, store = ctx.client, ctx.store
            ctx.bus:on(FB.NAME, D.EVENT, onView)
            client.listen("PLAYER_REGEN_DISABLED", fightStarts)
            client.listen("PLAYER_REGEN_ENABLED", function()
                units.flow.try()
                units.self.try()
                refresh()
            end)
            ctx.sched:every(FB.NAME, 1, refresh)
            refresh()
        end,
    })

    return api
end

ns.flowButton = FB.Declare(ns)
