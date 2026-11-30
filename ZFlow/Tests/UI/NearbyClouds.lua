local _, ns = ...

-- The minimap clouds (E-63's half of the nearby-nodes design):
-- one soft cloud per group of recorded spots, tan for Mining,
-- green for Herbalism, sized by how many spots are grouped,
-- a faint wash (alpha 0.22) with no edge. A group the minimap
-- can only put at its rim gets no cloud — a wash at the rim
-- would point where nothing is. Red before the code: there is
-- no NearbyClouds module.

local NC = ns.NearbyClouds
local tests = {}

tests["clouds: a group's spec is sized by its count, capped"] = function(t)
    t.ok(NC ~= nil, "the module stands")
    if not NC then return end
    local one = NC.Spec({ prof = "Mining", x = 0.5, y = 0.5, count = 1 })
    t.eq(one.size, 14, "one spot: 14px")
    t.eq(NC.Spec({ prof = "Mining", x = 0.5, y = 0.5, count = 3 }).size, 22, "three spots: +4 each")
    t.eq(NC.Spec({ prof = "Mining", x = 0.5, y = 0.5, count = 9 }).size, 34, "capped at 34px")
    t.eq(one.alpha, 0.22, "a wash, never dominant")
    t.eq(one.soft, true, "soft: a filled circle with no edge, no ring, no dots")
    t.eq({ one.r, one.g, one.b }, NC.TAN, "Mining is tan")
    local herb = NC.Spec({ prof = "Herbalism", x = 0.5, y = 0.5, count = 1 })
    t.eq({ herb.r, herb.g, herb.b }, NC.GREEN, "Herbalism is green")
    t.eq(NC.Spec({ prof = "Fishing", x = 0.5, y = 0.5, count = 1 }), nil, "a profession the data leaves out: no cloud")
    t.eq(NC.Spec(nil), nil)
end

tests["clouds: one look places a cloud per group on the minimap, and the next look tidies up"] = function(t)
    local c = ns.make.fakeClient()
    c.setScreen(1024, 768)
    c.setPosition(1, 0.5, 0.5)
    c.setMapSize(1, 1000, 1000)
    c.setMinimap({ size = 140, radius = 70, rotates = false, square = false })
    local state = {}
    local groups = {
        { prof = "Mining", x = 0.51, y = 0.5, count = 2 },
        { prof = "Herbalism", x = 0.49, y = 0.51, count = 1 },
    }
    local out = NC.Update(c, groups, state)
    t.eq(out.shown, 2, "both groups stand")
    t.eq(#c.minimapPins, 2, "one pin made per group")
    t.eq(c.minimapPins[1].shown, true)
    t.eq(c.minimapPins[1].spec.soft, true, "the spec that reached the client is the soft one")
    local again = NC.Update(c, { groups[1] }, state)
    t.eq(again.shown, 1, "the group that fell outside is gone")
    t.eq(c.minimapPins[2].shown, false, "its cloud is hidden, not left standing")
    local cleared = NC.Update(nil, nil, state)
    t.eq(cleared.shown, 0)
    t.eq(c.minimapPins[1].shown, false, "no client: everything hides")
end

return tests
