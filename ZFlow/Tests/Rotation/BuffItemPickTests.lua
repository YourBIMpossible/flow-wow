local _, ns = ...
-- Rotation/BuffItemPick.lua (parity row D-12; lead section 704): the buff
-- item the self button holds, told by its own tooltip. Made-up items.
-- Offline only: not tested in game.
local tests = {}
local BI = ns.BuffItemPick

local STONE, WEIGHT, OIL, ELIXIR, POTION = 9201, 9202, 9203, 9204, 9205
local LINES = {
    [STONE] = { "Coarse Sharpening Stone", "Use: Increase sharp weapon damage by 4 for 30 min." },
    [WEIGHT] = { "Coarse Weightstone", "Use: Increase the damage of a blunt weapon by 4 for 30 min." },
    [OIL] = { "Minor Wizard Oil", "Use: When applied to a melee weapon it increases spell damage by up to 8 for 30 min." },
    [ELIXIR] = { "Elixir of Lion's Strength", "Use: Increases your Strength by 4 for 1 hour." },
    [POTION] = { "Minor Healing Potion", "Use: Restores 70 to 90 health." },
}

tests["buff items: each kind told by its own tooltip"] = function(t)
    t.eq({ BI.Kind(LINES[STONE]) }, { "weapon", "edged" })
    t.eq({ BI.Kind(LINES[WEIGHT]) }, { "weapon", "blunt" })
    t.eq({ BI.Kind(LINES[OIL]) }, { "weapon", "any" })
    t.eq(BI.Kind(LINES[ELIXIR]), "self")
    t.eq(BI.Kind(LINES[POTION]), nil, "a heal is no buff item")
    t.eq(BI.Kind({ "Shiny Bauble", "Use: When applied to your fishing pole, increases Fishing by 25 for 10 min." }),
        nil, "a lure is the fishing key's")
    t.eq(BI.Kind(nil), nil)
    -- Twin's review (lead section 715): a heal over time with a duration is
    -- still a heal, no buff item.
    t.eq(BI.Kind({ "Healing Draught", "Use: Restores 20 health per 5 sec for 30 min." }), nil,
        "a restore with a duration")
end

-- Owner's total rule (2026-12-01 20:04 PST): every buff that can be
-- applied goes on the Buffs button — well-fed, an elixir, a potion, a
-- weapon buff. Some real items state their duration in a second
-- sentence ("Lasts 20 min." / "Lasts for 1 hour.") instead of "for N";
-- those were read as no buff item at all, so they were never suggested.
tests["buff items: a duration told as 'lasts' still tells the kind"] = function(t)
    t.eq(BI.Kind({ "Winterfall Firewater", "Use: Increases your attack power by 35. Lasts 20 min." }),
        "self", "a buff potion whose duration is a second sentence")
    t.eq({ BI.Kind({ "Brilliant Wizard Oil",
        "Use: While applied to target weapon it increases spell damage by up to 36. Lasts for 1 hour." }) },
        { "weapon", "any" }, "an oil whose duration is a second sentence")
    t.eq(BI.Kind({ "Elixir of Test", "Use: Increases your Agility by 25. Lasts for 1 hour." }),
        "self", "an elixir whose duration is a second sentence")
    -- The heal exclusion still wins over a "lasts" duration.
    t.eq(BI.Kind({ "Healing Draught", "Use: Restores 20 health per 5 sec. Lasts 30 min." }), nil,
        "a restore with a 'lasts' duration is still a heal")
    -- No duration told at all: still nothing read, nothing invented.
    t.eq(BI.Kind({ "Test Tonic", "Use: Increases your attack power by 35." }), nil,
        "no duration told: not read as a buff item")
end

