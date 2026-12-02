local _, ns = ...
-- Package P-SETS, branch 1 (lead DISPATCH section 230, item 4). Saved gear
-- sets end to end, on the whole add-on loaded on a fake client: the set
-- word saves what the character wears as item keys in its own saved data;
-- every context builder (the sell list, the bank list and the banker word,
-- the loot note) is fed those sets, so Disposition's inSet rule keeps a set
-- piece; hovering a set piece adds the keep line. No acting call is made.
-- Offline: the reads are the fake client's, not the game's. Not tested in game.
-- Made-up items only.
local tests = {}
-- Item names carry the game's quality colour (Items/Present.lua, Tint; the
-- colour itself is tested in Tests/Items/ItemColourTests.lua). These tests are
-- about the words, so they read them with the colour taken off.
local plain = ns.ItemPresent.Plain

local CLOAK, SWORD, RING, HELM = 1000, 2000, 15234, 3000
local PELT = 4865   -- not armor or a weapon: the bank's junk the banker word may sell
local LINK = {
    cloak = "item:1000:0:0:0:0:0:0:0",
    sword = "item:2000:0:0:0:0:0:0:0",
    ringBear = "item:15234:0:0:0:0:0:588:0",    -- key "15234:588"
    ringEagle = "item:15234:0:0:0:0:0:589:0",   -- the same ID, another suffix
    helm = "item:3000:0:0:0:0:0:0:0",
}
local INFO = {
    [CLOAK] = { name = "Frayed Cloak", quality = 0, sellPrice = 4, classID = 4 },
    [SWORD] = { name = "Bent Sword", quality = 0, sellPrice = 9, classID = 2 },
    [RING] = { name = "Dull Ring", quality = 0, sellPrice = 6, classID = 4 },
    [HELM] = { name = "Dented Helm", quality = 0, sellPrice = 7, classID = 4 },
    [PELT] = { name = "Ruined Pelt", quality = 0, sellPrice = 5, classID = 15 },
}
-- What the character wears: back, main hand, a finger.
local WORN = { [15] = LINK.cloak, [16] = LINK.sword, [11] = LINK.ringBear }

-- opts: char, account (saved tables), worn (slot -> link; nil: the worn read
-- is never set, so it is not known), bag (stacks).
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    local account = opts.account or {}
    account.settings = account.settings or {}
    account.settings.sell = account.settings.sell or {}
    if account.settings.sell.autoJunk == nil then account.settings.sell.autoJunk = false end
    c.setSaved(ns.id.accountDB, account)
    c.setSaved(ns.id.charDB, opts.char or {})
    c.setItemInfo(INFO)
    c.setBagItems(opts.bag or { { item = LINK.cloak, count = 1 } })
    if opts.worn then
        for slot, link in pairs(opts.worn) do c.setWorn(slot, link) end
    end
    local addon = ns.offline.addon(c)
    c.lists = { SellList = addon.sellList, BankList = addon.bankList }
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function joined(lines) return table.concat(lines or {}, " / ") end

local function has(lines, text)
    for _, l in ipairs(lines or {}) do
        if plain(l) == text then return true end
    end
    return false
end

