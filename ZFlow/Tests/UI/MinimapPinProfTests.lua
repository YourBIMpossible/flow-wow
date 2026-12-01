-- Tests for lead DISPATCH section 1010 M3 (ZFlow/UI/MinimapPin.lua): a
-- second target, the profession step (Nav/ProfStep.lua), placed through
-- the same N.MinimapPin, as Flow's P:UpdateProf (Modules/Nav/
-- MinimapPin.lua :415-438). Through the module's own look, with a small
-- kernel. Made-up places. Not tested in game.
local _, ns = ...

local Pin = ns.MinimapPin
local tests = {}

local MAP, OTHER = 1436, 1437

local function client()
    local c = ns.make.fakeClient()
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setMinimap({ size = 140, radius = 100, rotates = false })
    return c
end

-- A kernel with only what the pin module asks: its setting row, its
-- module, and use() of the arrow and the profession step.
local function kernel(profPlace, settings)
    local k = { uses = {} }
    function k.Setting() end
    function k.Module(_, m) k.module = m end
    function k.use(name) return k.uses[name] end
    k.uses.arrow = { Heading = function() return { map = MAP, x = 0.52, y = 0.5 } end }
    k.uses[ns.Nav.PROF_STEP] = { Step = function()
        if profPlace == nil then return nil end
        return { kind = "trainer", place = profPlace }
    end }
    -- The arrow's objective's places, as Nav/MobHopStep.lua gives them.
    k.uses.mobHopStep = { Area = function(heading)
        if type(heading) ~= "table" then return nil end
        return { { map = MAP, x = 0.49, y = 0.49 }, { map = MAP, x = 0.51, y = 0.49 }, { map = MAP, x = 0.51, y = 0.51 } }
    end }
    local api = Pin.Declare(k)
    local c = client()
    local s = { values = settings or {} }
    function s.get(self, key) return self.values[key] end
    local sched = {}
    function sched.every() end
    k.module.start({ client = c, store = { get = function() return nil end }, settings = s, sched = sched })
    return api, s, c
end

tests["minimap pin prof: the profession step is placed on the same map"] = function(t)
    local api = kernel({ map = MAP, x = 0.5, y = 0.47 })
    local r = api.update()
    t.eq(r.shown, true)
    t.eq(type(r.prof), "table", "the report has the profession place")
    if type(r.prof) ~= "table" then return end
    t.ok(math.abs(r.prof.x) < 0.01 and math.abs(r.prof.y - 21) < 0.01, "30 yd north: " .. tostring(r.prof.y))
    t.eq(r.prof.edge, false)
end

tests["minimap pin prof: on another map there is no profession place"] = function(t)
    local api = kernel({ map = OTHER, x = 0.5, y = 0.47 })
    local r = api.update()
    t.eq(r.shown, true, "the step pin still shows")
    t.eq(r.prof, nil, "no profession place off this map")
end

tests["minimap pin prof: off when the profession arrow is off"] = function(t)
    local api = kernel({ map = MAP, x = 0.5, y = 0.47 }, { ["nav.profArrow"] = false })
    local r = api.update()
    t.eq(r.shown, true)
    t.eq(r.prof, nil, "nav.profArrow off: no profession place")
end

tests["minimap pin prof: Update with a profession step and no other target still places it"] = function(t)
    local r = Pin.Update(client(), nil, {}, nil, nil, nil, nil, { prof = { place = { map = MAP, x = 0.52, y = 0.5 } } })
    t.eq(r.shown, false, "no main pin")
    t.eq(type(r.prof), "table", "the profession place is still said")
end

tests["minimap pin prof: setting off hides the profession pin and the area strip"] = function(t)
    local api, s, c = kernel({ map = MAP, x = 0.5, y = 0.47 })
    api.update()
    local prof
    for _, h in ipairs(c.minimapPins) do
        if type(h.spec) == "table" and h.spec.name == tostring(ns.id.addon) .. "MinimapProf" then prof = h end
    end
    t.ok(prof ~= nil and prof.shown == true, "the profession pin is shown first")
    if not prof then return end
    local strip = c.minimapStrips[1]
    t.ok(strip ~= nil and strip.shown == true, "the area strip is shown first, through the real look")
    s.values[Pin.SETTING] = false
    local r = api.update()
    t.eq(r.reason, Pin.OFF)
    t.eq(prof.shown, false, "off: the profession pin is hidden")
    t.ok(#c.minimapStrips >= 1, "a strip to hide")
    for i, each in ipairs(c.minimapStrips) do
        t.eq(each.shown, false, "off: area strip " .. i .. " is hidden")
    end
end

return tests
