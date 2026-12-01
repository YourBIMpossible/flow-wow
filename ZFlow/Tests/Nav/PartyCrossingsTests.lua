local _, ns = ...

-- FLOW-PARITY B-01, option (1) (lead section 1102; Zen-3's PLAN B-01, from-zen
-- RESULTS ~:13162-13166; Flow Modules/Nav/Crossings.lua b657e6e5:284-313
-- offered five crossings it typed in itself, which section 611 forbids):
-- party members who run the add-on tell each other the boats and
-- zeppelins they learned on their own trips (Nav/PartyCrossings.lua), the
-- way A2-29 shares places (Nav/PartyPlaces.lua): add-on data on the
-- PARTY channel only, in a party only (not alone, not a raid), while
-- party.crossingsShare is on (off by default), throttled; own echo and
-- strangers dropped. What arrives is kept apart (account
-- learned.places.partyCrossings, with from and seen), never in your own
-- list; the crossings step uses it when no crossing of your own joins the
-- same two maps (your own wins), and says "(from <member>)". Made-up
-- places, crossings and names. Not tested in game.
-- Fails before: there is no Nav/PartyCrossings.lua.

local tests = {}
local N = ns.Nav

local function PC() return N.PartyCrossings end

-- Anna's boat, taken twice: Durotar dock (map 1411, continent 1) to the
-- Tirisfal dock (map 1420, continent 0).
local function boat()
    return { key = "boat", how = "boat", seen = 2,
             a = { cont = 1, map = 1411, x = 0.5, y = 0.1, name = "Durotar dock", wait = 120 },
             b = { cont = 0, map = 1420, x = 0.6, y = 0.6, name = "Tirisfal dock" } }
end

