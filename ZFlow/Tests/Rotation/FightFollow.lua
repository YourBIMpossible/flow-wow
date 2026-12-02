-- C-51(b) (lead sections 1040, 1042; Flow Modules/Fight/Profiler.lua
-- :146-175, :316-320, :386-388): did you cast what was suggested, more in
-- your best fights than in your worst? Counted from the game's own cast
-- events only. A cast sent within the press audit's window after a press
-- of Flow's key (Rotation/Audit.lua Au.WINDOW) always matches, so it is
-- counted apart; the line speaks only of casts you chose yourself. Every
-- event below is written by hand; none is from a real fight.
-- Fails before: no rec:sawCast, no cast feed, no PR.Follow.
local _, ns = ...

local tests = {}
local WRATH, MOONFIRE, HEARTH = 5176, 8921, 8690

-- ------------------------------------------------------------ the record
tests["fight follow: casts you chose are counted, matched or not; key casts apart"] = function(t)
    local rec = ns.Fights.New()
    if type(rec.sawCast) ~= "function" then return t.ok(false, "no rec:sawCast") end
    rec:sawCast("Wrath", "Wrath", false)
    t.eq(#rec:list(), 0, "no fight open: nothing kept")
    rec:enter(10)
    rec:sawCast("Wrath", "Wrath", false)
    rec:sawCast("Moonfire", "Wrath", false)
    rec:sawCast("Wrath", "Wrath", true)
    rec:sawCast("Wrath", "Wrath", nil)
    rec:sawCast("Wrath", nil, false)
    rec:sawCast(nil, "Wrath", false)
    rec:leave(30)
    local f = rec:list()[1]
    t.eq({ f.chosen, f.followed, f.keyed }, { 2, 1, 1 },
        "two chosen, one of them the suggestion; one through the key; the rest not known")
end

tests["fight follow: a fight with no cast counted says 0, and the list is a copy"] = function(t)
    local rec = ns.Fights.New()
    if type(rec.sawCast) ~= "function" then return t.ok(false, "no rec:sawCast") end
    rec:enter(10)
    rec:leave(20)
    rec:enter(30)
    rec:sawCast("Wrath", "Wrath", false)
    local list = rec:list()
    t.eq({ list[2].chosen, list[2].followed, list[2].keyed }, { 0, 0, 0 })
    list[1].chosen = 99
    t.eq(rec:list()[1].chosen, 1, "a copy")
end

-- -------------------------------------------------------- the cast feed
-- opts.noKey: a client whose key presses cannot be followed.
local function start(viewOf, opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    function c.watchCombatLog() return true end
    function c.playerGUID() return "Player-1-0000AAAA" end
    function c.petGUID() return nil end
    if opts.noKey then
        function c.onKeyPress() return nil end
    end
    c.setSpellId("Wrath", WRATH)
    c.setSpellId("Moonfire", MOONFIRE)
    c.setSpellId("Hearthstone", HEARTH)
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    local log = ns.FightLog.Start(k, d, viewOf)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return c, log
end

local function view(spell)
    return { suggestion = { spell = spell }, snapshot = { spells = { Wrath = {}, Moonfire = {} } } }
end

local function cast(c, guid, id)
    c.fire("UNIT_SPELLCAST_SENT", "player", "", guid, id)
    c.fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, id)
end

local function counts(log)
    local f = log.fights()[1]
    if type(f) ~= "table" then return nil end
    return { f.chosen, f.followed, f.keyed }
end

tests["fight follow feed: what was suggested when the cast was sent, against what was cast"] = function(t)
    local now = view("Wrath")
    local c, log = start(function() return now end)
    c.fire("PLAYER_REGEN_DISABLED")
    c.advance(5)
    cast(c, "Cast-1", WRATH)
    c.advance(5)
    cast(c, "Cast-2", MOONFIRE)
    c.advance(5)
    -- The suggestion held when the cast was sent wins over a later one.
    c.fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-3", MOONFIRE)
    now = view("Moonfire")
    c.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", MOONFIRE)
    c.fire("PLAYER_REGEN_ENABLED")
    t.eq(counts(log), { 3, 1, 0 })
end

tests["fight follow feed: a cast of no pack spell, or with nothing suggested or not read, is left out"] = function(t)
    local now = view("Wrath")
    local c, log = start(function() return now end)
    c.fire("PLAYER_REGEN_DISABLED")
    cast(c, "Cast-1", HEARTH)
    c.fireSecret("UNIT_SPELLCAST_SENT", "player", "", c.SECRET, WRATH)
    c.fireSecret("UNIT_SPELLCAST_SUCCEEDED", "player", c.SECRET, WRATH)
    cast(c, "Cast-2", 999999)
    c.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-9", WRATH)
    c.fire("UNIT_SPELLCAST_SENT", "pet", "", "Cast-3", WRATH)
    c.fire("UNIT_SPELLCAST_SUCCEEDED", "pet", "Cast-3", WRATH)
    now = { snapshot = { spells = { Wrath = {} } } }
    cast(c, "Cast-4", WRATH)
    now = view("Wrath")
    now.stale = true
    cast(c, "Cast-5", WRATH)
    now = nil
    cast(c, "Cast-6", WRATH)
    c.fire("PLAYER_REGEN_ENABLED")
    t.eq(counts(log), { 0, 0, 0 })
end

tests["fight follow feed: a cast sent within the window after a press of the key is a key cast"] = function(t)
    local c, log = start(function() return view("Wrath") end)
    c.fire("PLAYER_REGEN_DISABLED")
    c.pressRotationKey()
    c.advance(ns.Audit.WINDOW - 0.2)
    cast(c, "Cast-1", WRATH)
    c.advance(5)
    cast(c, "Cast-2", WRATH)
    c.pressRotationKey()
    c.advance(ns.Audit.WINDOW + 0.2)
    cast(c, "Cast-3", MOONFIRE)
    c.fire("PLAYER_REGEN_ENABLED")
    t.eq(counts(log), { 2, 1, 1 }, "the first through the key; the other two chosen")
end

tests["fight follow feed: when the key's presses cannot be followed, no cast is said to be chosen"] = function(t)
    local c, log = start(function() return view("Wrath") end, { noKey = true })
    c.fire("PLAYER_REGEN_DISABLED")
    cast(c, "Cast-1", WRATH)
    cast(c, "Cast-2", MOONFIRE)
    c.fire("PLAYER_REGEN_ENABLED")
    t.eq(counts(log), { 0, 0, 0 }, "a key cast could not be told from one you chose")
end

-- ----------------------------------------------------------- the profiler
local function PR() return ns.Profiler end

local function rows(n, best, worst)
    local out = {}
    for i = 1, n do
        local good = i <= math.floor(n / 2)
        local share = worst
        local v = i
        if good then
            share = best
            v = 100 + i
        end
        out[#out + 1] = { kind = "solo", role = "dps", level = 12, dur = 60, v = v,
            hits = { Wrath = 3 }, follow = { n = 10, hit = math.floor(share * 10 + 0.5) } }
    end
    return out
end

tests["profiler follow: a row keeps the counts of casts you chose"] = function(t)
    if type(PR().Follow) ~= "function" then return t.ok(false, "no PR.Follow") end
    local f = { open = false, started = 0, ended = 60, group = false, elite = false, chosen = 8, followed = 6, keyed = 3,
        dealt = { total = 600, hits = 10, unread = 0, over = 0, spells = { Wrath = { total = 600, hits = 10 } } },
        healed = { total = 0, hits = 0, unread = 0, over = 0, spells = {} },
        taken = { total = 0, hits = 0, unread = 0, over = 0, spells = {} } }
    local r = PR().Row(f, "dps", 12)
    t.eq(r and r.follow, { n = 8, hit = 6 })
    f.chosen, f.followed = 0, 0
    r = PR().Row(f, "dps", 12)
    t.eq(r and r.follow, nil, "none chosen: no counts")
end

tests["profiler follow: the share in the best third against the worst"] = function(t)
    if type(PR().Follow) ~= "function" then return t.ok(false, "no PR.Follow") end
    local top, bottom = PR().Follow(rows(6, 0.9, 0.5), "solo", "dps", 12)
    t.ok(type(top) == "number" and math.abs(top - 0.9) < 0.001, "best: " .. tostring(top))
    t.ok(type(bottom) == "number" and math.abs(bottom - 0.5) < 0.001, "worst: " .. tostring(bottom))
    t.eq(PR().Follow(rows(5, 0.9, 0.5), "solo", "dps", 12), nil, "five fights")
    local some = rows(6, 0.9, 0.5)
    some[1].follow = nil
    t.eq(PR().Follow(some, "solo", "dps", 12), nil, "only fights with counts count")
end

tests["profiler follow: the line, first, when the gap is 0.15 or more; never of key casts"] = function(t)
    if type(PR().FOLLOW) ~= "string" then return t.ok(false, "no PR.FOLLOW") end
    t.eq(PR().FOLLOW_GAP, 0.15)
    t.eq(PR().FOLLOW:format("Solo", 90, 50),
        "In Solo fights, follow the suggested spell more. You followed it 90% of the time in your best fights. Only 50% in your worst.")
    local lines = PR().Insights(rows(6, 0.9, 0.5), "solo", "dps", 12)
    t.eq(lines[1], PR().FOLLOW:format("Solo", 90, 50))
    local close = PR().Insights(rows(6, 0.6, 0.5), "solo", "dps", 12)
    for _, l in ipairs(close) do
        t.ok(not l:find("chose", 1, true), "a gap under 0.15 says nothing: " .. l)
    end
end

tests["fight follow: the fight's first cast is kept as its opener"] = function(t)
    local rec = ns.Fights.New()
    if type(rec.sawCast) ~= "function" then return t.ok(false, "no rec:sawCast") end
    rec:enter(10)
    rec:sawCast("Moonfire", "Wrath", false)
    rec:sawCast("Wrath", "Wrath", false)
    rec:leave(30)
    t.eq(rec:list()[1].opener, "Moonfire", "the first cast, not the most cast")
    rec:enter(40)
    rec:sawCast("Wrath", "Wrath", true)
    rec:leave(50)
    t.eq(rec:list()[1].opener, "Wrath", "a cast through the key opens too")
    rec:enter(60)
    rec:leave(70)
    t.eq(rec:list()[1].opener, nil, "no cast: no opener")
end

return tests
