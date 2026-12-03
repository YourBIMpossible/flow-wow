local _, ns = ...

-- BuffItemPick (parity row D-12; lead section 704): the buff item the self
-- button holds when no self buff spell is due: a sharpening stone,
-- weightstone or oil on your main hand, or an elixir, scroll or flask whose
-- buff is not on you. As Flow's Modules/Rotation/BuffButton.lua (:93-108,
-- the item step) and BuffItems.lua (:270-300 what a stone or oil goes on,
-- :440-470 the item step). Out of a fight, from the bags only; nothing is
-- bought. The click is the player's own.
--
-- An item is told by its own tooltip (lead sections 611 and 619): Flow
-- named stones and oils by typed names; here a "Use:" line says it.
--   weapon  the Use line names a weapon: "sharp" goes on an edged weapon,
--           "blunt" on a blunt one, any other (an oil) on any weapon but a
--           fishing pole
--   self    the Use line gives something "for N sec/min/hour" — or the
--           duration stands in its own sentence, "Lasts N min" / "Lasts
--           for 1 hour" (Winterfall Firewater, the brilliant oils) — and
--           is no heal or restore (a healing potion is not a buff item);
--           its buff is the item's own use spell (client.itemSpellName)
-- A self item stands as the button's offer only when it is a buff item
-- by the game's own filing (owner, 2026-12-02 ~20:09 PST: the standing
-- offer was a Swiftness Potion — "Why would I want to use a speed buff
-- all the time?"). The rule is upstream Flow's (Modules/Rotation/
-- BuffItems.lua, the carried() scan and its BUFF_SUB): buff items are
-- consumables (class 0) filed as 2 elixir, 3 flask or 4 scroll — and a
-- potion (subclass 1) is never a buff item; upstream keeps potions on
-- its healing/emergency path, and has no duration rule anywhere. The
-- kind above is still told by the tooltip (lead sections 611 and 619:
-- Forever's filing can differ), but the filing rides the item record
-- (client.itemInfo's classID/subclassID, already read here for the
-- name), and when it is read it gates the standing pick: filed as
-- anything but a buff subclass, the item does not stand. When the
-- filing is not read, the tooltip telling stands alone — the pick does
-- not guess. (An earlier cut of this fix gated on the tooltip's
-- duration instead; the owner's standing rule — pull from the
-- original, don't reinvent — replaced it with upstream's filing rule.)
-- The weapon kinds are the game's item subclass numbers for weapons
-- (warcraft.wiki.gg, ItemType: Weapon subclasses): edged 0 one-handed axe,
-- 1 two-handed axe, 6 polearm, 7 one-handed sword, 8 two-handed sword, 13
-- fist weapon, 15 dagger; blunt 4 one-handed mace, 5 two-handed mace, 10
-- staff; 20 fishing pole. As Flow's EDGED and BLUNT (BuffItems.lua:289-292).
--
-- Pure:
--   BI.Kind(lines) -> "weapon", "self" or nil; and for a weapon its fit:
--     "edged", "blunt" or "any"
--   BI.Fits(fit, sub) -> true when an item of that fit goes on a weapon of
--     that subclass
--   BI.Pick(items, ctx [, skip]) -> { item = "item:ID", targetSlot = 16 | nil, name }
--     or nil. items = { { id, name, kind, fit, spell, classID, subclassID } }
--     in bag order; ctx = { inCombat, mainSub, mainEnchanted, buffs }.
--     A weapon item first (Flow: do it while you can), only when the
--     game says plainly that the main hand has no enchant; then a self
--     item whose buff is read as not on you and whose filing, when read,
--     is one of BI.BUFF_SUB. Anything not read: nothing.
--     skip: { item = "item:ID" } the other button already holds, or nil:
--     that item is never picked (the fish on both buttons, 2026-12-01:
--     the Flow button held it and this pick, unguarded, picked it again).
-- BI.Read(client) -> items, ctx   reads only; nil when the bags are not read
-- CLIENT NEED (stubbed in Core/ClientFake.lua, "§ D-12"):
--   client.itemSpellName(item) -> the name of the item's use spell, or nil
--     (C_Item.GetItemSpell(item)'s first value, else GetItemSpell)
-- Not tested in game.

local BI = {}
ns.BuffItemPick = BI

BI.EDGED = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [13] = true, [15] = true }
BI.BLUNT = { [4] = true, [5] = true, [10] = true }
BI.POLE = 20
BI.MAIN = 16
-- Upstream's filing rule (BuffItems.lua, BUFF_SUB): the consumable
-- subclasses that are buffs — 2 elixir, 3 flask, 4 scroll — under item
-- class 0. A potion (1) is not among them, and never stands here.
BI.CONSUMABLE = 0
BI.BUFF_SUB = { [2] = true, [3] = true, [4] = true }

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if ok then return v end
    return nil
end

function BI.Kind(lines)
    if type(lines) ~= "table" then return nil end
    for _, l in ipairs(lines) do
        if type(l) == "string" then
            local low = l:lower()
            if low:find("^use:") then
                if low:find("fishing pole", 1, true) then return nil end
                if low:find("weapon", 1, true) then
                    if low:find("sharp", 1, true) then return "weapon", "edged" end
                    if low:find("blunt", 1, true) then return "weapon", "blunt" end
                    return "weapon", "any"
                end
                local heals = low:find("restores", 1, true) or low:find("heals", 1, true)
                local lasts = low:find("for %d+ sec") or low:find("for %d+ min") or low:find("for %d+ hour")
                    or low:find("for %d+ hr")
                if not lasts then
                    -- The duration as its own sentence: "Lasts 20 min.",
                    -- "Lasts for 1 hour." (owner's total rule, 2026-12-01:
                    -- a buff potion told this way was never suggested).
                    if low:find("lasts %d+ sec") or low:find("lasts %d+ min") or low:find("lasts %d+ hour")
                        or low:find("lasts %d+ hr") or low:find("lasts for %d+") then
                        lasts = true
                    end
                end
                if lasts and not heals then return "self" end
                return nil
            end
        end
    end
    return nil
end

function BI.Fits(fit, sub)
    if type(sub) ~= "number" or sub == BI.POLE then return false end
    if fit == "edged" then return BI.EDGED[sub] == true end
    if fit == "blunt" then return BI.BLUNT[sub] == true end
    if fit == "any" then return BI.EDGED[sub] == true or BI.BLUNT[sub] == true end
    return false
end

-- A self item stands as the button's offer when it is a buff item by
-- the game's filing (upstream's BUFF_SUB rule): filed as a consumable
-- of subclass elixir, flask or scroll. Filed as anything else — a
-- potion above all — it does not stand. A filing the read did not
-- carry (classID nil) is not gated: the tooltip telling stands alone.
local function standing(it)
    if type(it.classID) ~= "number" then return true end
    if it.classID ~= BI.CONSUMABLE then return false end
    if type(it.subclassID) ~= "number" then return true end
    return BI.BUFF_SUB[it.subclassID] == true
