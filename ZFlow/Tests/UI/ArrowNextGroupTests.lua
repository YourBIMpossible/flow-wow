-- Two small arrow parts, over the fake client; no game client. Not seen in
-- game.
--   1. A2-25: under a kill step that hops between mob groups
--      (Nav/MobHopStep.lua hop.next), one line with the next group's
--      distance. No next group, no line. A group that is another open
--      objective's is named by it (hop.title, hop.next.title), and in a
--      group the last line says the area, not "you're here".
--   2. A2-23: the arrow provides StepKind() -> the step's family and its
--      label, for the minimap pin's hover words.
local _, ns = ...

local A = ns.Arrow

local function start()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true } })
    c.setScreen(1024, 768)
    c.setZone(1, 1411)
    c.setFacing(0)
    c.setPosition(1411, 0.5, 0.5)
    c.setMapSize(1411, 1000, 500)
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    local a = A.Declare(k, d)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, a
end

local function kill(hop)
    return { place = { cont = 1, map = 1411, x = 0.5, y = 0.3 }, label = "Kill boars", hop = hop }
end

return {
    ["arrow next group: the words, whole yards"] = function(t)
        t.ok(type(A.NextGroup) == "function", "Arrow.NextGroup exists")
        if type(A.NextGroup) ~= "function" then return end
        local step = kill({ n = 1, of = 3, yards = 10, next = { n = 2, yards = 84.7 } })
        local out = A.NextGroup(step)
        t.eq(out.nextGroup, "More 84 yd away")
        t.eq(step.nextGroup, nil, "the step handed in is not changed")
        t.eq(out.label, "Kill boars")
    end,

    ["arrow next group: no next group, the same step"] = function(t)
        if type(A.NextGroup) ~= "function" then t.ok(false, "Arrow.NextGroup exists") return end
        local none = kill({ n = 3, of = 3, yards = 10 })
        t.ok(A.NextGroup(none) == none, "no hop.next")
        local plain = kill(nil)
        t.ok(A.NextGroup(plain) == plain, "no hop")
        local noYards = kill({ n = 1, of = 3, next = { n = 2 } })
        t.ok(A.NextGroup(noYards) == noYards, "next without yards")
        local bad = kill({ n = 1, of = 3, next = { n = 2, yards = 0 / 0 } })
        t.ok(A.NextGroup(bad) == bad, "not a number")
        local text = kill({ n = 1, of = 3, next = { n = 2, yards = "84" } })
        t.ok(A.NextGroup(text) == text, "a string is not a distance")
        t.eq(A.NextGroup(nil), nil)
    end,

    ["arrow next group: the line stands under the label"] = function(t)
        local _, c = start()
        local step = kill(nil)
        step.nextGroup = "More 84 yd away"
        local got = A.GuideSource(c, {}, { quest = step }).lines.quest
        t.eq(got[1], "Kill boars")
        t.eq(got[2], "More 84 yd away")
        local without = A.GuideSource(c, {}, { quest = kill(nil) }).lines.quest
        t.eq(without[2] == "More 84 yd away", false, "no line without it")
    end,

    ["arrow next group: a group of another objective is named by it"] = function(t)
        local step = kill({ n = 1, of = 3, yards = 40, title = "Wolf slain: 0/5" })
        local out = A.NextGroup(step)
        t.eq(out.hopFor, "This group: Wolf slain: 0/5")
        t.eq(out.nextGroup, nil, "no next group, no distance line")
        t.eq(step.hopFor, nil, "the step handed in is not changed")
        local both = A.NextGroup(kill({ n = 1, of = 3, yards = 40, title = "Wolf slain: 0/5",
            next = { n = 2, yards = 84.7, title = "Boar Tusk: 1/4" } }))
        t.eq(both.hopFor, "This group: Wolf slain: 0/5")
        t.eq(both.nextGroup, "More 84 yd away: Boar Tusk: 1/4")
        local own = A.NextGroup(kill({ n = 1, of = 3, yards = 40, next = { n = 2, yards = 84.7, title = "" } }))
        t.eq(own.hopFor, nil, "the step's own group has no name line")
        t.eq(own.nextGroup, "More 84 yd away", "an empty title is no title")
        local odd = kill({ n = 1, of = 3, title = 7 })
        t.ok(A.NextGroup(odd) == odd, "a title that is not words: the same step")
    end,

    ["arrow next group: the group's name stands between the label and the distance"] = function(t)
        local _, c = start()
        local step = kill(nil)
        step.hopFor = "This group: Wolf slain: 0/5"
        step.nextGroup = "More 84 yd away"
        local got = A.GuideSource(c, {}, { quest = step }).lines.quest
        t.eq(got[1], "Kill boars")
        t.eq(got[2], "This group: Wolf slain: 0/5")
        t.eq(got[3], "More 84 yd away")
    end,

    ["arrow next group: in a group the last line says the area"] = function(t)
        local _, c = start()
        local function last(step)
            local got = A.GuideSource(c, {}, { quest = step }).lines.quest
            return got[#got]
        end
        local inGroup = kill({ n = 1, of = 3, yards = 0 })
        inGroup.place = { cont = 1, map = 1411, x = 0.5, y = 0.5 }
        t.eq(last(inGroup), A.AREA_TEXT)
        local plain = kill(nil)
        plain.place = { cont = 1, map = 1411, x = 0.5, y = 0.5 }
        t.eq(last(plain), A.HERE_TEXT, "a step with no groups keeps its words")
    end,

    ["arrow there: arrived with a quest mob's plate in view, the last line names it"] = function(t)
        local _, c = start()
        local function last(step)
            local got = A.GuideSource(c, {}, { quest = step }).lines.quest
            return got[#got]
        end
        t.eq(A.THERE_TEXT, "In view: %s")
        local here = kill(nil)
        here.place = { cont = 1, map = 1411, x = 0.5, y = 0.5 }
        here.there = "Mottled Boar"
        t.eq(last(here), "In view: Mottled Boar")
        here.there = ""
        t.eq(last(here), A.HERE_TEXT, "an empty name is no name")
        here.there = 7
        t.eq(last(here), A.HERE_TEXT, "a name that is not words")
        local far = kill(nil)
        far.there = "Mottled Boar"
        t.ok(last(far) ~= "In view: Mottled Boar", "not arrived: the distance stays")
        local corpse = kill(nil)
        corpse.place = { cont = 1, map = 1411, x = 0.5, y = 0.5 }
        corpse.corpse, corpse.there = true, "Mottled Boar"
        t.eq(last(corpse), A.CORPSE_HERE, "a corpse step keeps its own line")
        local group = kill({ n = 1, of = 3, yards = 0 })
        group.place = { cont = 1, map = 1411, x = 0.5, y = 0.5 }
        group.there = "Mottled Boar"
        t.eq(last(group), A.AREA_TEXT, "a mob group keeps the area's words")
    end,

    ["arrow step kind: provided, the family and the label"] = function(t)
        local k, _, a = start()
        local arrow = k.use(A.NAME)
        t.ok(type(arrow) == "table" and type(arrow.StepKind) == "function", "StepKind is provided")
        if type(arrow) ~= "table" or type(arrow.StepKind) ~= "function" then return end
        local kind, label = arrow.StepKind()
        t.eq(kind, nil)
        t.eq(label, nil)
        a.setGuide(function() return { quest = { label = "Go to the pin", family = "waypoint", place = { cont = 1, map = 1411, x = 0.5, y = 0.3 } } } end)
        t.eq(a.family(), "waypoint")
        kind, label = arrow.StepKind()
        t.eq(kind, "waypoint")
        t.eq(label, "Go to the pin")
    end,
}
