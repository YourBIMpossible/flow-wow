local _, ns = ...
-- E-new-7 (lead DISPATCH section 1158, C-20 scope): the skinning levelling
-- plan, end to end on the whole add-on loaded on a fake client. A corpse
-- targeted is read (client.targetSkinNeed, CLIENT NEED, stubbed in the
-- fake), and `<slash> skin` lists the beasts that should still give
-- Skinning points. Made-up creatures and quests. Not tested in game.
--
-- Fails before the change: no skin word, and the fake has no
-- c.setTargetSkinNeed.
local tests = {}

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c
end

local function said(c, part)
    local n = 0
    for _, p in ipairs(c.printed) do
        if ns.ItemPresent.Plain(p):find(part, 1, true) then n = n + 1 end
    end
    return n
end

tests["skin word: a corpse read on target is listed with what it needs"] = function(t)
    local c = boot()
    t.eq(type(c.setTargetSkinNeed), "function", "the fake has the corpse read")
    if type(c.setTargetSkinNeed) ~= "function" then return end
    c.setSkillRanks({ Skinning = { rank = 60, max = 75 } })
    c.setTargetSkinNeed({ npc = 90001, name = "Test Boar", level = 12, needs = 20 })
    c.fire("PLAYER_TARGET_CHANGED")
    c.advance(0.1, 2)
    c.slashes[ns.id.slash]("skin")
    t.eq(said(c, "Skinning 60/75"), 1, "the reading heads the plan")
    t.eq(said(c, "Test Boar: needs Skinning 20, read on its corpse"), 1, "the corpse read, as sure")
end

tests["skin word: a quest creature is a first guess, worded as one"] = function(t)
    local c = boot()
    c.setSkillRanks({ Skinning = { rank = 60, max = 75 } })
    c.setQuestLog({ { id = 90100, title = "Test Hunt", objectives = {} } })
    c.setQuestieModule("QuestieDB", {
        QueryQuestSingle = function(id, field)
            if id == 90100 and field == "objectives" then return { { { 90002 } } } end
            return nil
        end,
        QueryNPCSingle = function(id, field)
            if id ~= 90002 then return nil end
            if field == "name" then return "Test Stag" end
            if field == "minLevel" then return 17 end
            if field == "maxLevel" then return 18 end
            return nil
        end,
    })
    c.slashes[ns.id.slash]("skin")
    t.eq(said(c, "Test Stag: about level 17, so it likely needs Skinning 70"), 0, "17 needs 70 by the guess: red at 60, not listed")
    c.setSkillRanks({ Skinning = { rank = 72, max = 150 } })
    c.slashes[ns.id.slash]("skin")
    t.eq(said(c, "Test Stag: about level 17, so it likely needs Skinning 70, if it can be skinned"), 1, "a guess says likely")
end

tests["skin word: without Skinning, says so"] = function(t)
    local c = boot()
    c.slashes[ns.id.slash]("skin")
    t.eq(said(c, "no Skinning reading"), 1)
end

return tests
