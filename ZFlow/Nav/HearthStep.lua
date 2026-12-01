local _, ns = ...
-- Z-Flow hearthstone step (G46): "hearth to <place>", said when using the
-- hearthstone saves travel to the step the guide is on. Made only from the
-- bind name the client gives and the bind place this player saved
-- (Nav/HearthSeen.lua). Nothing is authored here and nothing is printed.
-- It only says so: nothing uses the stone for the player. Pure but for
-- N.HearthStepFrom, which reads the client and the store it is handed.
-- Not tested in game.
--
-- N.HEARTH_BIND   the saved bind place, char scope: "learned.places.bind"
--                 = { name, map, x, y, seen }
-- B-35 (lead sections 1018, 1022): whether the stone saves the walk is
-- N.HearthAdvice.Saving's rule, in seconds on foot (at least 120 s and a
-- quarter of the walk, as Flow's H.Compare), on one map or across maps of
-- one continent through client.mapCorners; on cooldown is still no step.
-- N.HEARTH_PLAIN  the text when the name is not known or does not fit
--
-- N.HearthStep(bind, target, here, cooldown) -> step, reason
--   bind      { name, map, x, y }: the name of the bind place and where it
--             is (x, y shares 0..1 of map). Any may be absent.
--   target    { map, x, y }: the place of the step the guide is on
--   here      { position = { map, x, y },
--               mapSize = function(map) -> { w, h } in yards, or nil,
--               corners = function(map) -> the map's corners, or nil,
--               legs = the trip-time read, or nil }
--   cooldown  seconds until the stone is ready: 0 ready, nil not known
--
--   step = { label, text = true, lands = { map, x, y }, saves, cue }
--   A text step: it has no place, so no arrow points anywhere for it.
--   label is "Hearth to <name>"; N.HEARTH_PLAIN when the name is not known
--   or the label would be over N.Waypoint.LABEL_MAX bytes (never cut).
--   lands is where the stone takes the player, when known. saves is the
--   seconds on foot saved; cue the arrow's line saying about how long
--   (N.HearthAdvice.CUE).
--
--   No step, and the reason, for the first of these that holds:
--     "no target"         target has no map or no x, y in 0..1
--     "cooldown unknown"  cooldown is not a number: never taken as ready
--     "on cooldown"       cooldown is above 0
--   Then, where the bind place is not known (no map, or no x, y in 0..1):
--   the step is text only, { label, text = true }, and the reason
--   "bind place unknown" comes with it: whether it saves travel is not
--   known and is not claimed. The caller decides whether to show it.
--   Then no step for:
--     "position unknown"  the map or the x, y of the player is not known
--     "size unknown"      the player on the map of the target, and its size
--                         in yards is not known
--     "other map"         how far is not known across maps: another
--                         continent, or no corners read
--     "no saving"         it saves too little (N.HearthAdvice.Saving)
--
-- N.HearthStepFrom(target, client, store) -> the same, read from
--   client.bindLocation(), client.hearthCooldown() (CLIENT NEED, both),
--   client.position(), client.mapSize(map) and the saved bind place. The
--   saved place is used only when its name is the name the client gives
--   now: a home made while the addon was not there is not known. client
--   and store default to the ones of the addon. It writes nothing; a read
--   that fails is "not known".
ns.Nav = ns.Nav or {}
local N = ns.Nav

N.HEARTH_BIND = "learned.places.bind"
N.HEARTH_PLAIN = "Use your hearthstone"

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function share(v)
    return finite(v) and v >= 0 and v <= 1
end

local function text(v)
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

local function placed(p)
    return type(p) == "table" and p.map ~= nil and share(p.x) and share(p.y)
end

local function labelOf(name)
    if name then
        local label = "Hearth to " .. name
        if #label <= (N.Waypoint and N.Waypoint.LABEL_MAX or 40) then return label end
    end
    return N.HEARTH_PLAIN
end

-- The size of a map in yards, or nil when it is not known.
local function sizeOf(here, map)
    if type(here.mapSize) ~= "function" then return nil end
    local ok, size = pcall(here.mapSize, map)
    if not ok or type(size) ~= "table" then return nil end
    if not (finite(size.w) and finite(size.h) and size.w > 0 and size.h > 0) then return nil end
    return size
end

function N.HearthStep(bind, target, here, cooldown)
    if type(bind) ~= "table" then bind = {} end
    if type(here) ~= "table" then here = {} end
    if not placed(target) then return nil, "no target" end
    if not finite(cooldown) then return nil, "cooldown unknown" end
    if cooldown > 0 then return nil, "on cooldown" end

    local step = { label = labelOf(text(bind.name)), text = true }
    if not placed(bind) then return step, "bind place unknown" end

    local at = nil
    if type(here.position) == "table" then at = here.position end
    if not at or at.map == nil or not (finite(at.x) and finite(at.y)) then return nil, "position unknown" end
    local size = sizeOf(here, target.map)
    if at.map == target.map and not size then return nil, "size unknown" end
    local H = N.HearthAdvice
    if type(H) ~= "table" or type(H.Saving) ~= "function" then return nil, "no saving" end
    local saves, why = H.Saving({ target = target, here = at, bind = bind, size = size,
                                  legs = here.legs, corners = here.corners })
    if not saves then
        if why == "far unknown" or why == "other map" then return nil, "other map" end
        return nil, "no saving"
    end
    step.saves = saves
    step.cue = H.CUE:format(math.floor(saves / 60 + 0.5))
    step.lands = { map = bind.map, x = bind.x, y = bind.y }
    return step
end

-- One read of the client, or nil when it has no such read or the read fails.
local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

-- One saved table, read without making it; nil when it is not there.
local function saved(store, scope, path)
    if type(store) ~= "table" or type(store.get) ~= "function" then return nil end
    local ok, v = pcall(store.get, store, scope, path)
    if not ok then return nil end
    return v
end

function N.HearthStepFrom(target, client, store)
    if client == nil then client = ns.client end
    if store == nil then store = ns.store end
    local name = text(ask(client, "bindLocation"))
    local bind = { name = name }
    local place = saved(store, "char", N.HEARTH_BIND)
    if name and type(place) == "table" and place.name == name then
        bind.map, bind.x, bind.y = place.map, place.x, place.y
    end
    return N.HearthStep(bind, target, {
        position = ask(client, "position"),
        mapSize = function(map) return ask(client, "mapSize", map) end,
        corners = function(map) return ask(client, "mapCorners", map) end,
    }, ask(client, "hearthCooldown"))
end