-- ------------------------------------------------------------------ pure
tests["party crossings B-01: encode and decode give the crossing back"] = function(t)
    if type(PC()) ~= "table" then return t.ok(false, "no Nav/PartyCrossings.lua") end
    local once = boat()
    once.key, once.seen = "once", 1          -- seen once: not offered, not sent
    local rows = PC().Mine({ boat(), once, { key = "junk" } }, "Horde")
    t.eq(#rows, 1, "only the crossings you can use")
    local msgs = PC().Encode(rows, 1)
    t.eq(#msgs, 1)
    t.ok(#msgs[1] <= PC().MAX_BYTES, "fits")
    local d, why = PC().Decode(msgs[1], 1)
    t.ok(d ~= nil, tostring(why))
    if not d then return end
    local cr = d.crossings[1]
    t.eq({ cr.how, cr.a.cont, cr.a.map, cr.a.name, cr.b.cont, cr.b.map, cr.b.name },
        { "boat", 1, 1411, "Durotar dock", 0, 1420, "Tirisfal dock" })
    t.ok(math.abs(cr.a.x - 0.5) < 0.001 and math.abs(cr.b.y - 0.6) < 0.001, "the spots")
    t.eq(cr.a.wait, nil, "only places are sent: no wait, no key, no count")
end

tests["party crossings B-01: malformed messages do not decode"] = function(t)
    if type(PC()) ~= "table" then return t.ok(false, "no Nav/PartyCrossings.lua") end
    local good = PC().Encode(PC().Mine({ boat() }, "Horde"), 1)[1]
    t.ok(PC().Decode(good, 1) ~= nil, "the good one decodes")
    local body = good:match("^%d+|X|%d+|%d+|(.*)$")
    local bad = { "", "hello", "1|X", "2|X|1|1|" .. body, "1|L|1|1|" .. body, "1|X|0|1|" .. body,
        "1|X|1|1|", "1|X|1|1|plane" .. body:sub(5), "1|X|1|1|" .. body .. ",extra",
        "1|X|1|1|" .. body:gsub("Durotar dock", "Bad|Name"), "1|X|1|1|" .. body:gsub("Durotar dock", "%%s"),
        "1|X|1|1|" .. body:gsub("^boat,1,1411", "boat,1,x"), "1|X|1|1|" .. body:gsub("^boat,1,1411,5000", "boat,1,1411,10001"),
        string.rep("1", 300) }
    for _, m in ipairs(bad) do t.eq(PC().Decode(m, 1), nil, m) end
    -- Both ends on one continent is no crossing.
    local same = boat()
    same.b.cont = 1
    t.eq(#PC().Mine({ same }, "Horde"), 0)
end

-- ----------------------------------------------------------- the module
-- opts.on, opts.party (false: alone), opts.account
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {})
    c.setSaved(ns.id.charDB, {})
    c.setPlayerName("Bert"); c.setAddonName("Bert"); c.setFaction("Horde")
    if opts.party ~= false then
        c.setGrouped(true)
        c.setParty(opts.party or { { unit = "party1", name = "Anna" } })
    else
        c.setGrouped(false)
        c.setParty({})
    end
    local k = ns.Kernel({}, c)
    PC().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    if opts.on == true then k.settings:set(PC().SETTING, true) end
    return k, c
end

local function annaSays()
    return PC().Encode(PC().Mine({ boat() }, "Horde"), ns.id.commVersion)[1]
end

local function kept(c)
    local root = c.saved(ns.id.accountDB)
    for _, key in ipairs({ "learned", "places", "partyCrossings" }) do
        if type(root) ~= "table" then return nil end
        root = root[key]
    end
    return root
end

local function count(tbl)
    local n = 0
    for _ in pairs(tbl or {}) do n = n + 1 end
    return n
end

tests["party crossings B-01: off by default; off, alone and in a raid keep and send nothing"] = function(t)
    if type(PC()) ~= "table" then return t.ok(false, "no Nav/PartyCrossings.lua") end
    local k, c = start({ account = { learned = { places = { crossings = { boat() } } } } })
    t.eq(k.settings:get(PC().SETTING), false, "off by default")
    c.advance(PC().EVERY + 1)
    t.eq(#c.addonSent, 0, "off: nothing sent")
    c.addonDeliver(PC().Prefix(), annaSays(), "PARTY", "Anna")
    t.eq(kept(c), nil, "off: nothing kept")
    local _, alone = start({ on = true, party = false })
    alone.addonDeliver(PC().Prefix(), annaSays(), "PARTY", "Anna")
    t.eq(kept(alone), nil, "alone: nothing kept")
    local _, raid = start({ on = true, party = { { unit = "raid1", name = "Anna" } } })
    raid.addonDeliver(PC().Prefix(), annaSays(), "PARTY", "Anna")
    t.eq(kept(raid), nil, "a raid: nothing kept")
end

tests["party crossings B-01: on in a party, sent on the party channel, throttled"] = function(t)
    if type(PC()) ~= "table" then return t.ok(false, "no Nav/PartyCrossings.lua") end
    local _, c = start({ on = true, account = { learned = { places = { crossings = { boat() } } } } })
    c.advance(PC().EVERY + 1)
    local mine = {}
    for _, m in ipairs(c.addonSent) do if m.prefix == PC().Prefix() then mine[#mine + 1] = m end end
    t.eq(#mine, 1)
    t.eq(mine[1] and mine[1].channel, "PARTY")
    c.advance(PC().EVERY + 1)
    local again = 0
    for _, m in ipairs(c.addonSent) do if m.prefix == PC().Prefix() then again = again + 1 end end
    t.eq(again, 1, "nothing new: not sent again")
end

tests["party crossings B-01: a member's crossing is kept apart, marked; own echo and strangers dropped"] = function(t)
    if type(PC()) ~= "table" then return t.ok(false, "no Nav/PartyCrossings.lua") end
    local k, c = start({ on = true })
    c.addonDeliver(PC().Prefix(), annaSays(), "PARTY", "Cid")
    t.eq(kept(c), nil, "not in the party: dropped")
    c.addonDeliver(PC().Prefix(), annaSays(), "PARTY", "Bert")
    t.eq(kept(c), nil, "own echo: dropped")
    c.addonDeliver(PC().Prefix(), annaSays(), "WHISPER", "Anna")
    t.eq(kept(c), nil, "another channel: dropped")
    c.addonDeliver(PC().Prefix(), annaSays(), "PARTY", "Anna-Realm")
    t.eq(count(kept(c)), 1, "kept")
    local _, e = next(kept(c) or {})
    t.eq(e and e.from, "Anna")
    t.eq(e and e.source, "party")
    t.eq(e and e.seen, N.CROSSING_SURE, "offered as a crossing seen enough")
    t.eq(c.saved(ns.id.accountDB).learned.places.crossings, nil, "nothing enters your own list")
    t.eq(#k.use(PC().NAME).Shared(), 1, "Shared() lists it")
end

return tests
