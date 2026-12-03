local _, ns = ...
-- The click plan (S15, P-KEYS slice C): what the rotation key, the
-- care key and the plan's Ctrl, Shift, Alt and Ctrl+Shift parts hold,
-- read off the rotation button's attribute rows (S.Plan), and the
-- adapter the Flow button's key frame sets them through (S.Button
-- over S.Rows / S.Signature).
--
-- This module used to also draw its own row of secure buttons — a
-- separately placed row of six, off by default, with its own grip
-- and place. The fault 10 restoration (slice 4, 2026-12-02) retired
-- the row: the clicking moved onto the deck of icons chained off the
-- Flow button (UI/RotationQueue.lua), whose secure overlays are the
-- client's to put on the pictures, fed by this same plan. The
-- module's two settings rows (rotation.clickSlots, clickSlots.layout)
-- and its diag word retired with the row; the one setting for the
-- deck is the queue's ("Click the icons beside the Flow button to
-- cast", on by default). No macro type and no macro text, ever
-- (section 246) — that rule stands.
--
-- What still lives here: the plan machinery other modules read —
-- S.Plan (the tracked set reads it), S.Button / S.Rows / S.Signature
-- (the Flow button's key frame adapter) — and the auto-attack badge
-- reading (S.SwingSpec), which UI/ButtonMarks.lua hands to the
-- client since slice 5 of the restoration put the marks on the
-- button. The module itself runs nothing.
--
-- Not tested in game.
local S = {}
ns.ClickSlots = S

local D = ns.RotationDriver
local C = ns.cast

S.NAME = "clickSlots"
S.SLOTS = { "key", "care", "ctrl", "shift", "alt", "more" }
S.PARTS = { "type", "spell", "unit", "item" }

local PART = {}
for _, p in ipairs(S.PARTS) do PART[p] = true end

-- The auto-attack badge: "on" while auto-attack is swinging, "off"
-- (dim) in a fight or with an enemy targeted, else no badge. The
-- badge's click toggles Attack by its bar slot when it is on the
-- bars, else by the spell. c.mainHand was built for its picture and
-- edge (Core/Client.lua's D-07 note).
S.ATTACK_NAMES = { "Attack", "Auto Attack" }
S.BADGE_ON, S.BADGE_OFF = "on", "off"

function S.SwingBadge(shown, swinging, inCombat, hostile)
    if shown ~= true then return nil end
    if swinging == true then return S.BADGE_ON end
    if inCombat == true or hostile == true then return S.BADGE_OFF end
    return nil
end

function S.AttackVia(slot, spell)
    if type(slot) == "number" and slot > 0 then return "action", slot end
    if type(spell) == "string" then return "spell", spell end
    return nil
end

-- The badge's whole ask of the client, from the reads the client has:
-- { state, via, value, picture, quality } — the picture the Attack
-- spell's, else the main hand weapon's; the quality the main hand's,
-- for the edge colour. nil when the badge is not shown.
function S.SwingSpec(client, f)
    if type(client) ~= "table" or type(f) ~= "table" then return nil end
    local state = S.SwingBadge(f.shown, f.swinging, f.inCombat, f.hostile)
    if state == nil then return nil end
    local bars = nil
    if type(client.actionSpells) == "function" then
        local ok, got = pcall(client.actionSpells)
        if ok and type(got) == "table" then bars = got end
    end
    local name = nil
    if type(client.spellId) == "function" then
        for _, n in ipairs(S.ATTACK_NAMES) do
            local ok, id = pcall(client.spellId, n)
            if ok and type(id) == "number" then
                name = n
                break
            end
        end
    end
    if name == nil then name = S.ATTACK_NAMES[1] end
    local slot = nil
    if bars ~= nil then slot = bars[name] end
    local via, value = S.AttackVia(slot, name)
    local picture = nil
    if type(client.spellTexture) == "function" and type(client.spellId) == "function" then
        local okId, id = pcall(client.spellId, name)
        if okId and type(id) == "number" then
            local okT, tex = pcall(client.spellTexture, id)
            if okT and (type(tex) == "string" or type(tex) == "number") then picture = tex end
        end
    end
    local hand = nil
    if type(client.mainHand) == "function" then
        local ok, got = pcall(client.mainHand)
        if ok and type(got) == "table" then hand = got end
    end
    if picture == nil and hand ~= nil and (type(hand.texture) == "string" or type(hand.texture) == "number") then
        picture = hand.texture
    end
    local quality = nil
    if hand ~= nil then quality = hand.quality end
    return { state = state, via = via, value = value, picture = picture, quality = quality }
end

-- One slot from a kind, a spell, a unit and an item text; nil when none.
local function entry(kind, spell, unit, item)
    if kind == "spell" and type(spell) == "string" and spell ~= "" then
        local out = { spell = spell }
        if type(unit) == "string" then out.unit = unit end
        return out
    end
    if kind == "item" and type(item) == "string" and item ~= "" then return { item = item } end
    return nil
end

-- S.Plan(rows, care) -> { key, care, ctrl, shift, alt, more }: each
-- { spell, unit } or { item = "item:ID" }, an empty slot left out. rows are
-- the rotation button's attribute rows (Rotation/Cast.lua C.Attributes);
-- care is the care key's plan (Rotation/CareKeys.lua CK.Plan), whose key
-- fills the care slot.
function S.Plan(rows, care)
    local m = {}
    if type(rows) == "table" then
        for _, r in ipairs(rows) do
            if type(r) == "table" and r.attr ~= nil then m[r.attr] = r.value end
        end
    end
    local plan = {}
    plan.key = entry(m.type, m.spell, m.unit, m.item)
    for _, slot in ipairs(C.MODIFIERS) do
        local suffix = "-" .. slot
        plan[slot] = entry(m["*type" .. suffix], m["*spell" .. suffix], m["*unit" .. suffix], m["*item" .. suffix])
    end
    if type(care) == "table" and type(care.key) == "table" then
        local ck = care.key
        if type(ck.item) == "number" then
            plan.care = { item = "item:" .. tostring(ck.item) }
        else
            plan.care = entry("spell", ck.spell, ck.unit, nil)
        end
    end
    return plan
end

-- S.Rows(plan) -> { { attr = "i:part", value } }: for each slot i its
-- type, spell, unit, item and shown (true, or nil: hidden), then "0:shown"
-- (the row itself) last. The key frame's row form of the plan; the Flow
-- button's adapter (S.Button) speaks it.
function S.Rows(plan)
    if type(plan) ~= "table" then plan = {} end
    local rows = {}
    for i, slot in ipairs(S.SLOTS) do
        local e = plan[slot]
        local kind, spell, unit, item, shown
        if type(e) == "table" then
            if type(e.item) == "string" then
                kind, item, shown = "item", e.item, true
            elseif type(e.spell) == "string" then
                kind, spell, shown = "spell", e.spell, true
                if type(e.unit) == "string" then unit = e.unit end
            end
        end
        rows[#rows + 1] = { attr = i .. ":type", value = kind }
        rows[#rows + 1] = { attr = i .. ":spell", value = spell }
        rows[#rows + 1] = { attr = i .. ":unit", value = unit }
        rows[#rows + 1] = { attr = i .. ":item", value = item }
        rows[#rows + 1] = { attr = i .. ":shown", value = shown }
    end
    rows[#rows + 1] = { attr = "0:shown", value = true }
    return rows
end

function S.Signature(plan)
    if plan == nil then return "clear" end
    local out = {}
    for _, row in ipairs(S.Rows(plan)) do out[#out + 1] = row.attr .. "=" .. tostring(row.value) end
    return table.concat(out, "|")
end

-- The key frame (Rotation/KeyFrame.lua) sets one attribute at a time; a
-- row of slots is spoken to as "i:part". "i:shown" shows or hides slot i.
local function parse(attr)
    if type(attr) ~= "string" then return nil end
    local i, part = attr:match("^(%d+):(%a+)$")
    if not i then return nil end
    return tonumber(i), part
end

function S.Button(row)
    local b = {}
    function b.set(attr, value)
        local i, part = parse(attr)
        if i == nil then return false, "refused" end
        if part == "shown" then return row.show(i, value == true) end
        if i == 0 or not PART[part] then return false, "refused" end
        return row.set(i, part, value)
    end
    function b.get(attr)
        local i, part = parse(attr)
        if i == nil then return nil end
        if part == "shown" then
            if row.isShown(i) == true then return true end
            return nil
        end
        if i == 0 or not PART[part] then return nil end
        return row.get(i, part)
    end
    return b
end

function S.Declare(k, diag)
    local api = {}
    -- Nothing runs here any more: the row retired in slice 4, and the
    -- badge hand-off moved to UI/ButtonMarks.lua in slice 5, which
    -- owns all four marks on the button. What this module keeps is
    -- its readings (S.Plan, S.Button, S.SwingSpec and their kin).
    k:Module({
        name = S.NAME,
        needs = { "client", "bus", D.NAME },
        start = function(ctx) end,
    })
    return api
end

-- The add-on's own: declared when this file loads. It draws nothing
-- and runs nothing; the plan readings are its whole work.
ns.clickSlots = S.Declare(ns, ns.diag)
