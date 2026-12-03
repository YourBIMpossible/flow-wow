local _, ns = ...
-- build-dungeon-visual: the dungeon windows show pictures, not word walls.
-- A boss carries its face (client.creatureIcon, by creature id; the kit's
-- own boss picture from Kit.look.icon when the client gives none), killed
-- reads on the picture (a card off: the kit's card draw desaturates its
-- icon and dims its words), and the boss loot window's drops carry their
-- item pictures (client.itemTexture, the call the client already has).
-- Made-up bosses, items and pictures. Not tested in game.
local tests = {}

local FACE = 900001          -- the made-up picture client.creatureIcon gives

local function fallback()
    local icons = ns.Kit and ns.Kit.look and ns.Kit.look.icon
    if type(icons) == "table" then return icons.boss end
    return nil
end

-- The parts of a kit tree (the tree itself, not the fake's record), in
-- order, by kind.
local function partsOf(tree, kind)
    local out = {}
    if type(tree) ~= "table" then return out end
    ns.Kit.Each(tree, function(part)
        if part.kind == kind then out[#out + 1] = part end
    end)
    return out
end

local function cardOf(tree, text)
    for _, part in ipairs(partsOf(tree, "card")) do
        if part.text == text then return part end
    end
    return nil
end

-- ---------------------------------------------------------------- BossLoot
-- The pure half: Lookup names the boss's creature, Rows keep an item's
-- picture, View puts the face over the drops and the picture on each drop.

local BL = ns.BossLoot

tests["dungeon visual: the loot lookup names the boss's creature, from the boss or its book"] = function(t)
    local book = {
        ["n:7001"] = { name = "Gravelmaw the Unfed", kills = 2, npcs = { [7001] = true },
            items = { ["item:4001"] = { times = 1 } } },
        ["e:501"] = { name = "Gravelmaw the Unfed", kills = 1, npcs = { [7002] = true, [7001] = true },
            items = {} },
    }
    local byNpc = BL.Lookup(book, nil, { npc = 7001 })
    t.eq(byNpc.npc, 7001, "the boss fought as a creature")
    local byKey = BL.Lookup(book, nil, { key = "e:501" })
    t.eq(byKey.npc, 7001, "the encounter's first creature, the same every time")
end

tests["dungeon visual: a loot row keeps the item's picture from its facts"] = function(t)
    local found = { name = "Gravelmaw the Unfed", kills = 1, n = 1, items = { ["item:4001"] = 1 } }
    local facts = { ["item:4001"] = { name = "Thornhelm", loaded = true, icon = 800401 } }
    local rows = BL.Rows(found, facts, {})
    t.eq(#rows, 1, "one row")
    t.eq(rows[1] and rows[1].icon, 800401, "the row carries the picture")
end

tests["dungeon visual: the loot window's head is the boss's face, and each drop its picture"] = function(t)
    local found = { name = "Gravelmaw the Unfed", kills = 1, n = 1, face = FACE,
        items = { ["item:4001"] = 1 } }
    local rows = { { key = "item:4001", times = 1, name = "Thornhelm", state = "wait", icon = 800401 } }
    local view = BL.View(found, rows, {}, nil)
    local card = cardOf(view, "Gravelmaw the Unfed")
    t.ok(card ~= nil, "a boss card under the header")
    t.eq(card and card.icon, FACE, "the face the client gave")
    t.eq(card and card.enabled, true, "a boss being fought stands at full strength")
    local lines = partsOf(view, "itemLine")
    t.eq(#lines, 1, "one drop")
    t.eq(lines[1] and lines[1].icon, 800401, "the drop's own picture")
end

tests["dungeon visual: with no face from the client, the loot window shows the kit's boss picture"] = function(t)
    local found = { name = "Gravelmaw the Unfed", kills = 0, n = 0, items = {} }
    local view = BL.View(found, {}, {}, nil)
    local card = cardOf(view, "Gravelmaw the Unfed")
    t.ok(card ~= nil, "a boss card even before any loot")
    t.eq(card and card.icon, fallback(), "the kit's boss picture, never bare words")
    t.ok(fallback() ~= nil, "the kit names a boss picture")
end

-- ------------------------------------------------------- the dungeon tracker
-- Inside a dungeon, a killed boss is a card: its face, greyed (the card is
-- off, and the kit's card draw desaturates the picture of an off card).

local TID = "dungeonTracker"
local TDM = 1581

local function tQuestie(opts)
    opts = opts or {}
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = TDM,
            Starts = { NPC = { 501 } } },
        [102] = { Id = 102, name = "Collecting Memories", level = 18, requiredLevel = 14, zoneOrSort = TDM,
            Starts = { NPC = { 501 } } },
    }
    local db = { QuestPointers = { [101] = true, [102] = true } }
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC() return { name = "Gryan", friendlyToFaction = "A" } end
    function db.QueryQuestSingle(id, field)
        local q = quests[id]
        if not q then return nil end
        if field == "questLevel" then return q.level end
        return q[field]
    end
    local zones = {}
    function zones:GetDungeons()
        if opts.badList then error("no list (test)") end
        return { [TDM] = { "The Deadmines" } }
    end
    return db, zones
end

local function tWatch(c)
    local box = {}
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        if id == TID then box.tree = tree end
        local h = real(id, tree, extra)
        if id == TID and type(h) == "table" then
            local update = h.update
            h.update = function(now)
                box.tree = now
                return update(now)
            end
        end
        return h
    end
    return box
end

-- opts: account (saved), faces (creature id -> picture for the stubbed
-- client.creatureIcon; false: the client has no such call at all).
local function tBoot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance")
    c.setLevel(18)
    c.setQuestDone(101, false); c.setQuestDone(102, false)
    c.setQuestLog({ { id = 101, title = "Red Silk", objectives = {} } })
    c.setInstance({ inside = true, kind = "party" })
    c.setInstanceName("The Deadmines")
    local db, zones = tQuestie(opts)
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    if opts.faces ~= false then
        local faces = opts.faces or {}
        c.creatureIcon = function(npc) return faces[npc] end
    end
    local box = tWatch(c)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(3, 30)
    return c, addon, box
end

local BOOK = { learned = { bossLoot = {
    ["e:1001"] = { name = "Rhahk'Zor", kills = 1, npcs = { [7001] = true }, items = {} },
} } }

tests["dungeon visual: a killed boss is a card with its face, the picture greyed"] = function(t)
    local c, _, box = tBoot({ account = BOOK, faces = { [7001] = FACE } })
    c.fire("ENCOUNTER_END", 1001, "Rhahk'Zor", 1, 5, 1)
    c.advance(0.2, 2)
    local card = cardOf(box.tree, "Rhahk'Zor")
    t.ok(card ~= nil, "the kill is a card, not a line of words")
    t.eq(card and card.icon, FACE, "the face of the boss's creature")
    t.eq(card and card.enabled, false, "off, so the kit greys the face: killed reads on the picture")
end

tests["dungeon visual: no creature call on the client: the killed boss still wears a picture"] = function(t)
    local c, _, box = tBoot({ account = BOOK, faces = false })
    c.fire("ENCOUNTER_END", 1001, "Rhahk'Zor", 1, 5, 1)
    c.advance(0.2, 2)
    local card = cardOf(box.tree, "Rhahk'Zor")
    t.ok(card ~= nil, "the kill is a card")
    t.eq(card and card.icon, fallback(), "the kit's boss picture in place of the face")
end

tests["dungeon visual: a kill the loot book never saw still wears the kit's picture"] = function(t)
    local c, _, box = tBoot({ faces = { [7001] = FACE } })
    c.fire("ENCOUNTER_END", 1002, "Unknown Brute", 1, 5, 1)
    c.advance(0.2, 2)
    local card = cardOf(box.tree, "Unknown Brute")
    t.ok(card ~= nil, "the kill is a card")
    t.eq(card and card.icon, fallback(), "no creature known: the kit's boss picture")
end

-- ------------------------------------------------------- the Dungeon Quests window
-- Its Bosses tab: every boss is a card with its face. One this account has
-- killed wears the killed treatment on the picture (card off); one still to
-- fight stands at full strength.

local WID = "dungeons"
local WDM, WSFK = 1581, 209

local function wQuestie()
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = WDM,
            Starts = { NPC = { 501 } } },
        [103] = { Id = 103, name = "The Defias Brotherhood", level = 22, requiredLevel = 20, zoneOrSort = WDM,
            Starts = { NPC = { 501 } }, preQuestSingle = { 101 }, nextQuestInChain = 0 },
        [201] = { Id = 201, name = "Arugal Must Die", level = 27, requiredLevel = 18, zoneOrSort = WSFK,
            Starts = { NPC = { 503 } } },
    }
    local npcs = { [501] = { name = "Gryan", friendlyToFaction = "A" }, [503] = { name = "Sorcerer", friendlyToFaction = "AH" } }
    local db = { QuestPointers = {} }
    for id in pairs(quests) do db.QuestPointers[id] = true end
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    function db.QueryQuestSingle(id, field)
        local q = quests[id]
        if not q then return nil end
        if field == "questLevel" then return q.level end
        return q[field]
    end
    function db.QueryNPCSingle(id, field)
        local n = npcs[id]
        if not n then return nil end
        return n[field]
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = 1436 })[area] end
    function zones:GetDungeons()
        return { [WDM] = { "The Deadmines", {}, nil, { { 40, 42.5, 71.8 } } }, [WSFK] = { "Shadowfang Keep" } }
    end
    return db, zones
