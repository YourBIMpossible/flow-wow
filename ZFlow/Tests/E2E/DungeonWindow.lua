-- The Dungeon Quests window (lead sections 303 item 6 and 318), end to end
-- on the whole add-on loaded on a fake client: opened by the slash word and
-- by the arrow menu, a dungeon picked from the list, Show on map sets the
-- player's waypoint, the search narrows the list, the tabs, the empty
-- panes, and close. Built from the kit's parts only (UI/Kit.lua). A
-- made-up Questie; no quest data of any add-on. Not tested in game.
local _, ns = ...
local tests = {}

local ID = "dungeons"
local DM, SFK = 1581, 209

local function questie(inside)
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [103] = { Id = 103, name = "The Defias Brotherhood", level = 22, requiredLevel = 20, zoneOrSort = DM,
            Starts = { NPC = { 501 } }, preQuestSingle = { 101 }, nextQuestInChain = 0 },
        [201] = { Id = 201, name = "Arugal Must Die", level = 27, requiredLevel = 18, zoneOrSort = SFK,
            Starts = { NPC = { 503 } } },
    }
    local npcs = { [501] = { name = "Gryan", friendlyToFaction = "A" }, [503] = { name = "Sorcerer", friendlyToFaction = "AH" } }
    if inside then
        -- Its giver is inside the Deadmines (Twin low note, icons by group).
        quests[108] = { Id = 108, name = "Deep Inside", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 505 } } }
        npcs[505] = { name = "Prisoner", friendlyToFaction = "A", spawns = { [DM] = { { 10, 10 } } } }
    end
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
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = 1436 })[area] end
    function zones:GetDungeons()
        return { [DM] = { "The Deadmines", {}, nil, { { 40, 42.5, 71.8 } } }, [SFK] = { "Shadowfang Keep" } }
    end
    return db, zones
end

-- opts: questie (false: none), account (the saved account table).
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction(opts.faction or "Alliance"); c.setLevel(18)
    for _, id in ipairs({ 101, 103, 108, 201 }) do c.setQuestDone(id, false) end
    -- R-02: the quest log read (empty unless given); opts.noLog: not read.
    if not opts.noLog then c.setQuestLog(opts.log or {}) end
    c.setZone(1, 1436); c.setPosition(1436, 0.5, 0.5)
    if opts.questie ~= false then
        local db, zones = questie(opts.inside)
        c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(2, 10)
    return c, addon
end

local function open(c)
    c.slashes[ns.id.slash]("dungeons")
    c.advance(2, 20)   -- the index is built in slices
    return c.kitWindows()[ID]
end

