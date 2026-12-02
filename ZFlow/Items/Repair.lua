local _, ns = ...

-- Repair (L6-C, S6): an early warning when gear you wear is worn down, and
-- a guide step to the nearest repair vendor this player's characters have
-- seen, when one is known; otherwise the warning is text only.
--
-- LOOK ONLY. Nothing here repairs, buys, clicks or opens anything: it reads
-- durability and saved places and says what it sees. Repairing stays the
-- player's (auto-repair is a vendor automation decided elsewhere).
--
-- Pure parts (no game reads; plain tables in):
--   w      = Repair.Worst(readings, threshold)  the most worn item, or nil
--   low    = Repair.Low(pct, threshold)         true only for a known share under it
--   vendor = Repair.Vendor(npcs, here)          the repair vendor to go to, or nil
--   step   = Repair.Step(vendor, here)          a guide step, or nil (text only)
--   lines  = Repair.Lines(worst, threshold, vendor)
-- Ported from Flow's Modules/Items/Repair.lua:13-37 (threshold, worst, low)
-- and :57-72 (the words, without Flow's own name and its auto-repair line).
--
--   readings  what client.durability() gives (CLIENT NEED):
--             { [slot] = { cur, max } } for the items you wear that have
--             durability; nil when it was not read
--   w         { pct = 0..1, slot, low = how many are under the threshold }
--   npcs      account "learned.places.npcs": { [name] = { map, x, y,
--             roles = { repair = true }, factions = { [faction] = true }, seen } }
--   here      { position = { map, x, y }, zone = { cont }, faction,
--               mapSize = fn(map) -> { w, h } in yards }; what is not known
--             is left out and not guessed
--   vendor    { name, map, x, y, onMap }
--   step      { label = "Repair at <name>", place = { cont, map, x, y },
--               radius = Repair.NEAR }, the shape Nav/ProfStep gives
--
-- Module: Repair.Declare(k) -> api; api.current() -> { lines, step, worst }
-- while something is low, else nil. One chat line when gear first goes low,
-- in the repair step's words (Repair.STEP) when it gives some;
-- not again until it has been fine in between. Checked on entering the world
-- and on UPDATE_INVENTORY_DURABILITY (CLIENT NEED: the event).
-- Setting: "repair.warnBelow" (number, 0..1, default 0.20): the row is the
-- lead's to add; until it is there the default is used.

local Repair = {}
ns.Repair = Repair

Repair.THRESHOLD = 0.20      -- Flow's Repair.lua:13
Repair.NEAR = 10             -- yards from the vendor that count as there (as N.PROF_NEAR)
Repair.NAME = "repairWarn"
Repair.SETTING = "repair.warnBelow"
-- Docs (warcraft.wiki.gg, Event UPDATE_INVENTORY_DURABILITY): the name matches;
-- it is told nothing. Not tested in game.
Repair.EVENT = "UPDATE_INVENTORY_DURABILITY"
-- The advisor prompt (UI/Advisor.lua: Add(id, text, priority), Remove(id)).
-- Shown while gear is low; a first guess at a priority above routine prompts.
Repair.ADVISOR = "advisor"
Repair.PROMPT_ID = "l6c.repair"
Repair.PROMPT_PRIORITY = 50
-- The repair step (Nav/RepairStep.lua): its Lines() name the nearest repair
-- vendor this character has seen, and are what the chat line and the
-- advisor prompt say. Without it, the warning's own lines.
Repair.STEP = "repairStep"
-- The words when no imported vendor is known. A vendor this character has
-- seen (Nav/ServiceSeen.lua) is named instead by the repair step's lines.
Repair.NO_VENDOR = "Repair at any blacksmith or armor vendor. Ask a city guard for one."

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function share(v)
    return finite(v) and v >= 0 and v <= 1
end

-- A share from 0 to 1. 0 is a real choice: nothing is under it, so the
-- warning is off. Anything that is no share falls back to the default.
local function thresholdOf(threshold)
    if finite(threshold) and threshold >= 0 and threshold <= 1 then return threshold end
    return Repair.THRESHOLD
end

function Repair.Worst(readings, threshold)
    if type(readings) ~= "table" then return nil end
    threshold = thresholdOf(threshold)
    local pct, slot, low
    for s, r in pairs(readings) do
        if type(r) == "table" and finite(r.cur) and finite(r.max) and r.max > 0 and r.cur >= 0 and r.cur <= r.max then
            local p = r.cur / r.max
            low = (low or 0) + (p < threshold and 1 or 0)
            if pct == nil or p < pct or (p == pct and tostring(s) < tostring(slot)) then pct, slot = p, s end
        end
    end
    if pct == nil then return nil end
    return { pct = pct, slot = slot, low = low }
end

function Repair.Low(pct, threshold)
    return finite(pct) and pct < thresholdOf(threshold) or false
end

-- Most recently seen first, then the lowest name; one with a date first.
local function before(a, b)
    if a.seen ~= b.seen then
        if a.seen and b.seen then return a.seen > b.seen end
        return a.seen ~= nil
    end
    return a.name < b.name
end

local function sizeOf(here, map)
    if type(here.mapSize) ~= "function" then return nil end
    local ok, size = pcall(here.mapSize, map)
    if not ok or type(size) ~= "table" then return nil end
    if not (finite(size.w) and finite(size.h) and size.w > 0 and size.h > 0) then return nil end
    return size
end

-- A repair vendor of your faction on your map, the nearest when distance
-- can be told; else the most recently seen one anywhere. nil when none is
-- known, or your faction is not known.
function Repair.Vendor(npcs, here)
    if type(npcs) ~= "table" then return nil end
    here = type(here) == "table" and here or {}
    if type(here.faction) ~= "string" then return nil end
    local list = {}
    for name, e in pairs(npcs) do
        if type(name) == "string" and type(e) == "table" and type(e.roles) == "table" and e.roles.repair == true
            and finite(e.map) and share(e.x) and share(e.y)
            and type(e.factions) == "table" and e.factions[here.faction] == true then
            list[#list + 1] = { name = name, map = e.map, x = e.x, y = e.y, seen = finite(e.seen) and e.seen or nil }
        end
    end
    if #list == 0 then return nil end
    local at = type(here.position) == "table" and here.position or nil
    local onMap = {}
    if at and at.map ~= nil then
        for _, c in ipairs(list) do
            if c.map == at.map then onMap[#onMap + 1] = c end
        end
    end
    local pick, near = nil, #onMap > 0
    local pool = near and onMap or list
    local size = near and finite(at.x) and finite(at.y) and sizeOf(here, at.map) or nil
    local bestD
    for _, c in ipairs(pool) do
        if size then
            local dx, dy = (c.x - at.x) * size.w, (c.y - at.y) * size.h
            local d = dx * dx + dy * dy
            if not pick or d < bestD or (d == bestD and before(c, pick)) then pick, bestD = c, d end
        elseif not pick or before(c, pick) then
            pick = c
        end
    end
    return { name = pick.name, map = pick.map, x = pick.x, y = pick.y, onMap = near }
end

function Repair.Step(vendor, here)
    if type(vendor) ~= "table" or type(vendor.name) ~= "string" then return nil end
    here = type(here) == "table" and here or {}
    local cont
    if vendor.onMap and type(here.zone) == "table" then cont = here.zone.cont end
    local step = { place = { cont = cont, map = vendor.map, x = vendor.x, y = vendor.y }, radius = Repair.NEAR }
    local label = "Repair at " .. vendor.name
    local max = ns.Nav and ns.Nav.Waypoint and ns.Nav.Waypoint.LABEL_MAX or 40
    if #label <= max then step.label = label end
    return step
end

function Repair.Lines(worst, threshold, vendor)
    threshold = thresholdOf(threshold)
    if type(worst) ~= "table" or not Repair.Low(worst.pct, threshold) then return {} end
    local pct = math.floor(worst.pct * 100 + 0.5)
    local more = ""
    if finite(worst.low) and worst.low > 1 then
        more = string.format(" (%d items under %d%%)", worst.low, math.floor(threshold * 100 + 0.5))
    end
    local out = { string.format("Your gear is worn down: one piece is at %d%% durability%s. Repair it before it breaks.", pct, more) }
    if type(vendor) == "table" and type(vendor.name) == "string" then
        out[#out + 1] = "You can repair at " .. vendor.name .. "."
    else
        out[#out + 1] = Repair.NO_VENDOR
    end
    return out
end

-- One read of the client, or nil when it has no such read or it fails.
local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

local function saved(store, scope, path)
    if type(store) ~= "table" or type(store.get) ~= "function" then return nil end
    local ok, v = pcall(store.get, store, scope, path)
    if not ok then return nil end
    return v
end

-- One check -> warning, state. state is "low" (with the warning), "fine"
-- (durability was read and nothing is low) or "unread" (it was not read:
-- that is not "fine", and the caller keeps what it knew).
function Repair.Check(client, store, threshold)
    local readings = ask(client, "durability")
    if type(readings) ~= "table" then return nil, "unread" end
    local worst = Repair.Worst(readings, threshold)
    if not worst or not Repair.Low(worst.pct, threshold) then return nil, "fine" end
    local here = {
        position = ask(client, "position"), zone = ask(client, "zone"), faction = ask(client, "faction"),
        mapSize = function(map) return ask(client, "mapSize", map) end,
    }
    local vendor = Repair.Vendor(saved(store, "account", "learned.places.npcs"), here)
    return { worst = worst, lines = Repair.Lines(worst, threshold, vendor), step = Repair.Step(vendor, here) }, "low"
end

function Repair.Declare(k)
    local api = {}
    local current, warned = nil, false
    local prompted = nil      -- the text last given to the advisor, or nil
    function api.current() return current end
    k:Module({
        name = Repair.NAME,
        needs = { "client", "store", "bus", "settings" },
        provides = { Current = api.current },
        start = function(ctx)
            -- The advisor panel (UI/Advisor.lua), looked up each time and
            -- never needed: without it, or when it refuses or raises, the
            -- warning works as before.
            local function prompt(text)
                local ok, advisor = pcall(ctx.use, Repair.ADVISOR)
                if not ok or type(advisor) ~= "table" then return end
                if text then
                    if type(advisor.Add) == "function" then
                        pcall(advisor.Add, Repair.PROMPT_ID, text, Repair.PROMPT_PRIORITY)
                    end
                elseif type(advisor.Remove) == "function" then
                    pcall(advisor.Remove, Repair.PROMPT_ID)
                end
            end
            -- What is said while gear is low: the repair step's lines when
            -- it gives some (it reads `current`, so this runs after that is
            -- set), else the warning's own. nil when nothing is low.
            local function words(warning)
                if not warning then return nil end
                local ok, step = pcall(ctx.use, Repair.STEP)
                if ok and type(step) == "table" and type(step.Lines) == "function" then
                    local okL, lines = pcall(step.Lines)
                    if okL and type(lines) == "table" and #lines > 0 then return table.concat(lines, " ") end
                end
                return table.concat(warning.lines, " ")
            end
            local function check()
                local warning, state = Repair.Check(ctx.client, ctx.store, ctx.settings:get(Repair.SETTING))
                -- Not read: neither low nor fine. What was known stays.
                if state == "unread" then return end
                current = warning
                -- Only on a change of what is said: a prompt is not re-added
                -- on every durability event, and nothing is removed that was
                -- never added.
                local text = words(warning)
                if text ~= prompted then
                    prompted = text
                    prompt(text)
                end
                if current and not warned then
                    warned = true
                    local id = k.id or ns.id
                    ctx.client.print(id.title .. ": " .. text)
                elseif not current then
                    warned = false
                end
            end
            ctx.bus:on(Repair.NAME, "PLAYER_ENTERING_WORLD", check)
            ctx.bus:on(Repair.NAME, Repair.EVENT, check)
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.repair = Repair.Declare(ns)