end

local function wKeepTree(c)
    local last
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        if id == WID then last = tree end
        local h = real(id, tree, extra)
        if id == WID and type(h) == "table" and type(h.update) == "function" then
            local update = h.update
            h.update = function(now)
                last = now
                return update(now)
            end
        end
        return h
    end
    return function() return last end
end

-- The Bosses tab of the Deadmines, on made-up data: Gryan (creature 501,
-- killed three times by this account) and an unnamed boss (creature 777,
-- never killed). faces: creature id -> picture; false: no such client call.
local function wBosses(t, faces)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { learned = { bossLoot = {
        ["n:501"] = { name = "Gryan", kills = 3, items = { ["item:12"] = { times = 2 } } } } } })
    c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    for _, id in ipairs({ 101, 103, 201 }) do c.setQuestDone(id, false) end
    c.setQuestLog({})
    c.setZone(1, 1436); c.setPosition(1436, 0.5, 0.5)
    local db, zones = wQuestie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    if faces ~= false then
        local map = faces or {}
        c.creatureIcon = function(npc) return map[npc] end
    end
    local drawn = wKeepTree(c)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(2, 10)
    addon.BossLootData = { instances = { { id = 9001, area = WDM, bosses = {
        { npcs = { 501 }, items = { 11, 12 } },
        { npcs = { 777 }, items = {} },
    } } } }
    c.setItemInfo({ [11] = { name = "Made Up Blade", quality = 2 }, [12] = { name = "Made Up Hat", quality = 3 } })
    c.slashes[ns.id.slash]("dungeons")
    c.advance(2, 20)
    t.eq(c.kitSelect(WID, "dungeons", 1), true, "the Deadmines picked")
    t.eq(c.kitSelect(WID, "tabs", 2), true, "the Bosses tab")
    return drawn()
