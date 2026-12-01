local _, ns = ...
-- Z-Flow trail graph (A1-20): the paths the player walked outdoors, kept
-- as points joined by the stretches walked between them, and the search
-- for the quickest walked way between two points. Pure: yards only, no
-- client, no frames, nothing saved here (Nav/TrailFollow.lua learns, saves
-- and asks). Behaviour from Flow Modules/Nav/Nav.lua: the graph and its
-- grid (:165-223), edge timing (:243-276), thinning (:281-347), the A*
-- search (:382-449) and the rules for using a trail (:3600-3725).
--
-- A graph: { x = {}, y = {}, adj = { [i] = { j, ... } }, indoor = { [i] = true },
--            t = { ["a:b"] = seconds, a < b } }
-- A grid (not saved): { ["cx:cy"] = { i, ... } }, cells of G.CELL yards.
--
--   G.New() -> graph                      G.Index(g) -> grid
--   G.Nearest(g, grid, x, y, r) -> i, yards | nil
--   G.Add(g, grid, x, y, indoor) -> i | nil (full)
--   G.Link(g, a, b) -> true when a new link was made
--   G.EdgeSeconds(yards, seconds) -> seconds | nil (not a 2..40 yd/s stretch)
--   G.EdgeCost(yards, seconds) -> cost
--   G.SetTime(g, a, b, seconds); G.Time(g, a, b) -> seconds | nil
--   G.Thin(g, gap, off) -> new graph, how many points went, map (old index -> new index; dropped points absent)
--   G.Search(g, s, e, cap) -> nodes, yards walked | nil
--   G.WorthIt(trail, direct, inside) -> bool
--   G.HeadingOk(hx, hy, lx, ly, gx, gy) -> bool
--   G.Advance(g, route, at, x, y) -> index; G.Carrot(g, route, at, x, y) -> index
ns.Nav = ns.Nav or {}
local N = ns.Nav

local G = {}
N.TrailGraph = G

G.SPACING = 15       -- yards between two learned points
G.SNAP = 8           -- yards: a point this close is the same point
G.MAX_EDGE = 45      -- yards: a longer move between two looks breaks the stretch
G.MAX_NODES = 6000   -- points one map holds
G.CELL = 50          -- grid cell, yards
G.MIN_SPEED = 2      -- yd/s: a slower stretch is not timed
G.MAX_SPEED = 40     -- yd/s: a faster stretch is not timed
G.COST_PER_SEC = 7
G.THIN_OFF = 2.5     -- yards off the line a dropped point may be
G.POP_CAP = 20000
G.WORTH_OUT = 1.5    -- a trail up to this many times the straight line, outdoors
G.WORTH_IN = 20      -- and inside
G.STRAIGHT = 80      -- yards: a closer target is pointed at straight
G.START_R = 40       -- yards: the player this close to the trail may take it
G.END_R = 80         -- yards: the target this close to the trail is on it
G.OFF_PATH = 60      -- yards off the route before it is planned again
G.REPLAN = 3         -- seconds between two plans
G.WINDOW = 6         -- route points looked ahead for the player's place
G.ARRIVED = 12       -- yards from the route's end: straight to the target
G.AHEAD = 35         -- yards: the lead is the furthest route point this close
G.HEADING = 60       -- degrees the lead may be off the target
G.HEADING_NEAR = 8   -- yards: a lead this close passes anyway
G.HEADING_OFF = 15   -- seconds a refused target is not tried again

local sqrt, floor, abs = math.sqrt, math.floor, math.abs

local function pairKey(a, b)
    if a > b then a, b = b, a end
    return a .. ":" .. b
end

local function cellKey(x, y)
    return floor(x / G.CELL) .. ":" .. floor(y / G.CELL)
end

local function round1(v) return floor(v * 10 + 0.5) / 10 end

function G.New()
    return { x = {}, y = {}, adj = {}, indoor = {}, t = {} }
end

