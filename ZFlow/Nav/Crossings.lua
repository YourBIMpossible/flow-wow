local _, ns = ...
-- Crossing to another continent: boats, zeppelins and whatever else carries
-- the player over the sea (S32). Ported in behaviour from legacy
-- Modules/Nav/Crossings.lua (0.35.369 to 0.35.377); the code is new.
--
-- RoutePlan orders places on ONE map. Steps on another continent cannot be
-- walked to, so they are left out and nothing says so. This module turns
-- "some of your steps are over the sea" into one step a continent, of a new
-- kind: go to the boarding place of the crossing that makes the whole trip
-- shortest. It is advice only. Nothing here boards, clicks or casts.
--
-- Pure: no client read, no saved data, no clock. The caller hands in the
-- crossings, the places and a way to measure. Nothing is authored here: the
-- legacy file carried five crossings with typed-in map spots, and they are
-- NOT ported, because where those numbers came from cannot be shown. A
-- crossing is either handed in by the caller or learned from the player's own
-- trips (N.CrossingSeen).
--
-- Shapes
--   place     { cont, map, x, y, name?, wx?, wy? }   x, y are shares 0..1 of
--             the map; wx, wy are world yards when a read gives them.
--   crossing  { key, a = place, b = place, how?, faction?, seen?, corrected? }
--             how is "zeppelin" or "boat" or not known; faction nil means
--             anyone; seen is set only on a crossing learned from trips.
--
-- API
--   N.CrossingApart(mapSize) -> apart(a, b) -> whole yards or nil
--   N.CrossingUsable(crossing, faction) -> boolean
--   N.CrossingBest(list, me, targets, apart, faction) -> best or nil, reason
--        best = { key, crossing, how, from, to, toBoard, toStep, yards, toCont }
--        reasons: "position unknown", "no crossings", "no place to aim for",
--        "no crossing joins"
--   N.CrossingWeight(yardsToBoard, hearthReady) -> number
--   N.CrossingWhen(weight) -> one line
--   N.CrossingText(how, toName, n, contName) -> the words of the step
--   N.CrossingLabel(how, toName) -> short label, never cut
--   N.CrossingSteps(input) -> steps, unjoined, reason
--        input = { list, me, faction, apart, hearthReady, contNames, on,
--                  waiting = { [cont] = { steps = {...}, targets = {...} } } }
--        reasons: "off", "position unknown"
--   N.CrossingStepFor(cont, steps) -> step or nil
--   N.CrossingSeen(list, before, after, opts) -> list, key or nil, what
--        opts = { apart, bind, learnNew }
--        what: "corrected", "new", "no change", "hearthstone",
--        "not near a known crossing", "full"
--   N.CrossingLines(list, steps, unjoined, on, faction) -> lines
--
-- A distance that is not known stays not known: it is never taken as short,
-- and the whole of a trip is not claimed when a part of it is missing.
--
-- The module (lead sections 182 and 184), at the end of this file, is the
-- one part that reads: the client (where the player is, the faction, map
-- sizes, the taxi read) and the crossings saved in N.CROSSING_PLACES. Its
-- one write is the player's own trips: every N.Crossings.EVERY seconds
-- api.sample() reads where the player is, and when the continent changes
-- between two places read off a flight it saves what N.CrossingSeen gives
-- (the hearthstone home, char N.Crossings.BIND, is not a crossing).
-- The setting N.CROSSING_SETTING (lead section 187): a plain false and
-- api.way gives nil, so a place over the sea is told as far; trips are
-- still sampled and saved, and used once it is on again.
--   N.Crossings.Declare(k[, diag]) -> api
--   ns.use("crossings") -> { Way = api.way, Waiting = api.Waiting }
--   api.Waiting() -> steps, unjoined (B-03 (a)): the crossing steps and
--        the cannot-be-routed lines of the ways given in the last
--        N.Crossings.WAIT_FRESH seconds from the player's continent
--   the word N.Crossings.WORD (B-03 (a), lead section 1094): N.CrossingLines
--        of the saved crossings (each with the wait kept on a dock) and
--        Waiting(); `crossings forget` sets N.CROSSING_PLACES to nothing and
--        says how many there were (N.Crossings.FORGOT)
--   api.sample() -> key, what or nil: one trip sample (the tick)
--   api.way(place) -> step or nil: the step Nav/Travel.lua expects for a
--        place on another continent, at the boarding place of the best
--        crossing on the player's own continent (N.CrossingSteps and
--        N.CrossingStepFor), with radius = N.Crossings.NEAR. nil for a place
--        on the player's continent, a place with no continent or no map
--        spot, the player's place or continent not known, or no crossing
--        known that joins the two. The place handed in is not changed.
--
-- Not tested in game. Needs game test: that the continent number changes when
-- a boat or zeppelin lands, and that the place read just before and just
-- after is good enough to tell a boarding place from a landing; that a
-- step's place carries the same continent number the zone read gives.

