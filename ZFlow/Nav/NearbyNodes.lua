local _, ns = ...

-- Parity rows E-64 and E-63, the data halves (lead section 784): gathering
-- nodes near you, as Flow's Modules/Crafting/Nearby.lua:
--   NB.Count / NB.Line (:140-180)  a tracker line of the nodes within RADIUS
--                                  yards of you and of your next step
--   NB.MinimapGroups (:209)        clouds on the minimap where they are,
--                                  per profession
-- Spots come only from the player's own GatherMate2 read (Nav/AddonSources
-- Nodes(), client.gatherMateNodes: { kind, x, y, node } on your map); none
-- of Flow's node table is copied (owner section 611), so Flow's "+skill"
-- mark (it needs a skill per node) is not here. Only the professions you
-- have: GatherMate2's "Mining" is Mining, "Herb Gathering" Herbalism;
-- fishing and treasure are left out. Our own words (section 757).
--   NN.Count(nodes, centres, radius, size, profs) -> { { name, prof, count } }
--     centres: places { x, y } on the same map (you, your next step);
--     size: the map in yards { w, h } (nil: nothing, distances unknown);
--     profs: { Mining = true, Herbalism = true } as you have them
--   NN.Line(counts[, max]) -> "Gather near you: ..." | nil
--   NN.Groups(nodes, here, cloud, near, size, profs) -> { { prof, x, y, count } }
--     spots within `near` yards of you, grouped when within `cloud` yards
--   NN.Merge(gm, kept[, size]) -> GatherMate2's nodes, then the player's own
--     kept spots (Nav/Nodes.lua { x, y, name, prof }) as { kind = prof, x, y,
--     node = name }; a kept spot within NN.CLOUD yards of a GatherMate2 node
--     of the same kind is that node and is left out (E-63, lead section
--     1091; Flow Modules/Crafting/Nearby.lua b657e6e5:1-10 draws from the
--     spots it knows). Without size the share is taken as 1000 yards.
-- E-63 skill gate (option a, the lead's ruling): `gate` is optional, last on
-- Count and Groups: { ranks = client.skillRanks(), learned = Nav/Nodes.lua
-- NodeSkill() }. A node whose learned skill (NN.Skill) is above your rank
-- is left out; a node that still raised skill at its last gather is marked
-- (up = true on the count and the group; "+skill" on the line). A node with
-- nothing learned, or no ranks read, is as before: no gate, no mark.
--   NN.Skill(learned, prof, name) -> the rank it needs, or nil: only the
--     game's "requires" rank (need); the lowest rank gathered at does not gate
-- Pure: no client read, nothing drawn. The tracker line and the minimap
-- clouds are the drawing lane's (two MUSE NEEDs). Not tested in game.
ns.Nav = ns.Nav or {}
local NN = {}
ns.Nav.NearbyNodes = NN

NN.RADIUS = 120      -- yards, as Flow's NB.RADIUS
NN.CLOUD = 15        -- yards, as Flow's NB.MINIMAP_YARDS
NN.MAX = 3           -- nodes named in the line
-- GatherMate2's kinds, and the kept spots' professions (Nav/Nodes.lua X.CAST).
NN.PROF = { Mining = "Mining", ["Herb Gathering"] = "Herbalism", Herbalism = "Herbalism" }
NN.LINE = "Gather near you: %s"
NN.MORE = ", and %d more"
NN.UP = " +skill"

local function number(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end

local function sized(size)
    return type(size) == "table" and number(size.w) and number(size.h) and size.w > 0 and size.h > 0
end

local function yards(a, b, size)
    local dx, dy = (a.x - b.x) * size.w, (a.y - b.y) * size.h
    return math.sqrt(dx * dx + dy * dy)
end

local function record(learned, prof, name)
    if type(learned) ~= "table" or type(learned[prof]) ~= "table" then return nil end
    local rec = learned[prof][name]
    if type(rec) ~= "table" then return nil end
    return rec
end

function NN.Skill(learned, prof, name)
    local rec = record(learned, prof, name)
    if not rec then return nil end
    -- low is only an upper bound: it is kept but never gates.
    if number(rec.need) then return rec.need end
    return nil
end

local function rankOf(gate, prof)
    if type(gate) ~= "table" or type(gate.ranks) ~= "table" then return nil end
    local r = gate.ranks[prof]
    if type(r) ~= "table" or not number(r.rank) then return nil end
    return r.rank
end

-- The node's profession when you have it, the node is placed and your rank
-- is not below its learned skill; then whether it still raises skill.
local function usable(nd, profs, gate)
    if type(nd) ~= "table" or not number(nd.x) or not number(nd.y) then return nil end
    local prof = NN.PROF[nd.kind]
    if not prof or type(profs) ~= "table" or profs[prof] ~= true then return nil end
    if type(nd.node) ~= "string" or nd.node == "" then return nil end
    if type(gate) ~= "table" then return prof, false end
    local rank = rankOf(gate, prof)
    if rank == nil then return prof, false end
    local need = NN.Skill(gate.learned, prof, nd.node)
    if need ~= nil and rank < need then return nil end
    local rec = record(gate.learned, prof, nd.node)
    local up = rec ~= nil and rec.up == true
    return prof, up
end

function NN.Count(nodes, centres, radius, size, profs, gate)
    local out = {}
    if type(nodes) ~= "table" or type(centres) ~= "table" or not sized(size) then return out end
    radius = tonumber(radius) or NN.RADIUS
    local by = {}
    for _, nd in ipairs(nodes) do
        local prof, up = usable(nd, profs, gate)
        if prof then
            local near = false
            for _, c in ipairs(centres) do
                if type(c) == "table" and number(c.x) and number(c.y) and yards(nd, c, size) <= radius then
                    near = true
                    break
                end
            end
            if near then
                local e = by[nd.node]
                if not e then
                    e = { name = nd.node, prof = prof, count = 0 }
                    by[nd.node] = e
                    out[#out + 1] = e
                end
                e.count = e.count + 1
                if up then e.up = true end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    return out
end

function NN.Line(counts, max)
    if type(counts) ~= "table" or #counts == 0 then return nil end
    max = tonumber(max) or NN.MAX
    local parts = {}
    for i = 1, math.min(#counts, max) do
        local part = tostring(counts[i].name) .. " x" .. tostring(counts[i].count)
        if counts[i].up == true then part = part .. NN.UP end
        parts[i] = part
    end
    local text = table.concat(parts, ", ")
    if #counts > max then text = text .. NN.MORE:format(#counts - max) end
    return NN.LINE:format(text)
end

function NN.Groups(nodes, here, cloud, near, size, profs, gate)
    local out = {}
    if type(nodes) ~= "table" or type(here) ~= "table" or not number(here.x) or not number(here.y)
        or not sized(size) then
        return out
    end
    cloud = tonumber(cloud) or NN.CLOUD
    near = tonumber(near) or NN.RADIUS
    for _, nd in ipairs(nodes) do
        local prof, up = usable(nd, profs, gate)
        if prof and yards(nd, here, size) <= near then
            local into = nil
            for _, g in ipairs(out) do
                if g.prof == prof and yards(nd, g, size) <= cloud then
                    into = g
                    break
                end
            end
            if into then
                into.x = (into.x * into.count + nd.x) / (into.count + 1)
                into.y = (into.y * into.count + nd.y) / (into.count + 1)
                into.count = into.count + 1
                if up then into.up = true end
            else
                local g = { prof = prof, x = nd.x, y = nd.y, count = 1 }
                if up then g.up = true end
                out[#out + 1] = g
            end
        end
    end
    return out
end

function NN.Merge(gm, kept, size)
    local out = {}
    if type(gm) == "table" then
        for _, nd in ipairs(gm) do out[#out + 1] = nd end
    end
    if type(kept) ~= "table" then return out end
    if not sized(size) then size = { w = 1000, h = 1000 } end
    local first = #out
    for _, sp in ipairs(kept) do
        local prof = nil
        if type(sp) == "table" then prof = NN.PROF[sp.prof] end
        if prof and number(sp.x) and number(sp.y) and type(sp.name) == "string" and sp.name ~= "" then
            local same = false
            for i = 1, first do
                local nd = out[i]
                if type(nd) == "table" and NN.PROF[nd.kind] == prof and number(nd.x) and number(nd.y)
                    and yards(nd, sp, size) <= NN.CLOUD then
                    same = true
                    break
                end
            end
            if not same then out[#out + 1] = { kind = prof, x = sp.x, y = sp.y, node = sp.name } end
        end
    end
    return out
end