function G.Index(g)
    local grid = {}
    for i = 1, #g.x do
        local key = cellKey(g.x[i], g.y[i])
        local cell = grid[key]
        if not cell then
            cell = {}
            grid[key] = cell
        end
        cell[#cell + 1] = i
    end
    return grid
end

function G.Nearest(g, grid, x, y, r)
    local best, bestD
    local cx0, cx1 = floor((x - r) / G.CELL), floor((x + r) / G.CELL)
    local cy0, cy1 = floor((y - r) / G.CELL), floor((y + r) / G.CELL)
    for cx = cx0, cx1 do
        for cy = cy0, cy1 do
            local cell = grid[cx .. ":" .. cy]
            if cell then
                for _, i in ipairs(cell) do
                    local dx, dy = g.x[i] - x, g.y[i] - y
                    local d = sqrt(dx * dx + dy * dy)
                    if d <= r and (bestD == nil or d < bestD) then best, bestD = i, d end
                end
            end
        end
    end
    return best, bestD
end

function G.Add(g, grid, x, y, indoor)
    if #g.x >= G.MAX_NODES then return nil end
    local i = #g.x + 1
    g.x[i], g.y[i], g.adj[i] = round1(x), round1(y), {}
    if indoor then g.indoor[i] = true end
    if grid then
        local key = cellKey(g.x[i], g.y[i])
        local cell = grid[key]
        if not cell then
            cell = {}
            grid[key] = cell
        end
        cell[#cell + 1] = i
    end
    return i
end

function G.Link(g, a, b)
    if a == b or not g.adj[a] or not g.adj[b] then return false end
    for _, j in ipairs(g.adj[a]) do
        if j == b then return false end
    end
    g.adj[a][#g.adj[a] + 1] = b
    g.adj[b][#g.adj[b] + 1] = a
    return true
end

function G.Dist(g, a, b)
    local dx, dy = g.x[a] - g.x[b], g.y[a] - g.y[b]
    return sqrt(dx * dx + dy * dy)
end

function G.EdgeSeconds(yards, seconds)
    if type(yards) ~= "number" or type(seconds) ~= "number" or seconds <= 0 then return nil end
    local speed = yards / seconds
    if speed < G.MIN_SPEED or speed > G.MAX_SPEED then return nil end
    return seconds
end

function G.EdgeCost(yards, seconds)
    if seconds == nil then return yards end
    local cost = seconds * G.COST_PER_SEC
    if cost < yards * 0.5 then cost = yards * 0.5 end
    if cost > yards * 4 then cost = yards * 4 end
    return cost
end

function G.SetTime(g, a, b, seconds)
    local key = pairKey(a, b)
    local had = g.t[key]
    if had == nil or seconds < had then g.t[key] = seconds end
end

function G.Time(g, a, b)
    return g.t[pairKey(a, b)]
end

-- Distance of point p from the line a-b.
local function offLine(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local len = sqrt(dx * dx + dy * dy)
    if len == 0 then return sqrt((px - ax) ^ 2 + (py - ay) ^ 2) end
    return abs(dx * (ay - py) - dy * (ax - px)) / len
end

local function linked(adj, a, b)
    for _, j in ipairs(adj[a]) do
        if j == b then return true end
    end
    return false
end

local function unlink(adj, a, b)
    local list = adj[a]
    for k = #list, 1, -1 do
        if list[k] == b then table.remove(list, k) end
    end
end

-- A new graph without the straight mid points: a point with exactly two
-- neighbours not joined to each other, within `off` yards of the line
-- between them, whose join would be `gap` yards or less, not indoors.
-- The join's time is the two times added (untimed when either is).
function G.Thin(g, gap, off)
    gap = gap or G.MAX_EDGE
    off = off or G.THIN_OFF
    local n = #g.x
    local adj, t, gone = {}, {}, {}
    for i = 1, n do
        adj[i] = {}
        for k, j in ipairs(g.adj[i] or {}) do adj[i][k] = j end
    end
    for key, v in pairs(g.t) do t[key] = v end
    local dropped = 0
    for i = 1, n do
        local a, b = adj[i][1], adj[i][2]
        if #adj[i] == 2 and not g.indoor[i] and not linked(adj, a, b)
            and G.Dist(g, a, b) <= gap
            and offLine(g.x[i], g.y[i], g.x[a], g.y[a], g.x[b], g.y[b]) <= off then
            local ta, tb = t[pairKey(a, i)], t[pairKey(i, b)]
            unlink(adj, a, i)
            unlink(adj, b, i)
            adj[a][#adj[a] + 1] = b
            adj[b][#adj[b] + 1] = a
            if ta ~= nil and tb ~= nil then t[pairKey(a, b)] = ta + tb end
            adj[i] = {}
            gone[i] = true
            dropped = dropped + 1
        end
    end
    local out, map = G.New(), {}
    for i = 1, n do
        if not gone[i] then
            local m = #out.x + 1
            map[i] = m
            out.x[m], out.y[m], out.adj[m] = g.x[i], g.y[i], {}
            if g.indoor[i] then out.indoor[m] = true end
        end
    end
    for i = 1, n do
        local m = map[i]
        if m then
            for _, j in ipairs(adj[i]) do
                local mj = map[j]
                if mj then
                    out.adj[m][#out.adj[m] + 1] = mj
                    local seconds = t[pairKey(i, j)]
                    if seconds ~= nil then out.t[pairKey(m, mj)] = seconds end
                end
            end
        end
    end
    return out, dropped, map
end

-- Binary heap of { cost, node } by cost.
local function push(heap, cost, node)
    local i = #heap + 1
    heap[i] = { cost, node }
    while i > 1 do
        local p = floor(i / 2)
        if heap[p][1] <= heap[i][1] then break end
        heap[p], heap[i] = heap[i], heap[p]
        i = p
    end
end

local function pop(heap)
    local top = heap[1]
    local last = heap[#heap]
    heap[#heap] = nil
    local n = #heap
    if n > 0 then
        heap[1] = last
        local i = 1
        while true do
            local l, r, small = i * 2, i * 2 + 1, i
            if l <= n and heap[l][1] < heap[small][1] then small = l end
            if r <= n and heap[r][1] < heap[small][1] then small = r end
            if small == i then break end
            heap[small], heap[i] = heap[i], heap[small]
            i = small
        end
    end
    return top
end

-- A* on EdgeCost; the heuristic is half the straight line (the cheapest an
-- edge can be), so the way found is the cheapest. nil when there is none
-- or `cap` pops (G.POP_CAP) are used up.
function G.Search(g, s, e, cap)
    if not g.adj[s] or not g.adj[e] then return nil end
    cap = cap or G.POP_CAP
    local function h(i) return G.Dist(g, i, e) * 0.5 end
    local cost, from, done = { [s] = 0 }, {}, {}
    local heap = {}
    push(heap, h(s), s)
    local pops = 0
    while #heap > 0 do
        if pops >= cap then return nil end
        pops = pops + 1
        local item = pop(heap)
        local i = item[2]
        if not done[i] then
            done[i] = true
            if i == e then
                local nodes = { e }
                while from[nodes[1]] do table.insert(nodes, 1, from[nodes[1]]) end
                local yards = 0
                for k = 2, #nodes do yards = yards + G.Dist(g, nodes[k - 1], nodes[k]) end
                return nodes, yards
            end
            for _, j in ipairs(g.adj[i]) do
                if not done[j] then
                    local c = cost[i] + G.EdgeCost(G.Dist(g, i, j), G.Time(g, i, j))
                    if cost[j] == nil or c < cost[j] then
                        cost[j] = c
                        from[j] = i
                        push(heap, c + h(j), j)
                    end
                end
            end
        end
    end
    return nil
end

function G.WorthIt(trail, direct, inside)
    if type(trail) ~= "number" or type(direct) ~= "number" then return false end
    local most = G.WORTH_OUT
    if inside then most = G.WORTH_IN end
    return trail < direct * most
end

-- The lead (lx, ly) is within G.HEADING degrees of the target (gx, gy) as
-- seen from the player (hx, hy), or within G.HEADING_NEAR yards.
function G.HeadingOk(hx, hy, lx, ly, gx, gy)
    local ax, ay = lx - hx, ly - hy
    local lead = sqrt(ax * ax + ay * ay)
    if lead <= G.HEADING_NEAR then return true end
    local bx, by = gx - hx, gy - hy
    local goal = sqrt(bx * bx + by * by)
    if goal == 0 then return true end
    local cos = (ax * bx + ay * by) / (lead * goal)
    if cos > 1 then cos = 1 elseif cos < -1 then cos = -1 end
    return math.deg(math.acos(cos)) <= G.HEADING
end

local function to(g, i, x, y)
    local dx, dy = g.x[i] - x, g.y[i] - y
    return sqrt(dx * dx + dy * dy)
end

-- The route point nearest the player among the next G.WINDOW from `at`.
function G.Advance(g, route, at, x, y)
    local best, bestD = at, nil
    local last = at + G.WINDOW
    if last > #route then last = #route end
    for k = at, last do
        local d = to(g, route[k], x, y)
        if bestD == nil or d < bestD then best, bestD = k, d end
    end
    return best
end

-- The furthest route point from `at` on that is within G.AHEAD yards.
function G.Carrot(g, route, at, x, y)
    local best = at
    if best < #route then best = at + 1 end
    for k = best + 1, #route do
        if to(g, route[k], x, y) > G.AHEAD then break end
        best = k
    end
    return best
end