tests["buff items: a 'lasts' elixir is read from the bags and picked"] = function(t)
    local FIRE = 9206
    local c = ns.make.fakeClient()
    c.setCombat(false)
    c.setBagItems({ { item = FIRE, count = 1 } })
    c.setItemInfo({ [FIRE] = { name = "Winterfall Firewater" } })
    c.setItemLines(FIRE, { "Winterfall Firewater", "Use: Increases your attack power by 35. Lasts 20 min." })
    c.setItemSpellName(FIRE, "Firewater")
    c.setPlayerBuffs({})
    c.setWeaponEnchant({ main = { has = true } })
    local list, ctx = BI.Read(c)
    t.eq(#list, 1, "the firewater is read as a buff item")
    if list and list[1] then t.eq(list[1].kind, "self") end
    local pick = BI.Pick(list, ctx)
    t.ok(pick ~= nil and pick.item == "item:" .. FIRE, "and picked while its buff is missing")
    c.setPlayerBuffs({ Firewater = 600 })
    local _, ctx2 = BI.Read(c)
    t.eq(BI.Pick(list, ctx2), nil, "its buff on you: nothing picked")
end

-- Twin's review: the self button's slot is a weapon hand or nothing.
tests["buff items: a target slot other than the two weapon hands is dropped"] = function(t)
    local FB = ns.FlowButton
    local function slotOf(e)
        for _, row in ipairs(FB.Rows(e)) do
            if row.attr == "1:target-slot" then return row.value end
        end
        return "no row"
    end
    t.eq(slotOf({ item = "item:1", targetSlot = 16 }), 16)
    t.eq(slotOf({ item = "item:1", targetSlot = 17 }), 17)
    t.eq(slotOf({ item = "item:1", targetSlot = 18 }), nil, "18 is dropped")
    t.eq(slotOf({ spell = "Power Word: Fortitude", targetSlot = 16 }), nil, "a spell has no slot")
end

tests["buff items: a stone or oil fits the weapon it is for"] = function(t)
    t.eq(BI.Fits("edged", 7), true, "a sword")
    t.eq(BI.Fits("edged", 4), false, "a mace")
    t.eq(BI.Fits("blunt", 4), true)
    t.eq(BI.Fits("any", 10), true, "a staff")
    t.eq(BI.Fits("any", 20), false, "never a fishing pole")
    t.eq(BI.Fits("edged", nil), false, "the weapon not read")
end

local function items()
    return {
        { id = ELIXIR, name = "Elixir of Lion's Strength", kind = "self", spell = "Lion's Strength" },
        { id = STONE, name = "Coarse Sharpening Stone", kind = "weapon", fit = "edged" },
    }
end

-- Fails before: there is no such pick.
tests["buff items: the weapon first, then a buff that is not on you, out of a fight only"] = function(t)
    local ctx = { inCombat = false, mainSub = 7, mainEnchanted = false, buffs = {} }
    t.eq(BI.Pick(items(), ctx), { item = "item:" .. STONE, targetSlot = 16, name = "Coarse Sharpening Stone" })
    ctx.mainEnchanted = true
    t.eq(BI.Pick(items(), ctx), { item = "item:" .. ELIXIR, name = "Elixir of Lion's Strength" })
    ctx.buffs = { ["Lion's Strength"] = 600 }
    t.eq(BI.Pick(items(), ctx), nil, "its buff is on")
    ctx.buffs, ctx.mainEnchanted = {}, nil
    t.eq(BI.Pick(items(), ctx).item, "item:" .. ELIXIR, "the enchant not read: no weapon item")
    ctx.buffs = nil
    t.eq(BI.Pick(items(), ctx), nil, "buffs not read: no self item")
    t.eq(BI.Pick(items(), { inCombat = true, mainSub = 7, mainEnchanted = false, buffs = {} }), nil, "in a fight")
    t.eq(BI.Pick(items(), { mainSub = 7, mainEnchanted = false, buffs = {} }), nil, "combat not read")
end

tests["buff items: read from the bags, the worn weapon and the buffs"] = function(t)
    local c = ns.make.fakeClient()
    c.setCombat(false)
    c.setBagItems({ { item = POTION, count = 1 }, { item = ELIXIR, count = 2 }, { item = STONE, count = 3 } })
    c.setItemInfo({ [STONE] = { name = "Coarse Sharpening Stone" }, [ELIXIR] = { name = "Elixir of Lion's Strength" },
        [POTION] = { name = "Minor Healing Potion" }, [2488] = { name = "Sword", classID = 2, subclassID = 7 } })
    for id, l in pairs(LINES) do c.setItemLines(id, l) end
    c.setItemSpellName(ELIXIR, "Lion's Strength")
    c.setPlayerBuffs({})
    c.setWeaponEnchant({ main = { has = false } })
    c.wornLinks = function() return { [16] = "item:2488" } end
    local list, ctx = BI.Read(c)
    t.eq(#list, 2, "the potion is no buff item")
    t.eq(list[1].spell, "Lion's Strength")
    t.eq(ctx.mainSub, 7)
    t.eq(ctx.mainEnchanted, false)
    t.eq(BI.Pick(list, ctx).item, "item:" .. STONE)
    c.setBagItems(nil)
    t.eq(BI.Read(c), nil, "bags not read")
end

-- Owner, 2026-12-02 ~20:09 PST: the self button's standing offer was a
-- Swiftness Potion ("Casts Swiftness Potion on you when you click it").
-- "Why would I want to use a speed buff all the time?" The pick let it
-- stand because the kind telling is by the Use line alone, and a potion's
-- line states a duration like any elixir's. Upstream Flow's own rule
-- (Modules/Rotation/BuffItems.lua, the carried() scan and BUFF_SUB):
-- buff items are told by the game's own filing — consumable (class 0)
-- subclass 2 elixir, 3 flask, 4 scroll; 6 item enhancement on the
-- weapon; 5 food only when it makes you Well Fed — and a potion
-- (subclass 1) is never a buff item at all: potions live on upstream's
-- healing/emergency path, not the buff pick. There is no duration rule
-- upstream. Ported here: when the filing is read, the standing self
-- pick stands only for an item filed as one of the buff subclasses;
-- when the filing is not read, the tooltip telling stands alone (this
-- module tells items by their tooltips because Forever's filing can
-- differ — upstream rescues stones and oils by name for the same
-- reason). The first cut of this fix gated on duration instead; the
-- owner's standing rule (pull from the original, don't reinvent)
-- replaced it with upstream's filing rule.
local SWIFT = 9210
local SWIFT_LINES = { "Swiftness Draught", "Use: Increases run speed by 50% for 15 sec." }

tests["buff pick: a potion filed by the game never stands, an elixir does"] = function(t)
    local ctx = { inCombat = false, buffs = {} }
    local potion = { id = SWIFT, name = "Swiftness Draught", kind = "self", spell = "Swiftness",
        classID = 0, subclassID = 1 }
    local elixir = { id = ELIXIR, name = "Elixir of Lion's Strength", kind = "self", spell = "Lion's Strength",
        classID = 0, subclassID = 2 }
    t.eq(BI.Pick({ potion }, ctx), nil, "a potion alone: the button offers nothing")
    local pick = BI.Pick({ potion, elixir }, ctx)
    t.ok(pick ~= nil and pick.item == "item:" .. ELIXIR, "first in the bags, still passed by for the elixir")
    local flask = { id = 9211, name = "Test Flask", kind = "self", spell = "Flask", classID = 0, subclassID = 3 }
    local fpick = BI.Pick({ flask }, ctx)
    t.ok(fpick ~= nil and fpick.item == "item:9211", "a flask stands")
    local scroll = { id = 9212, name = "Test Scroll", kind = "self", spell = "Scroll", classID = 0, subclassID = 4 }
    local spick = BI.Pick({ scroll }, ctx)
    t.ok(spick ~= nil and spick.item == "item:9212", "a scroll stands")
    local other = { id = 9213, name = "Test Other", kind = "self", spell = "Other", classID = 0, subclassID = 8 }
    t.eq(BI.Pick({ other }, ctx), nil, "a consumable filed as another kind: not a buff item")
    local goods = { id = 9214, name = "Test Goods", kind = "self", spell = "Goods", classID = 7, subclassID = 0 }
    t.eq(BI.Pick({ goods }, ctx), nil, "not filed as a consumable at all: not a buff item")
    local unfiled = { id = 9215, name = "Unfiled Draught", kind = "self", spell = "Unfiled" }
    local upick = BI.Pick({ unfiled }, ctx)
    t.ok(upick ~= nil and upick.item == "item:9215", "filing not read: the tooltip telling stands alone")
end

tests["buff pick: the filing, not the duration, is the line"] = function(t)
    local ctx = { inCombat = false, buffs = {} }
    -- A long potion is still a potion; a short elixir is still an elixir.
    -- (The duration gate this build first shipped got both of these
    -- wrong; upstream has no duration rule.)
    local longPotion = { id = SWIFT, name = "Swiftness Draught", kind = "self", spell = "Swiftness",
        classID = 0, subclassID = 1, secs = 3600 }
    t.eq(BI.Pick({ longPotion }, ctx), nil, "filed as a potion: never stands, however long it lasts")
    local shortElixir = { id = ELIXIR, name = "Elixir of Lion's Strength", kind = "self",
        spell = "Lion's Strength", classID = 0, subclassID = 2, secs = 15 }
    local pick = BI.Pick({ shortElixir }, ctx)
    t.ok(pick ~= nil and pick.item == "item:" .. ELIXIR, "filed as an elixir: stands, however short it lasts")
end

tests["buff pick: a swiftness draught is read with its filing, and not picked"] = function(t)
    t.eq(BI.Kind(SWIFT_LINES), "self", "the telling is unchanged: the filing, not the telling, gates the pick")
    local c = ns.make.fakeClient()
    c.setCombat(false)
    c.setBagItems({ { item = SWIFT, count = 2 } })
    c.setItemInfo({ [SWIFT] = { name = "Swiftness Draught", classID = 0, subclassID = 1 } })
    c.setItemLines(SWIFT, SWIFT_LINES)
    c.setItemSpellName(SWIFT, "Swiftness")
    c.setPlayerBuffs({})
    c.setWeaponEnchant({ main = { has = true } })
    local list, ctx = BI.Read(c)
    t.eq(#list, 1, "read from the bags")
    if list and list[1] then
        t.eq(list[1].classID, 0, "its class rides the record")
        t.eq(list[1].subclassID, 1, "its subclass rides the record: a potion")
    end
    t.eq(BI.Pick(list, ctx), nil, "the only candidate, and a potion: the button offers nothing")
end

return tests