local function starts(lines, prefix)
    for _, l in ipairs(lines or {}) do
        if plain(l):sub(1, #prefix) == prefix then return true end
    end
    return false
end

local function count(lines, prefix)
    local n = 0
    for _, l in ipairs(lines or {}) do
        if plain(l):sub(1, #prefix) == prefix then n = n + 1 end
    end
    return n
end

-- What one slash line prints, the title taken off.
local function say(c, rest)
    local from = #c.printed
    c.slashes[ns.id.slash](rest)
    local out, p = {}, ns.id.title .. ": "
    for i = from + 1, #c.printed do
        local line = tostring(c.printed[i])
        if line:sub(1, #p) == p then line = line:sub(#p + 1) end
        out[#out + 1] = line
    end
    return out
end

-- The list as the player has it since it moved to the window kit (lead
-- section 303): whether its kit window is shown, and the text lines of the
-- last listing (what the text panel shows on a client that cannot draw the
-- kit). Read each time it is asked, as a panel's own fields were.
local function panelOf(c, name)
    local id = name
    if type(c.kitWindows()[id]) ~= "table" then return nil end
    return setmetatable({}, { __index = function(_, field)
        if field == "shown" then return c.kitWindows()[id].shown end
        if field == "lines" then return c.lists[id].last() or {} end
        return nil
    end })
end

local function copy(lines)
    local out = {}
    for i, l in ipairs(lines or {}) do out[i] = l end
    return out
end

-- One merchant visit: the sell panel's lines while the window is open.
local function visit(c)
    c.setMerchantOpen(true)
    local p = panelOf(c, "SellList")
    local lines = p and copy(p.lines) or nil
    c.setMerchantOpen(false)
    return lines
end

local function savedSets(c)
    local db = c.saved(ns.id.charDB)
    return type(db.state) == "table" and db.state.gearSets or nil
end

-- The set word -------------------------------------------------------------

-- Fails before: Gear/Sets.lua (the set word, GearSets.Run "save") and
-- Core/Client.lua / ClientFake.lua c.wornLinks are absent: the word prints
-- the add-on's "type help" line and nothing is saved.
tests["gear sets: set save keeps what you wear, by item key, for this character only"] = function(t)
    local c = start({ worn = WORN })
    t.eq(say(c, "set save Tank"), { "Set tank saved: 3 pieces." })
    local sets = savedSets(c)
    t.ok(type(sets) == "table" and #sets == 1, "one set saved for the character")
    local set = type(sets) == "table" and sets[1] or {}
    t.eq(set.name, "tank", "the name as typed (the slash line is lower-cased)")
    t.eq(set.items, { "15234:588", CLOAK, SWORD }, "item keys in slot order: the ring keeps its suffix")
    local fields = {}
    for key in pairs(set) do fields[#fields + 1] = tostring(key) end
    table.sort(fields)
    t.eq(fields, { "items", "name", "slots" }, "a set holds its name, its keys and their slots (no character name)")
    t.eq(set.slots, { 11, 15, 16 }, "the slot each key was worn in, in the same order")
    local account = c.saved(ns.id.accountDB)
    t.eq(account.state, nil, "nothing saved account wide")
end

-- Fails before: the set word is absent (Gear/Sets.lua GearSets.Run, the
-- "not read" answer to c.wornLinks() returning nil).
tests["gear sets: what you wear not readable says so and saves nothing"] = function(t)
    local c = start()
    t.eq(say(c, "set save tank"), { "Can't read what you wear right now, so no set was saved." })
    t.eq(savedSets(c), nil, "nothing saved")
end

-- Fails before: the set word is absent (GearSets.Run, the listing; the
-- imported sets read from account settings.gear.mySets).
tests["gear sets: the set word lists your sets and the imported ones, or says how to make one"] = function(t)
    local account = { settings = { gear = { mySets = { heal = { [1] = LINK.helm, [5] = "item:3001:0:0:0:0:0:0:0" } } } } }
    local c = start({ worn = WORN, account = account,
        bag = { { item = LINK.cloak, count = 1 }, { item = LINK.helm, count = 1 } } })
    t.eq(say(c, "set"), {
        "You have no saved sets. Say " .. ns.id.slash .. " set save <name> to save what you wear as one.",
        "Imported sets (not used to keep items): heal (2 pieces)",
    })
    say(c, "set save tank")
    t.eq(say(c, "set"), {
        "Your sets: tank (3 pieces)",
        "Imported sets (not used to keep items): heal (2 pieces)",
    })
    -- The imported set is shown only: its helm is still offered (it is
    -- account wide, so it may be another character's).
    local lines = visit(c)
    t.ok(starts(lines, "1 x Dented Helm: "), "the imported set's helm is offered: " .. joined(lines))
    t.ok(has(lines, "Frayed Cloak: in your tank set"), "your own set holds: " .. joined(lines))
end

-- The hold ---------------------------------------------------------------

-- Fails before: UI/SellList.lua Lines builds its context without `sets`
-- (and the set word is absent), so the cloak is offered as junk.
tests["gear sets: a saved set piece is never offered at the merchant; the kept section names the set"] = function(t)
    local c = start({ worn = WORN })
    local before = visit(c)
    t.ok(starts(before, "1 x Frayed Cloak: "), "no set yet: the grey cloak is offered: " .. joined(before))

    say(c, "set save tank")
    local after = visit(c)
    t.ok(not starts(after, "1 x Frayed Cloak: "), "the set piece is not offered: " .. joined(after))
    t.ok(has(after, ns.ItemPresent.KEPT_HEADER), "a kept section: " .. joined(after))
    t.ok(has(after, "Frayed Cloak: in your tank set"), "kept, naming the set: " .. joined(after))
end

-- Fails before: the set word is absent and Reservations.Changed is not
-- called by it, so an open list does not change.
tests["gear sets: saving and forgetting with the merchant open relists at once"] = function(t)
    local c = start({ worn = WORN })
    c.setMerchantOpen(true)
    local p = panelOf(c, "SellList")
    t.ok(starts(p.lines, "1 x Frayed Cloak: "), "offered before: " .. joined(p.lines))
    say(c, "set save tank")
    t.ok(has(p.lines, "Frayed Cloak: in your tank set"), "held at once: " .. joined(p.lines))
    t.eq(say(c, "set forget tank"), { "Set tank forgotten." })
    t.ok(starts(p.lines, "1 x Frayed Cloak: "), "offered again at once: " .. joined(p.lines))
    t.ok(not has(p.lines, "Frayed Cloak: in your tank set"), "no longer held: " .. joined(p.lines))
    c.setMerchantOpen(false)
end

-- Fails before: the set word is absent (GearSets.Run "forget").
tests["gear sets: a forgotten set holds nothing; forgetting one you don't have says so"] = function(t)
    local c = start({ worn = WORN })
    say(c, "set save tank")
    t.ok(not starts(visit(c), "1 x Frayed Cloak: "), "held while saved")
    t.eq(say(c, "set forget tank"), { "Set tank forgotten." })
    t.eq(savedSets(c), {}, "the saved list is empty")
    local lines = visit(c)
    t.ok(starts(lines, "1 x Frayed Cloak: "), "offered again: " .. joined(lines))
    t.eq(say(c, "set forget tank"), { "You have no set named tank." })
end

-- Fails before: the item key match (GearSets.Facts keyed by Items.Key) and
-- the sell list's context feed are absent; the bear ring is offered too.
tests["gear sets: only the exact item is held: the same ID with another suffix is offered"] = function(t)
    local c = start({ worn = WORN, bag = { { item = LINK.ringBear, count = 1 }, { item = LINK.ringEagle, count = 1 } } })
    say(c, "set save tank")
    local lines = visit(c)
    t.eq(count(lines, "1 x Dull Ring: "), 1, "one ring offered (the eagle one): " .. joined(lines))
    t.ok(has(lines, "Dull Ring: in your tank set"), "the bear ring is held: " .. joined(lines))
end

-- Fails before: the set word is absent; the second character fails only
-- if sets were saved account wide (GearSets.PATH is char scope).
tests["gear sets: another character's saved data holds none of your set"] = function(t)
    local c = start({ worn = WORN })
    say(c, "set save tank")
    t.ok(not starts(visit(c), "1 x Frayed Cloak: "), "held for the character that saved it")
    -- A second character: the same account data, its own character data.
    local other = start({ account = c.saved(ns.id.accountDB) })
    local lines = visit(other)
    t.ok(starts(lines, "1 x Frayed Cloak: "), "offered to the other character: " .. joined(lines))
    t.eq(say(other, "set"), { "You have no saved sets. Say " .. ns.id.slash .. " set save <name> to save what you wear as one." })
end

-- Fails before: UI/BankList.lua Context builds without `sets` (the context
-- the banker word, the auction list and the trader use too).
tests["gear sets: a set piece in the bank is not offered for sale by the banker word; the bank list holds it"] = function(t)
    local c, addon = start({ worn = WORN,
        char = { learned = { bankCounts = { at = 1000, counts = { [CLOAK] = 1, [PELT] = 2 } } } } })
    local function toSell()
        local lines, part = say(c, "banker"), nil
        local out = {}
        for _, l in ipairs(lines) do
            if plain(l):find("^In your bank") then part = plain(l):find("sell", 1, true) and "sell" or "bank" end
            if part == "sell" then out[#out + 1] = l end
        end
        return out
    end
    -- E-19 join (section 885): armor in the bank is never offered for sale
    -- by the banker word (NOT_OUT, as Flow's B.TakeOutRows), set or no set;
    -- the bank's junk that is not armor still is.
    local before = toSell()
    t.ok(starts(before, "2 x Ruined Pelt: junk"), "no set yet: the banker would sell the pelt: " .. joined(before))
    t.ok(not starts(before, "1 x Frayed Cloak"), "no set yet: banked armor is held back (NOT_OUT): " .. joined(before))
    say(c, "set save tank")
    local after = toSell()
    t.ok(not starts(after, "1 x Frayed Cloak"), "the set piece is not offered for sale: " .. joined(after))
    t.ok(starts(after, "2 x Ruined Pelt: junk"), "the pelt still is: " .. joined(after))
    -- The bank list's decision context holds it too.
    local d = addon.Disposition.Decide({ key = CLOAK, quality = 0, sellPrice = 4, classID = 4 },
        addon.BankList.Context(addon.store, nil))
    t.eq(d.rule, "inSet", "the bank context keeps it as a set piece")
    t.eq(d.action, "keep")
    -- At the bank it is not offered to put away.
    c.setBankOpen(true)
    local p = panelOf(c, "BankList")
    t.ok(p ~= nil and not starts(p.lines, "1 x Frayed Cloak"), "not offered to bank: " .. joined(p and p.lines))
    c.setBankOpen(false)
end

-- Fails before: Items/LootNote.lua FromItem builds its context without
-- `sets` (and the set word is absent), so looting the cloak notes it as junk.
tests["gear sets: looting a set piece gives no sell note; once forgotten it does"] = function(t)
    local c = start({ worn = WORN })
    c.setOwnLoot(function(line) if line == "loot cloak" then return LINK.cloak, 1 end end)
    say(c, "set save tank")
    local from = #c.printed
    c.fire("CHAT_MSG_LOOT", "loot cloak")
    t.eq(#c.printed, from, "no note for a set piece")
    say(c, "set forget tank")
    from = #c.printed
    c.fire("CHAT_MSG_LOOT", "loot cloak")
    t.eq(#c.printed, from + 1, "a note once the set is forgotten")
    t.ok(ns.ItemPresent.Plain(tostring(c.printed[#c.printed])):find("Junk: 1 x Frayed Cloak", 1, true) ~= nil,
        "the junk note: " .. tostring(c.printed[#c.printed]))
end

-- Fails before: nothing calls Items/TooltipDisposition.lua at run time
-- (the gear sets module's onItemTooltip listener is absent).
tests["gear sets: hovering a set piece adds the keep line; another suffix gets none"] = function(t)
    local c = start({ worn = WORN })
    local function lines(link)
        local out = {}
        for _, a in ipairs(c.showItemTooltip(link)) do out[#out + 1] = a.text end
        return out
    end
    t.ok(not has(lines(LINK.cloak), "Keep: in your tank set"), "no line before a set is saved")
    say(c, "set save tank")
    t.ok(has(lines(LINK.cloak), "Keep: in your tank set"), "the keep line: " .. joined(lines(LINK.cloak)))
    t.ok(has(lines(LINK.ringBear), "Keep: in your tank set"), "the worn ring too")
    t.ok(not has(lines(LINK.ringEagle), "Keep: in your tank set"), "not the other ring: " .. joined(lines(LINK.ringEagle)))
end

for name, fn in pairs(tests) do
    tests[name] = function(t)
        return fn(setmetatable({ eq = function(got, want, msg) return t.eq(plain(got), plain(want), msg) end },
            { __index = t }))
    end
end

-- C-42-keep (lead section 791; Flow's sets kept their pieces): an item in
-- one of the game's own equipment sets (client.equipmentSets, read only) is
-- held too: never offered at the merchant, kept naming the game set. It is
-- matched by its item ID (the game gives a set's items as IDs). Fails
-- before: only Z-Flow's own saved sets were held.
tests["gear sets C-42-keep: a piece of a game equipment set is never offered at the merchant"] = function(t)
    local c = start({ worn = WORN })
    local before = visit(c)
    t.ok(starts(before, "1 x Frayed Cloak: "), "no set yet: the grey cloak is offered: " .. joined(before))
    c.setEquipmentSets({ { id = 1, name = "Tank", icon = 1, worn = false, items = { [15] = CLOAK } } })
    local after = visit(c)
    t.ok(not starts(after, "1 x Frayed Cloak: "), "the game set's piece is not offered: " .. joined(after))
    t.ok(has(after, "Frayed Cloak: in your Tank set"), "kept, naming the game set: " .. joined(after))
    c.setEquipmentSets(nil)
    t.ok(starts(visit(c), "1 x Frayed Cloak: "), "the game's sets not read: nothing held for them")
end

-- C-42-keep CHANGES-1 (lead section 804): the client is passed in. This
-- file's ns.GearSets is not the booted add-on's own table, so a lookup by
-- the add-on's store finds no client from here; Facts takes it as an
-- argument (the add-on's own callers still find theirs by their store).
tests["gear sets C-42-keep: the facts name both kinds of set"] = function(t)
    local Sets = ns.GearSets
    local c, addon = start({ worn = WORN })
    say(c, "set save tank")
    c.setEquipmentSets({ { id = 1, name = "Pvp", items = { [16] = SWORD, [15] = CLOAK } } })
    local facts = Sets.Facts(addon.store, c)
    t.eq(facts and facts[CLOAK], { "tank", "Pvp" }, "your set, then the game's")
    t.eq(facts and facts[SWORD], { "tank", "Pvp" })
    c.setEquipmentSets({})
    t.eq(Sets.Facts(addon.store, c)[CLOAK], { "tank" })
    t.eq(addon.GearSets.Facts(addon.store)[SWORD], { "tank" }, "the add-on's own copy finds its client by its store")
end

return tests
