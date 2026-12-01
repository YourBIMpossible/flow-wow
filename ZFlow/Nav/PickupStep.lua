local _, ns = ...
-- The arrow's pick-up step (FLOW-PARITY A2-03; lead section 973 item 2):
-- with no step of the player's own quests, the arrow is sent to accept a
-- new quest in the level window, as legacy Flow's "pickups" goal
-- (Modules/Nav/Goals.lua:631-660; no text of it). The quests are the
-- player's Questie's, read by Nav/RoutePickups.lua P.Read (level window,
-- not in the log, not done, for this race and class, giver placed on this
-- map): real data only, nothing authored here.
--
-- Cost: P.Read walks Questie's quest list, so it runs on this module's own
-- tick, every PS.EVERY seconds and only out of combat, never when the step
-- is asked for. Step() only picks from what was read: the nearest quest on
-- the map you stand on that is not in your log now.
--
-- Off with the setting PS.SETTING (on by default, as Flow's "New quests"
-- route kind), or when the route's kinds leave out new quests and
-- low-level quests are off too (Flow Goals.lua:640-642: either one). With
-- low-level quests on (Nav/LowQuests.lua), the read takes them as well.
-- No step while the quest log has no free slot (Flow Goals.lua:634): the
-- log's size is client.questLogMax() (Core/Client.lua); while
-- the client does not say it, the step is never held back for it. Look
-- only: nothing is accepted for the player.
--
--   PS.Pick(list, here, log) -> step or nil (pure)
--     list  P.Read's pick-ups; here { map, x, y[, size = { w, h }] };
--     log   { [quest id] = true }
--     step  { kind = "next", quest, label, why = PS.WHY,
--             place = { map, x, y } }, a copy
--   PS.Declare(k[, reader]) -> api, module "pickupStep" providing Step()
--     reader(client, here, log, opts) -> list: P.Read unless given (tests)
-- The arrow asks it after the player's own quest step (UI/Arrow.lua).
-- Not tested in game.

ns.Nav = ns.Nav or {}
local N = ns.Nav
local PS = {}
N.PickupStep = PS

PS.NAME = "pickupStep"
-- The step's reason. Its own words: this step needs no planned route.
PS.WHY = "a quest you can take near you"
PS.HELP = "When none of your quests has a step to go to, the arrow points to the nearest quest you can take"
    .. " (from Questie) on the map you are on, unless your quest log is full. It stays off while your route"
    .. " leaves out new quests and low-level quests are off. Nothing is accepted for you."
PS.SETTING = "nav.pickupArrow"
PS.EVERY = 30

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function PS.Pick(list, here, log)
    if type(list) ~= "table" or type(here) ~= "table" or here.map == nil then return nil end
    local w, h = 1, 1
    if type(here.size) == "table" and finite(here.size.w) and finite(here.size.h) then
        w, h = here.size.w, here.size.h
    end
    local best, bestD
    for _, it in ipairs(list) do
        local p = nil
        if type(it) == "table" then p = it.place end
        if type(p) == "table" and p.map == here.map and it.quest ~= nil
            and not (type(log) == "table" and log[it.quest]) then
            local d = 0
            if finite(here.x) and finite(here.y) and finite(p.x) and finite(p.y) then
                local dx, dy = (p.x - here.x) * w, (p.y - here.y) * h
                d = dx * dx + dy * dy
            end
            if bestD == nil or d < bestD then best, bestD = it, d end
        end
    end
    if not best then return nil end
    return { kind = "next", quest = best.quest, label = best.label, why = PS.WHY,
             place = { map = best.place.map, x = best.place.x, y = best.place.y } }
end

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if ok then return v end
    return nil
end

local function logOf(client)
    local out = {}
    local rows = ask(client, "questLog")
    if type(rows) ~= "table" then return out, 0 end
    local n = 0
    for _, r in ipairs(rows) do
        if type(r) == "table" and r.id ~= nil then
            out[r.id] = true
            n = n + 1
        end
    end
    return out, n
end

-- Flow Goals.lua:634: a full quest log, as far as the client says.
local function logFull(client, n)
    local most = ask(client, "questLogMax")
    if type(most) ~= "number" or most ~= most or most <= 0 then return false end
    return n >= most
end

local function lowOn()
    local LQ = N.LowQuests
    if type(LQ) ~= "table" or type(LQ.On) ~= "function" then return false end
    local ok, v = pcall(LQ.On)
    return ok and v == true
end

local function hereOf(client)
    local pos = ask(client, "position")
    if type(pos) ~= "table" or pos.map == nil then return nil end
    local here = { map = pos.map, x = pos.x, y = pos.y }
    local size = ask(client, "mapSize", pos.map)
    if type(size) == "table" then here.size = { w = size.w, h = size.h } end
    return here
end

function PS.Declare(k, reader)
    local api = {}
    local ctx
    local list = nil

    local function on()
        local s = ctx and ctx.settings
        if type(s) ~= "table" or type(s.get) ~= "function" then return false end
        local ok, v = pcall(s.get, s, PS.SETTING)
        if ok and v == false then return false end
        -- The route's kinds: new quests left out, and low-level quests off
        -- too, means no pick-up step (Flow: either one is enough).
        local RK, T = N.RouteKinds, N.TripRoute
        if type(RK) == "table" and type(T) == "table" and type(T.Kinds) == "function" then
            if not RK.Includes(T.Kinds(ctx.store), "newQuests") and not lowOn() then return false end
        end
        return true
    end

    local function read()
        if not ctx or not on() then return end
        local here = hereOf(ctx.client)
        if not here then return end
        local fn = reader
        if type(fn) ~= "function" and type(N.RoutePickups) == "table" then fn = N.RoutePickups.Read end
        if type(fn) ~= "function" then return end
        local ok, got = pcall(fn, ctx.client, here, (logOf(ctx.client)), { low = lowOn() })
        if ok and type(got) == "table" then list = got end
    end

    function api.Step()
        if not ctx or not on() or not list then return nil end
        local here = hereOf(ctx.client)
        if not here then return nil end
        local log, n = logOf(ctx.client)
        if logFull(ctx.client, n) then return nil end
        return PS.Pick(list, here, log)
    end

    k:Setting({ key = PS.SETTING, scope = "account", type = "bool", default = true,
        label = "Point the arrow to new quests", group = "travel.arrow",
        help = PS.HELP,
        synonyms = { "pick", "pickup", "new", "quest", "accept", "arrow", "giver" } })

    k:Module({
        name = PS.NAME,
        needs = { "client", "settings", "store" },
        provides = { Step = api.Step },
        ticks = { { every = PS.EVERY, when = "outOfCombat", run = function() read() end } },
        start = function(c) ctx = c end,
        stop = function()
            ctx = nil
            list = nil
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.pickupStep = PS.Declare(ns)
