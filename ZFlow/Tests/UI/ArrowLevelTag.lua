-- Parity row C-13 on the quest arrow: the quest's level tag stands after the
-- step's name on the arrow's label line, as it does on the tracker's rows
-- (Nav/QuestLevel.lua). The tag is the questLevel module's; the arrow adds
-- nothing of its own and says nothing when there is none. The step's name
-- for the menu and the minimap pin stays untagged. Fake client; not seen in
-- game.
local _, ns = ...

local A = ns.Arrow

local function client()
    local c = ns.make.fakeClient()
    c.setScreen(1024, 768)
    c.setZone(1, 1411)
    c.setFacing(0)
    c.setPosition(1411, 0.5, 0.5)
    c.setMapSize(1411, 1000, 500)
    return c
end

local function quest(id)
    return { place = { cont = 1, map = 1411, x = 0.5, y = 0.3 }, label = "Gnoll Trouble", quest = id }
end

return {
    ["arrow level tag: a copy with the tag of the step's quest"] = function(t)
        t.ok(type(A.LevelTagged) == "function", "Arrow.LevelTagged exists")
        if type(A.LevelTagged) ~= "function" then return end
        local asked
        local step = quest(11)
        local out = A.LevelTagged(step, function(id) asked = id return " [16]" end)
        t.eq(asked, 11)
        t.eq(out.levelTag, " [16]")
        t.eq(out.label, "Gnoll Trouble", "the name is not changed")
        t.eq(step.levelTag, nil, "the step handed in is not changed")
    end,

    ["arrow level tag: no quest, no tag, a raise: the same step"] = function(t)
        if type(A.LevelTagged) ~= "function" then t.ok(false, "Arrow.LevelTagged exists") return end
        local tag = function() return " [16]" end
        local none = quest(nil)
        t.ok(A.LevelTagged(none, tag) == none, "no quest id")
        local step = quest(11)
        t.ok(A.LevelTagged(step, function() return "" end) == step, "an empty tag")
        t.ok(A.LevelTagged(step, function() return 16 end) == step, "not a string")
        t.ok(A.LevelTagged(step, function() error("no") end) == step, "a raise")
        t.ok(A.LevelTagged(step, nil) == step, "no reader")
        local worded = quest(11)
        worded.lines = { "Gnoll Trouble", "more" }
        t.ok(A.LevelTagged(worded, tag) == worded, "a step with lines of its own")
        t.eq(A.LevelTagged(nil, tag), nil)
    end,

    ["arrow level tag: the tag stands after the name on the label line"] = function(t)
        local c = client()
        local step = quest(11)
        step.levelTag = " [16]"
        local got = A.GuideSource(c, {}, { quest = step }).lines.quest
        t.eq(got[1], "Gnoll Trouble [16]")
        local plain = A.GuideSource(c, {}, { quest = quest(11) }).lines.quest
        t.eq(plain[1], "Gnoll Trouble")
    end,
}