end

tests["dungeon visual: the Bosses tab: a killed boss's face is greyed, one to fight stands full"] = function(t)
    local tree = wBosses(t, { [501] = 910501, [777] = 910777 })
    local killed = cardOf(tree, "Gryan")
    t.ok(killed ~= nil, "the killed boss is a card")
    t.eq(killed and killed.icon, 910501, "its face")
    t.eq(killed and killed.enabled, false, "off: the kit greys its face and dims its name")
    local unnamed = cardOf(tree, ns.DungeonRead.BOSS_UNNAMED)
    t.ok(unnamed ~= nil, "the boss still to fight is a card")
    t.eq(unnamed and unnamed.icon, 910777, "its face")
    t.eq(unnamed and unnamed.enabled, true, "at full strength: still to fight")
end

tests["dungeon visual: the Bosses tab without the creature call: the kit's boss picture on every card"] = function(t)
    local tree = wBosses(t, false)
    local killed = cardOf(tree, "Gryan")
    t.ok(killed ~= nil, "the killed boss is a card")
    t.eq(killed and killed.icon, fallback(), "the killed boss wears the kit's picture")
    local unnamed = cardOf(tree, ns.DungeonRead.BOSS_UNNAMED)
    t.ok(unnamed ~= nil, "the boss to fight is a card")
    t.eq(unnamed and unnamed.icon, fallback(), "the boss to fight wears it too")