end

function BI.Pick(items, ctx, skip)
    if type(items) ~= "table" or type(ctx) ~= "table" or ctx.inCombat ~= false then return nil end
    local skipItem = nil
    if type(skip) == "table" and type(skip.item) == "string" then skipItem = skip.item end
    local function held(it)
        if skipItem == nil then return false end
        if type(it.id) ~= "number" then return false end
        return "item:" .. it.id == skipItem
    end
    if ctx.mainEnchanted == false then
        for _, it in ipairs(items) do
            if type(it) == "table" and it.kind == "weapon" and BI.Fits(it.fit, ctx.mainSub) and not held(it) then
                return { item = "item:" .. it.id, targetSlot = BI.MAIN, name = it.name }
            end
        end
    end
    if type(ctx.buffs) == "table" then
        for _, it in ipairs(items) do
            if type(it) == "table" and it.kind == "self" and type(it.spell) == "string" and it.spell ~= ""
                and ctx.buffs[it.spell] == nil and not held(it) and standing(it) then
                return { item = "item:" .. it.id, name = it.name }
            end
        end
    end
    return nil
end

function BI.Read(client)
    local stacks = ask(client, "bagItems")
    if type(stacks) ~= "table" then return nil end
    local items, seen = {}, {}
    for _, st in ipairs(stacks) do
        local id
        if type(st) == "table" then id = ns.Items.Id(st.item) end
        if id and not seen[id] and (st.count == nil or (type(st.count) == "number" and st.count > 0)) then
            seen[id] = true
            local lines = ask(client, "itemLines", id)
            local kind, fit = BI.Kind(lines)
            if kind then
                local info = ask(client, "itemInfo", id)
                local name
                if type(info) == "table" and type(info.name) == "string" then name = info.name end
                local spell, classID, subclassID
                if kind == "self" then
                    spell = ask(client, "itemSpellName", id)
                    if type(info) == "table" then
                        if type(info.classID) == "number" then classID = info.classID end
                        if type(info.subclassID) == "number" then subclassID = info.subclassID end
                    end
                end
                items[#items + 1] = { id = id, name = name, kind = kind, fit = fit, spell = spell,
                    classID = classID, subclassID = subclassID }
            end
        end
    end
    local ctx = { buffs = ask(client, "playerBuffs") }
    local combat = ask(client, "inCombat")
    if type(combat) == "boolean" then ctx.inCombat = combat end
    local we = ask(client, "weaponEnchant")
    local main
    if type(we) == "table" then main = we.main end
    if type(main) == "table" and type(main.has) == "boolean" then ctx.mainEnchanted = main.has end
    local worn = ask(client, "wornLinks")
    local link
    if type(worn) == "table" then link = worn[BI.MAIN] end
    if link ~= nil then
        local info = ask(client, "itemInfo", link)
        if type(info) == "table" and type(info.subclassID) == "number" then ctx.mainSub = info.subclassID end
    end
    return items, ctx
end

