local _, ns = ...

-- NearbyClouds (E-63): the recorded gather spots near you, as soft
-- clouds on the minimap — one per group from Nav/NearbyNodes.lua's
-- NN.Groups. A cloud is a soft filled circle with no edge, no ring
-- and no dots: a background wash (alpha 0.22), tan for Mining and
-- green for Herbalism, sized by how many spots are grouped. These
-- are area hints, not markers, so they never take the navigation
-- purple, and a group the minimap can only put at its rim gets no
-- cloud — a wash at the rim would point where nothing is. Spots
-- are places nodes grow (the player's own GatherMate2 records),
-- never a claim that a node is there now.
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
NC.EVERY = 1        -- seconds between looks, as the tracker's
NC.BASE = 14        -- a one-spot cloud's diameter, px
NC.STEP = 4         -- px per extra spot in the group
NC.CAP = 34         -- the widest a cloud gets, px
NC.ALPHA = 0.22     -- the wash's fill alpha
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
    return { size = size, r = colour[1], g = colour[2], b = colour[3], alpha = NC.ALPHA, soft = true }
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
-- size or profession is remade, so the wash always matches its group.
local function handle(client, state, i, spec)
    local h = state.handles[i]
    if h and state.specs[i] == spec.size and state.profs[i] == spec.r then return h end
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
    return h
end

function NC.Update(client, groups, state)
    if type(state) ~= "table" then state = {} end
    state.handles = state.handles or {}
    state.placed = state.placed or {}
    state.specs = state.specs or {}
    state.profs = state.profs or {}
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

function NC.Declare(k)
    local api = {}
    local state = {}
    k:Module({
        name = NC.NAME,
        needs = { "client", "sched" },
        start = function(ctx)
            local client = ctx.client
            if type(client.minimap) ~= "function" or type(client.minimapPin) ~= "function" then return end
            ctx.sched:every(NC.NAME, NC.EVERY, function()
                local NN = ns.Nav and ns.Nav.NearbyNodes
                local src = k.use and k.use("gatherMateSource")
                if not (NN and src and type(src.Nodes) == "function") then
                    NC.Update(nil, nil, state)
                    return
                end
                local ok, nodes = pcall(src.Nodes)
                local pos = ask(client, "position")
                if not ok or type(nodes) ~= "table" or type(pos) ~= "table" then
                    NC.Update(nil, nil, state)
                    return
                end
                local size = ask(client, "mapSize", pos.map)
                local profs = ask(client, "professions")
                local groups = NN.Groups(nodes, { x = pos.x, y = pos.y }, NN.CLOUD, NN.RADIUS, size, profs)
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