local function texts(rec)
    local out = {}
    for _, p in ipairs(rec and rec.parts or {}) do
        if p.text ~= nil then out[#out + 1] = tostring(p.text) end
    end
    return table.concat(out, " | ")
end

local function hasKind(rec, kind)
    for _, p in ipairs(rec and rec.parts or {}) do
        if p.kind == kind then return true end
    end
    return false
end

-- A topic list always has one picked (UI/Kit.lua: the first unless told),
-- so the window opens on the lowest-level dungeon, its Quests tab.
tests["dungeon window: the slash word opens it, built from kit parts, on the first dungeon's Quests"] = function(t)
    local c = boot()
    local rec = open(c)
    t.ok(rec ~= nil, "a kit window")
    t.eq(rec and rec.shown, true, "shown")
    t.ok(hasKind(rec, "topicList"), "the dungeon list on the left")
    t.ok(hasKind(rec, "tabs"), "the tabs")
    t.ok(hasKind(rec, "header"), "the header with search")
    local words = texts(rec)
    t.ok(words:find("Red Silk", 1, true) ~= nil, "the Deadmines first: " .. words)
end

tests["dungeon window: a dungeon picked shows its quests by group; Show on map sets the waypoint"] = function(t)
    local c, addon = boot()
    open(c)
    t.eq(c.kitSelect(ID, "dungeons", 1), true, "the Deadmines, lowest level first")
    local words = texts(c.kitWindows()[ID])
    t.ok(words:find("Red Silk", 1, true) ~= nil, words)
    t.ok(words:find("Pick up before you go", 1, true) ~= nil, words)
    t.ok(words:find("Later", 1, true) ~= nil, words)
    t.eq(c.kitClick(ID, "showOnMap"), true, "the button is there and live")
    local slot = addon.store:get("char", ns.Nav.Waypoint.PATH)
    local wp = type(slot) == "table" and slot.waypoint or nil
    t.ok(wp ~= nil, "a waypoint is set")
    t.eq(wp and { wp.map, wp.x, wp.y, wp.label }, { 1436, 0.425, 0.718, "The Deadmines" })
    t.ok(texts(c.kitWindows()[ID]):find("Waypoint set", 1, true) ~= nil, "and the window says so")
end

tests["dungeon window: search narrows the list"] = function(t)
    local c = boot()
    open(c)
    t.eq(c.kitType(ID, "header", "shadow"), true)
    t.eq(c.kitSelect(ID, "dungeons", 2), false, "one dungeon left")
    t.eq(c.kitSelect(ID, "dungeons", 1), true)
    t.ok(texts(c.kitWindows()[ID]):find("Arugal Must Die", 1, true) ~= nil, "Shadowfang Keep's quest")
    c.kitType(ID, "header", "zzz")
    t.ok(texts(c.kitWindows()[ID]):find(ns.DungeonRead.WHY_NO_MATCH[1], 1, true) ~= nil, "nothing found says so")
end

-- Lead DISPATCH 426: the made-up Questie uses real area numbers, so a case
-- about the Bosses tab gives the add-on it loaded (its own table, made
-- fresh by boot) the boss list it runs on.

local function notes(rec)
    local out = {}
    for _, p in ipairs(rec and rec.parts or {}) do
        if p.note ~= nil then out[#out + 1] = tostring(p.note) end
    end
    return table.concat(out, " | ")
end

-- The tree the kit was last handed for this window, kept as it is drawn and
-- redrawn (the record's parts keep only kind, text and note).
local function keepTree(c)
    local last
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        if id == ID then last = tree end
        local h = real(id, tree, extra)
        if id == ID and type(h) == "table" and type(h.update) == "function" then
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

-- Fails before: the Bosses tab listed only bosses this account had killed,
-- each headed "(N kills)" (UI/DungeonWindow.lua bossesPane).
tests["dungeon window 426: Bosses lists every boss and its drops before the first kill, no kill count"] = function(t)
    do
        local c, addon = boot({ account = { learned = { bossLoot = {
            ["n:501"] = { name = "Gryan", kills = 3, items = { ["item:12"] = { times = 2 } } } } } } })
        addon.BossLootData = { instances = { { id = 9001, area = DM, bosses = {
            { npcs = { 501 }, items = { 11, 12 } },
            { npcs = { 777 }, items = {} },
        } } } }
        c.setItemInfo({ [11] = { name = "Made Up Blade", quality = 2 }, [12] = { name = "Made Up Hat", quality = 3 } })
        local drawn = keepTree(c)
        open(c)
        c.kitSelect(ID, "dungeons", 1)
        t.eq(c.kitSelect(ID, "tabs", 2), true)
        local rec = c.kitWindows()[ID]
        local words = texts(rec)
        t.ok(words:find("Gryan", 1, true) ~= nil, "the boss by its name: " .. words)
        t.ok(words:find("kill", 1, true) == nil, "no kill count: " .. words)
        t.ok(words:find(ns.DungeonRead.BOSS_UNNAMED, 1, true) ~= nil, "a boss nothing names says so, never a number")
        t.ok(words:find("777", 1, true) == nil, "no bare creature number")
        t.ok(words:find(ns.DungeonRead.BOSS_NO_DATA[1], 1, true) ~= nil, "a boss with no list says so")
        t.eq(notes(rec), ns.DungeonRead.SEEN, "only the drop this account saw is marked")
        -- From zflow-dungeon-bosses 01af5a3a (section 303 (e)): each drop is
        -- an item line that carries its item, so the kit shows the game's
        -- own item tooltip on hover; this tab has no Show on map footer.
        local items = {}
        ns.Kit.Each(drawn(), function(part)
            if part.kind == "itemLine" then items[#items + 1] = part.item end
        end)
        t.eq(items, { 11, 12 }, "each item line carries its item")
        t.eq(hasKind(rec, "footer"), false, "no Show on map footer on the Bosses tab")
    end
end

tests["dungeon window: Bosses with no loot seen, and Map with no entrance, say why"] = function(t)
    local c, addon = boot()
    addon.BossLootData = { instances = {} }
    open(c)
    c.kitType(ID, "header", "shadow")
    c.kitSelect(ID, "dungeons", 1)
    t.eq(c.kitSelect(ID, "tabs", 2), true)
    t.ok(texts(c.kitWindows()[ID]):find(ns.DungeonRead.WHY_NO_LOOT[1], 1, true) ~= nil, "no loot seen")
    t.eq(c.kitSelect(ID, "tabs", 3), true)
    t.ok(texts(c.kitWindows()[ID]):find(ns.DungeonRead.WHY_NO_ENTRANCE[1], 1, true) ~= nil, "no entrance")
end

tests["dungeon window: without Questie the window opens and says what is missing"] = function(t)
    local c = boot({ questie = false })
    local rec = open(c)
    t.eq(rec and rec.shown, true)
    t.ok(texts(rec):find(ns.DungeonStates.WHY.noQuestie[1], 1, true) ~= nil, texts(rec))
end

tests["dungeon window: close, and open again from the arrow menu"] = function(t)
    local c = boot()
    open(c)
    t.eq(c.kitClose(ID), true)
    t.eq(c.kitWindows()[ID].shown, false)
    c.slashes[ns.id.slash]("arrow demo")
    c.advance(0.1, 2)
    local q = c.arrows[1]
    t.ok(q ~= nil, "an arrow to right-click")
    if q then
        q.click("right")
        -- B-53: with Questie there the row opens its level; the window
        -- row is the first one in it.
        t.eq(q.enter("dungeons"), true, "the menu has the row")
        t.eq(q.pickRow("dungeons.window"), true, "and its level the window row")
    end
    t.eq(c.kitWindows()[ID].shown, true, "open again")
end

-- Lead section 319: the Z-Flow (arrow) menu row is the main way in; the
-- slash word is the shortcut. Opened first from the menu, nothing before.
tests["dungeon window 319: the Z-Flow menu row opens it the first time"] = function(t)
    local c = boot()
    t.eq(c.kitWindows()[ID], nil, "not made before it is asked for")
    c.slashes[ns.id.slash]("arrow demo")
    c.advance(0.1, 2)
    local q = c.arrows[1]
    t.ok(q ~= nil, "an arrow to right-click")
    if not q then return end
    q.click("right")
    t.eq(q.enter("dungeons"), true, "the menu has the Dungeon quests row")
    t.eq(q.pickRow("dungeons.window"), true, "and its level the window row")
    c.advance(2, 20)
    local rec = c.kitWindows()[ID]
    t.eq(rec and rec.shown, true, "open from the menu")
    t.ok(texts(rec):find("Red Silk", 1, true) ~= nil, "with the first dungeon's quests: " .. texts(rec))
end

-- Twin review 18:06, F1: the window has a name (so the game's Escape list
-- can close it; the kit wires Escape for a named window) and its place is
-- kept when moved, and given back at the next open.
tests["dungeon window F1: a name for Escape, and its place kept over a reload"] = function(t)
    local c, addon = boot()
    local asked
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        asked = extra
        return real(id, tree, extra)
    end
    open(c)
    t.eq(asked and asked.name, ns.id.framePrefix .. "DungeonWindow", "a name of its own")
    t.ok(asked and type(asked.onMoved) == "function", "told when moved")
    t.eq(c.kitDrag(ID, { "CENTER", "CENTER", 30, -40 }, 720, 520), true)
    local saved = addon.store:get("account", ns.DungeonWindow.PATH)
    t.eq(saved, { point = { "CENTER", "CENTER", 30, -40 }, width = 720, height = 520 })
    local c2 = boot({ account = c.saved(ns.id.accountDB) })
    local rec = open(c2)
    t.eq(rec and rec.point, { "CENTER", "CENTER", 30, -40 }, "where it was left")
    t.eq(rec and { rec.width, rec.height }, { 720, 520 }, "the size it was left at")
end

-- Twin review, F3 (lead section 303 item 6): an icon on each quest line,
-- the kit's quest pictures (UI/Kit/Theme.lua Kit.look.icon), by group.
tests["dungeon window F3: each quest line carries the kit's icon for its group"] = function(t)
    local c = boot()
    local last
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        last = tree
        local h = real(id, tree, extra)
        if type(h) == "table" then
            local update = h.update
            h.update = function(now)
                last = now
                return update(now)
            end
        end
        return h
    end
    open(c)
    local icons = {}
    ns.Kit.Each(last, function(part)
        if part.kind == "line" and type(part.text) == "string" then icons[part.text] = part.icon end
    end)
    local look = ns.Kit.look.icon
    t.eq(icons["Red Silk"], look.questAvailable, "a pickup: available")
    t.eq(icons["The Defias Brotherhood"], look.questLater, "a later quest: later")
end

-- Lead DISPATCH 343: the look of the game's dungeon journal. The list
-- shows each dungeon's level range with its name; above the tabs a
-- summary line names the dungeon, its range at the right and its quest
-- count below (all worked out by Nav/DungeonStates.lua).
local function capture(c)
    local box = {}
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        box.tree = tree
        local h = real(id, tree, extra)
        if type(h) == "table" then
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

local function partByKey(tree, key)
    local found
    ns.Kit.Each(tree, function(part)
        if part.key == key then found = part end
    end)
    return found
end

tests["dungeon window 343: the list shows each dungeon's level range"] = function(t)
    local c = boot()
    local box = capture(c)
    open(c)
    local list = partByKey(box.tree, "dungeons")
    t.eq(list and list.items, { "The Deadmines (18-22)", "Shadowfang Keep (27)" })
end

tests["dungeon window 343: a summary line above the tabs: name, level range, quest count"] = function(t)
    local c = boot()
    local box = capture(c)
    open(c)
    local s = partByKey(box.tree, "summary")
    t.ok(s ~= nil, "a summary line")
    t.eq(s and { s.kind, s.text, s.right, s.sub }, { "line", "The Deadmines", "Levels 18-22", "2 quests" })
    local order = {}
    ns.Kit.Each(box.tree, function(part)
        if part.key == "summary" or part.key == "tabs" then order[#order + 1] = part.key end
    end)
    t.eq(order, { "summary", "tabs" }, "the summary stands above the tabs")
    c.kitType(ID, "header", "shadow")
    s = partByKey(box.tree, "summary")
    t.eq(s and { s.text, s.right, s.sub }, { "Shadowfang Keep", "Level 27", "1 quest" }, "follows the pick")
end

-- Twin low note: the other three groups' icons. unfold: a group to open
-- first (Not for you is folded at first).
local function iconsOf(c, unfold)
    local last
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        last = tree
        local h = real(id, tree, extra)
        if type(h) == "table" then
            local update = h.update
            h.update = function(now)
                last = now
                return update(now)
            end
        end
        return h
    end
    open(c)
    if unfold then c.kitClick(ID, "group." .. unfold) end
    local icons = {}
    ns.Kit.Each(last, function(part)
        if part.kind == "line" and type(part.text) == "string" then icons[part.text] = part.icon end
    end)
    return icons
end

tests["dungeon window icons: in your log, inside, and not for you"] = function(t)
    local look = ns.Kit.look.icon
    local icons = iconsOf((boot({ inside = true, log = { { id = 101, title = "Red Silk", objectives = {} } } })))
    t.eq(icons["Red Silk"], look.questInLog, "in your log")
    t.eq(icons["Deep Inside"], look.questAvailable, "inside: the available mark")
    local horde = iconsOf((boot({ faction = "Horde" })), "notforyou")
    t.eq(horde["Red Silk"], look.questNotForYou, "the other faction's quest")
end

-- Owner 2026-12-02: a quest line guides ahead -- who has it, the level
-- it opens at -- and never restates the state its group already names.
tests["dungeon window guide: each quest line says what runs ahead of the player"] = function(t)
    local c = boot()
    local box = capture(c)
    open(c)
    t.eq(c.kitSelect(ID, "dungeons", 1), true, "the Deadmines")
    local subs = {}
    ns.Kit.Each(box.tree, function(p)
        if p.text ~= nil and p.sub ~= nil then subs[tostring(p.text)] = tostring(p.sub) end
    end)
    local red, defias = subs["Red Silk"], subs["The Defias Brotherhood"]
    t.ok(red ~= nil and red:find("From Gryan", 1, true) ~= nil, "who has it, before you go: " .. tostring(red))
    t.ok(red == nil or red:find("Pick it up before you go in.", 1, true) == nil,
        "the state is not restated: " .. tostring(red))
    t.ok(defias ~= nil and defias:find("Available at Level 20", 1, true) ~= nil,
        "the level it opens at: " .. tostring(defias))
    t.ok(defias == nil or defias:find("Come back for it on a later run.", 1, true) == nil,
        "the state is not restated: " .. tostring(defias))
end


return tests
