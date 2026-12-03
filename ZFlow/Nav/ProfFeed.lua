local _, ns = ...
-- Z-Flow profession coach feed (lead section 382, C2 P-COACH): ONE step
-- across all the character's professions, for the profession needle.
-- LOOK ONLY: nothing here crafts, buys, trains or moves for the player.
--
-- The steps come from the planner (C1, Items/ProfPlan.lua, with C3's
-- Items/ProfSources.lua) through its declared module: ns.profPlan.plan(
-- profession) -> steps, why, say, read live from the client and the store.
-- The pointing reads (api.step, api.pin) take the planner's pointer plan
-- (ns.profPlan.pointerPlan) instead: the same steps, gated to a step the
-- player can finish, so the needle never names one ingredient of a
-- recipe he cannot complete. api.result and the Lines keep the full plan.
-- Each step
--   { kind, text, item, count, target }
--   kind    learn_recipe | train_tier | craft | make_part | take_bank |
--           gather | buy_vendor | buy_auction | go_station
--   text    the plain instruction the player reads
--   target  { map, x, y } (x, y shares 0..1 of map), or nil: text only
-- With no steps, say is the one thing a new player does next.
--
-- F.Pick(input) -> result. Pure: plain tables in, nothing changed.
--   input = { names = { profession, ... }, readings = { [p] = { skill, max } },
--             plan = function(p) -> steps, why, say,
--             cont = the player's continent,
--             reached = function(target) -> true when the player stands there,
--             cost = function(target) -> seconds or nil,
--             contOf = function(map) -> continent or nil,
--             contName = function(map) -> its continent's name or nil }
--   result = { rows = { { prof, skill, max, capped, steps = { text, ... } } },
--              pick = { prof, step, rank, seconds, held, text } or nil }
--   A profession below its max is a candidate, and one at its max whose
--   plan says to train the next rank (the only way to its next point).
--   Its candidate is its plan's current step: the first, past a "go to a
--   station" the player already stands at (or whose place was never seen,
--   when the step after it names the station itself). Ranks, lowest first:
--     1 a craft or part with no place: done where the player stands (0 s)
--     2 a place on this continent with a travel time (with 1, by seconds)
--     3 a place on this continent, how far not known
--     4 no place known
--     5 a place on another continent: held back, as text
--     6 nothing known (no reading, or no step): the planner's own words
--       for what to do next, else "Open your X window once"
--   Ties: the lower profession name. pick is nil when no profession is
--   below its max (or none is known).
-- (The module's Step also gives the pick, for Nav/ProfStep.lua's
-- N.ProfChoose between it and the older step.)
-- F.Step(result) -> the step the needle takes (Nav/ProfStep.lua's shapes):
--   a place: { place = { cont, map, x, y }, radius, label, detail, look }
--   else text: { still = true, lines = { text, ... }, label }
--   Lead section 416 item 2: after the pick's own lines, one line for each
--   other profession, by name, its own current step (F.Also): the text
--   step's lines, a place step's also (said under its label and detail by
--   UI/Arrow.lua). The needle still points at the pick.
--   Owner fault 2 (2026-12-01, reopened the same day, reopened a second
--   time that evening) supersedes item 2 for every step the arrow shows:
--   F.Step, F.Placed and the profStep module's Step attach none of
--   F.Also's lines any more, a place step's "look for" line rides as its
--   own step.look, and UI/Arrow.lua does not draw a step's `also` list
--   at all. F.Also stays as the aggregation itself; its lines live in
--   the Professions window's data and in F.Lines, not under the needle.
-- F.PlaceFor(pick, place) -> { map, x, y } or nil: the nearest known place
--   for a pick in words (Nav/ProfStep.lua N.ProfPlace), asked as
--   place(step, prof).
--   nil for a pick with a target of its own, one held back for another
--   continent, one with no step, and when no place is known.
-- F.Placed(result, target, cont) -> the pick in words as a step with that
--   place, in the shape of a step the plan placed itself: { place, radius,
--   label, detail, look }, so the arrow says how far it is. Every line the
--   step in words had is kept: its text is the label (over the limit: the
--   detail, under the profession's name), and the plan's "look for" line
--   is its look. The other professions' lines are not attached (owner
--   fault 2, reopened 2026-12-01). nil with no pick or no place. Which
--   step is picked, and its rank, do not change.
-- F.NoPlace(pick) -> one plain line (F.NO_PLACE) for a pick in words whose
--   kind has a place to go to (a trainer, a banker, an auctioneer, a node)
--   when none is known; nil for any other pick. F.Step(result, note) says
--   it right under the step's own words. A station step already says what
--   to look for (the plan's look line).
-- F.Lines(result) -> the lines of "/zflow prof plan".
--
-- Module F.Declare(k, diag): setting F.SETTING (account, on by default,
-- group "professions"; the "Professions" tick of the route menu), provides
-- { Step, Off, Lines, Place }; Nav/ProfStep.lua's step asks it first. The
-- word "prof" ("prof plan").
--   Place(step, prof) -> { name, map, x, y }, from or nil: N.ProfPlace.Pick
--   with this module's reads and its one Questie reader, for another
--   module's step in words (Nav/WeaponMasterStep.lua), whatever the
--   Professions tick says. Like every ask, it reads nothing of Questie
--   itself: the scan is this module's tick, out of combat.
--   Service(kind, client) -> { name, map, x, y, yards }, or nil and true
--   while Questie's list is still being gone through: Questie's nearest
--   vendor, repair vendor, flight master, innkeeper, banker or auctioneer
--   (N.ProfPlace.Service) from the same one reader and pass, for N.Nearest
--   (Nav/ServiceNearest.lua, parity rows A2-10 and A1-41).
--   List(kind, client) -> { { name, map, x, y } }, or nil and true while
--   Questie's list is still being gone through (nil alone: no Questie):
--   every NPC of that service kind the player's faction can use, on any
--   map (N.ProfPlace.List), from the same one reader and pass, for
--   Nav/FlightUnknown.lua (parity row B-08). The ask reads nothing itself.
ns.Nav = ns.Nav or {}
local N = ns.Nav

N.ProfFeed = N.ProfFeed or {}
local F = N.ProfFeed

F.NAME = "profFeed"
F.SETTING = "nav.professions"
F.WORD = "prof"
F.HELP = "prof plan: what each of your professions needs next, and the step the arrow shows"
F.OPEN = "Open your %s window once"
F.HELD = "Next time you are in %s: %s"
F.HELD_UNNAMED = "Next time you are on that continent: %s"
-- Lead section 416 item 2: another profession's step over
-- N.Waypoint.LABEL_MAX bytes is said short, by its kind; a kind not here,
-- or a short line still over, is left out, never cut.
F.ALSO_SHORT = "%s: %s"
F.KIND_WORDS = {
    learn_recipe = "learn a recipe",
    train_tier = "train the next rank",
    -- F10 (lead section 1164): ranks taught by a book or a quest.
    rank_book = "buy a book",
    rank_quest = "do a quest",
    craft = "make an item",
    make_part = "make a part",
    take_bank = "take from the bank",
    use_recipe = "use a recipe",
    gather = "gather",
    gather_skill = "gather",
    buy_vendor = "buy from a vendor",
    buy_auction = "buy at the auction house",
    go_station = "go to a station",
    -- Kinds the planner gained with lead section 419 (Items/ProfPlan.lua).
    open_window = "open its window",
    find_material = "find materials",
}
-- Yards a second on foot (Nav/Legs.lua's L.RUN); a first guess.
F.RUN = 7
-- Kinds done where the player stands when the step has no place.
F.HERE = { craft = true, make_part = true }
-- Section 387 R5: the map pin's kind and role (the client's own colours
-- for "new"), and how often it is looked at, in seconds. A first guess.
F.PIN_KIND = "new"
F.PIN_ROLE = "profession"
F.PIN_EVERY = 1
-- How often the reader of the player Questie is given a part of its work
-- (N.ProfPlace.Questie, reader.work): each frame, and never in combat.
F.SCAN_EVERY = 0.01

-- Said under a step in words when no place is known for it; by the kind
-- of place (Nav/ProfStep.lua N.ProfPlace.KIND). %s: the profession.
F.NO_PLACE = {
    trainer = "No %s trainer place known yet",
    banker = "No bank place known yet",
    auction = "No auction house place known yet",
    node = "No %s node place known yet",
}
-- The gathering professions whose nodes are saved (Nav/Nodes.lua).
F.NODE_PROFS = { Mining = true, Herbalism = true }

F.WHY = {
    "it can be done where you stand",
    "the nearest, about %d seconds away",
    "its place is known, how far is not",
    "no place is known for it",
    "every other step is on another continent",
    "nothing is known about it yet",
}

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function share(v)
    return finite(v) and v >= 0 and v <= 1
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok then return nil end
    return v
end

local function reading(readings, prof)
    local r = type(readings) == "table" and readings[prof] or nil
    if type(r) == "table" and finite(r.skill) and finite(r.max) and r.max > 0 then return r end
    return nil
end

-- The usable steps of a plan answer (a table with non-empty text), and
-- the planner's words for an empty plan, or nil.
local function stepsOf(plan, prof)
    local out = {}
    if type(plan) ~= "function" then return out, nil end
    local ok, got, _, say = pcall(plan, prof)
    if not ok then return out, nil end
    if type(got) == "table" then
        for _, s in ipairs(got) do
            if type(s) == "table" and type(s.text) == "string" and s.text ~= "" then out[#out + 1] = s end
        end
    end
    if type(say) ~= "string" or say == "" then say = nil end
    return out, say
end

local function placed(target)
    return type(target) == "table" and target.map ~= nil and share(target.x) and share(target.y)
end

-- The step the player is on: past each leading "go to a station" that is
-- done (the player stands there) or that has no seen place while a later
-- step follows.
function F.Current(steps, reached)
    local i = 1
    while steps[i] and steps[i + 1] and steps[i].kind == "go_station" do
        local to = steps[i].target
        if placed(to) and call(reached, to) ~= true then break end
        i = i + 1
    end
    return steps[i]
end

-- One profession's candidate: { prof, step, rank, seconds, held, text }.
local function candidate(prof, first, input, say)
    if not first then return { prof = prof, rank = 6, text = say or F.OPEN:format(prof) } end
    local c = { prof = prof, step = first, text = first.text }
    if not placed(first.target) then
        -- Lead section 414: no place known: what to look for goes with it.
        if type(first.look) == "string" and first.look ~= "" then c.look = first.look end
        if F.HERE[first.kind] then c.rank, c.seconds = 1, 0 else c.rank = 4 end
        return c
    end
    -- A smelt whose forge the player stands at is done here.
    if F.HERE[first.kind] and call(input.reached, first.target) == true then
        c.rank, c.seconds = 1, 0
        return c
    end
    local cont = call(input.contOf, first.target.map)
    c.cont = cont
    if finite(cont) and finite(input.cont) and cont ~= input.cont then
        c.rank, c.held = 5, true
        local name = call(input.contName, first.target.map)
        if type(name) == "string" and name ~= "" then
            c.text = F.HELD:format(name, first.text)
        else
            c.text = F.HELD_UNNAMED:format(first.text)
        end
        return c
    end
    local seconds = call(input.cost, first.target)
    if finite(seconds) and seconds >= 0 then
        c.rank, c.seconds = 2, seconds
    else
        c.rank = 3
    end
    return c
end

local function better(a, b)
    local ra, rb = a.rank, b.rank
    -- Ranks 1 and 2 are one list, by seconds.
    if ra <= 2 and rb <= 2 then
        if a.seconds ~= b.seconds then return a.seconds < b.seconds end
    elseif ra ~= rb then
        return ra < rb
    end
    return a.prof < b.prof
end

function F.Pick(input)
    if type(input) ~= "table" then input = {} end
    local names = {}
    for _, name in ipairs(type(input.names) == "table" and input.names or {}) do
        if type(name) == "string" then names[#names + 1] = name end
    end
    table.sort(names)
    local rows, best = {}, nil
    for _, prof in ipairs(names) do
        local r = reading(input.readings, prof)
        local steps, say = {}, nil
        if r then steps, say = stepsOf(input.plan, prof) end
        local row = { prof = prof, steps = {}, say = say }
        if r then row.skill, row.max, row.capped = r.skill, r.max, r.skill >= r.max end
        for i, s in ipairs(steps) do row.steps[i] = s.text end
        rows[#rows + 1] = row
        local now = F.Current(steps, input.reached)
        -- Every profession's own current step, for F.Also (section 416).
        local c = candidate(prof, now, input, say)
        row.next = c
        if not row.capped or (now and now.kind == "train_tier") then
            if not best or better(c, best) then best = c end
        end
    end
    return { rows = rows, pick = best }
end

-- One line for another profession's step: its words, else short by kind.
local function alsoLine(c)
    local max = N.Waypoint and N.Waypoint.LABEL_MAX or 40
    if type(c.text) == "string" and #c.text <= max then return c.text end
    local words = F.KIND_WORDS[type(c.step) == "table" and c.step.kind or ""]
    if not words then return nil end
    local line = F.ALSO_SHORT:format(c.prof, words)
    if #line <= max then return line end
    return nil
end

-- F.Also(result, covered) -> { line, ... }: one for each profession but the
-- one the shown step covers (covered, else the pick's), in name order (one
-- at its max only for its training); a line too long is left out.
-- Lead section 418 item 6: covered is the older step's profession when
-- N.ProfChoose (Nav/ProfStep.lua) shows that step instead.
function F.Also(result, covered)
    local out = {}
    local pick = type(result) == "table" and result.pick or nil
    if covered == nil and type(pick) == "table" then covered = pick.prof end
    local rows = type(result) == "table" and type(result.rows) == "table" and result.rows or {}
    for _, row in ipairs(rows) do
        -- A profession at its max says only its training (it gains no
        -- point any other way).
        local own = type(row.next) == "table" and row.prof ~= covered
        local stuck = row.capped and not (own and type(row.next.step) == "table" and row.next.step.kind == "train_tier")
        if own and not stuck then
            local line = alsoLine(row.next)
            if line then out[#out + 1] = line end
        end
    end
    return out
end

-- Lead section 414: what to look for comes right under the step's words.
-- Owner fault 2, second reopening (2026-12-01): no `also` lines are
-- attached to a step at all any more — the parameter is gone, so no
-- caller can pass the other professions' lines in. UI/Arrow.lua no
-- longer draws a step's `also` list either; the two ends of that path
-- are both closed.
local function textStep(text, look, note)
    local step = { still = true, lines = { text } }
    if type(look) == "string" and look ~= "" then step.lines[#step.lines + 1] = look end
    if type(note) == "string" and note ~= "" then step.lines[#step.lines + 1] = note end
    if #text <= (N.Waypoint and N.Waypoint.LABEL_MAX or 40) then step.label = text end
    return step
end

-- The pick as a step with a place: its words as the label (or the detail),
-- and what to look for as the step's own look line (step.look, drawn by
-- UI/Arrow.lua under the step's own words — its own line only).
local function placeStep(pick, to, cont)
    local step = { place = { cont = cont, map = to.map, x = to.x, y = to.y },
                   radius = N.PROF_NEAR or 10 }
    local max = N.Waypoint and N.Waypoint.LABEL_MAX or 40
    if #pick.text <= max then
        step.label = pick.text
    else
        step.detail = pick.text
        if #pick.prof <= max then step.label = pick.prof end
    end
    if type(pick.look) == "string" and pick.look ~= "" then step.look = pick.look end
    return step
end

function F.Step(result, note)
    local pick = type(result) == "table" and result.pick or nil
    if type(pick) ~= "table" then return nil end
    -- Owner fault 2 (2026-12-01): the arrow carries the pick's step only.
    -- F.Also's lines for the other professions are NOT attached here —
    -- stacked under the chevrons they were a wall of text. Their detail
    -- belongs in the Professions window. F.Also itself stays for its
    -- window and step-card readers.
    if pick.rank ~= 2 and pick.rank ~= 3 then return textStep(pick.text, pick.look, note) end
    return placeStep(pick, pick.step.target, pick.cont)
end

function F.PlaceFor(pick, place)
    if type(pick) ~= "table" or type(pick.step) ~= "table" or pick.held == true then return nil end
    if placed(pick.step.target) then return nil end
    local to = call(place, pick.step, pick.prof)
    if not placed(to) then return nil end
    return to
end

function F.NoPlace(pick)
    if type(pick) ~= "table" or type(pick.step) ~= "table" or pick.held == true then return nil end
    if placed(pick.step.target) then return nil end
    local PP = N.ProfPlace
    local kind
    if type(PP) == "table" and type(PP.KIND) == "table" then kind = PP.KIND[pick.step.kind] end
    local words
    if kind ~= nil then words = F.NO_PLACE[kind] end
    if type(words) ~= "string" then return nil end
    if kind == "node" and not F.NODE_PROFS[pick.prof] then return nil end
    return words:format(tostring(pick.prof))
end

function F.Placed(result, target, cont)
    local pick = type(result) == "table" and result.pick or nil
    if type(pick) ~= "table" or type(pick.text) ~= "string" or type(pick.prof) ~= "string"
        or not placed(target) then
        return nil
    end
    -- Owner fault 2, reopened 2026-12-01: only the pick's own lines go
    -- under the needle (placeStep adds its "look for" line itself).
    -- F.Also's lines for the other professions are NOT attached here —
    -- on the owner's screen they stacked under this step as a wall of
    -- text, the same fault the batch-14 fix closed in F.Step. Their
    -- detail belongs in the Professions window and in F.Lines.
    return placeStep(pick, target, cont)
end

function F.Lines(result)
    local out = {}
    local rows = type(result) == "table" and type(result.rows) == "table" and result.rows or {}
    if #rows == 0 then
        out[1] = "You have no profession yet: a trainer in a city teaches one."
        return out
    end
    for _, row in ipairs(rows) do
        if row.skill == nil then
            out[#out + 1] = row.prof .. ": " .. F.OPEN:format(row.prof)
        else
            out[#out + 1] = ("%s: %d of %d%s"):format(row.prof, row.skill, row.max,
                row.capped and ", at its max" or "")
            if #row.steps == 0 and not row.capped then
                out[#out + 1] = "  " .. (row.say or F.OPEN:format(row.prof))
            end
            for i, text in ipairs(row.steps) do out[#out + 1] = ("  %d. %s"):format(i, text) end
        end
    end
    local pick = result.pick
    if type(pick) ~= "table" then
        out[#out + 1] = "Next: every profession is at its max; train the next rank at its trainer."
        return out
    end
    local why = F.WHY[pick.rank]
    if pick.rank == 2 then why = why:format(math.floor(pick.seconds + 0.5)) end
    out[#out + 1] = ("Next: %s (%s): %s."):format(pick.text, pick.prof, why)
    return out
end

-- The straight yards in the world from me (client.worldPosition) to
-- target = { map, x, y } on the map with corners c (client.mapCorners), or
-- nil when either is not known or they are on different continents.
local function worldYards(me, c, target)
    if type(me) ~= "table" or type(c) ~= "table" or me.cont ~= c.cont then return nil end
    local wx = c.ox + target.x * (c.ex - c.ox) + target.y * (c.sx - c.ox)
    local wy = c.oy + target.x * (c.ey - c.oy) + target.y * (c.sy - c.oy)
    local d = math.sqrt((wx - me.wx) ^ 2 + (wy - me.wy) ^ 2)
    if not finite(d) then return nil end
    return d
end

-- The planner's live read (Items/ProfPlan.lua's declared module), or nil.
local function planOf()
    local P = ns.profPlan
    if type(P) == "table" and type(P.plan) == "function" then return P.plan end
    return nil
end

-- The pointer's plan (the planner's PointerPlan): the needle, the echo
-- and the minimap dot point by it, so a material is named only for a
-- step the player can finish. A planner without it: the plan itself.
local function pointerPlanOf()
    local P = ns.profPlan
    if type(P) == "table" and type(P.pointerPlan) == "function" then return P.pointerPlan end
    return planOf()
end

function F.Declare(k, diag)
    local api = {}
    local ctx

    local function ask(name, ...)
        local client = ctx and ctx.client
        if type(client) ~= "table" then return nil end
        return call(client[name], ...)
    end

    function api.off()
        if not ctx or type(ctx.settings) ~= "table" or type(ctx.settings.get) ~= "function" then return false end
        local ok, v = pcall(ctx.settings.get, ctx.settings, F.SETTING)
        return ok and v == false
    end

    -- Seconds from the player to target: on this map, the player's own
    -- trips (Nav/Legs.lua) or the straight line; on another map, the
    -- straight line in the world. nil when not known.
    local function cost(target)
        local pos = ask("position")
        if type(pos) == "table" and pos.map == target.map and share(pos.x) and share(pos.y) then
            local size = ask("mapSize", pos.map)
            if type(size) ~= "table" or not (finite(size.w) and finite(size.h)) then return nil end
            local a = { x = pos.x * size.w, y = pos.y * size.h }
            local b = { x = target.x * size.w, y = target.y * size.h }
            local d = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
            local yards = d
            local legs = type(ctx.use) == "function" and call(ctx.use, "legs") or nil
            local planner = type(legs) == "table" and call(legs.Planner, pos.map) or nil
            if type(planner) == "function" then
                local ok, y, how = pcall(planner, a, b, d)
                if ok and finite(y) and y > 0 and (how == "exact" or how == "area") then
                    yards = how == "area" and math.max(d, y) or y
                end
            end
            return yards / F.RUN
        end
        local d = worldYards(ask("worldPosition"), ask("mapCorners", target.map), target)
        if not d then return nil end
        return d / F.RUN
    end

    -- far(place) -> the straight yards in the world to a place on another
    -- map, or nil: for many places in one ask (Questie's vendors), so where
    -- the player is and each map's corners are read once, not once a place.
    local function farOf()
        local me, asked, corners = nil, false, {}
        return function(target)
            if not asked then me, asked = ask("worldPosition"), true end
            local c = corners[target.map]
            if c == nil then
                c = ask("mapCorners", target.map) or false
                corners[target.map] = c
            end
            return worldYards(me, c, target)
        end
    end

    -- Is the player standing at target (within the needle's own radius)?
    local function reached(target)
        local pos = ask("position")
        if type(pos) ~= "table" or pos.map ~= target.map or not (share(pos.x) and share(pos.y)) then return false end
        local size = ask("mapSize", pos.map)
        if type(size) ~= "table" or not (finite(size.w) and finite(size.h)) then return false end
        local d = math.sqrt(((pos.x - target.x) * size.w) ^ 2 + ((pos.y - target.y) * size.h) ^ 2)
        return d <= (N.PROF_NEAR or 10)
    end

    local function names()
        local out, has = {}, {}
        local function add(name)
            if type(name) == "string" and not has[name] then
                has[name] = true
                out[#out + 1] = name
            end
        end
        local list = ask("professions")
        if type(list) == "table" then
            for name in pairs(list) do
                if N.PROF_NAMES == nil or N.PROF_NAMES[name] then add(name) end
            end
        end
        local readings = api.readings()
        if type(readings) == "table" then
            for name in pairs(readings) do add(name) end
        end
        return out
    end

    function api.readings()
        if not ctx or type(ctx.store) ~= "table" then return nil end
        local ok, v = pcall(ctx.store.get, ctx.store, "char", "learned.facts.profSkill")
        if not ok then return nil end
        -- Lead section 414: at the skill the game has now, window or not.
        local P = ns.ProfPlan
        if type(P) == "table" and type(P.Readings) == "function" then return P.Readings(ctx.client, v) end
        return v
    end

    -- The continent of a map, or nil when the client does not say.
    local function contOf(map)
        local got = ask("mapCont", map)
        if got ~= nil then return got end
        local c = ask("mapCorners", map)
        if type(c) == "table" then return c.cont end
        return nil
    end

    -- The nearest known place for a step in words (Nav/ProfStep.lua,
    -- N.ProfPlace), or nil. It reads only what the step needs.
    -- named: N.ProfPlace.Pick's answer (the name, and where from) instead.
    local questie
    local function place(step, prof, named)
        local PP = N.ProfPlace
        if not ctx or type(PP) ~= "table" or type(PP.Of) ~= "function" or type(PP.From) ~= "function" then
            return nil
        end
        local kind = type(PP.KIND) == "table" and PP.KIND[step.kind] or nil
        if kind == nil then return nil end
        -- The reader of the player's Questie: one for the session, so its
        -- scan is done once and kept (N.ProfPlace.Questie).
        if questie == nil and type(PP.Questie) == "function" then questie = PP.Questie() end
        local of = PP.Of
        if named then of = PP.Pick end
        if type(of) ~= "function" then return nil end
        return of(step, prof, PP.From(ctx.client, ctx.store, ctx.use, kind,
            { contOf = contOf, far = cost, questie = questie }))
    end

    -- Questie's nearest NPC of a service kind (N.ProfPlace.Service), for
    -- N.Nearest (Nav/ServiceNearest.lua): { name, map, x, y, yards (on
    -- another map, when the world says how far) } or nil, and true while
    -- the answer is still on its way. client: the asker's; another client
    -- than this module's is not answered. The ask reads nothing of Questie.
    local function service(kind, client)
        local PP = N.ProfPlace
        if not ctx or (client ~= nil and client ~= ctx.client) then return nil end
        if type(PP) ~= "table" or type(PP.Service) ~= "function" or type(PP.From) ~= "function" then return nil end
        if type(PP.SERVICES) ~= "table" or PP.SERVICES[kind] ~= true then return nil end
        if questie == nil and type(PP.Questie) == "function" then questie = PP.Questie() end
        local far = farOf()
        local known = PP.From(ctx.client, ctx.store, ctx.use, "service", { contOf = contOf, far = far, questie = questie })
        local to = PP.Service(kind, known)
        if not to then
            return nil, type(questie) == "table" and call(questie.waiting, ctx.client) == true or nil
        end
        if type(known.here) ~= "table" or to.map ~= known.here.map then to.yards = far(to) end
        return to
    end

    -- Every one of Questie's NPCs of a service kind the player's faction
    -- can use (N.ProfPlace.List), for Nav/FlightUnknown.lua: the kept
    -- answer of the one pass, or nil, and true while it is still on its
    -- way. client as for service. The ask reads nothing of Questie.
    local function list(kind, client)
        local PP = N.ProfPlace
        if not ctx or (client ~= nil and client ~= ctx.client) then return nil end
        if type(PP) ~= "table" or type(PP.List) ~= "function" then return nil end
        if type(PP.SERVICES) ~= "table" or PP.SERVICES[kind] ~= true then return nil end
        if questie == nil and type(PP.Questie) == "function" then questie = PP.Questie() end
        if type(questie) ~= "table" then return nil end
        local out = PP.List(kind, call(questie.places, ctx.client), ask("faction"))
        if out then return out end
        if call(questie.waiting, ctx.client) == true then return nil, true end
        return nil
    end

    local function resultWith(plan)
        if not ctx then return nil end
        local zone = ask("zone")
        local cont = type(zone) == "table" and zone.cont or nil
        if cont == nil then
            local w = ask("worldPosition")
            cont = type(w) == "table" and w.cont or nil
        end
        return F.Pick({
            names = names(),
            readings = api.readings(),
            plan = plan,
            cont = cont,
            cost = cost,
            reached = reached,
            contOf = contOf,
            contName = function(map) return ask("mapContName", map) end,
        })
    end

    function api.result()
        return resultWith(planOf())
    end

    -- The result the pointing surfaces read (api.step, api.pin): the
    -- same pick, over the pointer's plan.
    local function pointerResult()
        return resultWith(pointerPlanOf())
    end

    -- The needle's step, or nil: off, no planner yet, or nothing below max.
    -- Also the pick and the whole result (for F.Also under the older step).
    function api.step()
        if not ctx or api.off() or not planOf() then return nil end
        local result = pointerResult()
        local pick
        if type(result) == "table" then pick = result.pick end
        -- A pick in words with a known place: the same lines, and a place.
        -- With none known for a kind that has one, a plain line says so.
        local to = F.PlaceFor(pick, place)
        -- (Only with where the player is known: else nothing was looked for.)
        local step
        if to then step = F.Placed(result, to, contOf(to.map)) end
        if not step then
            local note
            local at = ask("position")
            if not to and type(at) == "table" and at.map ~= nil and share(at.x) and share(at.y) then
                note = F.NoPlace(pick)
            end
            step = F.Step(result, note)
        end
        return step, pick, result
    end

    function api.lines()
        return F.Lines(api.result())
    end

    -- Lead section 387 R5: the picked step with a place on this continent
    -- is a labelled pin on the world map (client.mapPins, as
    -- UI/RouteTracker.lua draws its stop), while the world map shows that
    -- step's map. Cleared with no such step, or the tick off.
    local pins
    local function clearPin()
        if pins then pcall(pins.clear) end
    end
    function api.pin()
        if not ctx or api.off() or not planOf() then return clearPin() end
        local result = pointerResult()
        local pick = type(result) == "table" and result.pick or nil
        -- A pick in words with a known place is pinned at that place too.
        local to
        if type(pick) == "table" then
            if pick.rank == 2 or pick.rank == 3 then to = pick.step.target else to = F.PlaceFor(pick, place) end
        end
        if not to then return clearPin() end
        if not pins then
            local h = ask("mapPins")
            if type(h) ~= "table" then return nil end
            pins = h
        end
        local okMap, map = pcall(pins.map)
        if not okMap or map == nil or map ~= to.map then return clearPin() end
        pcall(pins.draw, { { name = pick.text, kind = F.PIN_KIND, role = F.PIN_ROLE, x = to.x, y = to.y } }, {})
        return nil
    end

    k:Setting({ key = F.SETTING, scope = "account", type = "bool", default = true,
        label = "Professions: show the next step", group = "professions",
        synonyms = { "profession", "professions", "coach", "arrow", "next step", "skill" } })

    k:Module({
        name = F.NAME,
        needs = { "client", "store", "settings" },
        provides = { Step = api.step, Off = api.off, Lines = api.lines,
                     Place = function(step, prof)
                         if type(step) ~= "table" then return nil end
                         return place(step, prof, true)
                     end,
                     Service = service, List = list },
        ticks = {
            { every = F.PIN_EVERY, when = "always", run = function() api.pin() end },
            -- Lead section 564: the Questie read is spread over frames and
            -- waits for combat to end. With nothing wanted it does nothing.
            { every = F.SCAN_EVERY, when = "outOfCombat", run = function()
                if ctx and type(questie) == "table" and type(questie.work) == "function" then
                    questie.work(ctx.client)
                end
            end },
        },
        start = function(c) ctx = c end,
        stop = function()
            clearPin()
            ctx = nil
        end,
    })

    if type(diag) == "table" and type(diag.commands) == "table" then
        diag.commands[F.WORD] = function(rest)
            if not ctx then return end
            local say = function(line) ctx.client.print(ns.id.title .. ": " .. line) end
            if rest ~= "plan" then
                say("type " .. ns.id.slash .. " prof plan to see what your professions need next.")
                return
            end
            for _, line in ipairs(api.lines()) do say(line) end
        end
        if type(diag.help) == "table" then diag.help[F.WORD] = F.HELP end
    end
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.profFeed = F.Declare(ns, ns.diag)
