-- FLOW-PARITY F-21, the wiring (UI/Arrow.lua): the login intro's name
-- block (UI/Kit/IntroName.lua, Muse's) drawn on the quest arrow while
-- UI/LoginIntro.lua's LI.EVENT plays, by Nav/IntroPlay.lua's clock. Over
-- the fake client, whose arrow handle gives a recording holder
-- (h.holder(); h.intro holds what was made). No game client. Not tested
-- in game.
local _, ns = ...

local A, N = ns.Arrow, ns.Nav

-- opts.style: the saved arrow style (nil: the modern picture arrow).
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    local layout = { arrowIntroSeen = true }
    if opts.style then layout.arrowStyle = opts.style end
    -- A style saved with the modern arrow's mark is a choice, and is kept.
    if opts.style then layout.arrowModern = true end
    c.setSaved(ns.id.accountDB, { layout = layout })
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
    c.advance(0.01, 1)
    return c, a, k
end

local function payload(short)
    local show, tail, spins = ns.LoginIntro.Times(short)
    return { title = ns.id.title .. " 1.2.3", status = "4 spells known", show = show, tail = tail, spins = spins }
end

-- The texts of the elements now shown, in making order.
local function texts(intro)
    local out = {}
    for _, el in ipairs(intro.fonts) do
        if el.shown then out[#out + 1] = el.text end
    end
    return out
end

local tests = {}

tests["arrow login intro: the name block shows while the intro plays"] = function(t)
    local c, a, k = start()
    local q = a.handles.quest
    t.eq(q.intro, nil, "nothing is made before the intro plays")
    k.bus:emit(ns.LoginIntro.EVENT, payload(false))
    c.advance(1, 1)
    t.eq(type(q.intro), "table", "the holder was asked for")
    t.eq(#q.intro.fonts, 5, "three copies of the name, the title, the status")
    t.eq(#q.intro.softs, 1, "one soft backing")
    t.eq(texts(q.intro), { ns.id.title, ns.id.title, ns.id.title, "1.2.3", "4 spells known" },
        "the name three times, the version, the status")
    t.eq(q.intro.fonts[3].alpha, 1, "past the fade-in the face is at full strength")
end

tests["arrow login intro: the block is hidden when the intro ends"] = function(t)
    local c, a, k = start()
    local q = a.handles.quest
    k.bus:emit(ns.LoginIntro.EVENT, payload(false))
    c.advance(1, 1)
    c.advance(4, 4)
    t.eq(texts(q.intro), {}, "nothing of the block stays up")
    local made = #q.intro.fonts
    k.bus:emit(ns.LoginIntro.EVENT, payload(false))
    c.advance(1, 1)
    t.eq(#q.intro.fonts, made, "a second play makes nothing new")
    t.eq(#texts(q.intro), 5, "and shows the block again")
end

tests["arrow login intro: the modern picture arrow stays still"] = function(t)
    local c, a, k = start()
    local q = a.handles.quest
    k.bus:emit(ns.LoginIntro.EVENT, payload(false))
    c.advance(1, 1)
    t.eq(q.shaped, nil, "the modern arrow is drawn from its pictures")
    t.eq(#texts(q.intro), 5, "with the block above it")
end

tests["arrow login intro: the ring style spins under the block, then stops"] = function(t)
    local c, a, k = start({ style = "3d" })
    local q = a.handles.quest
    c.advance(0.1, 1)
    local still = q.shaped
    t.eq(type(still), "table", "the 3D style draws shapes")
    k.bus:emit(ns.LoginIntro.EVENT, payload(false))
    c.advance(1, 1)
    local want = N.IntroAt(1, 3.2, 1.4, N.INTRO_SPINS).spin
    t.eq(a.introSpin(), want, "the ring's turn is the intro clock's")
    c.advance(4, 4)
    t.eq(a.introSpin(), nil, "after the intro the ring is not turned")
end

tests["arrow login intro: the short intro is the block only, no spin"] = function(t)
    local c, a, k = start({ style = "3d" })
    local q = a.handles.quest
    k.bus:emit(ns.LoginIntro.EVENT, payload(true))
    c.advance(0.7, 1)
    t.eq(#texts(q.intro), 5, "the block shows")
    t.eq(a.introSpin(), nil, "nothing turns")
    c.advance(1, 2)
    t.eq(texts(q.intro), {}, "and it is over after 1.6 seconds")
end

tests["arrow login intro: a payload that is not a table plays nothing"] = function(t)
    local c, a, k = start()
    k.bus:emit(ns.LoginIntro.EVENT, "no")
    c.advance(1, 1)
    t.eq(a.handles.quest.intro, nil, "nothing made")
    t.eq(a.introSpin(), nil, "nothing turned")
end

return tests
