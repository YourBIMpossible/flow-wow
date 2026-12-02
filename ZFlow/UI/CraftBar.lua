local _, ns = ...

-- Craft bar (upstream Flow #34; Z-Flow CF-34 / P-CRAFT, lead sections 226
-- and 234; parity row E-57, the drawing half): a small panel with the
-- profession window, one row per learned recipe of the open profession.
-- A row's count is its tick: above zero, the recipe is picked; the count
-- starts at what the bags cover (held to CraftQueue.MAX) and the player
-- can lower it, or take it to zero to untick.
--
-- The click contract (lead section 234, binding): the client craft call
-- is asked ONLY from the player's click on Start or Smelt all — one
-- recipe per click, with its count as the game's repeat. A finished
-- craft only counts (Items/CraftQueue.lua's Made); the next recipe waits
-- for the next click. Nothing here asks a craft from a finish, a timer
-- or a redraw. Stops are the queue's (Q.Blocker / Q.WHY): combat, moving,
-- the station, the bags, the reagents, a second click on Stop, an
-- interrupt, the window closing, the bar closing.
--
-- The run, its stops and its lines are Items/CraftQueue.lua's; the
-- progress text while a craft is going is Items/CraftProgress.lua's
-- (ns.use("craftProgress")). This file owns the rows, the counts the
-- player set, and the click.
--
--   CraftBar.Covered(reagents, have) -> n | nil   pure: crafts the bags
--     cover, the scarcest reagent deciding; nil when a reagent or a
--     count was not read (never guessed)
--   CraftBar.Picks(rows) -> picks                 pure: the rows ticked
--     above zero, as CraftQueue.New takes them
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
B.WIDTH = 320
B.DEFAULT_POINT = { "TOPLEFT", "TOPLEFT", 408, -560 }
B.START = "Start"
B.STOP = "Stop"
B.SMELT = "Smelt all"

local function whole(n)
    return type(n) == "number" and n == n and n >= 1 and n < math.huge and n == math.floor(n)
end

local function text(v)
    return type(v) == "string" and v ~= ""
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
    local panel, ctx
    local counts = {}       -- [recipe id] = the count the player set
    local recipes = {}      -- the open window's recipes, as read
    local profession        -- the open window's profession id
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

    -- The rows as drawn and as picked: learned recipes only, each with
    -- the count the player set, or what the bags cover when they have
    -- not set one.
    local function buildRows()
        local out = {}
        for _, r in ipairs(recipes) do
            if type(r) == "table" and r.learned == true and type(r.id) == "number" then
                local covered = B.Covered(reagentsOf(r.id), have)
                local most = ns.CraftQueue.MAX
                if covered ~= nil then most = covered end
                local value
                if type(counts[r.id]) == "number" then value = counts[r.id] else value = covered end
                if value == nil then value = 0 end
                if value > most then value = most end
                if value < 0 then value = 0 end
                out[#out + 1] = { id = r.id, name = r.name, count = value, max = most }
            end
        end
        return out
    end

    local function smelts()
        if profession == nil then return false end
        return ns.CraftQueue.SMELTS[profession] == true
    end

    local draw
    local function drawNow()
        if panel then draw() end
    end

    local function stopRun(why, detail)
        if not run then return end
        local q = run.q
        run = nil
        ask("stopCraftRepeat")
        progressStop(why)
        line = ns.CraftQueue.StopLine(q, why, detail)
        drawNow()
    end

    local function finishRun()
        if not run then return end
        local q = run.q
        run = nil
        line = ns.CraftQueue.DoneLine(q)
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
            startRun(B.Picks(buildRows()))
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
        local rows = {}
        if line ~= nil then rows[#rows + 1] = { kind = "info", text = line } end
        local going = run ~= nil
        for _, r in ipairs(buildRows()) do
            rows[#rows + 1] = { kind = "number", key = "count:" .. r.id, label = r.name,
                value = r.count, min = 0, max = r.max, enabled = not going }
        end
        if going then
            if run.asked ~= run.q.at then
                rows[#rows + 1] = { kind = "button", key = "start", label = B.START, enabled = true }
            end
            rows[#rows + 1] = { kind = "button", key = "stop", label = B.STOP, enabled = true }
        else
            local picks = B.Picks(buildRows())
            rows[#rows + 1] = { kind = "button", key = "start", label = B.START, enabled = #picks > 0 }
            if smelts() then
                rows[#rows + 1] = { kind = "button", key = "smelt", label = B.SMELT, enabled = true }
            end
        end
        panel.draw(rows, act)
    end

    local function readWindow()
        local r = ask("recipes")
        if type(r) == "table" then
            profession = r.profession
            if type(r.recipes) == "table" then recipes = r.recipes else recipes = {} end
        else
            profession = nil
            recipes = {}
        end
    end

    function api.shown()
        return panel ~= nil and panel.shown() == true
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
                if panel then panel.show(true) end
            end)
            c.bus:on(B.NAME, "TRADE_SKILL_LIST_UPDATE", function()
                if not api.shown() then return end
                readWindow()
                drawNow()
            end)
            c.bus:on(B.NAME, "TRADE_SKILL_CLOSE", function()
                stopRun("window")
                if panel then panel.show(false) end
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
        end,
        stop = function()
            run = nil
            ctx = nil
            if panel then panel.show(false) end
        end,
    })
    return api
end

ns.craftBar = B.Declare(ns)
