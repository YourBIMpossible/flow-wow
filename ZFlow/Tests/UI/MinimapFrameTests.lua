-- Tests for ZFlow/UI/MinimapFrame.lua: the minimap frame — Z-Flow's
-- own frame (baked texture art, ZFlow/Art/MinimapFrame.tga) in place
-- of the stock gold border, with the compass letters in the frame
-- and the dots riding the groove on its inner edge. The old ring's
-- inner white line is gone: no strip is ever drawn. The frame art
-- itself waits on a client call (c.minimapFrame, a CLIENT NEED,
-- modelled here per test); the dots and letters stand without it.
-- Made-up places, test only. Not tested in game.
local _, ns = ...

local Frame = ns.MinimapFrame
local RC = ns.RouteColor
local tests = {}

local MAP = 1411

local function near(a, b)
    return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6
end

-- The frame's geometry in the test world: the minimap is 140 wide
-- (half 70), the frame box is the minimap + 14 outset a side (half
-- 84); the art's groove centre is 197/256 of the frame's half and
-- the letter band's centre 219/256 (tools/make-minimap-frame-art.py).
local HALF = 84
local DOT_R = HALF * 197 / 256
local LET_R = HALF * 219 / 256

-- A made-up client. o: position, sizes (by map), facing, mini,
-- withText (a minimap text surface), noArt (no frame-art call).
-- The handles it made are in o.pins, o.strips, o.texts, o.arts.
local function client(o)
    o.pins, o.strips, o.texts, o.arts = {}, {}, {}, {}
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
    function c.minimapFrame(spec)
        if o.noArt then return nil end
        local f = { shown = false, shows = 0 }
        local h = { spec = spec, frame = f }
        function h.show(on)
            f.shown = on == true
            f.shows = f.shows + 1
            return true
        end
        o.arts[#o.arts + 1] = h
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

tests["minimap frame: the name, the setting constants and the art's numbers"] = function(t)
    t.eq(Frame.NAME, "minimapFrame")
    t.eq(Frame.SETTING, "nav.minimapFrame")
    t.ok(type(Frame.EVERY) == "number" and Frame.EVERY > 0)
    t.eq(Frame.DOT, 10)
    t.eq(Frame.OUTSET, 14)
    t.ok(near(Frame.TRACK, 197 / 256), "the groove's place in the art")
    t.ok(near(Frame.LETTERS, 219 / 256), "the letter band's place in the art")
    t.eq(Frame.ArtPath(false), "Interface\\AddOns\\" .. tostring(ns.id.addon) .. "\\Art\\MinimapFrame")
    t.eq(Frame.ArtPath(true), "Interface\\AddOns\\" .. tostring(ns.id.addon) .. "\\Art\\MinimapFrameSquare")
end

tests["minimap frame: the art stands through the frame call, once"] = function(t)
    local o = world()
    local state = {}
    local c = client(o)
    local r = Frame.Update(c, state, {})
    t.eq(r.shown, true)
    t.eq(r.art, true, "the frame art is up")
    t.eq(#o.arts, 1, "one art handle")
    if #o.arts < 1 then return end
    t.eq(o.arts[1].spec.texture, Frame.ArtPath(false), "the round art for a round minimap")
    t.eq(o.arts[1].frame.shown, true)
    t.eq(o.arts[1].frame.shows, 1)
    Frame.Update(c, state, {})
    t.eq(#o.arts, 1, "the handle is kept")
    t.eq(o.arts[1].frame.shows, 1, "and not shown twice")
end

tests["minimap frame: no line is drawn any more — the strip is never asked for"] = function(t)
    local o = world()
    local c = client(o)
    Frame.Update(c, {}, { quest = { map = MAP, x = 0.55, y = 0.5 }, prof = { map = MAP, x = 0.5, y = 0.45 } })
    t.eq(#o.strips, 0, "the old ring's line is retired with the ring")
end

tests["minimap frame: the quest dot rides the frame's groove, in its distance colour"] = function(t)
    local o = world()
    local r = Frame.Update(client(o), {}, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.eq(r.shown, true)
    t.ok(type(r.quest) == "table", "the quest dot is reported")
    if not r.quest then return end
    t.ok(near(r.quest.x, DOT_R) and near(r.quest.y, 0), "east, on the groove")
    t.ok(near(r.quest.distance, 50))
    local er, eg, eb = RC.Of({ state = "zone" }, 50)
    t.ok(near(r.quest.r, er) and near(r.quest.g, eg) and near(r.quest.b, eb), "the one colour rule at 50 yards")
    local h = pinNamed(o, "MinimapFrameQuest")
    t.ok(h ~= nil, "the quest handle was made")
    if not h then return end
    t.eq(h.frame.shown, true)
    t.eq(h.spec.size, Frame.DOT)
end

tests["minimap frame: the profession dot is the bright purple, always"] = function(t)
    local o = world()
    local r = Frame.Update(client(o), {}, { prof = { map = MAP, x = 0.5, y = 0.45 } })
    t.ok(type(r.prof) == "table")
    if not r.prof then return end
    t.ok(near(r.prof.x, 0) and near(r.prof.y, DOT_R), "north, on the groove")
    local er, eg, eb = RC.ProfessionDot()
    t.ok(near(r.prof.r, er) and near(r.prof.g, eg) and near(r.prof.b, eb), "the dot does not ramp (rule 4)")
    t.ok(pinNamed(o, "MinimapFrameProf") ~= nil, "its own handle")
end

tests["minimap frame: while you run back, the corpse dot stands instead, in the arrow's red"] = function(t)
    local o = world()
    local r = Frame.Update(client(o), {}, {
        quest = { map = MAP, x = 0.5, y = 0.45 },
        corpse = { map = MAP, x = 0.55, y = 0.5 },
    })
    t.eq(r.quest, nil, "the quest dot waits")
    t.ok(type(r.corpse) == "table")
    if not r.corpse then return end
    t.ok(near(r.corpse.x, DOT_R) and near(r.corpse.y, 0), "the corpse, east on the groove")
    local er, eg, eb = RC.Of({ state = "corpse" }, 50)
    t.ok(near(r.corpse.r, er) and near(r.corpse.g, eg) and near(r.corpse.b, eb), "the corpse red")
end

tests["minimap frame: a step with no bearing gets no dot, and the report says why"] = function(t)
    local o = world()
    local state = {}
    local c = client(o)
    local r = Frame.Update(c, state, { quest = { map = 9999, x = 0.5, y = 0.5 } })
    t.eq(r.quest, nil)
    t.eq(r.questWhy, "other map")
    t.eq(#o.pins, 0, "no handle is made for a dot that cannot stand")
    Frame.Update(c, state, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    local h = pinNamed(o, "MinimapFrameQuest")
    t.ok(h ~= nil and h.frame.shown, "the dot stands")
    Frame.Update(c, state, {})
    t.eq(h.frame.shown, false, "and is hidden when the step is gone")
end

tests["minimap frame: the letters stand in the frame's band, in artifact gold"] = function(t)
    local o = world()
    o.withText = true
    local r = Frame.Update(client(o), {}, {})
    t.ok(type(r.letters) == "table")
    if not r.letters then return end
    t.eq(#r.letters, 4)
    t.eq(#o.texts, 4, "four letter handles")
    local want = { { "N", 0, LET_R }, { "E", LET_R, 0 }, { "S", 0, -LET_R }, { "W", -LET_R, 0 } }
    for i, w in ipairs(want) do
        t.eq(r.letters[i].letter, w[1])
        t.ok(near(r.letters[i].x, w[2]) and near(r.letters[i].y, w[3]), w[1] .. " at its point in the band")
        local h = o.texts[i]
        t.eq(h.frame.text, w[1], "the letter itself")
        t.eq(h.frame.shown, true)
        t.eq(h.spec.size, Frame.LETTER_SIZE)
        t.ok(near(h.spec.r, 230 / 255) and near(h.spec.g, 204 / 255) and near(h.spec.b, 128 / 255),
            "artifact gold, the sample's letters")
    end
end

tests["minimap frame: a turning minimap turns the dots and letters; no facing, neither"] = function(t)
    local o = world()
    o.withText = true
    o.mini.rotates = true
    o.facing = -math.pi / 2
    local r = Frame.Update(client(o), {}, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.ok(type(r.quest) == "table")
    if r.quest then t.ok(near(r.quest.x, 0) and near(r.quest.y, DOT_R), "east is ahead, at the top") end
    t.ok(type(r.letters) == "table")
    if r.letters then t.ok(near(r.letters[1].x, -LET_R) and near(r.letters[1].y, 0), "N turned to the left") end
    local o2 = world()
    o2.mini.rotates = true
    o2.facing = nil
    local r2 = Frame.Update(client(o2), {}, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.eq(r2.quest, nil)
    t.eq(r2.questWhy, "facing unknown")
    t.eq(r2.art, true, "the frame itself needs no facing")
end

tests["minimap frame: a square minimap gets the square art and edge dots"] = function(t)
    local o = world()
    o.mini.square = true
    local state = {}
    local c = client(o)
    local r = Frame.Update(c, state, { quest = { map = MAP, x = 0.55, y = 0.45 } })
    t.eq(r.art, true)
    t.eq(#o.arts, 1)
    if #o.arts < 1 then return end
    t.eq(o.arts[1].spec.texture, Frame.ArtPath(true), "the square art for a square minimap")
    t.ok(type(r.quest) == "table")
    if r.quest then t.ok(near(r.quest.x, DOT_R) and near(r.quest.y, DOT_R), "north-east in the corner") end
    -- And back to round: the square art goes down, the round art stands.
    o.mini.square = false
    Frame.Update(c, state, {})
    t.eq(#o.arts, 2, "one handle per shape")
    t.eq(o.arts[1].frame.shown, false, "the square art is hidden")
    t.eq(o.arts[2].frame.shown, true, "the round art stands")
end

tests["minimap frame: without the art call the dots and letters stand, and nothing errors"] = function(t)
    local o = world()
    o.noArt = true
    o.withText = true
    local r = Frame.Update(client(o), {}, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.eq(r.shown, true)
    t.eq(r.art, false, "the report says the art is not up")
    t.eq(#o.arts, 0, "no handle without the call")
    t.ok(type(r.quest) == "table", "the dot stands")
    t.ok(type(r.letters) == "table", "the letters stand")
end

tests["minimap frame: no minimap read, no frame"] = function(t)
    local o = world()
    local state = {}
    local c = client(o)
    Frame.Update(c, state, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.eq(o.arts[1].frame.shown, true, "the art stands while the minimap is known")
    o.mini = nil
    local r = Frame.Update(c, state, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    t.eq(r.shown, false)
    t.eq(r.reason, "minimap unknown")
    t.eq(o.arts[1].frame.shown, false, "the art is taken down with the rest")
    local h = pinNamed(o, "MinimapFrameQuest")
    t.ok(h == nil or not h.frame.shown, "no dot stands")
end

tests["minimap frame: HideAll takes the art down with the dots and letters"] = function(t)
    local o = world()
    o.withText = true
    local state = {}
    local c = client(o)
    Frame.Update(c, state, { quest = { map = MAP, x = 0.55, y = 0.5 } })
    local r = Frame.HideAll(state, "turned off")
    t.eq(r.shown, false)
    t.eq(r.reason, "turned off")
    t.eq(o.arts[1].frame.shown, false, "the art is hidden (the client puts the stock frame back)")
    local h = pinNamed(o, "MinimapFrameQuest")
    t.eq(h.frame.shown, false, "the dot is hidden")
    t.eq(o.texts[1].frame.shown, false, "the letters are hidden")
end

tests["minimap frame: the row is an account bool, ON by default"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    local addon = ns.offline.addon(c)
    local row = addon.settings:row(Frame.SETTING)
    t.ok(type(row) == "table", "the row is there")
    t.eq(row and row.scope, "account")
    t.eq(row and row.type, "bool")
    t.eq(row and row.default, true)
    t.eq(row and row.group, "travel.map")
    t.eq(row and row.label, "Minimap frame")
end

tests["minimap frame: the module follows the setting"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setMinimap({ size = 140, radius = 100, rotates = false })
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local api = Frame.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    api.Refresh()
    t.eq(api.last().shown, true, "on by default: the frame stands")
    t.eq(api.last().art, false, "the fake has no frame-art call yet: the art waits, guarded")
    k.settings:set(Frame.SETTING, false)
    api.Refresh()
    t.eq(api.last().shown, false, "off: the frame is gone")
    t.eq(api.last().reason, Frame.OFF)
    k.settings:set(Frame.SETTING, true)
    api.Refresh()
    t.eq(api.last().shown, true, "on again: the frame stands")
end

return tests
