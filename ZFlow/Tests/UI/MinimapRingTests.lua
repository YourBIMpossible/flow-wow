-- Tests for ZFlow/UI/MinimapRing.lua: the compass ring inside the
-- minimap's rim — a dot for the step the arrow points at in its
-- distance colour, a purple dot for the profession step, the ring's
-- own line, and the N/E/S/W letters where the client has a minimap
-- text surface (modelled here per test, as the unwired call is).
-- Made-up places, test only. Not tested in game.
local _, ns = ...

local Ring = ns.MinimapRing
local RC = ns.RouteColor
local tests = {}

local MAP = 1411

local function near(a, b)
    return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6
end

-- A made-up client. o: position, sizes (by map), facing, mini,
-- withText (give it a minimap text surface), noStrip, noFrame.
-- The handles it made are in o.pins (in order), o.strips, o.texts.
local function client(o)
    o.pins, o.strips, o.texts = {}, {}, {}
    local c = {}
    function c.position() return o.position end
    function c.mapSize(map) return o.sizes and o.sizes[map] end
    function c.facing() return o.facing end
    function c.minimap() return o.mini end
    function c.minimapPin(spec)
        if o.noFrame then return nil end
        local f = { shown = false, places = 0, hides = 0 }
        local h = { spec = spec, frame = f }
        function h.place(x, y, edge)
            f.x, f.y, f.edge, f.shown = x, y, edge, true
            f.places = f.places + 1
        end
        function h.hide() f.shown = false f.hides = f.hides + 1 end
        function h.colour(r, g, b) f.tint = { r, g, b } end
        o.pins[#o.pins + 1] = h
        return h
    end
    function c.minimapStrip(spec)
        if o.noStrip then return nil end
        local f = { shown = false, draws = 0, points = {} }
        local h = { spec = spec, frame = f }
        function h.draw(points)
            f.points = points
            f.draws = f.draws + 1
            f.shown = #points >= 2
        end
        function h.hide() f.shown = false end
        o.strips[#o.strips + 1] = h
        return h
    end
    if o.withText then
        function c.minimapText(spec)
            local f = { shown = false, places = 0, hides = 0 }
            local h = { spec = spec, frame = f }
            function h.place(x, y)
                f.x, f.y, f.shown = x, y, true
                f.places = f.places + 1
            end
            function h.text(s) f.text = s end
            function h.colour(r, g, b) f.tint = { r, g, b } end
            function h.hide() f.shown = false f.hides = f.hides + 1 end
            o.texts[#o.texts + 1] = h
            return h
        end
    end
    return c
end

-- The player in the middle of a 1000 yard map; the minimap 140 wide,
-- north up. The dots' ring sits 15 inside the rim (radius 55), the
-- letters 7 inside (radius 63).
local function world()
    return {
        position = { map = MAP, x = 0.5, y = 0.5 },
        sizes = { [MAP] = { w = 1000, h = 1000 } },
        facing = 0,
        mini = { size = 140, radius = 100, rotates = false },
    }
end

local function pinNamed(o, suffix)
    for _, h in ipairs(o.pins) do
        if type(h.spec) == "table" and h.spec.name == tostring(ns.id.addon) .. suffix then return h end
    end
    return nil
end

tests["minimap ring: the name, the setting constants and the first guesses"] = function(t)
    t.eq(Ring.NAME, "minimapRing")
    t.eq(Ring.SETTING, "nav.minimapRing")
    t.ok(type(Ring.EVERY) == "number" and Ring.EVERY > 0)
    t.ok(type(Ring.DOT) == "number" and Ring.DOT > 0)
end

tests["minimap ring: the quest dot stands inside the rim, in its distance colour"] = function(t)
    local o = world()
    local r = Ring.Update(client(o), {}, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.eq(r.shown, true)
    t.ok(type(r.quest) == "table", "the quest dot is reported")
    if not r.quest then return end
    t.ok(near(r.quest.x, 55) and near(r.quest.y, 0), "east, on the dots' ring inside the rim")
    t.ok(near(r.quest.distance, 50))
    local er, eg, eb = RC.Of({ state = "zone" }, 50)
    t.ok(near(r.quest.r, er) and near(r.quest.g, eg) and near(r.quest.b, eb), "the one colour rule at 50 yards")
    local h = pinNamed(o, "MinimapRingQuest")
    t.ok(h ~= nil, "the quest handle was made")
    if not h then return end
    t.eq(h.frame.shown, true)
    t.ok(near(h.frame.x, 55) and near(h.frame.y, 0))
    t.eq(h.spec.size, Ring.DOT)
end

tests["minimap ring: in the step's area the dot takes the here colour"] = function(t)
    local o = world()
    local r = Ring.Update(client(o), {}, { quest = { map = MAP, x = 0.51, y = 0.5 } })
    t.ok(type(r.quest) == "table")
    if not r.quest then return end
    local er, eg, eb = RC.Of({ state = "here" }, 10)
    t.ok(near(r.quest.r, er) and near(r.quest.g, eg) and near(r.quest.b, eb), "blue in the area, as the arrow")
    t.ok(near(r.quest.x, 55), "the dot still stands: the way to the middle of the area")
end

tests["minimap ring: the profession dot is the bright purple, always"] = function(t)
    local o = world()
    local r = Ring.Update(client(o), {}, { prof = { map = MAP, x = 0.5, y = 0.45 } })
    t.ok(type(r.prof) == "table")
    if not r.prof then return end
    t.ok(near(r.prof.x, 0) and near(r.prof.y, 55), "north, on the ring")
    local er, eg, eb = RC.ProfessionDot()
    t.ok(near(r.prof.r, er) and near(r.prof.g, eg) and near(r.prof.b, eb), "the dot does not ramp (rule 4)")
    t.ok(pinNamed(o, "MinimapRingProf") ~= nil, "its own handle")
end

tests["minimap ring: a step with no bearing gets no dot, and the report says why"] = function(t)
    local o = world()
    local state = {}
    local c = client(o)
    local r = Ring.Update(c, state, { quest = { map = 9999, x = 0.5, y = 0.5 },
        prof = { map = MAP, x = 0.5, y = 0.5 } })
    t.eq(r.quest, nil)
    t.eq(r.questWhy, "other map")
    t.eq(r.prof, nil)
    t.eq(r.profWhy, "on the spot")
    t.eq(#o.pins, 0, "no handle is made for a dot that cannot stand")
    -- A dot that stood is hidden when its step loses its bearing.
    Ring.Update(c, state, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    local h = pinNamed(o, "MinimapRingQuest")
    t.ok(h ~= nil and h.frame.shown, "the dot stands")
    local r2 = Ring.Update(c, state, {})
    t.eq(r2.quest, nil)
    t.eq(h.frame.shown, false, "and is hidden when the step is gone")
end

tests["minimap ring: while you run back, the corpse dot stands instead, in the arrow's red"] = function(t)
    local o = world()
    local r = Ring.Update(client(o), {}, {
        quest = { map = MAP, x = 0.5, y = 0.45 },
        corpse = { map = MAP, x = 0.55, y = 0.5 },
    })
    t.eq(r.quest, nil, "the quest dot waits")
    t.ok(type(r.corpse) == "table")
    if not r.corpse then return end
    t.ok(near(r.corpse.x, 55) and near(r.corpse.y, 0), "the corpse, east")
    local er, eg, eb = RC.Of({ state = "corpse" }, 50)
    t.ok(near(r.corpse.r, er) and near(r.corpse.g, eg) and near(r.corpse.b, eb), "the corpse red")
end

tests["minimap ring: a turning minimap turns the dots; no facing, no dots"] = function(t)
    local o = world()
    o.mini.rotates = true
    o.facing = -math.pi / 2
    local r = Ring.Update(client(o), {}, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.ok(type(r.quest) == "table")
    if r.quest then t.ok(near(r.quest.x, 0) and near(r.quest.y, 55), "east is ahead, at the top") end
    local o2 = world()
    o2.mini.rotates = true
    o2.facing = nil
    local r2 = Ring.Update(client(o2), {}, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.eq(r2.quest, nil)
    t.eq(r2.questWhy, "facing unknown")
    t.eq(r2.line, true, "the ring itself needs no facing")
end

tests["minimap ring: a square minimap puts the dots on its edge"] = function(t)
    local o = world()
    o.mini.square = true
    local r = Ring.Update(client(o), {}, { quest = { map = MAP, x = 0.55, y = 0.45 } })
    t.ok(type(r.quest) == "table")
    if not r.quest then return end
    t.ok(near(r.quest.x, 55) and near(r.quest.y, 55), "north-east in the corner")
end

tests["minimap ring: the ring's own line is drawn once, and again when the minimap changes"] = function(t)
    local o = world()
    local state = {}
    local c = client(o)
    local r = Ring.Update(c, state, {})
    t.eq(r.line, true)
    t.eq(#o.strips, 1, "one strip handle")
    if #o.strips < 1 then return end
    local f = o.strips[1].frame
    t.eq(f.shown, true)
    t.eq(#f.points, Ring.SEGMENTS + 1, "segments and the closing point")
    t.eq(f.draws, 1)
    Ring.Update(c, state, {})
    t.eq(f.draws, 1, "an unchanged ring is not drawn again")
    o.mini = { size = 200, radius = 100, rotates = false }
    Ring.Update(c, state, {})
    t.eq(f.draws, 2, "a bigger minimap redraws it")
    local o2 = world()
    o2.noStrip = true
    local r2 = Ring.Update(client(o2), {}, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.eq(r2.line, false, "no strip on the client: no line, and no error")
    t.ok(type(r2.quest) == "table", "the dots still stand")
end

tests["minimap ring: without a text surface the letters wait, and nothing errors"] = function(t)
    local o = world()
    local r = Ring.Update(client(o), {}, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.eq(r.shown, true)
    t.eq(r.letters, nil, "no letters without the call")
    t.ok(type(r.quest) == "table", "the dots ship without it")
end

tests["minimap ring: the letters stand inside the rim at their points"] = function(t)
    local o = world()
    o.withText = true
    local r = Ring.Update(client(o), {}, {})
    t.ok(type(r.letters) == "table")
    if not r.letters then return end
    t.eq(#r.letters, 4)
    t.eq(#o.texts, 4, "four letter handles")
    local want = { { "N", 0, 63 }, { "E", 63, 0 }, { "S", 0, -63 }, { "W", -63, 0 } }
    for i, w in ipairs(want) do
        t.eq(r.letters[i].letter, w[1])
        t.ok(near(r.letters[i].x, w[2]) and near(r.letters[i].y, w[3]), w[1] .. " at its point")
        local h = o.texts[i]
        t.eq(h.frame.text, w[1], "the letter itself")
        t.eq(h.frame.shown, true)
        t.ok(near(h.frame.x, w[2]) and near(h.frame.y, w[3]))
    end
    -- And they turn with a turning minimap: facing east, N at the left.
    local o2 = world()
    o2.withText = true
    o2.mini.rotates = true
    o2.facing = -math.pi / 2
    local r2 = Ring.Update(client(o2), {}, {})
    t.ok(type(r2.letters) == "table")
    if r2.letters then t.ok(near(r2.letters[1].x, -63) and near(r2.letters[1].y, 0), "N turned to the left") end
end

tests["minimap ring: no minimap read, no ring"] = function(t)
    local o = world()
    o.mini = nil
    local state = {}
    local c = client(o)
    Ring.Update(c, state, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    local r = Ring.Update(c, state, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.eq(r.shown, false)
    t.eq(r.reason, "minimap unknown")
    local h = pinNamed(o, "MinimapRingQuest")
    t.ok(h == nil or not h.frame.shown, "nothing stands")
end

tests["minimap ring: the row is an account bool, off by default"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    local addon = ns.offline.addon(c)
    local row = addon.settings:row(Ring.SETTING)
    t.ok(type(row) == "table", "the row is there")
    t.eq(row and row.scope, "account")
    t.eq(row and row.type, "bool")
    t.eq(row and row.default, false)
    t.eq(row and row.group, "travel.map")
    t.eq(row and row.label, "Compass ring on the minimap")
end

tests["minimap ring: the module follows the setting"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setMinimap({ size = 140, radius = 100, rotates = false })
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local api = Ring.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    api.Refresh()
    t.eq(api.last().shown, false, "off by default: no ring")
    t.eq(api.last().reason, Ring.OFF)
    t.eq(#c.minimapPins, 0, "no dot handles while off")
    t.eq(#c.minimapStrips, 0, "no line while off")
    k.settings:set(Ring.SETTING, true)
    api.Refresh()
    t.eq(api.last().shown, true, "on: the ring stands")
    t.eq(api.last().line, true, "its line is drawn through the fake's strip")
    t.eq(#c.minimapStrips, 1)
    k.settings:set(Ring.SETTING, false)
    api.Refresh()
    t.eq(api.last().shown, false, "off again: the ring is gone")
    t.eq(c.minimapStrips[1].shown, false, "the line is hidden")
end

return tests