ns.Nav = ns.Nav or {}
local N = ns.Nav

-- The numbers are the ones legacy used.
N.CROSSING_WEIGHT = 2.5   -- far from it: after what is left to do here
N.CROSSING_W_NEAR = 1.1   -- close to it: by its distance, like any step
N.CROSSING_W_NOW = 0.5    -- close to it and the hearthstone ready: first
N.CROSSING_NEAR = 250     -- yards: a trip this near a known end is that crossing
N.CROSSING_CLOSE = 800    -- yards: this near the boarding place counts as close
N.CROSSING_SURE = 2       -- trips before a learned crossing is offered
N.CROSSING_MAX = 40       -- learned crossings kept
N.CROSSING_PLACES = "learned.places.crossings"
N.CROSSING_SETTING = "nav.crossings"
N.CROSSING_PLAIN = "Crossing to another continent"

local HOW = { zeppelin = "Zeppelin", boat = "Boat" }
local LISTED = 5

local function num(v) return type(v) == "number" and v == v end
local function share(v) return num(v) and v >= 0 and v <= 1 end
local function placed(p) return type(p) == "table" and num(p.map) and share(p.x) and share(p.y) end
local function whole(p) return placed(p) and num(p.cont) end

local function copyPlace(p, name)
    return { cont = p.cont, map = p.map, x = p.x, y = p.y, name = name or p.name, wx = p.wx, wy = p.wy }
end

local function yards(dx, dy)
    return math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
end

-- A way to measure, built on a map size read. Two places on one map are
-- measured by the size of that map. Two maps of one continent are measured
-- only when both places carry world yards. Anything else is not known.
function N.CrossingApart(mapSize)
    return function(a, b)
        if not placed(a) or not placed(b) then return nil end
        if a.map == b.map then
            if type(mapSize) ~= "function" then return nil end
            local ok, size = pcall(mapSize, a.map)
            if not ok or type(size) ~= "table" then return nil end
            if not num(size.w) or not num(size.h) or size.w <= 0 or size.h <= 0 then return nil end
            return yards((a.x - b.x) * size.w, (a.y - b.y) * size.h)
        end
        if num(a.cont) and a.cont == b.cont and num(a.wx) and num(a.wy) and num(b.wx) and num(b.wy) then
            return yards(a.wx - b.wx, a.wy - b.wy)
        end
        return nil
    end
end

local function joins(cr)
    return type(cr) == "table" and whole(cr.a) and whole(cr.b) and cr.a.cont ~= cr.b.cont
end

function N.CrossingUsable(cr, faction)
    if not joins(cr) then return false end
    if cr.faction ~= nil and cr.faction ~= faction then return false end
    if cr.seen ~= nil and not (num(cr.seen) and cr.seen >= N.CROSSING_SURE) then return false end
    return true
end

-- Known and smaller first; known before not known; nil when it does not decide.
local function first(x, y)
    if x ~= nil and y ~= nil then
        if x ~= y then return x < y end
        return nil
    end
    if x ~= nil then return true end
    if y ~= nil then return false end
    return nil
end

local function better(p, q)
    local r = first(p.yards, q.yards)
    if r ~= nil then return r end
    r = first(p.toStep, q.toStep)
    if r ~= nil then return r end
    r = first(p.toBoard, q.toBoard)
    if r ~= nil then return r end
    return tostring(p.key) < tostring(q.key)
