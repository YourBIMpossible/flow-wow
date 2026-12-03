local _, ns = ...
-- build-dungeon-visual, the guide half (owner 2026-12-02: "None of these
-- guides are helpful. They just tell you what you already know after the
-- fact."). Guidance runs ahead of the player or it is decoration:
--   * no row composes a line that restates the quest's state (the old
--     per-state "next" lines, and the tracker's "In your log: finish it
--     before you leave", are gone);
--   * the before-you-enter list names who hands a quest out (its giver),
--     and keeps the prospective facts (what comes first, at what level);
--   * inside, the missable is said before it is missed: a quest that
--     starts from an item dropped inside says so, with the item's name.
-- Made-up quests, givers and items. Not tested in game.
local tests = {}

local S = ns.DungeonStates

-- ------------------------------------------------------------- the pane itself
-- Helpers in the shape of Tests/Nav/DungeonStates.lua.

local function q(id, over)
    local out = { Id = id, name = "Quest " .. id, level = 20, requiredLevel = 15 }
    for k, v in pairs(over or {}) do out[k] = v end
    return out
end

local function ctx(quests, over)
    local c = {
        level = 20, done = {}, log = {},
        get = function(id) return quests[id] end,
        eligible = function() return true end,
        dungeonOf = function() return nil end,
        inside = function() return false end,
        atEntrance = function() return false end,
    }
    for k, v in pairs(over or {}) do c[k] = v end
    return c
end

local function everyRow(pane, fn)
    for _, g in ipairs(pane.groups) do
        for _, r in ipairs(g.rows) do fn(g, r) end
    end
end

tests["dungeon guide: no pane row carries a state-restating next line, for any state"] = function(t)
    local quests = {
        [1] = q(1, { name = "In log" }),
        [2] = q(2, { name = "Easy pickup" }),
        [3] = q(3, { name = "Later one", level = 30, requiredLevel = 26 }),
        [4] = q(4, { name = "Opens inside" }),
        [5] = q(5, { name = "Chained", preQuestSingle = { 2 } }),
    }
    local pane = S.Pane({ available = true, dungeon = { key = 7, name = "The Deadmines" },
        quests = { quests[1], quests[2], quests[3], quests[4], quests[5] },
        ctx = ctx(quests, { log = { [1] = true },
            inside = function(qu) return qu.Id == 4 end }) })
    t.eq(S.NEXT, nil, "the per-state lines are gone from the states module")
    local n = 0
    everyRow(pane, function(_, r)
        n = n + 1
        t.eq(r.next, nil, tostring(r.name) .. ": no next line")
    end)
    t.eq(n, 5, "all five quests placed")
end

tests["dungeon guide: a quest to pick up names its giver; one in your log does not"] = function(t)
    local quests = {
        [1] = q(1, { name = "In log", giverName = "Gryan" }),
        [2] = q(2, { name = "Easy pickup", giverName = "Gryan" }),
        [3] = q(3, { name = "Chained", giverName = "Gryan", preQuestSingle = { 2 } }),
    }
    local pane = S.Pane({ available = true, dungeon = { key = 7, name = "The Deadmines" },
        quests = { quests[1], quests[2], quests[3] },
        ctx = ctx(quests, { log = { [1] = true } }) })
    local byName = {}
    everyRow(pane, function(_, r) byName[r.name] = r end)
    t.eq(byName["Easy pickup"] and byName["Easy pickup"].giver, "From Gryan", "the giver, before you go")
    t.eq(byName["Chained"] and byName["Chained"].giver, "From Gryan", "an unlock names its giver too")
    t.eq(byName["In log"] and byName["In log"].giver, nil, "already yours: no giver line")
    local chained = byName["Chained"]
    t.ok(chained and chained.note ~= nil and chained.note:find("First:", 1, true) == 1,
        "what comes first survives: " .. tostring(chained and chained.note))
end

-- ------------------------------------------------------- the window's own text

-- The same made-up world as the dungeon window's tests, plus a quest
-- that starts from an item dropped inside (the missable).
local function gQuestie()
    local DM, SFK = 1581, 209
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [103] = { Id = 103, name = "The Defias Brotherhood", level = 22, requiredLevel = 20, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [109] = { Id = 109, name = "The Sealed Letter", level = 19, requiredLevel = 16, zoneOrSort = DM,
            Starts = { Item = { 900 } } },
        [201] = { Id = 201, name = "Arugal Must Die", level = 27, requiredLevel = 18, zoneOrSort = SFK,
            Starts = { NPC = { 503 } } },
    }
    local npcs = { [501] = { name = "Gryan", friendlyToFaction = "A" },
        [503] = { name = "Sorcerer", friendlyToFaction = "AH" } }
    local db = { QuestPointers = {} }
    for id in pairs(quests) do db.QuestPointers[id] = true end
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    function db.QueryQuestSingle(id, field)
        local qq = quests[id]
        if not qq then return nil end
        if field == "questLevel" then return qq.level end
        return qq[field]
    end
    function db.QueryNPCSingle(id, field) return npcs[id] and npcs[id][field] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = 1436 })[area] end
    function zones:GetDungeons()
        return { [DM] = { "The Deadmines", {}, nil, { { 40, 42.5, 71.8 } } }, [SFK] = { "Shadowfang Keep" } }
    end
    return db, zones
