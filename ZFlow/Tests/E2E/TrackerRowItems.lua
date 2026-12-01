local _, ns = ...

-- End to end (A2-18 l3, lead section 1010): the quest's own item on every
-- route tracker row, not only the current one, on the whole add-on with a
-- fake client. Each line names the item only: no button, it uses nothing.
-- Made-up quests, items and places; not tested in game.

local tests = {}

local MAP = 1436
local WHISTLE = 7001
local SICKLE = 7002

local function questie(many)
    local quests = {
        [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } },
        [402] = { ObjectiveData = { { Type = "monster", Id = 9102 } } },
    }
    local npcs = {
        [9101] = { name = "Boar", spawns = { [40] = { { 55, 50 } } } },
        [9102] = { name = "Herb Thing", spawns = { [40] = { { 20, 50 } } } },
    }
    if many then
        -- Boars in two places, Herbs in three (its objectives; turn-ins
        -- are given but show only once a quest is done).
        quests[401] = { ObjectiveData = { { Type = "monster", Id = 9101 }, { Type = "monster", Id = 9103 } },
            finishedBy = { { 9105 } } }
        quests[402] = { ObjectiveData = { { Type = "monster", Id = 9102 }, { Type = "monster", Id = 9104 },
            { Type = "monster", Id = 9107 } }, finishedBy = { { 9106 } } }
        npcs[9103] = { name = "Old Boar", spawns = { [40] = { { 60, 50 } } } }
        npcs[9104] = { name = "Herb Root", spawns = { [40] = { { 15, 50 } } } }
        npcs[9107] = { name = "Herb Bud", spawns = { [40] = { { 25, 50 } } } }
        npcs[9105] = { name = "Boar Master", spawns = { [40] = { { 65, 50 } } } }
        npcs[9106] = { name = "Herbalist", spawns = { [40] = { { 10, 50 } } } }
    end
    local db = {}
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    return db, zones
end

local BOARS = { id = 401, title = "Boars", objectives = { { text = "Boars called: 0/4" } } }
local HERBS = { id = 402, title = "Herbs", objectives = { { text = "Herbs: 0/5" } } }
local BOARS2 = { id = 401, title = "Boars",
    objectives = { { text = "Boars called: 0/4" }, { text = "Old Boar slain: 0/1" } } }
local HERBS2 = { id = 402, title = "Herbs", objectives = { { text = "Herbs: 0/5" }, { text = "Roots: 0/2" }, { text = "Buds: 0/3" } } }

-- opts: count (of the whistle in the bags), use (can it be used), item
-- (false: the quest has no item), second (the sickle's count for the
-- second quest; false: that quest has no item)
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie(opts.many)
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    if opts.many then c.setQuestLog({ BOARS2, HERBS2 }) else c.setQuestLog({ BOARS, HERBS }) end
    if opts.item ~= false then
        c.setQuestItem(401, WHISTLE)
        c.setItemCount(WHISTLE, opts.count == nil and 1 or opts.count)
        c.setItemUse(WHISTLE, opts.use == nil or opts.use)
        c.setItemInfo({ [WHISTLE] = { name = "Test Whistle", quality = 1 },
                        [SICKLE] = { name = "Test Sickle", quality = 2 } })
        c.setItemTexture(WHISTLE, 134400)
    end
    if opts.second ~= false then
        c.setQuestItem(402, SICKLE)
        c.setItemCount(SICKLE, opts.second or 2)
        c.setItemUse(SICKLE, true)
        c.setItemTexture(SICKLE, 134401)
    end
    local seen = {}
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        local h = real(id, tree, extra)
        if id == ns.RouteTracker.ID then
            seen.tree = tree
            if type(h) == "table" and type(h.update) == "function" then
                local update = h.update
                h.update = function(now) seen.tree = now; return update(now) end
            end
        end
        return h
    end
    c.trackerSeen = seen
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    c.slashes[ns.id.slash]("route")
    c.advance(2, 10)
    return c, addon
