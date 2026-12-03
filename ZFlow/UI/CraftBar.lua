local _, ns = ...

-- Craft bar (upstream Flow #34; Z-Flow CF-34 / P-CRAFT, lead sections 226
-- and 234; parity row E-57, the drawing half): a panel with the
-- profession window, listing the learned recipes of the open profession
-- that the bags can make — and, since the owner's screenshot report of
-- 2026-12-02, ONLY those.
--
-- The screenshot was this bar, not the Professions panel (UI/ProfDock.lua):
-- that panel lists at most five recipes that still give a skill point,
-- grouped under headings, drawn by the kit, and no row of it carries a
-- stepper. The shot showed every learned Blacksmithing recipe as
-- "Name: count" with a - and a + button on every row — the plain panel's
-- number row (c.rowPanel's draw in Core/Client.lua), which only this bar
-- feeds one row per recipe. Its counts were the crafts the bags cover,
-- so most read 0. The owner's words are the spec now:
--   * a recipe the bags cover none of (or whose reagents were not read)
--     gets no row; a recipe that becomes makeable appears at the next
--     draw, and one that stops being makeable goes;
--   * "Create all" stands at the very top; below it the rows;
--   * an "All" checkbox stands under Create all, on by default: with
--     All on, Create all makes every listed recipe at the count its
--     stepper shows; with All off, it makes only the recipes whose
--     stepper the player set — and a stepper at 0 leaves its recipe
--     out either way;
--   * the steppers stay: a row's count is its tick, set by hand between
--     0 and what the bags cover.
--
-- The bar is drawn by the shared kit (KitHost, the two-grey look of the
-- other modern windows), with the plain panel behind it carrying the
-- same list and the same clicks when the kit cannot draw. On the plain
-- panel the All checkbox is a button that says its state ("All: on").
--
-- The click contract (lead section 234, binding) is unchanged: the
-- client craft call is asked ONLY from the player's click on Create
-- all, Create next or Smelt all — one recipe per click, with its count
-- as the game's repeat. A finished craft only counts
-- (Items/CraftQueue.lua's Made); the next recipe waits for the next
-- click. Nothing here asks a craft from a finish, a timer or a redraw.
-- Stops are the queue's (Q.Blocker / Q.WHY): combat, moving, the
-- station, the bags, the reagents, a second click on Stop, an
-- interrupt, the window closing, the bar closing.
--
-- The run and its stop reasons are Items/CraftQueue.lua's; the
-- progress text while a craft is going is Items/CraftProgress.lua's
-- (ns.use("craftProgress")). The finish and stop lines the bar
-- shows are this file's own (B.NextLine / B.StopLine), and they run
-- ahead of the player (owner's guidance rule, 2026-12-02): a finish
-- names what can be made next, a stop names the reason and what is
-- still to make -- neither repeats what was already made. This file
-- owns the rows, the counts the player set, the All state, and the
-- clicks.
--
--   CraftBar.Covered(reagents, have) -> n | nil   pure: crafts the bags
--     cover, the scarcest reagent deciding; nil when a reagent or a
--     count was not read (never guessed)
--   CraftBar.List(recipes, coveredOf, counts) -> rows   pure: the rows
--     that stand — learned recipes coveredOf reads at 1 or more, each
--     at the count the player set for it (counts[id], capped at the
--     covered count, floored at 0, marked set) or the covered count
--     when they have not set one
--     row = { id, name, count, max, covered, set }
--   CraftBar.Picks(rows) -> picks                 pure: the rows ticked
--     above zero, as CraftQueue.New takes them
--   CraftBar.Chosen(rows, all) -> picks           pure: what Create all
--     makes — Picks when all is true; only the set rows above zero
--     when it is not
--   CraftBar.NextLine(rows) -> line               pure: the line when
--     a run finishes — what can be made next (see B.NextLine)
--   CraftBar.StopLine(q, why, detail) -> line     pure: the line when
--     a run stops — the queue's reason, then what is still to make
--   CraftBar.View(model) -> a kit window spec     pure
--   CraftBar.Plain(model) -> the plain panel's rows   pure
--     model = { prof, line, going, waiting, all, canCreate, smelt,
--       rows, onStart, onStop, onSmelt, onAll, and onCount on each row }
--   CraftBar.Declare(k) -> api
--
-- Smelt all stands on the Mining window only (CraftQueue.SMELTS): one
-- click ticks every smelt the bags cover (Q.MakeAll) and starts the
-- first, under the same contract.
--
-- Not seen in game: where the bar stands, and the game's repeat itself.

ns.CraftBar = {}
local B = ns.CraftBar

B.NAME = "craftBar"
B.ID = "CraftBar"
B.WIDTH = 320
B.DEFAULT_POINT = { "TOPLEFT", "TOPLEFT", 408, -560 }
B.CREATE_ALL = "Create all"
B.CREATE_NEXT = "Create next"
B.STOP = "Stop"
B.SMELT = "Smelt all"
B.ALL = "All"
B.ALL_ON = "All: on"
B.ALL_OFF = "All: off"
B.TITLE = "%s: %s"
B.TITLE_PLAIN = "%s: crafting"

local function whole(n)
    return type(n) == "number" and n == n and n >= 1 and n < math.huge and n == math.floor(n)
end

local function text(v)
    return type(v) == "string" and v ~= ""
end

local function title()
    local id = ns.id
    if type(id) == "table" and type(id.title) == "string" then return id.title end
    return "The add-on"
end

local function noop() end

local function orNoop(f)
    if type(f) == "function" then return f end
    return noop
end

local function rowName(r)
    if type(r) == "table" and text(r.name) then return r.name end
    if type(r) == "table" then return "recipe " .. tostring(r.id) end
    return "recipe"
end

function B.Covered(reagents, have)
    if type(reagents) ~= "table" or #reagents == 0 then return nil end
    if type(have) ~= "function" then return nil end
    local n
    for _, r in ipairs(reagents) do
        if type(r) ~= "table" or not whole(r.count) then return nil end
        local held = have(r.item)
        if type(held) ~= "number" or held ~= held or held < 0 or held == math.huge then return nil end
        local can = math.floor(held / r.count)
        if n == nil or can < n then n = can end
    end
    return n
end

-- The rows that stand: a learned recipe the covered read puts at one
-- or more. A recipe covered at 0, or not read, is not listed (owner,
-- 2026-12-02: "I'm not sure why all of these things that have zero on
-- them are in this list"). A count the player set for a recipe that
-- leaves the list is kept, and stands again if the recipe returns.
function B.List(recipes, coveredOf, counts)
    local out = {}
    if type(recipes) ~= "table" or type(coveredOf) ~= "function" then return out end
    if type(counts) ~= "table" then counts = {} end
    for _, r in ipairs(recipes) do
        if type(r) == "table" and r.learned == true and type(r.id) == "number" then
            local covered = coveredOf(r.id)
            if type(covered) == "number" and covered == covered and covered >= 1 and covered < math.huge then
                covered = math.floor(covered)
                local value = covered
                if type(counts[r.id]) == "number" then value = math.floor(counts[r.id]) end
                if value > covered then value = covered end
                if value < 0 then value = 0 end
                out[#out + 1] = { id = r.id, name = r.name, count = value, max = covered,
                    covered = covered, set = counts[r.id] ~= nil }
            end
        end
    end
    return out
end

function B.Picks(rows)
    local picks = {}
    if type(rows) ~= "table" then return picks end
    for _, r in ipairs(rows) do
        if type(r) == "table" and type(r.id) == "number" and whole(r.count) then
            picks[#picks + 1] = { id = r.id, name = r.name, count = math.min(r.count, ns.CraftQueue.MAX) }
        end
    end
    return picks
end

-- What Create all makes: with All on, every listed row ticked above
-- zero; with All off, only the rows whose stepper the player set (a
-- row set to zero is out either way).
function B.Chosen(rows, all)
    if all == true then return B.Picks(rows) end
    local picks = {}
    if type(rows) ~= "table" then return picks end
    for _, r in ipairs(rows) do
        if type(r) == "table" and r.set == true and type(r.id) == "number" and whole(r.count) then
            picks[#picks + 1] = { id = r.id, name = r.name, count = math.min(r.count, ns.CraftQueue.MAX) }
        end
    end
    return picks
end

-- The line the bar shows when a run finishes: what can be made
-- next, never what was made (owner's guidance rule, 2026-12-02:
-- guidance runs ahead of the player; what he made is in his bags
-- for him to see). The first row still ticked above zero leads;
-- when every row stands at zero, the first row names what the bags
-- cover for it; when no row stands, nothing more can be made.
function B.NextLine(rows)
    if type(rows) ~= "table" then rows = {} end
    local pick
    for _, r in ipairs(rows) do
        if type(r) == "table" and type(r.count) == "number" and r.count > 0 then
            pick = r
            break
        end
    end
    if pick == nil then
        for _, r in ipairs(rows) do
            if type(r) == "table" then
                pick = r
                break
            end
        end
    end
    if pick == nil then
        return "Nothing more can be made from your bags right now."
    end
    local n = pick.count
    if type(n) ~= "number" or n <= 0 then n = pick.covered end
    if type(n) ~= "number" then n = 0 end
    local name = pick.name
    if type(name) ~= "string" then name = "recipe " .. tostring(pick.id) end
    return "You can make now: " .. name .. " x" .. n .. "."
end

-- The line the bar shows when a run stops: the queue's reason for
-- the stop (what to fix or get: the missing reagent, the station,
-- the full bags), then what the recipe whose turn it was still has
-- to make -- never the count already made (same rule). The reason's
-- words are CraftQueue's WHY, filled in as its StopLine fills them;
-- only the tail differs.
function B.StopLine(q, why, detail)
    local Q = ns.CraftQueue
    local reason
    if type(Q) == "table" and type(Q.WHY) == "table" then reason = Q.WHY[why] end
    if type(reason) ~= "string" then reason = tostring(why) end
    if why == "missing" then
        local item = detail
        if type(item) ~= "string" then item = "a reagent" end
        reason = string.format(reason, item)
    elseif why == "station" then
        if type(detail) == "string" and detail ~= "" then reason = detail end
    end
    local row
    if type(q) == "table" and type(q.rows) == "table" and type(Q) == "table"
        and type(Q.Current) == "function" then
        row = Q.Current(q)
    end
    if type(row) == "table" then
        local left = 0
        if type(row.count) == "number" and type(row.made) == "number" then
            left = row.count - row.made
        end
        if left > 0 then
            local name = row.name
            if type(name) ~= "string" then name = "recipe " .. tostring(row.id) end
            return "Stopped: " .. reason .. ". Still to make: " .. name .. " x" .. left .. "."
        end
    end
    return "Stopped: " .. reason .. "."
end

function B.View(model)
    if type(model) ~= "table" then model = {} end
    local children = {}
    local going = model.going == true
    if text(model.line) then
        children[#children + 1] = { kind = "line", key = "status", text = model.line, wrap = true }
    end
    if going then
        if model.waiting == true then
            children[#children + 1] = { kind = "button", key = "start", text = B.CREATE_NEXT,
                onClick = orNoop(model.onStart) }
        end
        children[#children + 1] = { kind = "button", key = "stop", text = B.STOP,
            onClick = orNoop(model.onStop) }
    else
        children[#children + 1] = { kind = "button", key = "start", text = B.CREATE_ALL,
            onClick = orNoop(model.onStart), enabled = model.canCreate == true }
        children[#children + 1] = { kind = "row", key = "allRow", label = B.ALL,
            control = { kind = "checkbox", key = "allBox", checked = model.all == true,
                onToggle = orNoop(model.onAll) } }
        if model.smelt == true then
            children[#children + 1] = { kind = "button", key = "smelt", text = B.SMELT,
                onClick = orNoop(model.onSmelt) }
        end
    end
    local rows = {}
    if type(model.rows) == "table" then rows = model.rows end
    for _, r in ipairs(rows) do
        children[#children + 1] = { kind = "row", key = "row:" .. tostring(r.id), label = rowName(r),
            enabled = not going,
            control = { kind = "number", key = "count:" .. tostring(r.id), value = r.count,
                min = 0, max = r.max, step = 1, enabled = not going, onChange = orNoop(r.onCount) } }
    end
    local heading
    if text(model.prof) then
        heading = string.format(B.TITLE, title(), model.prof)
    else
        heading = string.format(B.TITLE_PLAIN, title())
    end
    return { id = B.ID, title = heading, width = B.WIDTH, fit = true,
        point = B.DEFAULT_POINT, escape = false, children = children }
end

-- The plain panel's rows for the same model: the same order and the
-- same keys, so its clicks are the bar's own act() either way. The
-- All checkbox is a button that says its state in words.
function B.Plain(model)
    if type(model) ~= "table" then model = {} end
    local out = {}
    local going = model.going == true
    if text(model.line) then out[#out + 1] = { kind = "info", text = model.line } end
    if going then
        if model.waiting == true then
            out[#out + 1] = { kind = "button", key = "start", label = B.CREATE_NEXT }
        end
        out[#out + 1] = { kind = "button", key = "stop", label = B.STOP }
    else
        out[#out + 1] = { kind = "button", key = "start", label = B.CREATE_ALL,
            enabled = model.canCreate == true }
        local allLabel = B.ALL_OFF
        if model.all == true then allLabel = B.ALL_ON end
        out[#out + 1] = { kind = "button", key = "all", label = allLabel }
        if model.smelt == true then
            out[#out + 1] = { kind = "button", key = "smelt", label = B.SMELT }
        end
    end
    local rows = {}
    if type(model.rows) == "table" then rows = model.rows end
    for _, r in ipairs(rows) do
        out[#out + 1] = { kind = "number", key = "count:" .. tostring(r.id), label = rowName(r),
            value = r.count, min = 0, max = r.max, enabled = not going }
    end
    return out
end

-- A schematic's mats ({ [item] = count }) as the queue's reagent list
-- ({ { item, count } }), in item order so every reader sees the same list.
local function reagentsList(mats)
    if type(mats) ~= "table" then return nil end
    local items = {}
    for item in pairs(mats) do items[#items + 1] = item end
    table.sort(items, function(a, b) return tostring(a) < tostring(b) end)
    local out = {}
    for _, item in ipairs(items) do out[#out + 1] = { item = item, count = mats[item] } end
    return out
end

-- Free bag slots from the bags read, as the info bar counts them: only
-- plain bags count; nil when the bags were not read or a plain bag's
-- numbers were not.
local function freeSlots(rows)
    if type(rows) ~= "table" then return nil end
    local free = 0
    for _, r in ipairs(rows) do
        if type(r) == "table" and (r.family == nil or r.family == 0) then
            if type(r.free) ~= "number" or r.free ~= r.free or r.free < 0 or r.free == math.huge then
                return nil
            end
            free = free + math.floor(r.free)
        end
    end
    return free
end

function B.Declare(k)
    local api = {}
    local host, ctx
    local counts = {}       -- [recipe id] = the count the player set
    local recipes = {}      -- the open window's recipes, as read
    local profession        -- the open window's profession id
    local profName          -- and its name, for the bar's title
    local allOn = true      -- the All checkbox: on by default (owner, 2026-12-02)
    local run               -- { q = the CraftQueue run, asked = the row last asked } while one is going
    local line              -- the status line over the rows, or nil

    local function ask(name, ...)
        if type(ctx) ~= "table" then return nil end
        local client = ctx.client
        if type(client) ~= "table" then return nil end
        local f = client[name]
        if type(f) ~= "function" then return nil end
        local ok, a, b = pcall(f, ...)
        if ok then return a, b end
        return nil
    end

    local function progress()
        if type(ctx) == "table" and type(ctx.use) == "function" then
            local ok, cp = pcall(ctx.use, "craftProgress")
            if ok and type(cp) == "table" and type(cp.Current) == "function" then
                local okV, view = pcall(cp.Current)
                if okV and type(view) == "table" and text(view.text) then return view.text end
            end
        end
        return nil
    end

    local function progressStop(why)
        if type(ctx) == "table" and type(ctx.use) == "function" then
            local ok, cp = pcall(ctx.use, "craftProgress")
            if ok and type(cp) == "table" and type(cp.Stop) == "function" then pcall(cp.Stop, why) end
        end
    end

    local function progressBegin(picks)
        if type(ctx) == "table" and type(ctx.use) == "function" then
            local ok, cp = pcall(ctx.use, "craftProgress")
            if ok and type(cp) == "table" and type(cp.Begin) == "function" then pcall(cp.Begin, picks) end
        end
    end

    local function reagentsOf(id)
        local s = ask("recipeSchematic", id)
        if type(s) ~= "table" then return nil end
        return reagentsList(s.mats)
    end

    local function have(item)
        return ask("itemCount", item)
    end

    -- The rows as drawn and as picked: the learned recipes the bags
    -- cover, each with the count the player set, or what the bags
    -- cover when they have not set one (B.List).
    local function buildRows()
        return B.List(recipes, function(id) return B.Covered(reagentsOf(id), have) end, counts)
    end

    local function smelts()
        if profession == nil then return false end
        return ns.CraftQueue.SMELTS[profession] == true
    end

    local draw
    local function drawNow()
        if host then draw() end
    end

    local function stopRun(why, detail)
        if not run then return end
        local q = run.q
        run = nil
        ask("stopCraftRepeat")
        progressStop(why)
        line = B.StopLine(q, why, detail)
        drawNow()
    end

    local function finishRun()
        if not run then return end
        run = nil
        line = B.NextLine(buildRows())
        drawNow()
    end

    -- The one place the craft call is asked: from the click, for the
    -- row whose turn it is. A stop the queue names ends the run before
    -- anything is asked.
    local function askCurrent()
        local Q = ns.CraftQueue
        local row = Q.Current(run.q)
        if row == nil then
            finishRun()
            return
        end
        local usable, why = ask("recipeUsable", row.id)
        local reads = {
            combat = ask("inCombat"),
            moving = ask("moving"),
            usable = usable,
            why = why,
            free = freeSlots(ask("bags")),
            reagents = reagentsOf(row.id),
            have = have,
        }
        local stop, detail = Q.Blocker(row, reads)
        if stop ~= nil then
            if stop == "missing" then
                local info = ask("itemInfo", detail)
                if type(info) == "table" and text(info.name) then detail = info.name else detail = nil end
            end
            stopRun(stop, detail)
            return
        end
        local ok, err = ask("craftRecipe", row.id, row.count)
        if ok == true then run.asked = run.q.at end
        if ok ~= true then
            local mapped = "noStart"
            if err == "combat" then mapped = "combat" end
            if err == "noCall" or err == "raised" then mapped = "noCall" end
            stopRun(mapped)
            return
        end
        local said = progress()
        if said ~= nil then line = said else line = Q.Line(run.q) end
        drawNow()
    end

    local function startRun(picks)
        local Q = ns.CraftQueue
        local q = Q.New(picks)
        if #q.rows == 0 then return end
        run = { q = q, asked = 0 }
        progressBegin(picks)
        askCurrent()
    end

    local function act(key, value)
        if type(key) ~= "string" then return end
        if key == "start" then
            if run then
                -- A run between recipes: this click asks the next one.
                -- While a repeat is still going the click asks nothing.
                if run.asked == run.q.at then return end
                askCurrent()
                return
            end
            startRun(B.Chosen(buildRows(), allOn))
            return
        end
        if key == "all" then
            allOn = not allOn
            drawNow()
            return
        end
        if key == "smelt" then
            if run or not smelts() then return end
            local list = {}
            for _, r in ipairs(recipes) do
                if type(r) == "table" and r.learned == true and type(r.id) == "number" then
                    list[#list + 1] = { id = r.id, name = r.name, learned = true }
                end
            end
            local picks = ns.CraftQueue.MakeAll(list, reagentsOf, have)
            local picked = {}
            for _, p in ipairs(picks) do picked[p.id] = p.count end
            for _, r in ipairs(list) do
                local n = picked[r.id]
                if n == nil then n = 0 end
                counts[r.id] = n
            end
            if #picks == 0 then
                drawNow()
                return
            end
            startRun(picks)
            return
        end
        if key == "stop" then
            stopRun("click")
            return
        end
        local id = key:match("^count:(%d+)$")
        if id ~= nil then
            id = tonumber(id)
            if type(value) == "number" and value == value and value >= 0 then
                counts[id] = math.floor(value)
            end
            drawNow()
        end
    end

    draw = function()
        local rows = buildRows()
        local going = run ~= nil
        local waiting = false
        if going then waiting = run.asked ~= run.q.at end
        local showSmelt = false
        if not going then showSmelt = smelts() end
        local model = { prof = profName, line = line, going = going, waiting = waiting,
            all = allOn, rows = rows, smelt = showSmelt,
            canCreate = #B.Chosen(rows, allOn) > 0 }
        model.onStart = function() act("start") end
        model.onStop = function() act("stop") end
        model.onSmelt = function() act("smelt") end
        model.onAll = function(checked)
            allOn = checked == true
            drawNow()
        end
        for _, r in ipairs(rows) do
            local id = r.id
            r.onCount = function(v) act("count:" .. id, v) end
        end
        host.draw(B.View(model), B.Plain(model), act)
    end

    local function readWindow()
        local r = ask("recipes")
        if type(r) == "table" then
            profession = r.profession
            if text(r.name) then profName = r.name else profName = nil end
            if type(r.recipes) == "table" then recipes = r.recipes else recipes = {} end
        else
            profession = nil
            profName = nil
            recipes = {}
        end
    end

    function api.shown()
        if host == nil then return false end
        return host.shown() == true
    end

    k:Module({
        name = B.NAME,
        needs = { "client", "bus" },
        provides = { Shown = api.shown },
        start = function(c)
            ctx = c
            local client = c.client

            c.bus:on(B.NAME, "TRADE_SKILL_SHOW", function()
                readWindow()
                run = nil
                line = nil
                drawNow()
                if host then host.show(true) end
            end)
            c.bus:on(B.NAME, "TRADE_SKILL_LIST_UPDATE", function()
                if not api.shown() then return end
                readWindow()
                drawNow()
            end)
            c.bus:on(B.NAME, "TRADE_SKILL_CLOSE", function()
                stopRun("window")
                if host then host.show(false) end
            end)
            -- A finished craft only counts; it never asks the next one.
            c.bus:on(B.NAME, "UNIT_SPELLCAST_SUCCEEDED", function(unit, _, id)
                if not run or unit ~= "player" then return end
                local row = ns.CraftQueue.Current(run.q)
                if row == nil or row.id ~= id then return end
                if ns.CraftQueue.Made(run.q) then
                    finishRun()
                    return
                end
                local said = progress()
                if said ~= nil then line = said else line = ns.CraftQueue.Line(run.q) end
                drawNow()
            end)
            c.bus:on(B.NAME, "UNIT_SPELLCAST_INTERRUPTED", function(unit, _, id)
                if not run or unit ~= "player" then return end
                local row = ns.CraftQueue.Current(run.q)
                if row == nil or row.id ~= id then return end
                stopRun("interrupted")
            end)
            c.bus:on(B.NAME, "PLAYER_REGEN_DISABLED", function()
                if run then stopRun("combat") end
            end)

            local id = k.id or ns.id
            local panel
            if type(client.rowPanel) == "function" then
                panel = client.rowPanel({ name = id.framePrefix .. "CraftBar", width = B.WIDTH, height = 80 })
            end
            if panel then
                panel.show(false)
                panel.place(B.DEFAULT_POINT)
                panel.onClose(function()
                    stopRun("closed")
                end)
            end
            host = ns.KitHost.New(k, client, { name = id.framePrefix .. "CraftBarKit", panel = panel,
                place = function() return B.DEFAULT_POINT end,
                onClose = function() stopRun("closed") end })
        end,
        stop = function()
            run = nil
            ctx = nil
            if host then host.show(false) end
        end,
    })
    return api
end

ns.craftBar = B.Declare(ns)