end

-- ------------------------------------------------------- the boss loot window
-- End to end: the panel asks the client for the boss's face (by the
-- creature the fight names) and for each drop's picture (the itemTexture
-- call the client already has), and both reach the kit tree.

local LENC, LBOSS = 501, "Gravelmaw the Unfed"
local LNPC = 7001
local LGUID = "Creature-0-0-0-0-7001-00000A"
local LHELM = 4001
local function lroll(id) return "item:" .. id .. ":0:0:0:0:0:0:0" end
local function lplain(id) return "item:" .. id end
local LSTA, LDEF = "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"

local function lStart()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setClass("PALADIN"); c.setFaction("Alliance"); c.setLevel(60); c.setDead(false)
    c.setItemInfo({ [LHELM] = { name = "Thornhelm" } })
    c.setItem(lplain(LHELM), { kind = "INVTYPE_HEAD", classID = 4, subclassID = 4, minLevel = 50,
        unmet = {}, stats = { [LSTA] = 20, [LDEF] = 10 } })
    c.setItem(lplain(3001), { kind = "INVTYPE_HEAD", stats = { [LSTA] = 5 } })
    c.setWorn(1, lplain(3001))
    c.creatureIcon = function(npc)
        if npc == LNPC then return FACE end
        return nil
    end
    local last
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        if id == "BossLoot" then last = tree end
        local h = real(id, tree, extra)
        if id == "BossLoot" and type(h) == "table" and type(h.update) == "function" then
            local update = h.update
            h.update = function(now)
                last = now
                return update(now)
            end
        end
        return h
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    addon.settings:set("spec.role", "tank")
    c.setTarget({ exists = false }); c.setCombat(false)
    c.advance(2, 4)
    return c, function() return last end
end

local function lPull(c)
    c.setBossUnit({ exists = true, guid = LGUID, name = LBOSS })
    c.fire("ENCOUNTER_START", LENC, LBOSS, 1, 5)
    c.setCombat(true)
end

tests["dungeon visual: the loot panel asks for the face and the drop pictures, and both are drawn"] = function(t)
    local c, tree = lStart()
    c.setItemTexture(LHELM, 800001)
    lPull(c)
    c.fire("ENCOUNTER_END", LENC, LBOSS, 1, 5, 1)
    c.setBossUnit({ exists = false })
    c.setCombat(false)
    c.offerRoll(1, lroll(LHELM))
    lPull(c)
    local card = cardOf(tree(), LBOSS)
    t.ok(card ~= nil, "the boss's card heads the window")
    t.eq(card and card.icon, FACE, "the face the client gave for the boss's creature")
    local lines = partsOf(tree(), "itemLine")
    t.eq(#lines, 1, "the one drop seen")
    t.eq(lines[1] and lines[1].name, "Thornhelm", "the drop")
    t.eq(lines[1] and lines[1].icon, 800001, "the drop's picture from client.itemTexture")
end

return tests
