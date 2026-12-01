local _, ns = ...
-- Z-Flow: resting gather spots (parity row A1-21, lead section 481). Any
-- spot rests: your own kept nodes (Nav/Nodes.lua, read, not changed), and
-- the spots the current step points between, handed in with Watch(source,
-- spots): Questie's spawn spots and GatherMate2's nodes of the profession
-- step (Nav/ProfStep.lua), the area points of the quest step
-- (Nav/QuestRead.lua).
--   looted  a loot window opened within NR.LOOT_YARDS of the nearest spot
--           that is not resting (kept, profession or quest): that spot
--           rests for NR.REST seconds (it is growing back).
--   empty   standing within NR.EMPTY_YARDS of the nearest kept or
--           profession spot that is not resting for NR.EMPTY_SECONDS
--           without looting, out of combat: nothing is there, it rests the
--           same. Quest points rest on loot only, as Flow's.
-- A spot is keyed by its map and its place rounded to a hundredth of a
-- share (as Nav/ServiceSeen.lua keys mailboxes), no id needed, so the same
-- place from two sources is one key. Rests are for this session only, in
-- memory, as Flow's: nothing is saved, no setting.
-- Callers: Nav/ProfStep.lua (PP.From's Questie spots, N.ProfNextFrom's
-- GatherMate2 nodes, the kept nodes) asks Resting(spot) and passes a
-- resting one over; Nav/QuestRead.lua hands Nav/QuestSource.lua's pick the
-- same ask for quest points. `nodes go` (Nav/Nodes.lua api.go) takes Next().
-- Compared with Flow Modules/Nav/Nav.lua (b657e6e5): SPOT_REST 240 and
-- spotKey at :4451-4453; N:NearestSpot (skips a resting point) at
-- :4454-4467; N.ClearSpotNear (12 yd) and its LOOT_OPENED at :4468-4477;
-- N.EMPTY_YARDS, N.EMPTY_SECONDS (15, 4) at :4486; N.SpotEmpty at :4494;
-- watchSpot at :4498-4515, which skips in combat (InCombatLockdown, :4500)
-- and watches gather steps only (N.GatherSpots).
-- LOOK ONLY: nothing is looted, cast or moved. Not tested in game.
--
-- Pure:
--   NR.Key(spot, map, size) -> "map:x:y"; map the spot's own, else the one
--     given; x, y in whole yards when size { w, h } is known (Flow spotKey,
--     Nav.lua b657e6e5:4453, floors world yards; rounded here so one place
--     read by two sources does not split at a yard's edge), else in
--     thousandths of a share (~5 yd); nil without a place (Zen CHANGES-2 1)
--   NR.Resting(rests, key, now) -> true while it rests
--   NR.Empty(d, since, now) -> true once the spot turned out empty
--   NR.Next(list, rests, now, map, size) -> the first { node, d } not resting
--   NR.Nearest(p, spots, size, rests, now) -> the nearest spot on p's map
--     that is not resting, and its yards; nil when the map's size is not
--     known (unknown stays unknown: nothing rests by a guessed distance,
--     Zen CHANGES-2 2)
-- Module "nodeRest" provides Next(), Resting(spot), RestNear(p, spots),
-- Watch(source, spots).
ns.Nav = ns.Nav or {}
local N = ns.Nav
local NR = {}
N.NodeRest = NR

NR.NAME = "nodeRest"
NR.REST = 240          -- Flow SPOT_REST
NR.LOOT_YARDS = 12     -- Flow N.ClearSpotNear
NR.EMPTY_YARDS = 15    -- Flow N.EMPTY_YARDS
NR.EMPTY_SECONDS = 4   -- Flow N.EMPTY_SECONDS
NR.EVERY = 1
NR.LOOK = 5            -- nodes asked of Nav/Nodes.lua per look
NR.EVENT = "LOOT_OPENED"
-- The step sources watched for an empty spot; quest points ("quest") rest
-- on loot only, as Flow's watchSpot asks N.GatherSpots.
NR.EMPTY_SOURCES = { questie = true, gatherMate = true }

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function sized(size)
    if type(size) == "table" and finite(size.w) and finite(size.h) and size.w > 0 and size.h > 0 then
        return size.w, size.h
    end
    return nil
end

function NR.Key(spot, map, size)
    if type(spot) ~= "table" or not finite(spot.x) or not finite(spot.y) then return nil end
    local m = spot.map
    if m == nil then m = map end
    if m == nil then return nil end
    local w, h = sized(size)
    if not w then w, h = 1000, 1000 end
    return string.format("%s:%d:%d", tostring(m),
        math.floor(spot.x * w + 0.5), math.floor(spot.y * h + 0.5))
end

function NR.Resting(rests, key, now)
    if type(rests) ~= "table" or key == nil then return false end
    local at = rests[key]
    if not (finite(at) and finite(now)) then return false end
    return now - at < NR.REST
end

function NR.Empty(d, since, now)
    if not (finite(d) and finite(since) and finite(now)) then return false end
    return d < NR.EMPTY_YARDS and now - since >= NR.EMPTY_SECONDS
end

function NR.Next(list, rests, now, map, size)
    if type(list) ~= "table" then return nil end
    for _, r in ipairs(list) do
        if type(r) == "table" and not NR.Resting(rests, NR.Key(r.node, map, size), now) then return r end
    end
    return nil
end

function NR.Nearest(p, spots, size, rests, now)
    if type(p) ~= "table" or p.map == nil or not finite(p.x) or not finite(p.y) then return nil end
    if type(spots) ~= "table" then return nil end
    local w, h = sized(size)
    if not w then return nil end
    local best, bestD
    for _, s in ipairs(spots) do
        if type(s) == "table" and (s.map == nil or s.map == p.map) and finite(s.x) and finite(s.y)
            and not NR.Resting(rests, NR.Key(s, p.map, size), now) then
            local dx, dy = (s.x - p.x) * w, (s.y - p.y) * h
            local d = math.sqrt(dx * dx + dy * dy)
            if not bestD or d < bestD then best, bestD = s, d end
        end
    end
    return best, bestD
end

function NR.Declare(k)
    local api = {}
    local ctx
    local rests = {}
    local watched = {}
    local atKey, atSince

    local function ask(name, ...)
        local c = ctx and ctx.client
        if type(c) ~= "table" or type(c[name]) ~= "function" then return nil end
        local ok, v = pcall(c[name], ...)
        if ok then return v end
        return nil
    end

    local function now()
        return ask("now")
    end

    local function here()
        local p = ask("position")
        if type(p) ~= "table" or p.map == nil or not finite(p.x) or not finite(p.y) then return nil end
        return p
    end

    local function sizeOf(map)
        local size = ask("mapSize", map)
        if type(size) == "table" then return size end
        return nil
    end

    -- Nodes' nearest, with known distances only.
    local function nearest()
        if not ctx then return nil end
        local name = "nodes"
        if N.Nodes and N.Nodes.NAME then name = N.Nodes.NAME end
        local ok, mod = pcall(ctx.use, name)
        if not ok or type(mod) ~= "table" or type(mod.Nearest) ~= "function" then return nil end
        local okN, list, known = pcall(mod.Nearest, NR.LOOK)
        if not okN or type(list) ~= "table" or not known then return nil end
        return list
    end

    -- The kept nodes and the step's spots as one list; the quest points
    -- only when withQuest.
    local function candidates(withQuest)
        local all = {}
        local list = nearest()
        if list then
            for _, r in ipairs(list) do
                if type(r) == "table" and type(r.node) == "table" then all[#all + 1] = r.node end
            end
        end
        for source, spots in pairs(watched) do
            if withQuest or NR.EMPTY_SOURCES[source] then
                for _, s in ipairs(spots) do all[#all + 1] = s end
            end
        end
        return all
    end

    -- The nearest spot that is not resting within NR.LOOT_YARDS of p rests
    -- (Flow N.ClearSpotNear). True when one did.
    function api.RestNear(p, spots)
        if type(p) ~= "table" then return false end
        local t = now()
        if not finite(t) then return false end
        local size = sizeOf(p.map)
        local s, d = NR.Nearest(p, spots, size, rests, t)
        if not (s and d < NR.LOOT_YARDS) then return false end
        local key = NR.Key(s, p.map, size)
        if key == nil then return false end
        rests[key] = t
        return true
    end

    local function looted()
        local p = here()
        if p then api.RestNear(p, candidates(true)) end
        atKey, atSince = nil, nil
    end

    -- Is the player in combat? Only a plain yes counts.
    local function fighting()
        return ask("inCombat") == true
    end

    local function tick()
        -- No watching in combat (as Flow watchSpot, Nav.lua:4500):
        -- standing by a spot in a fight says nothing about it, and the
        -- watch starts again after.
        if fighting() then atKey, atSince = nil, nil return end
        local p, t = here(), now()
        if not (p and finite(t)) then atKey, atSince = nil, nil return end
        local size = sizeOf(p.map)
        local s, d = NR.Nearest(p, candidates(false), size, rests, t)
        if not (s and d < NR.EMPTY_YARDS) then atKey, atSince = nil, nil return end
        local key = NR.Key(s, p.map, size)
        if atKey ~= key then atKey, atSince = key, t return end
        if NR.Empty(d, atSince, t) then
            rests[key] = t
            atKey, atSince = nil, nil
        end
    end

    function api.Next()
        if not ctx then return nil end
        local list = nearest()
        if not list then return nil end
        local p = here()
        local map
        if p then map = p.map end
        return NR.Next(list, rests, now(), map, sizeOf(map))
    end

    -- A spot with no map of its own is taken on the player's map (a kept node).
    function api.Resting(spot)
        local p = here()
        local map
        if p then map = p.map end
        local m = map
        if type(spot) == "table" and spot.map ~= nil then m = spot.map end
        return NR.Resting(rests, NR.Key(spot, map, sizeOf(m)), now())
    end

    -- The spots the current step of a source points between ("questie",
    -- "gatherMate", "quest"); nil or an empty list: none.
    function api.Watch(source, spots)
        if type(source) ~= "string" then return end
        if type(spots) == "table" and #spots > 0 then
            watched[source] = spots
        else
            watched[source] = nil
        end
    end

    k:Module({
        name = NR.NAME,
        needs = { "client", "bus" },
        provides = {
            Next = function() return api.Next() end,
            Resting = function(spot) return api.Resting(spot) end,
            RestNear = function(p, spots) return api.RestNear(p, spots) end,
            Watch = function(source, spots) return api.Watch(source, spots) end,
        },
        ticks = { { every = NR.EVERY, when = "always", run = function() pcall(tick) end } },
        start = function(c)
            ctx = c
            c.bus:on(NR.NAME, NR.EVENT, function() pcall(looted) end)
        end,
        stop = function() ctx = nil; rests = {}; watched = {}; atKey, atSince = nil, nil end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.nodeRest = NR.Declare(ns)
