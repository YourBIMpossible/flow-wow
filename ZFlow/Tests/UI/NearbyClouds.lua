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

tests["clouds E-63 dim: a group carrying the +skill mark draws its cloud dimmed"] = function(t)
    t.ok(NC ~= nil, "the module stands")
    if not NC then return end
    local marked = NC.Spec({ prof = "Mining", x = 0.5, y = 0.5, count = 2, up = true })
    t.eq(marked.up, true, "the spec still carries the mark (the E2E reads it)")
    t.eq(marked.alpha, NC.ALPHA * 0.45, "dimmed to about 0.45 of the usable cloud's alpha")
    t.ok(marked.alpha < NC.ALPHA, "dimmer than a usable cloud")
    t.eq(marked.size, 18, "the dimming changes nothing else: size as counted")
    t.eq({ marked.r, marked.g, marked.b }, NC.TAN, "the kind colour is unchanged")
    t.eq(marked.soft, true, "still the same soft disc")
    local plain = NC.Spec({ prof = "Mining", x = 0.5, y = 0.5, count = 2 })
    t.eq(plain.alpha, NC.ALPHA, "no mark: the full wash, as today")
    t.eq(plain.up, nil, "no mark carried")
end

tests["clouds E-63 dim: one look dims only the marked group's cloud"] = function(t)
    local c = ns.make.fakeClient()
    c.setScreen(1024, 768)
    c.setPosition(1, 0.5, 0.5)
    c.setMapSize(1, 1000, 1000)
    c.setMinimap({ size = 140, radius = 70, rotates = false, square = false })
    local state = {}
    local groups = {
        { prof = "Mining", x = 0.51, y = 0.5, count = 2, up = true },
        { prof = "Herbalism", x = 0.49, y = 0.51, count = 1 },
    }
    local out = NC.Update(c, groups, state)
    t.eq(out.shown, 2, "both groups stand: a marked cloud stays on the map")
    t.eq(c.minimapPins[1].spec.alpha, NC.ALPHA * 0.45, "the marked group is dimmed")
    t.eq(c.minimapPins[2].spec.alpha, NC.ALPHA, "the unmarked group keeps full strength")
end

tests["clouds E-63 dim: a group that gains the mark has its cloud remade dimmed"] = function(t)
    local c = ns.make.fakeClient()
    c.setScreen(1024, 768)
    c.setPosition(1, 0.5, 0.5)
    c.setMapSize(1, 1000, 1000)
    c.setMinimap({ size = 140, radius = 70, rotates = false, square = false })
    local state = {}
    local group = { prof = "Mining", x = 0.51, y = 0.5, count = 1 }
    NC.Update(c, { group }, state)
    t.eq(#c.minimapPins, 1, "one cloud made")
    t.eq(c.minimapPins[1].spec.alpha, NC.ALPHA, "full strength while unmarked")
    group.up = true
    NC.Update(c, { group }, state)
    t.eq(#c.minimapPins, 2, "the cloud is remade when the mark lands")
    t.eq(c.minimapPins[1].shown, false, "the old full-strength cloud is hidden")
    t.eq(c.minimapPins[2].spec.alpha, NC.ALPHA * 0.45, "the remade cloud is dimmed")
    t.eq(c.minimapPins[2].shown, true, "the remade cloud stands")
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