end

local ID = "dungeons"

local function wBoot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    for _, id in ipairs({ 101, 103, 109, 201 }) do c.setQuestDone(id, false) end
    c.setQuestLog({})
    c.setZone(1, 1436); c.setPosition(1436, 0.5, 0.5)
    local db, zones = gQuestie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setItemInfo({ [900] = { name = "Sealed Letter" } })
    ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(2, 10)
    return c
end

local function wCapture(c)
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

local function subsOf(tree)
    local subs = {}
    ns.Kit.Each(tree, function(p)
        if p.text ~= nil and p.sub ~= nil then subs[tostring(p.text)] = tostring(p.sub) end
    end)
    return subs
end

local function anyText(tree, needle)
    local hit = false
    ns.Kit.Each(tree, function(p)
        if hit then return end
        for _, field in ipairs({ "text", "sub", "note", "right" }) do
            local v = p[field]
            if type(v) == "string" and v:find(needle, 1, true) ~= nil then hit = true end
        end
    end)
    return hit
end

local RESTATED = { "Pick it up before you go in.", "Do it on this run.",
    "Do the quests named first, then pick this one up.",
    "You pick it up inside, during the run.",
    "It opens during the run; pick it up there.",
    "Come back for it on a later run.",
    "Its lead-in is long; leave it for a later run.",
    "In your log: finish it before you leave." }

tests["dungeon guide: the window's quest lines guide ahead, not after"] = function(t)
    local c = wBoot()
    local box = wCapture(c)
    c.slashes[ns.id.slash]("dungeons")
    c.advance(2, 20)
    t.eq(c.kitSelect(ID, "dungeons", 1), true, "the Deadmines")
    local subs = subsOf(box.tree)
    local red = subs["Red Silk"]
    t.ok(red ~= nil and red:find("From Gryan", 1, true) ~= nil,
        "the pick-up list names the giver: " .. tostring(red))
    local defias = subs["The Defias Brotherhood"]
    t.ok(defias ~= nil and defias:find("Available at Level 20", 1, true) ~= nil,
        "the level it needs is the line: " .. tostring(defias))
    local letter = subs["The Sealed Letter"]
    t.ok(letter ~= nil and letter:find("Starts from", 1, true) ~= nil
        and letter:find("Sealed Letter", 1, true) ~= nil,
        "the missable says what it starts from: " .. tostring(letter))
    for _, line in ipairs(RESTATED) do
        t.eq(anyText(box.tree, line), false, "not composed: " .. line)
    end
end

-- ------------------------------------------------------ the tracker's own text

-- The dungeon tracker's harness (the shape of its own tests).
local function tQuestie()
    local DM = 1581
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [102] = { Id = 102, name = "Collecting Memories", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
    }
    local db = { QuestPointers = { [101] = true, [102] = true } }
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC() return { name = "Gryan", friendlyToFaction = "A" } end
    function db.QueryQuestSingle(id, field)
        local qq = quests[id]
        if not qq then return nil end
        if field == "questLevel" then return qq.level end
        return qq[field]
    end
    local zones = {}
    function zones:GetDungeons()
        return { [DM] = { "The Deadmines" } }
    end
    return db, zones
end

local TID = "dungeonTracker"

tests["dungeon guide: the tracker carries no state-restating line under a quest in your log"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance")
    c.setLevel(18)
    c.setQuestDone(101, false); c.setQuestDone(102, false)
    c.setQuestLog({ { id = 101, title = "Red Silk", objectives = {} } })
    c.setInstance({ inside = true, kind = "party" })
    c.setInstanceName("The Deadmines")
    local db, zones = tQuestie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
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
    ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(3, 30)
    local found = false
    ns.Kit.Each(box.tree, function(p)
        if p.text == "Red Silk" then found = true end
    end)
    t.ok(box.tree ~= nil and found, "the tracker stands with Red Silk on it")
    t.eq(anyText(box.tree, "finish it before you leave"), false,
        "the named line is not composed anywhere in the tracker")
    local sub
    ns.Kit.Each(box.tree, function(p)
        if p.text == "Red Silk" then sub = p.sub end
    end)
    t.eq(sub, nil, "Red Silk stands on its own: no chain, no restatement")
end

return tests
