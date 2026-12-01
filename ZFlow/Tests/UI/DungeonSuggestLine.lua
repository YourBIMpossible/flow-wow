-- FLOW-PARITY B-54 (lead section 1144; Zen's RECHECK at f74a2fcc; Flow
-- b657e6e5 Modules/Nav/Dungeons.lua D:Best :957-963, D:Suggest :789): while
-- "Suggest dungeons" is on (off as made, lead section 1031), the Dungeon
-- Quests window's head says the run worth doing, from Nav/DungeonBadge.lua
-- B.Status(B.Build(k, st)) data: its name and your measured ratio, in our
-- words. Nothing when the setting is off, the run is not measured, or it
-- is below B.THRESHOLD or has fewer than B.MIN_QUESTS quests for you.
-- A made-up Questie and a stand-in dungeonVisit; not tested in game.
-- Red before: nothing showed the suggestion (B.Build had no caller).
local _, ns = ...
local tests = {}

local M = ns.DungeonMenuWindow
local ID = "dungeonMenu"
local DM, SFK = 1581, 209

local function questie()
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [102] = { Id = 102, name = "Collecting Memories", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [104] = { Id = 104, name = "Oh Brother", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
        [201] = { Id = 201, name = "Arugal Must Die", level = 27, requiredLevel = 18, zoneOrSort = SFK,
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
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = 1436 })[area] end
    function zones:GetDungeons()
        return { [DM] = { "The Deadmines", {}, nil, { { 40, 42.5, 71.8 } } }, [SFK] = { "Shadowfang Keep" } }
    end
    return db, zones
end

-- opts: ratios ({ [dungeon name] = ratio }), suggest (the setting).
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    for _, id in ipairs({ 101, 102, 104, 201 }) do c.setQuestDone(id, false) end
    c.setZone(1, 1436); c.setPosition(1436, 0.5, 0.5)
    c.setQuestLog({})
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    ns.Settings.Rows.Declare(k)
    local ratios = opts.ratios or {}
    k:Module({
        name = "dungeonVisit",
        provides = { Ratio = function(name) return ratios[name] end, LastLine = function() return nil end },
        start = function() end,
    })
    local api = M.Declare(k, ns.diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    if opts.suggest then k.settings:set(ns.DungeonBadge.SUGGEST_SETTING, true) end
    return k, c, api
end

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

local function suggestPart(c, api)
    local drawn = keepTree(c)
    api.Open()
    c.advance(2, 20)
    api.Close()
    api.Open()
    c.advance(1, 5)
    local found
    ns.Kit.Each(drawn(), function(part)
        if part.key == "suggest" then found = part end
    end)
    return found
end

tests["dungeon suggest B-54: on, a measured run with quests for you: one line at the head"] = function(t)
    if type(M.SUGGEST) ~= "string" then return t.ok(false, "no M.SUGGEST") end
    local _, c, api = boot({ suggest = true, ratios = { ["The Deadmines"] = 2 } })
    local part = suggestPart(c, api)
    t.eq(part and part.text, M.SUGGEST:format("The Deadmines", 2))
    t.ok(not M.SUGGEST:find("Flow", 1, true), "our own words")
end

tests["dungeon suggest B-54: off (as made), nothing"] = function(t)
    local _, c, api = boot({ ratios = { ["The Deadmines"] = 2 } })
    t.eq(suggestPart(c, api), nil)
end

tests["dungeon suggest B-54: unmeasured, or below the threshold: nothing"] = function(t)
    local _, c, api = boot({ suggest = true })
    t.eq(suggestPart(c, api), nil, "no run measured")
    local _, c2, api2 = boot({ suggest = true, ratios = { ["The Deadmines"] = 1.1 } })
    t.eq(suggestPart(c2, api2), nil, "below the threshold")
end

tests["dungeon suggest B-54: the line from the badge's data, pure"] = function(t)
    if type(M.SuggestLine) ~= "function" then return t.ok(false, "no M.SuggestLine") end
    t.eq(M.SuggestLine({ best = { key = DM, name = "The Deadmines", ratio = 2.5 } }),
        M.SUGGEST:format("The Deadmines", 2.5))
    t.eq(M.SuggestLine({ best = { key = DM, name = "The Deadmines", ratio = 2.5 }, inside = true }), nil,
        "inside a dungeon: none")
    t.eq(M.SuggestLine({ prepared = { key = DM, name = "The Deadmines", ratio = 2.5 } }), nil,
        "a run prepared is not a suggestion")
    t.eq(M.SuggestLine(nil), nil)
end

return tests
