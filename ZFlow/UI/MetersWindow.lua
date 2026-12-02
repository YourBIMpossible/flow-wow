local _, ns = ...

-- FLOW-PARITY D-33, the window: Rotation/Meters.lua has the data (the
-- game's own threat and damage-meter reads, through Core/Client.lua's
-- c.groupThreat and c.damageMeter) and sorts it with its pure core, but
-- says it by the word only; its file says the Flow Meters window is
-- Muse's. This is that window: the same two lists and the same rows
-- (the top two and you, by Meters.Rows), each readable row a line over
-- a bar of its share of the list's biggest value, in the kit's window.
--
-- Look only: it reads the two lists and draws them. It counts nothing
-- itself, saves nothing, and changes nothing in the game. A value the
-- game hides in a fight is said as hidden and carries no bar; a read
-- this client does not give is said in the meters' own words, never as
-- an empty list. While the window stands open it refills on a tick, so
-- the lists move as the fight does; it opens from the arrow menu's
-- Flow windows (the "Meters" row) and nowhere else.
--
--   MetersWindow.Parts(threat, dps, show) -> kit parts (pure)
--     threat / dps: the reads' entry lists ({ name, value, me, hidden }),
--     or nil when the client gives no such read. show: Meters.Show's
--     answer for now (in a group, or a training dummy as the target).
--   MetersWindow.Declare(k) -> api (api.Open, api.Close, api.Shown, api.Parts)
--   ns.use("metersWindow") -> { Open, Close, Shown, Parts }
local MW = {}
ns.MetersWindow = MW

MW.NAME = "metersWindow"
MW.ID = "metersWindow"
MW.HEADER = "Meters"
MW.WIDTH, MW.HEIGHT = 320, 320
MW.POINT = { "CENTER", "CENTER", 0, 0 }
MW.EVERY = 2     -- seconds between refills while the window stands open

local function meters() return ns.Meters end

-- A readable amount in short, in the meters' own form (Rotation/
-- Meters.lua's amount, which is local there): "56", "1.2k", "34k",
-- "1.2m". Only ever called on a value already known readable.
local function amount(v)
    if v >= 1e6 then return string.format("%.1fm", v / 1e6) end
    if v >= 1e4 then return string.format("%.0fk", v / 1e3) end
    if v >= 1e3 then return string.format("%.1fk", v / 1e3) end
    return string.format("%.0f", v)
end

local function readable(e)
    return type(e) == "table" and e.hidden ~= true and type(e.value) == "number" and e.value == e.value
end

-- A row's name as it may be said (the meters' nameOf, in our own code):
-- a hidden row's name goes through tostring under pcall, as a secret
-- may refuse string.format; anything unusable is the meters' "?".
local function nameOf(e)
    if e.hidden == true then
        local ok, text = pcall(tostring, e.name)
        if ok and type(text) == "string" then return text end
        return meters().UNNAMED
    end
    if type(e.name) == "string" and e.name ~= "" then return e.name end
    return meters().UNNAMED
end

local function listParts(kids, key, head, entries, readWord, emptyText)
    local M = meters()
    kids[#kids + 1] = { kind = "section", key = key .. "Head", text = head }
    if type(entries) ~= "table" then
        kids[#kids + 1] = { kind = "line", key = key .. "None", text = M.NO_READ:format(readWord) }
        return
    end
    local rows = M.Rows(entries, M.ROWS)
    if #rows == 0 then
        kids[#kids + 1] = { kind = "line", key = key .. "None", text = emptyText }
        return
    end
    local top = nil
    for _, e in ipairs(rows) do
        if readable(e) then
            if top == nil or e.value > top then top = e.value end
        end
    end
    if top == nil or top <= 0 then top = 1 end
    for i, e in ipairs(rows) do
        local name = nameOf(e)
        if e.me then name = name .. M.YOU end
        if e.hidden == true then
            kids[#kids + 1] = { kind = "line", key = key .. i, text = name, right = M.HIDDEN }
        else
            kids[#kids + 1] = { kind = "stack", key = key .. i, children = {
                { kind = "line", text = name },
                { kind = "bar", text = amount(e.value), value = e.value, max = top },
            } }
        end
    end
end

function MW.Parts(threat, dps, show)
    local M = meters()
    if show ~= true then
        return { { kind = "line", key = "notshown", text = M.NOT_SHOWN } }
    end
    local kids = {}
    listParts(kids, "threat", M.THREAT, threat, M.READ_WORDS.groupThreat, M.EMPTY_FOR.groupThreat)
    listParts(kids, "dps", M.DPS, dps, M.READ_WORDS.damageMeter, M.EMPTY_FOR.damageMeter)
    return kids
end

function MW.Declare(k)
    local api = {}
    local ctx
    local handle

    local function client()
        if ctx and ctx.client then return ctx.client end
        return nil
    end

    -- The meters' own guarded ask: (the read exists, its answer). An
    -- answer of nil is the read missing or failed, as the word reads it.
    local function ask(name)
        local c = client()
        if type(c) ~= "table" or type(c[name]) ~= "function" then return false, nil end
        local ok, v = pcall(c[name])
        if not ok then return true, nil end
        return true, v
    end

    function api.Parts()
        if not ctx then return nil end
        local _, inGroup = ask("grouped")
        local _, target = ask("targetName")
        if meters().Show(inGroup == true, target) ~= true then
            return MW.Parts(nil, nil, false)
        end
        local _, threat = ask("groupThreat")
        local _, dps = ask("damageMeter")
        return MW.Parts(threat, dps, true)
    end

    local function window(kids)
        local cl = client()
        if not cl or type(cl.kitWindow) ~= "function" then return end
        local id = k.id or ns.id
        local tree, why = ns.Kit.Window({ id = MW.ID, title = tostring(id.title) .. ": " .. MW.HEADER,
            children = kids, width = MW.WIDTH, height = MW.HEIGHT, point = MW.POINT })
        if not tree then
            k.problems:add(MW.NAME, "tree", tostring(why))
            return
        end
        if handle then
            handle.update(tree)
        else
            handle = cl.kitWindow(MW.ID, tree, {
                name = tostring(id.framePrefix) .. "Meters",
                point = MW.POINT, width = MW.WIDTH, height = MW.HEIGHT,
                failed = function(err) k.problems:add(MW.NAME, "draw", tostring(err)) end,
            })
            if not handle then
                k.problems:add(MW.NAME, "window", "the client could not draw the window")
                return
            end
        end
        handle.show(true)
    end

    function api.Open()
        local kids = api.Parts()
        if not kids then return false end
        window(kids)
        return handle ~= nil
    end

    function api.Close()
        if handle and type(handle.close) == "function" then handle.close() end
    end

    function api.Shown()
        if handle and type(handle.shown) == "function" then return handle.shown() == true end
        return false
    end

    local function refill()
        if not ctx or not api.Shown() then return end
        local kids = api.Parts()
        if kids then window(kids) end
    end

    k:Module({
        name = MW.NAME,
        needs = { "client" },
        provides = {
            Open = function() return api.Open() end,
            Close = function() api.Close() end,
            Shown = function() return api.Shown() end,
            Parts = function() return api.Parts() end,
        },
        ticks = { { every = MW.EVERY, when = "always", run = refill } },
        start = function(c) ctx = c end,
        stop = function() ctx = nil end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.metersWindow = MW.Declare(ns)
