local _, ns = ...
-- The marks on the Flow button (fault 10 restoration, slice 5): the
-- four small pictures the original carries on its one button, and
-- which of them show, when, with what picture. This module owns that
-- logic; the drawing surfaces are the client's (named in the
-- slice's client needs), and every call here is guarded — a client
-- without a surface is left alone and nothing is raised.
--
--   * the combat mark: crossed swords on the face's top-left
--     corner, shown in a fight (client.combatMark).
--   * the queued mini: the next-swing spell (Maul, Heroic Strike)
--     queued and not the face itself, as a small picture on the
--     top-right corner (client.queuedMark); Attack queued is the
--     badge's business, not the mini's.
--   * the swing badge: the auto-attack picture at the face's side,
--     lit while swinging, dim in a fight while off
--     (client.swingBadge). The reading is Rotation/ClickSlots.lua's
--     S.SwingSpec, which reads c.mainHand() for the picture and the
--     quality edge; the hand-off lives here since this slice.
--   * the advice corner: in a fight, when the key is locked to the
--     pull spell and the advice is a different spell, the advised
--     spell's picture at the bottom-right corner with a small label
--     saying how to cast it instead (client.adviceMark). The lock
--     itself is behaviour on the secure button — the client's piece
--     (named in the client needs); until it lands, the view carries
--     no lock and the corner stays dark.
--
-- Not tested in game.
local M = {}
ns.ButtonMarks = M

local D = ns.RotationDriver

M.NAME = "buttonMarks"

-- How to cast the advised spell instead, by the lock's word for the
-- way: the label the corner carries. An unknown way gets no label;
-- the picture still speaks.
M.HOW = { shift = "Shift+", key2 = "Key 2", bar = "bar" }

-- The queued next-swing spell's name, or nil: a spell the snapshot
-- reads as queued (snapshot.current) that is not an attack toggle
-- (the badge's) and not the face's own spell. With several, the
-- first by name, so the answer does not depend on table order.
function M.QueuedSpell(view)
    if type(view) ~= "table" or type(view.snapshot) ~= "table" then return nil end
    local current = view.snapshot.current
    if type(current) ~= "table" then return nil end
    local S = ns.ClickSlots
    local face = nil
    if type(view.suggestion) == "table" then face = view.suggestion.spell end
    local best = nil
    for name, on in pairs(current) do
        if on == true and type(name) == "string" and name ~= face then
            local isAttack = false
            if type(S) == "table" and type(S.ATTACK_NAMES) == "table" then
                for _, a in ipairs(S.ATTACK_NAMES) do
                    if name == a then isAttack = true end
                end
            end
            if not isAttack then
                if best == nil or name < best then best = name end
            end
        end
    end
    return best
end

-- A mark's picture for a spell name: its texture by id, or nil.
local function picture(client, name)
    if type(name) ~= "string" or name == "" then return nil end
    if type(client.spellId) ~= "function" or type(client.spellTexture) ~= "function" then return nil end
    local okId, id = pcall(client.spellId, name)
    if not okId or type(id) ~= "number" then return nil end
    local ok, tex = pcall(client.spellTexture, id)
    if not ok then return nil end
    if type(tex) == "number" and tex > 0 then return tex end
    if type(tex) == "string" and tex ~= "" then return tex end
    return nil
end

-- The queued mini's spec: { spell, texture }, or nil.
function M.Queued(client, view)
    local name = M.QueuedSpell(view)
    if name == nil then return nil end
    return { spell = name, texture = picture(client, name) }
end

-- The advice corner's spec: { spell, texture, label }, or nil. The
-- lock the client's piece reports through the view:
-- { held = <the spell the key holds>, advised = <the advised
-- spell>, how = <"shift" | "key2" | "bar"> }.
function M.Advice(client, view)
    if type(view) ~= "table" or type(view.snapshot) ~= "table" then return nil end
    if view.snapshot.inCombat ~= true then return nil end
    local lock = view.lock
    if type(lock) ~= "table" then return nil end
    if type(lock.advised) ~= "string" or lock.advised == "" then return nil end
    if lock.advised == lock.held then return nil end
    local label = nil
    if type(lock.how) == "string" then label = M.HOW[lock.how] end
    return { spell = lock.advised, texture = picture(client, lock.advised), label = label }
end

function M.Declare(k)
    local api = {}
    k:Module({
        name = M.NAME,
        needs = { "client", "bus", D.NAME },
        start = function(ctx)
            local client = ctx.client

            local function clear()
                if type(client.swingBadge) == "function" then pcall(client.swingBadge, nil) end
                if type(client.combatMark) == "function" then pcall(client.combatMark, false) end
                if type(client.queuedMark) == "function" then pcall(client.queuedMark, nil) end
                if type(client.adviceMark) == "function" then pcall(client.adviceMark, nil) end
            end
            api.clear = clear

            ctx.bus:on(M.NAME, D.EVENT, function(view)
                if type(view) ~= "table" or type(view.snapshot) ~= "table" then
                    clear()
                    return
                end
                local snap = view.snapshot
                if type(client.swingBadge) == "function" then
                    local S = ns.ClickSlots
                    local spec = nil
                    if type(S) == "table" and type(S.SwingSpec) == "function" then
                        spec = S.SwingSpec(client, { shown = k.settings:get(D.SETTING) == true,
                            swinging = snap.attacking == true, inCombat = snap.inCombat == true,
                            hostile = snap.hostile == true })
                    end
                    pcall(client.swingBadge, spec)
                end
                if type(client.combatMark) == "function" then
                    pcall(client.combatMark, snap.inCombat == true)
                end
                if type(client.queuedMark) == "function" then
                    pcall(client.queuedMark, M.Queued(client, view))
                end
                if type(client.adviceMark) == "function" then
                    pcall(client.adviceMark, M.Advice(client, view))
                end
            end)
        end,
        stop = function()
            if api.clear then api.clear() end
        end,
    })
    return api
end

-- The add-on's own: declared when this file loads.
ns.buttonMarks = M.Declare(ns)