end

local function measure(apart, a, b)
    if type(apart) ~= "function" then return nil end
    local ok, d = pcall(apart, a, b)
    if ok and num(d) and d >= 0 then return d end
    return nil
end

function N.CrossingBest(list, me, targets, apart, faction)
    if not whole(me) then return nil, "position unknown" end
    local usable = {}
    if type(list) == "table" then
        for _, cr in ipairs(list) do
            if N.CrossingUsable(cr, faction) then usable[#usable + 1] = cr end
        end
    end
    if #usable == 0 then return nil, "no crossings" end
    local aims = {}
    if type(targets) == "table" then
        for _, p in ipairs(targets) do
            if whole(p) and p.cont ~= me.cont then aims[#aims + 1] = p end
        end
    end
    if #aims == 0 then return nil, "no place to aim for" end

    local best
    for _, cr in ipairs(usable) do
        for turn = 1, 2 do
            local from, to = cr.a, cr.b
            if turn == 2 then from, to = cr.b, cr.a end
            if from.cont == me.cont then
                local toStep, reaches
                for _, p in ipairs(aims) do
                    if p.cont == to.cont then
                        reaches = true
                        local d = measure(apart, to, p)
                        if d ~= nil and (toStep == nil or d < toStep) then toStep = d end
                    end
                end
                if reaches then
                    local toBoard = measure(apart, me, from)
                    local yards = nil
                    if toBoard ~= nil and toStep ~= nil then yards = toBoard + toStep end
                    local found = {
                        key = cr.key, crossing = cr, how = cr.how, from = from, to = to,
                        toBoard = toBoard, toStep = toStep, toCont = to.cont, yards = yards,
                    }
                    if best == nil or better(found, best) then best = found end
                end
            end
        end
    end
    if best == nil then return nil, "no crossing joins" end
    return best
end

-- Where the step sits among the others. Not known is never taken as close,
-- and a hearthstone not known to be ready is not taken as ready.
function N.CrossingWeight(yardsToBoard, hearthReady)
    if not num(yardsToBoard) or yardsToBoard > N.CROSSING_CLOSE then return N.CROSSING_WEIGHT end
    if hearthReady == true then return N.CROSSING_W_NOW end
    return N.CROSSING_W_NEAR
end

function N.CrossingWhen(weight)
    if weight == N.CROSSING_W_NOW then
        return "You are close to it and your hearthstone is ready to bring you back, so it comes first."
    end
    if weight == N.CROSSING_W_NEAR then
        return "You are close to it, so it is placed by its distance like any other step."
    end
    return "It comes after what is left to do here."
end

local function named(v) return type(v) == "string" and v ~= "" end

local function waits(n)
    if not num(n) then n = 0 end
    if n == 1 then return "1 step waits" end
    return string.format("%d steps wait", n)
end

function N.CrossingText(how, toName, n, contName)
    local head = HOW[how] or "Crossing"
    if not named(toName) then
        return string.format("%s to another continent (%s there)", head, waits(n))
    end
    local where = "on another continent"
    if named(contName) then where = "in " .. contName end
    return string.format("%s to %s (%s %s)", head, toName, waits(n), where)
end

-- The label an arrow or pin can carry. A name too long for it is not cut:
-- the plain words are used instead.
function N.CrossingLabel(how, toName)
    if not named(toName) then return N.CROSSING_PLAIN end
    local label = (HOW[how] or "Crossing") .. " to " .. toName
    local max = 40
    if N.Waypoint and N.Waypoint.LABEL_MAX then max = N.Waypoint.LABEL_MAX end
    if #label > max then return N.CROSSING_PLAIN end
    return label
end

local REASON = {
    ["no crossings"] = "no crossing you can use is known yet",
    ["no place to aim for"] = "those steps have no place on the map to aim for",
    ["no crossing joins"] = "no known crossing joins your continent to that one",
}

local function stepWords(s)
    if type(s) == "table" then
        if named(s.label) then return s.label end
        if named(s.text) then return s.text end
    end
    return "a step"
end

-- One step a continent that holds steps of the player. What no crossing
-- reaches comes back as a line saying what is missing, never as silence.
function N.CrossingSteps(input)
    local steps, unjoined = {}, {}
    if type(input) ~= "table" then return steps, unjoined, "position unknown" end
    if input.on == false then return steps, unjoined, "off" end
    local me = input.me
    if not whole(me) then return steps, unjoined, "position unknown" end

    local conts = {}
    if type(input.waiting) == "table" then
        for cont, w in pairs(input.waiting) do
            if num(cont) and cont ~= me.cont and type(w) == "table" and type(w.steps) == "table" and #w.steps > 0 then
                conts[#conts + 1] = cont
            end
        end
    end
    table.sort(conts)

    local names = {}
    if type(input.contNames) == "table" then names = input.contNames end
    for _, cont in ipairs(conts) do
        local w = input.waiting[cont]
        local n = #w.steps
        local contName = nil
        if named(names[cont]) then contName = names[cont] end
        local where = "on another continent"
        if contName then where = "in " .. contName end
        local best, why = N.CrossingBest(input.list, me, w.targets, input.apart, input.faction)
        if best == nil then
            local plural = "s"
            if n == 1 then plural = "" end
            local reason = REASON[why]
            if reason == nil then reason = REASON["no crossing joins"] end
            unjoined[#unjoined + 1] = string.format("%d step%s %s cannot be routed: %s", n, plural, where, reason)
        else
            local weight = N.CrossingWeight(best.toBoard, input.hearthReady)
            local details = {}
            if n == 1 then
                details[1] = string.format("1 step of yours is %s, where the route cannot take you by land:", where)
            else
                details[1] = string.format("%d steps of yours are %s, where the route cannot take you by land:", n, where)
            end
            local forQuests = {}
            for i, s in ipairs(w.steps) do
                if i <= LISTED then details[#details + 1] = "- " .. stepWords(s) end
                if type(s) == "table" and num(s.quest) then forQuests[s.quest] = true end
            end
            if n > LISTED then details[#details + 1] = string.format("- and %d more", n - LISTED) end
            local boardAt, landAt = "the boarding place", "the landing"
            if named(best.from.name) then boardAt = best.from.name end
            if named(best.to.name) then landAt = best.to.name end
            details[#details + 1] = string.format("Board at %s; it lands at %s.", boardAt, landAt)
            details[#details + 1] = N.CrossingWhen(weight)
            details[#details + 1] = "The boarding place is corrected from where you really board."
            steps[#steps + 1] = {
                kind = "crossing",
                key = "cross:" .. tostring(cont),
                crossing = best.key,
                how = best.how,
                toCont = cont,
                label = N.CrossingLabel(best.how, best.to.name),
                text = N.CrossingText(best.how, best.to.name, n, contName),
                place = { cont = best.from.cont, map = best.from.map, x = best.from.x, y = best.from.y },
                lands = { cont = best.to.cont, map = best.to.map, x = best.to.x, y = best.to.y },
                toBoard = best.toBoard,
                yards = best.yards,
                weight = weight,
                forQuests = forQuests,
                details = details,
                -- S32 (Nav/CrossingWords.lua): only a crossing learned from
                -- the player's trips says its dock, landing and wait.
                -- B-03: standing at the boarding place with no wait known
                -- says to wait there; the time stays unknown.
            }
            if best.crossing.seen ~= nil and N.CrossingHint then
                local atBoard = false
                if num(best.toBoard) and best.toBoard <= (N.CROSSING_AT_BOARD or 0) then atBoard = true end
                steps[#steps].hint = N.CrossingHint(best.how, best.from.name, best.to.name, best.from.wait, atBoard)
            end
        end
    end
    return steps, unjoined
end

function N.CrossingStepFor(cont, steps)
    if type(steps) ~= "table" then return nil end
    for _, s in ipairs(steps) do
        if type(s) == "table" and s.toCont == cont then return s end
    end
    return nil
end

-- A trip the player made: the place read just before the continent changed
-- and the place read just after. A trip that starts beside a known end is
-- that crossing, and both its ends are set to where the player really was.
-- A trip from nowhere known is kept and counted; it is offered as a crossing
-- only after N.CROSSING_SURE trips. A landing at the hearthstone place is the
-- hearthstone, not a crossing. The list handed in is never changed.
function N.CrossingSeen(list, before, after, opts)
    if type(list) ~= "table" then list = {} end
    if type(opts) ~= "table" then opts = {} end
    if not whole(before) or not whole(after) or before.cont == after.cont then
        return list, nil, "no change"
    end
    local apart = opts.apart

    local bind = opts.bind
    if placed(bind) and bind.map == after.map then
        local d = measure(apart, bind, after)
        if d == nil or d <= N.CROSSING_NEAR then return list, nil, "hearthstone" end
    end

    local hit
    for i, cr in ipairs(list) do
        if joins(cr) then
            for turn = 1, 2 do
                local from, to = cr.a, cr.b
                if turn == 2 then from, to = cr.b, cr.a end
                if from.cont == before.cont and to.cont == after.cont then
                    local d = measure(apart, before, from)
                    if d ~= nil and d <= N.CROSSING_NEAR then
                        local found = { index = i, turn = turn, key = cr.key, toStep = measure(apart, after, to), toBoard = d }
                        if hit == nil or better(found, hit) then hit = found end
                    end
                end
            end
        end
    end

    local out = {}
    for i, cr in ipairs(list) do out[i] = cr end

    if hit ~= nil then
        local cr = list[hit.index]
        local fixed = {}
        for k, v in pairs(cr) do fixed[k] = v end
        if hit.turn == 1 then
            fixed.a, fixed.b = copyPlace(before, cr.a.name), copyPlace(after, cr.b.name)
        else
            fixed.b, fixed.a = copyPlace(before, cr.b.name), copyPlace(after, cr.a.name)
        end
        fixed.corrected = true
        if num(cr.seen) then fixed.seen = cr.seen + 1 end
        out[hit.index] = fixed
        return out, cr.key, "corrected"
    end

    if opts.learnNew == false then return list, nil, "not near a known crossing" end

    local learned, taken = 0, {}
    for _, cr in ipairs(list) do
        if type(cr) == "table" then
            if cr.seen ~= nil then learned = learned + 1 end
            if cr.key ~= nil then taken[tostring(cr.key)] = true end
        end
    end
    if learned >= N.CROSSING_MAX then return list, nil, "full" end

    local base = "seen:" .. tostring(before.map) .. ":" .. tostring(after.map)
    local key, n = base, 1
    while taken[key] do
        n = n + 1
        key = base .. ":" .. tostring(n)
    end
    out[#out + 1] = { key = key, seen = 1, a = copyPlace(before), b = copyPlace(after) }
    return out, key, "new"
end

local function endName(p)
    if named(p.name) then return p.name end
    return "map " .. tostring(p.map)
end

-- The wait line of a crossing, from the longest wait kept on either end;
-- nil when none is kept or the words are not loaded.
local function waitOf(cr)
    if type(N.CrossingWaitLine) ~= "function" then return nil end
    local secs = nil
    for _, e in ipairs({ cr.a, cr.b }) do
        if type(e) == "table" and num(e.wait) and (secs == nil or e.wait > secs) then secs = e.wait end
    end
    if secs == nil then return nil end
    return N.CrossingWaitLine(cr.how, secs)
end

-- What the player is told when asking about crossings.
function N.CrossingLines(list, steps, unjoined, on, faction)
    local usable, once = {}, {}
    if type(list) == "table" then
        for _, cr in ipairs(list) do
            if N.CrossingUsable(cr, faction) then
                usable[#usable + 1] = cr
            elseif joins(cr) and num(cr.seen) and cr.seen < N.CROSSING_SURE then
                once[#once + 1] = cr
            end
        end
    end
    local byKey = function(p, q) return tostring(p.key) < tostring(q.key) end
    table.sort(usable, byKey)
    table.sort(once, byKey)

    local off = ""
    if on == false then off = " (off)" end
    local lines = { string.format("crossings you can use: %d%s", #usable, off) }
    for _, cr in ipairs(usable) do
        local how, fixed = "", ""
        if named(cr.how) then how = cr.how .. " " end
        if cr.corrected then fixed = " (corrected from a trip of yours)" end
        local line = string.format("  %s: %s%s <-> %s%s", tostring(cr.key), how, endName(cr.a), endName(cr.b), fixed)
        -- B-03 (a): the wait you stood through on a dock, when one was kept
        -- (Nav/CrossingWords.lua keeps it on the end the trip left from).
        local said = waitOf(cr)
        if said then line = line .. ". " .. said end
        lines[#lines + 1] = line
    end
    for _, cr in ipairs(once) do
        lines[#lines + 1] = string.format("  seen once, not yet used: %s <-> %s", endName(cr.a), endName(cr.b))
    end
    local told = false
    if type(steps) == "table" then
        for _, s in ipairs(steps) do
            if type(s) == "table" and named(s.text) then
                lines[#lines + 1] = "  on your route: " .. s.text
                told = true
            end
        end
    end
    if type(unjoined) == "table" then
        for _, line in ipairs(unjoined) do
            if named(line) then
                lines[#lines + 1] = "  " .. line
                told = true
            end
        end
    end
    if not told then lines[#lines + 1] = "  nothing of yours waits on another continent" end
    return lines
end

-- ---------------------------------------------------------------- module

N.Crossings = N.Crossings or {}
local Crossings = N.Crossings

Crossings.NAME = "crossings"
Crossings.NEAR = 10            -- yards from the boarding place that count as there
Crossings.EVERY = 0.5          -- seconds between trip samples (a first guess, as N.Gates.EVERY)
Crossings.BIND = "learned.places.bind"   -- char: the hearthstone home (Nav/HearthSeen.lua)
-- B-03 (a), lead section 1094 (Flow Modules/Nav/Crossings.lua b657e6e5:333-347):
-- the word, its help, and what forget says. Our own words.
Crossings.WORD = "crossings"
Crossings.HELP = "crossings: the boats and zeppelins you know from your trips, and your steps waiting over the sea; crossings forget clears them"
Crossings.FORGOT = "forgot %d crossing(s) learned from your trips."
-- Seconds a way given stays in Waiting(): the route asks again while it
-- still has a step over the sea (Nav/Travel.lua), so an older one is gone.
Crossings.WAIT_FRESH = 30

-- One read of the client, or nil when it has no such read or it fails.
local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

function Crossings.Declare(k, diag)
    local api = {}
    local ctx
    -- B-03 (a): the last way given for each continent over the sea:
    -- { step, unjoined, at, from } (Flow C.Waiting, Crossings.lua
    -- b657e6e5:205-225).
    local ways = {}

    local function saved()
        local ok, list = pcall(ctx.store.get, ctx.store, "account", N.CROSSING_PLACES)
        if ok and type(list) == "table" then return list end
        return nil
    end

    -- Lead section 184 G2: the player's own trips. Each sample reads where
    -- the player is; a read that is not whole keeps the place before (a
    -- loading screen), a flight or a taxi read that is not known forgets
    -- it. When the continent changes between two places read off a
    -- flight, N.CrossingSeen gets both and its list is saved. Only what
    -- this client showed; nothing is copied in.
    local last, lastName
    -- S32: the still run the player stands in, the last one long enough to
    -- be a wait (where the boat was boarded), and the place words read.
    local still, board

    function api.sample()
        if not ctx then return nil end
        local client = ctx.client
        local pos, zone = ask(client, "position"), ask(client, "zone")
        if type(pos) ~= "table" or type(zone) ~= "table" then return nil end
        local here = { cont = zone.cont, map = pos.map, x = pos.x, y = pos.y }
        if not whole(here) then return nil end
        if ask(client, "onTaxi") ~= false then
            last, lastName, still, board = nil, nil, nil, nil
            return nil
        end
        local hereName = nil
        if N.CrossingName then hereName = N.CrossingName(ask(client, "placeText")) end
        if N.CrossingStill then
            local ended
            still, ended = N.CrossingStill(still, here, ask(client, "now"), hereName)
            if type(ended) == "table" and type(ended.secs) == "number" and ended.secs >= N.CROSSING_WAIT_MIN then
                board = ended
            end
        end
        -- Only on the side the wait was read on: the landing's word never
        -- judges the dock's wait (the crossing itself is judged below).
        if board and N.CrossingBoardKept and (last == nil or last.cont == here.cont) then
            board = N.CrossingBoardKept(board, hereName)
        end
        local before, beforeName = last, lastName
        last, lastName = here, hereName
        if before == nil or before.cont == here.cont then return nil end
        local apart = N.CrossingApart(function(map) return ask(client, "mapSize", map) end)
        local boarded = board
        if boarded and N.CrossingBoardKept then boarded = N.CrossingBoardKept(boarded, beforeName, before, apart) end
        board = nil
        local okBind, bind = pcall(ctx.store.get, ctx.store, "char", Crossings.BIND)
        if not okBind or type(bind) ~= "table" then bind = nil end
        local list, key, what = N.CrossingSeen(saved(), before, here, { apart = apart, bind = bind })
        if key == nil then return nil, what end
        if N.CrossingNameTrip then
            local okName, namedList = pcall(N.CrossingNameTrip, saved(), list, key, before, boarded, hereName)
            if okName and type(namedList) == "table" then list = namedList end
        end
        local okSet = pcall(ctx.store.set, ctx.store, "account", N.CROSSING_PLACES, list)
        if not okSet then return nil, "not saved" end
        return key, what
    end

    -- B-01 (1), lead section 1102: the crossings party members sent
    -- (Nav/PartyCrossings.lua, kept apart) after the player's own; one that
    -- joins the same two maps as a usable crossing of your own is left out
    -- (your own wins). Twin's CH1 (lead section 1108): only while the row
    -- PC.SETTING is on; off, what was kept is not used.
    local function withParty(own, faction)
        local PC = N.PartyCrossings
        if type(PC) ~= "table" or type(PC.STORE) ~= "string" or type(PC.SETTING) ~= "string" then return own end
        local okS, share = pcall(ctx.settings.get, ctx.settings, PC.SETTING)
        if not okS or share ~= true then return own end
        local okP, party = pcall(ctx.store.get, ctx.store, "account", PC.STORE)
        if not okP or type(party) ~= "table" then return own end
        local function pairOf(cr)
            local m1, m2 = cr.a.map, cr.b.map
            if m1 > m2 then m1, m2 = m2, m1 end
            return tostring(m1) .. ">" .. tostring(m2)
        end
        local out, mine = {}, {}
        if type(own) == "table" then
            for _, cr in ipairs(own) do
                out[#out + 1] = cr
                if N.CrossingUsable(cr, faction) then mine[pairOf(cr)] = true end
            end
        end
        local keys = {}
        for key in pairs(party) do keys[#keys + 1] = key end
        table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
        for _, key in ipairs(keys) do
            local cr = party[key]
            if joins(cr) and cr.source == "party" and not mine[pairOf(cr)] then out[#out + 1] = cr end
        end
        return out
    end

    function api.way(place)
        if not ctx or not whole(place) then return nil end
        local okS, on = pcall(ctx.settings.get, ctx.settings, N.CROSSING_SETTING)
        if okS and on == false then return nil end
        local client = ctx.client
        local pos, zone = ask(client, "position"), ask(client, "zone")
        if type(pos) ~= "table" or type(zone) ~= "table" then return nil end
        local me = { cont = zone.cont, map = pos.map, x = pos.x, y = pos.y }
        if not whole(me) or me.cont == place.cont then return nil end
        local target = { cont = place.cont, map = place.map, x = place.x, y = place.y }
        -- A travel preview (Nav/Try.lua, <slash> try crossing) hands in a
        -- made-up crossing, in memory only: it is used here in place of the
        -- saved ones and never saved (api.sample reads only saved()).
        local faction = ask(client, "faction")
        local list = withParty(saved(), faction)
        local okTry, try = pcall(function()
            if k.use then return k.use("try") end
            return nil
        end)
        if okTry and type(try) == "table" and type(try.Crossings) == "function" then
            local okList, made = pcall(try.Crossings)
            if okList and type(made) == "table" then list = made end
        end
        local steps, unjoined = N.CrossingSteps({
            list = list, me = me, faction = ask(client, "faction"),
            apart = N.CrossingApart(function(map) return ask(client, "mapSize", map) end),
            waiting = { [target.cont] = { steps = { { place = target } }, targets = { target } } },
        })
        local step = N.CrossingStepFor(target.cont, steps)
        ways[target.cont] = { step = step, unjoined = unjoined, at = ask(client, "now"), from = me.cont }
        if step == nil then return nil end
        step.radius = Crossings.NEAR
        -- B-01 (1): a member's crossing says whose it is (Nav/Travel.lua).
        if type(list) == "table" then
            for _, cr in ipairs(list) do
                if type(cr) == "table" and cr.key == step.crossing and cr.source == "party"
                    and type(cr.from) == "string" then
                    step.sharedBy = cr.from
                end
            end
        end
        return step
    end

    -- B-03 (a): the steps of yours waiting over the sea, from the ways given
    -- in the last Crossings.WAIT_FRESH seconds from the continent you are
    -- on: steps (crossing steps) and unjoined (lines for those no crossing
    -- joins). Both empty when nothing waits or the clock is not known.
    function api.Waiting()
        local steps, unjoined = {}, {}
        if not ctx then return steps, unjoined end
        local t = ask(ctx.client, "now")
        local zone = ask(ctx.client, "zone")
        local cont = nil
        if type(zone) == "table" then cont = zone.cont end
        if not num(t) then return steps, unjoined end
        local conts = {}
        for c2 in pairs(ways) do conts[#conts + 1] = c2 end
        table.sort(conts, function(a, b) return tostring(a) < tostring(b) end)
        for _, c2 in ipairs(conts) do
            local w = ways[c2]
            if num(w.at) and t - w.at <= Crossings.WAIT_FRESH and w.from == cont then
                if type(w.step) == "table" then steps[#steps + 1] = w.step end
                if type(w.unjoined) == "table" then
                    for _, line in ipairs(w.unjoined) do unjoined[#unjoined + 1] = line end
                end
            end
        end
        return steps, unjoined
    end

    local function say(line)
        if ctx then ctx.client.print((k.id or ns.id).title .. ": " .. line) end
    end

    -- crossings forget: how many were kept (nil when it could not be
    -- saved), then none.
    function api.forget()
        if not ctx then return nil end
        local list = saved()
        local n = 0
        if list then n = #list end
        local ok = pcall(ctx.store.set, ctx.store, "account", N.CROSSING_PLACES, nil)
        if not ok then return nil end
        ways = {}
        return n
    end

    if type(diag) == "table" and type(diag.commands) == "table" then
        diag.commands[Crossings.WORD] = function(rest)
            if not ctx then return end
            local word = ""
            if type(rest) == "string" then word = rest:match("^%s*(.-)%s*$") end
            if word == "forget" then
                local n = api.forget()
                if n == nil then
                    say("could not forget the crossings.")
                else
                    say(Crossings.FORGOT:format(n))
                end
                return
            end
            local okS, on = pcall(ctx.settings.get, ctx.settings, N.CROSSING_SETTING)
            if not okS then on = nil end
            local steps, unjoined = api.Waiting()
            local lines = N.CrossingLines(saved(), steps, unjoined, on, ask(ctx.client, "faction"))
            say(lines[1])
            for i = 2, #lines do ctx.client.print(lines[i]) end
        end
        if type(diag.help) == "table" then diag.help[Crossings.WORD] = Crossings.HELP end
    end

    k:Module({
        name = Crossings.NAME,
        needs = { "client", "store", "sched", "settings" },
        provides = { Way = function(place) return api.way(place) end,
                     Waiting = function() return api.Waiting() end },
        ticks = { { every = Crossings.EVERY, when = "always", run = function() api.sample() end } },
        start = function(c) ctx = c end,
        stop = function()
            ctx, last, lastName, still, board = nil, nil, nil, nil, nil
            ways = {}
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.crossings = Crossings.Declare(ns, ns.diag)
