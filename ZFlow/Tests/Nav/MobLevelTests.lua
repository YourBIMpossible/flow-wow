local _, ns = ...

-- Tests for ZFlow/Nav/MobLevel.lua (FLOW-PARITY A2-12, option (a); lead
-- section 989 item 4): a mob's level range from the player's own Questie NPC
-- row (QuestieDB.GetNPC: minLevel, maxLevel), for the drop lines on a step
-- with no place (Nav/DropLines.lua DL.Lines' levelOf). Real data only: a
-- level not given as numbers, or the wrong way round, is no level. Fails
-- before: there is no MobLevel.

local tests = {}

local function ML() return ns.Nav.MobLevel end

tests["mob level A2-12: a range, one level, or nothing"] = function(t)
    t.eq(type(ML()), "table")
    if type(ML()) ~= "table" then return end
    t.eq({ ML().Of({ minLevel = 12, maxLevel = 14 }) }, { 12, 14 })
    t.eq({ ML().Of({ minLevel = 12, maxLevel = 12 }) }, { 12, 12 }, "one level")
    t.eq(ML().Of({ minLevel = 14, maxLevel = 12 }), nil, "the wrong way round: no level")
    t.eq(ML().Of({ minLevel = "12", maxLevel = 14 }), nil, "not a number")
    t.eq(ML().Of({ minLevel = 0, maxLevel = 0 }), nil, "0 is no level")
    t.eq(ML().Of({ maxLevel = 14 }), nil, "no low end")
    t.eq(ML().Of(nil), nil)
end

tests["mob level A2-12: levelOf over the player's Questie, guarded"] = function(t)
    if type(ML()) ~= "table" then return t.ok(false, "no MobLevel") end
    local db = { GetNPC = function(id)
        if id == 101 then return { minLevel = 12, maxLevel = 14 } end
        if id == 666 then error("broken row") end
        return nil
    end }
    local levelOf = ML().From(db)
    t.eq({ levelOf(101) }, { 12, 14 })
    t.eq(levelOf(102), nil, "Questie has no such NPC")
    t.eq(levelOf(666), nil, "a read that raises gives no level")
    t.eq(ML().From(nil), nil, "no Questie: no levelOf")
    t.eq(ML().From({}), nil, "no GetNPC: no levelOf")
end

tests["drop lines A2-12: the level after the name, in our own words"] = function(t)
    local DL = ns.Nav.DropLines
    local rows = { { npc = 101, name = "Gnoll Brute", times = 4, looted = 40, share = 10 },
                   { npc = 102, name = "Gnoll Pup", times = 1, looted = 3 } }
    local function levelOf(npc)
        if npc == 101 then return 12, 14 end
        if npc == 102 then return 9, 9 end
        return nil
    end
    local lines = DL.Lines(rows, levelOf)
    t.eq(lines[1], "Gnoll Brute (level 12-14): 4 of your 40 loots (10%)")
    t.eq(lines[2], "Gnoll Pup (level 9): 1 of your 3 loots")
    t.eq(DL.Lines(rows, nil)[1], "Gnoll Brute: 4 of your 40 loots (10%)", "no levelOf: as before")
end

return tests
