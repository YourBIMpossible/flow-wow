local _, ns = ...
-- Z-Flow rides (S33): "Talk to Bunthen Plainswind" when the player is in a
-- ride's zone and the step the guide is on is outside it. Ported from
-- legacy Flow 0.35.377 (Modules/Nav/Rides.lua): after Teleport: Moonglade
-- the owner asked "how do I get back now? where do I go from Moonglade?";
-- the way out is a person, the druids' flight master. Pure. It only says
-- so: nothing talks to anyone for the player. Not tested in game.
--
-- N.RIDES  { { name, from, to, toName, class, faction, how }, ... } as
--          legacy Flow has them (maps are the game's uiMapIDs: Moonglade
--          1450, Thunder Bluff 1456, Teldrassil 1438). Legacy's landing
--          coordinates are not ported: the landing is learned from the
--          player's own ride instead (B-26, N.RIDE_LANDINGS).
--
-- N.RideStep(rides, target, here, class, faction, npcs, mapSize, landings, corners)
--   -> step, reason (landings and corners: B-26, below)
--   target   { map, x, y }: the step the guide is on
--   here     { position = { map, x, y } }
--   class    the player's class token, or nil
--   faction  "Horde" or "Alliance", or nil
--   npcs     the saved npc places, account "learned.places.npcs"
--            [name] = { map, x, y, ... }; where the ride's npc stands is
--            taken only from there, never authored
--   step = { label = "Talk to <name>", text = true, ride = name,
--            detail = how, point = { map, x, y } when the npc's saved place
--            is on the player's map, yards = straight yards to it when
--            mapSize(map) gives { w, h } and the player's x, y are known }
--   FLOW-PARITY B-26 (lead section 1102; Flow Modules/Nav/Rides.lua
--   b657e6e5:36-38 R.Cost): N.RideStep(..., mapSize, landings, corners)
--   weighs the ride against walking in world yards, through
--   corners(map) -> client.mapCorners and Nav/Flights.lua ToWorld: to the
--   master, N.RIDE_TALK, the flight at N.RIDE_SPEEDUP times running, and on
--   from the landing (landings[name] = { map, x, y }, account
--   N.RIDE_LANDINGS, learned from the player's own rides). A ride that does
--   not beat walking gives no step ("walking is shorter"); a weighed one has
--   measured = true, cost and walk. With no landing, no corners, or the
--   master's place not known, it is named as before with measured = false
--   (Nav/Travel.lua then says N.RIDE_NOT_MEASURED). Nothing is guessed.
--
-- N.RideCost(toNpc, flight, onward) -> running yards, or nil for a leg not
--   known (Flow's R.Cost with its SPEEDUP 4.5 and TALK 40)
-- N.RideNpcs(npcs, services) -> [name] = { map, x, y }: the saved npc
--   places (account learned.places.npcs), then the player's own sightings
--   by name (account learned.places.services, Nav/ServiceSeen.lua)
-- N.RideLanding(rides, at, landed, npcs, mapSize, class, faction) -> name
--   or nil: a flight boarded within N.RIDE_NEAR_MASTER yards of a ride's
--   master on its `from` map that landed on its `to` map
--
-- N.RideText(step) -> "140 yd to <name>: <how>" (legacy R.Text), or
--   "<name>: <how>" without yards; "" for no step
-- N.IsRide(name) -> true when name is a ride master in N.RIDES
-- N.RidesDeclare(k) declares the "rides" module: ns.use("rides").IsRide
--   No step, and the reason, for the first of these that holds:
--     "no target", "class unknown", "faction unknown", "position unknown",
--     "same map" (the step is on the player's map), "no ride" (none leaves
--     the player's map for this class and faction)
ns.Nav = ns.Nav or {}
local N = ns.Nav

N.RIDES = {
    { name = "Bunthen Plainswind", from = 1450, to = 1456, toName = "Thunder Bluff",
      class = "DRUID", faction = "Horde", how = "he flies druids to Thunder Bluff, free" },
    { name = "Silva Fil'naveth", from = 1450, to = 1438, toName = "Rut'theran Village, below Darnassus",
      class = "DRUID", faction = "Alliance", how = "she flies druids to Rut'theran Village, free" },
}
N.RIDE_PLAIN = "Talk to the flight master here"
-- B-26 (Flow Modules/Nav/Rides.lua b657e6e5:31-32 R.SPEEDUP, R.TALK).
N.RIDE_SPEEDUP = 4.5        -- a flight covers ground about this many times faster than running
N.RIDE_TALK = 40            -- the talk and the take-off, in running yards
N.RIDE_NEAR_MASTER = 30     -- yards from the master that count as boarding his ride (a first guess)
N.RIDE_LANDINGS = "learned.rides"
N.RIDE_NOT_MEASURED = "Not measured against walking yet."
N.RIDE_EVERY = 0.5          -- seconds between looks for a ride taken

local function share(v) return type(v) == "number" and v >= 0 and v <= 1 end
local function finite(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end

function N.RideCost(toNpc, flight, onward)
    if not finite(toNpc) or not finite(flight) or not finite(onward) then return nil end
    return toNpc + N.RIDE_TALK + flight / N.RIDE_SPEEDUP + onward
end

-- A place in world yards { cont, x, y }, or nil.
local function world(corners, p)
    if type(corners) ~= "function" or type(p) ~= "table" or not share(p.x) or not share(p.y) then return nil end
    local F = N.Flights
    if type(F) ~= "table" or type(F.ToWorld) ~= "function" then return nil end
    local ok, c = pcall(corners, p.map)
    if not ok or type(c) ~= "table" then return nil end
    local cont, wx, wy = F.ToWorld(c, p.x, p.y)
    if cont == nil then return nil end
    return { cont = cont, x = wx, y = wy }
end

local function apart(a, b)
    if a == nil or b == nil or a.cont ~= b.cont then return nil end
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

-- The ride's cost and the walk, in yards, or nil when a part is not known.
local function weigh(ride, spot, pos, target, landings, corners)
    if type(landings) ~= "table" then return nil end
    local land = landings[ride.name]
    if type(land) ~= "table" or land.map ~= ride.to then return nil end
    local me, master = world(corners, pos), world(corners, spot)
    local landed, there = world(corners, land), world(corners, target)
    local walk = apart(me, there)
    local cost = N.RideCost(apart(me, master), apart(master, landed), apart(landed, there))
    if walk == nil or cost == nil then return nil end
    return cost, walk
end

function N.RideNpcs(npcs, services)
    local out = {}
    if type(services) == "table" then
        for _, e in pairs(services) do
            if type(e) == "table" and type(e.name) == "string" and type(e.map) == "number" then
                out[e.name] = { map = e.map, x = e.x, y = e.y }
            end
        end
    end
    if type(npcs) == "table" then
        for name, e in pairs(npcs) do
            if type(name) == "string" and type(e) == "table" then out[name] = e end
        end
    end
    return out
end

local function fits(r, class, faction)
    return (r.class == nil or r.class == class) and (r.faction == nil or r.faction == faction)
end

function N.RideLanding(rides, at, landed, npcs, mapSize, class, faction)
    if type(at) ~= "table" or type(landed) ~= "table" or type(rides) ~= "table" then return nil end
    if not share(at.x) or not share(at.y) or not share(landed.x) or not share(landed.y) then return nil end
    for _, r in ipairs(rides) do
        if type(r) == "table" and r.from == at.map and r.to == landed.map and fits(r, class, faction) then
            local spot = nil
            if type(npcs) == "table" then spot = npcs[r.name] end
            local size = nil
            if type(mapSize) == "function" then
                local ok, v = pcall(mapSize, at.map)
                if ok then size = v end
            end
            if type(spot) == "table" and spot.map == at.map and share(spot.x) and share(spot.y)
                and type(size) == "table" and finite(size.w) and finite(size.h) then
                local dx, dy = (spot.x - at.x) * size.w, (spot.y - at.y) * size.h
                if math.sqrt(dx * dx + dy * dy) <= N.RIDE_NEAR_MASTER then return r.name end
            end
        end
    end
    return nil
end

local function labelMax()
    return (N.Waypoint and N.Waypoint.LABEL_MAX) or (ns.Waypoint and ns.Waypoint.LABEL_MAX) or 40
end

function N.RideStep(rides, target, here, class, faction, npcs, mapSize, landings, corners)
    if type(target) ~= "table" or type(target.map) ~= "number" then return nil, "no target" end
    if type(class) ~= "string" or class == "" then return nil, "class unknown" end
    if faction ~= "Horde" and faction ~= "Alliance" then return nil, "faction unknown" end
    local pos = type(here) == "table" and here.position or nil
    if type(pos) ~= "table" or type(pos.map) ~= "number" then return nil, "position unknown" end
    if pos.map == target.map then return nil, "same map" end
    local ride
    for _, r in ipairs(type(rides) == "table" and rides or {}) do
        if type(r) == "table" and r.from == pos.map and (r.class == nil or r.class == class)
            and (r.faction == nil or r.faction == faction) then
            ride = r
            break
        end
    end
    if not ride then return nil, "no ride" end
    local label = "Talk to " .. ride.name
    if #label > labelMax() then label = N.RIDE_PLAIN end
    local step = { label = label, text = true, ride = ride.name, detail = ride.how, measured = false }
    local spot = type(npcs) == "table" and npcs[ride.name] or nil
    if type(spot) == "table" and spot.map == pos.map and share(spot.x) and share(spot.y) then
        -- B-26: weighed against walking when every leg is known.
        local cost, walk = weigh(ride, spot, pos, target, landings, corners)
        if cost ~= nil then
            if cost >= walk then return nil, "walking is shorter" end
            step.measured, step.cost, step.walk = true, cost, walk
        end
        step.point = { map = spot.map, x = spot.x, y = spot.y }
        local size = type(mapSize) == "function" and mapSize(pos.map) or nil
        if type(size) == "table" and type(size.w) == "number" and type(size.h) == "number"
            and size.w > 0 and size.h > 0 and share(pos.x) and share(pos.y) then
            local dx, dy = (spot.x - pos.x) * size.w, (spot.y - pos.y) * size.h
            step.yards = math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
        end
    end
    return step
end

function N.RideText(step)
    if type(step) ~= "table" or type(step.ride) ~= "string" then return "" end
    local how = step.detail or "a ride from here"
    if type(step.yards) == "number" then
        return string.format("%d yd to %s: %s", step.yards, step.ride, how)
    end
    return step.ride .. ": " .. how
end

function N.IsRide(name)
    if type(name) ~= "string" then return false end
    for _, r in ipairs(N.RIDES) do
        if r.name == name then return true end
    end
    return false
end

-- The "rides" module: IsRide for Flight paths, and B-26's learning of the
-- landing from the player's own rides: every N.RIDE_EVERY seconds it reads
-- where the player is and the taxi read; the place read last before a
-- flight began is where it was boarded; where it ended, if N.RideLanding
-- says it was a ride, is saved to account N.RIDE_LANDINGS[name] =
-- { map, x, y, seen }. Only this client's reads; nothing is authored.
-- Twin's CH1 (lead section 1108): the sampler asks where the player is only
-- for a class and faction that has a ride in N.RIDES, decided once a
-- session when both are read; out of combat only (no ride is boarded in
-- a fight). Twin's N3: a position the client does not give leaves the
-- boarding as it was.
function N.RidesDeclare(k)
    local ctx = nil
    local ground, boarded = nil, nil
    local hasRide = nil   -- nil: not decided yet; true or false for the session

    local function ask(name, ...)
        if not ctx then return nil end
        local c = ctx.client
        if type(c) ~= "table" or type(c[name]) ~= "function" then return nil end
        local ok, v = pcall(c[name], ...)
        if ok then return v end
        return nil
    end

    local function saved(path)
        local ok, v = pcall(ctx.store.get, ctx.store, "account", path)
        if ok and type(v) == "table" then return v end
        return nil
    end

    local function rideFor()
        if hasRide ~= nil then return hasRide end
        local class, faction = ask("class"), ask("faction")
        if class == nil or faction == nil then return false end
        hasRide = false
        for _, r in ipairs(N.RIDES) do
            if type(r) == "table" and fits(r, class, faction) then hasRide = true end
        end
        return hasRide
    end

    local function look()
        if not ctx or not rideFor() then return end
        local pos, taxi = ask("position"), ask("onTaxi")
        if type(pos) ~= "table" or type(pos.map) ~= "number" or not share(pos.x) or not share(pos.y) then return end
        if taxi == true then
            if boarded == nil then boarded = ground end
            return
        end
        if taxi ~= false then
            ground, boarded = nil, nil
            return
        end
        local from = boarded
        boarded = nil
        ground = { map = pos.map, x = pos.x, y = pos.y }
        if from == nil then return end
        local npcs = N.RideNpcs(saved("learned.places.npcs"), saved("learned.places.services"))
        local name = N.RideLanding(N.RIDES, from, ground, npcs, function(map) return ask("mapSize", map) end,
            ask("class"), ask("faction"))
        if name == nil then return end
        local all = saved(N.RIDE_LANDINGS) or {}
        local out = {}
        for key, v in pairs(all) do out[key] = v end
        out[name] = { map = ground.map, x = ground.x, y = ground.y, seen = ask("clock") }
        pcall(ctx.store.set, ctx.store, "account", N.RIDE_LANDINGS, out)
    end

    k:Module({
        name = "rides",
        needs = { "client", "store" },
        provides = { IsRide = N.IsRide },
        ticks = { { every = N.RIDE_EVERY, when = "outOfCombat", run = function() pcall(look) end } },
        start = function(c) ctx = c end,
        stop = function()
            ctx, ground, boarded, hasRide = nil, nil, nil, nil
        end,
    })
end

-- The addon's own: declared when this file loads.
N.RidesDeclare(ns)
