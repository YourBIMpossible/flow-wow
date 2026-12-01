local _, ns = ...

-- NearbyClouds (E-63): the recorded gather spots near you, as soft
-- clouds on the minimap — one per group from Nav/NearbyNodes.lua's
-- NN.Groups. A cloud is a soft filled circle with no edge, no ring
-- and no dots: a background wash (alpha 0.22), tan for Mining and
-- green for Herbalism, sized by how many spots are grouped. These
-- are area hints, not markers, so they never take the navigation
-- purple, and a group the minimap can only put at its rim gets no
-- cloud — a wash at the rim would point where nothing is. Spots
-- are places nodes grow (the player's own GatherMate2 records, and
-- the spots the player gathered, Nav/Nodes.lua Kept, merged by
-- NN.Merge so one place is one spot), never a claim that a node is
-- there now. Without GatherMate2 the kept spots alone are drawn. A
-- spot resting after you looted it (Nav/NodeRest.lua Resting) is
-- left out until it grows back. The row NC.SETTING ("Gathering
-- spots on the minimap", Finding your way) turns them off; on by
-- default, as Flow's (Modules/Crafting/Nearby.lua b657e6e5:72).
--
-- E-63 skill gate: a group above your learned skill is not drawn; a
-- group that still raises skill gives its spec up = true. The mark's
-- look (agreed 2026-12-01): the same soft disc in the same kind
-- colour, drawn dimmer — alpha NC.DIM of the usable cloud's — so the
-- marked cloud reads as "not yet" beside a full-strength one, and it
-- stays on the map. The group's own mark is the fact: NN.Groups sets
-- a group's up only from its spots, and the slot remake below keys
-- on it, so a group that gains or loses the mark is redrawn at the
-- matching strength. No new colour, no glyph, no art.
--
-- LOOK ONLY: nothing is clicked, targeted, moved, saved or printed.
--
--   NC.Spec(group) -> the client spec for one group, or nil
--   NC.Update(client, groups, state) -> { shown = n }
--     one look; state is kept between looks (the clouds are made
--     once, as needed, as UI/RouteArea.lua's marks are)
--   NC.Declare(k) -> api
-- Not tested in game.

local NC = {}
ns.NearbyClouds = NC

NC.NAME = "nearbyClouds"
NC.SETTING = "nav.gatherClouds"
NC.EVERY = 1        -- seconds between looks, as the tracker's
NC.BASE = 14        -- a one-spot cloud's diameter, px
NC.STEP = 4         -- px per extra spot in the group
NC.CAP = 34         -- the widest a cloud gets, px
NC.ALPHA = 0.22     -- the wash's fill alpha
NC.DIM = 0.45       -- a marked ("+skill") cloud's share of NC.ALPHA
NC.TAN = { 0.76, 0.64, 0.45 }    -- Mining (a first guess, in Flow's tint family)
NC.GREEN = { 0.45, 0.72, 0.38 }  -- Herbalism (a first guess)

local COLOUR = { Mining = NC.TAN, Herbalism = NC.GREEN }

local function ask(client, read, ...)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    return client[read](...)
end

local function whole(v) return type(v) == "number" and v >= 0 and v == math.floor(v) and v < math.huge end

-- One group's drawing spec: its size from its count, its colour
-- from its profession, the wash's alpha, and soft (a filled circle
-- with no edge). Nil for a group the data leaves out.
function NC.Spec(group)
    if type(group) ~= "table" then return nil end
    local colour = COLOUR[group.prof]
    if not colour then return nil end
    if not whole(group.count) or group.count < 1 then return nil end
    local size = NC.BASE + NC.STEP * (group.count - 1)
    if size > NC.CAP then size = NC.CAP end
    local spec = { size = size, r = colour[1], g = colour[2], b = colour[3], alpha = NC.ALPHA, soft = true }
    if group.up == true then
        spec.up = true
        spec.alpha = NC.ALPHA * NC.DIM
    end
    return spec
end

local function hideFrom(state, n)
    for i = n + 1, #state.handles do
        if state.placed[i] then
            state.handles[i].hide()
            state.placed[i] = false
        end
    end
end

-- Cloud i's handle, made with its spec; a slot whose group changed
-- size, profession or "+skill" mark (E-63) is remade, so the wash always matches its group.
local function handle(client, state, i, spec)
    local h = state.handles[i]
    if h and state.specs[i] == spec.size and state.profs[i] == spec.r
        and state.ups[i] == (spec.up == true) then return h end
    if h and state.placed[i] then h.hide(); state.placed[i] = false end
    state.handles[i] = nil
    if state.noFrame then return nil end
    h = ask(client, "minimapPin", spec)
    if type(h) ~= "table" or type(h.place) ~= "function" or type(h.hide) ~= "function" then
        state.noFrame = true
        return nil
    end
    state.handles[i] = h
    state.specs[i] = spec.size
    state.profs[i] = spec.r
    state.ups[i] = spec.up == true
    return h
end

function NC.Update(client, groups, state)
    if type(state) ~= "table" then state = {} end
    state.handles = state.handles or {}
    state.placed = state.placed or {}
    state.specs = state.specs or {}
    state.profs = state.profs or {}
    state.ups = state.ups or {}
    local N = ns.Nav
    local seen = ask(client, "minimap")
    if type(seen) ~= "table" or type(groups) ~= "table" or not (N and type(N.MinimapPin) == "function") then
        hideFrom(state, 0)
        return { shown = 0 }
    end
    local pos = ask(client, "position")
    if type(pos) ~= "table" or pos.map == nil then
        hideFrom(state, 0)
        return { shown = 0 }
    end
    local here = { position = pos, size = ask(client, "mapSize", pos.map), facing = ask(client, "facing") }
    local shown = 0
    for _, g in ipairs(groups) do
        local spec = NC.Spec(g)
        if spec then
            local mini = { size = seen.size, radius = seen.radius, rotates = seen.rotates,
                           square = seen.square, inset = spec.size / 2 }
            local pin = N.MinimapPin({ map = pos.map, x = g.x, y = g.y }, here, mini)
            if pin and not pin.edge then
                shown = shown + 1
                local h = handle(client, state, shown, spec)
                if h then
                    h.place(pin.x, pin.y, pin.edge)
                    state.placed[shown] = true
                end
            end
        end
    end
    hideFrom(state, shown)
    return { shown = shown }
end

-- A module the kernel may or may not have; nil when it has none or the
-- look-up raises.
local function used(k, name)
    if type(k.use) ~= "function" then return nil end
    local ok, mod = pcall(k.use, name)
    if ok and type(mod) == "table" then return mod end
    return nil
end

-- GatherMate2's nodes on your map, or nil without the add-on.
local function gatherMate(k)
    local src = used(k, "gatherMateSource")
    if not src or type(src.Nodes) ~= "function" then return nil end
    local ok, nodes = pcall(src.Nodes)
    if ok and type(nodes) == "table" then return nodes end
    return nil
end

-- The spots you gathered on `map`, or nil.
local function kept(k, map)
    local nodes = used(k, "nodes")
    if not nodes or type(nodes.Kept) ~= "function" then return nil end
    local ok, list = pcall(nodes.Kept, map)
    if ok and type(list) == "table" then return list end
    return nil
end

-- E-63 skill gate: your ranks and what is learned of each node's skill
-- (Nav/Nodes.lua NodeSkill), for NN.Groups; nil when nodes is not there.
local function gate(k, client)
    local nodes = used(k, "nodes")
    if not nodes or type(nodes.NodeSkill) ~= "function" then return nil end
    local ok, learned = pcall(nodes.NodeSkill)
    if not ok or type(learned) ~= "table" then return nil end
    return { ranks = ask(client, "skillRanks"), learned = learned }
end

-- The spots that are not resting; a rest read that raises keeps the spot.
local function awake(k, map, spots)
    local rest = used(k, "nodeRest")
    if not rest or type(rest.Resting) ~= "function" then return spots end
    local out = {}
    for _, nd in ipairs(spots) do
        local ok, resting = pcall(rest.Resting, { map = map, x = nd.x, y = nd.y })
        if not (ok and resting == true) then out[#out + 1] = nd end
    end
    return out
end

function NC.Declare(k)
    local api = {}
    local state = {}
    k:Setting({ key = NC.SETTING, scope = "account", type = "bool", default = true,
        label = "Gathering spots on the minimap", group = "travel.route",
        help = "Shows a soft patch on the minimap where herbs or ore grow near you, from the spots you gathered and GatherMate2 when you have it.",
        synonyms = { "gather", "herbs", "ore", "minimap", "clouds", "nodes" } })
    k:Module({
        name = NC.NAME,
        needs = { "client", "sched", "settings" },
        start = function(ctx)
            local client = ctx.client
            if type(client.minimap) ~= "function" or type(client.minimapPin) ~= "function" then return end
            ctx.sched:every(NC.NAME, NC.EVERY, function()
                local NN = ns.Nav and ns.Nav.NearbyNodes
                local okOn, on = pcall(ctx.settings.get, ctx.settings, NC.SETTING)
                local pos = ask(client, "position")
                if not NN or not okOn or on == false or type(pos) ~= "table" then
                    NC.Update(nil, nil, state)
                    return
                end
                local size = ask(client, "mapSize", pos.map)
                local spots = awake(k, pos.map, NN.Merge(gatherMate(k), kept(k, pos.map), size))
                local profs = ask(client, "professions")
                local groups = NN.Groups(spots, { x = pos.x, y = pos.y }, NN.CLOUD, NN.RADIUS, size, profs,
                    gate(k, client))
                NC.Update(client, groups, state)
            end)
        end,
        stop = function()
            NC.Update(nil, nil, state)
        end,
    })
    return api
end

ns.nearbyClouds = NC.Declare(ns)