end

-- The tracker's parts as the kit was last given them (the fake client's
-- window record keeps only kind, key and text; boot keeps the tree itself).
local function parts(c)
    local w = c.kitWindows()[ns.RouteTracker.ID]
    local tree = c.trackerSeen and c.trackerSeen.tree or nil
    return tree and tree.children or {}, w
end

local function part(c, key)
    for i, p in ipairs((parts(c))) do
        if p.key == key then return p, i end
    end
    return nil
end

local function after(c, key)
    local list = parts(c)
    local _, at = part(c, key)
    if at == nil then return nil end
    return list[at + 1]
end

tests["tracker row items: a row after the current one carries its quest's item"] = function(t)
    local c = boot()
    local cur = part(c, "current")
    t.eq(cur and cur.text, "Boars 0/4")
    t.eq(after(c, "current") and after(c, "current").name, "Test Whistle", "the current row's item, as before")
    local nx = part(c, "next1")
    t.eq(nx and nx.text, "Herbs 0/5")
    local item = after(c, "next1")
    t.eq(item and item.kind, "itemLine", "the next row has its item line")
    t.eq(item and item.name, "Test Sickle")
    t.eq(item and item.count, 2)
    t.eq(item and item.icon, 134401)
    t.eq(item and item.quality, 2)
    t.eq(item and item.note, ns.RouteTracker.ITEM_NOTE)
    t.eq(item and item.onClick, nil, "a line, not a button: it uses nothing")
end

tests["tracker row items: a row with no item has no item field and no line"] = function(t)
    local c = boot({ second = false })
    local nx = part(c, "next1")
    t.eq(nx and nx.text, "Herbs 0/5")
    t.eq(nx and nx.item, nil, "no item field on the row's line")
    local following = after(c, "next1")
    t.ok(following == nil or following.kind ~= "itemLine", "no item line under it")
end

tests["tracker row items: the count is read again, and a used-up item goes"] = function(t)
    local c = boot({ second = 3 })
    t.eq(after(c, "next1") and after(c, "next1").count, 3)
    c.setItemCount(SICKLE, 1)
    c.advance(5, 60)
    t.eq(after(c, "next1") and after(c, "next1").count, 1, "not the stale 3")
    c.setItemCount(SICKLE, 0)
    c.advance(5, 60)
    local following = after(c, "next1")
    t.ok(following == nil or following.kind ~= "itemLine", "none left in the bags: no line")
end

-- Lead ruling (A2-18 l3): a quest's item line shows once, under the first
-- row of that quest; its other rows share it. The current row's line is
-- that one line for the current quest.
tests["tracker row items: a quest with several rows shows its item line once"] = function(t)
    local c = boot({ many = true })
    local list = parts(c)
    local keys, rowsOf = {}, { Boars = 0, Herbs = 0 }
    local lines = {}
    local firstHerbs
    for i, p in ipairs(list) do
        keys[#keys + 1] = tostring(p.key)
        if p.kind == "line" and type(p.text) == "string" then
            local name = p.text:match("^(%a+)")
            if rowsOf[name] then
                rowsOf[name] = rowsOf[name] + 1
                if name == "Herbs" and firstHerbs == nil then firstHerbs = i end
            end
        end
        if p.kind == "itemLine" then lines[p.name] = (lines[p.name] or 0) + 1 end
    end
    local seen = table.concat(keys, ",")
    t.ok(rowsOf.Herbs >= 3, "Herbs has three rows: " .. seen)
    t.ok(rowsOf.Boars >= 2, "Boars has several rows: " .. seen)
    t.eq(lines["Test Sickle"], 1, "the sickle once: " .. seen)
    t.eq(lines["Test Whistle"], 1, "the whistle once, under the current row: " .. seen)
    t.eq(after(c, "current") and after(c, "current").name, "Test Whistle")
    local under = firstHerbs and list[firstHerbs + 1]
    t.eq(under and under.name, "Test Sickle", "under the first Herbs row")
end

return tests
