local _, ns = ...
-- The fake minimap pin answers as the real one (Core/Client.lua
-- c.minimapPin) in the cases Lazy listed (lead sections 1082, 1084), and
-- the fake game setting default is text or nil as the real read. Fake
-- only; nothing here is a claim about the game.
-- Fails before: the fake kept hover words and a hollow call on a soft pin,
-- placed a NaN, stored raw colours and sizes, and kept a number default.
local tests = {}

local function pin(spec)
    local c = ns.make.fakeClient()
    return c.minimapPin(spec or {}), c
end

tests["fake pin mirror: a soft pin takes no hover words and no hollow"] = function(t)
    local h = pin({ soft = true })
    h.info("corpse", "Your corpse")
    h.hollow(true)
    t.eq(h.infoSet, nil)
    t.eq(h.infos, nil)
    t.eq(h.kind, nil)
    t.eq(h.hollowSet, nil)
end

tests["fake pin mirror: the kind is kept with the words and cleared with them"] = function(t)
    local h = pin()
    h.info("corpse", "Your corpse")
    t.eq(h.kind, "corpse")
    h.info("corpse", "Your corpse")
    t.eq(h.infos, 2, "calls are counted, not changes")
    h.info("corpse", nil)
    t.eq(h.kind, nil)
    t.eq(h.infoSet, nil)
end

tests["fake pin mirror: a NaN place is dropped"] = function(t)
    local h = pin()
    h.place(0 / 0, 1)
    h.place(1, 0 / 0)
    t.eq(h.shown, false)
    t.eq(h.places, 0)
end

tests["fake pin mirror: the edge dims the pin, inside it is full"] = function(t)
    local h = pin()
    h.place(10, 10, true)
    t.eq(h.alpha, 0.6)
    h.place(10, 10, false)
    t.eq(h.alpha, 1)
end

tests["fake pin mirror: a colour that is not three numbers is near-black"] = function(t)
    local h = pin()
    h.colour(nil)
    t.eq(h.tint, { r = 0.1, g = 0.1, b = 0.1 })
    h.colour(1, 0 / 0, 0)
    t.eq(h.tint, { r = 0.1, g = 0.1, b = 0.1 })
    h.colour(1, 0.5, 0)
    t.eq(h.tint, { r = 1, g = 0.5, b = 0 })
end

tests["fake pin mirror: marks hide the pin's own disc, none shows it again"] = function(t)
    local h = pin()
    t.eq(h.discShown, true)
    h.marks({ { 1, 2 } }, 4, 1, 1, 1)
    t.eq(h.discShown, false)
    h.marks({}, 4, 1, 1, 1)
    t.eq(h.discShown, true)
end

tests["fake pin mirror: marks with no good size or colour take the real defaults"] = function(t)
    local h = pin()
    h.marks({ { 1, 2 } })
    t.eq(h.marksSet.size, 3)
    t.eq(h.marksSet.r, 0.1)
    h.marks({ { 1, 2 } }, 0 / 0, 1, 1, 1)
    t.eq(h.marksSet.size, 3)
    h.marks({ { 1, 2 } }, -2, 1, 1, 1)
    t.eq(h.marksSet.size, 3)
    h.marks({ { 1, 2 } }, 5, 1, 1, 1)
    t.eq(h.marksSet.size, 5)
end

tests["fake game setting default: text or nil, as the real read"] = function(t)
    local c = ns.make.fakeClient()
    c.setGameSettingDefault("a", 1)
    t.eq(c.gameSettingDefault("a"), "1")
    c.setGameSettingDefault("a", 0 / 0)
    t.eq(c.gameSettingDefault("a"), nil)
    c.setGameSettingDefault("a", true)
    t.eq(c.gameSettingDefault("a"), nil)
    c.setGameSettingDefault("a", "0")
    t.eq(c.gameSettingDefault("a"), "0")
end

return tests
