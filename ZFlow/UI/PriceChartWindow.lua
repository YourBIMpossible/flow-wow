local _, ns = ...

-- FLOW-PARITY E-41, the window: Items/PriceChart.lua is the data half
-- (the points, the axis, the placing, the words) and Items/AuctionLog.lua
-- keeps the history itself — per realm and faction, each item's cheapest
-- buyout for one at each of the player's own auction searches, up to 48
-- looks. This is the window that data was kept for, as legacy Flow's
-- Modules/Items/PriceChart.lua drew it: the item's price over time.
--
-- The kit has no line-drawing part, so the chart stands as one bar a
-- look, oldest first, each bar's fill the price on the data half's own
-- axis scale, with the time labels under it. It does not pretend to be
-- the line the original drew: a kit plot part is named as a need in the
-- handover. A history longer than the bar cap is thinned evenly, the
-- first and last looks always kept, and the thinning is said in the
-- window, never done silently.
--
-- Doors: the chart word (<slash> chart, then shift-click the item into
-- the line, or type its item number); the arrow menu's Flow windows
-- (reopens the last item, or says none is chosen); and Alt + click an
-- item, through the client's c.onModifiedItemClick (in the build,
-- with its fake and its CaptureCoverage line), registered only while
-- that call exists.
-- The Alt + click follows the setting Items/AuctionLog.lua already
-- declares (items.chartClick). Look only: nothing here buys, bids,
-- posts or searches; it only reads the history the player's own
-- searches already kept.
--
--   PriceChartWindow.Parts(name, points, now[, date]) -> kit parts (pure)
--     date: a date(fmt, at) function when the client gives one (for the
--     calendar stamps of PriceChart.Stamp); without one the labels say
--     how long ago each look was, in PriceChart.Span's words.
--   PriceChartWindow.Thin(points, max) -> points, thinned (pure)
--   PriceChartWindow.ClickId(arg) -> itemID | nil   a link or a number
--   PriceChartWindow.LinkName(arg) -> the link's [name], or nil
--   PriceChartWindow.Declare(k, diag) -> api (api.Show(id, name), api.Open)
--   ns.use("priceChartWindow") -> { Open, Show }
local PW = {}
ns.PriceChartWindow = PW

PW.NAME = "priceChartWindow"
PW.ID = "priceChartWindow"
PW.HEADER = "Prices"
PW.WIDTH, PW.HEIGHT = 340, 400
PW.POINT = { "CENTER", "CENTER", 0, 0 }
PW.MAX_BARS = 14     -- the most looks drawn as bars at once
PW.WORD = "chart"
PW.HELP = "an item's auction price history as a chart: shift-click the item into the line, or type its item number"
PW.NO_ITEM = "No item chosen yet. Alt + click an item, or type " .. ns.id.slash .. " chart and shift-click the item into the line."
PW.BAD = ns.id.slash .. " chart: shift-click an item into the line, or type its item number."
PW.THIN = "%d looks; the chart shows %d of them, spread across the whole time."

local PC = ns.PriceChart

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- At most `max` of the points, spread evenly over the whole list, the
-- first and the last always among them. Under the cap: all of them.
function PW.Thin(points, max)
    if type(points) ~= "table" then return {}, false end
    if type(max) ~= "number" or max < 2 then max = PW.MAX_BARS end
    max = math.floor(max)
    local out = {}
    if #points <= max then
        for i, p in ipairs(points) do out[i] = p end
        return out, false
    end
    local n = #points
    for i = 0, max - 1 do
        out[#out + 1] = points[1 + math.floor(i * (n - 1) / (max - 1))]
    end
    return out, true
end

-- One look's time label: the calendar stamp when a date read is given,
-- else how long ago it was. nil when neither can be said.
local function stampOf(at, span, now, date)
    local s = PC.Stamp(at, span, date)
    if s then return s end
    if finite(now) and finite(at) and now >= at then return PC.Span(now - at) .. " ago" end
    return nil
end

function PW.Parts(name, points, now, date)
    if type(points) ~= "table" then points = {} end
    local head, line = PC.Words(name, points, now)
    local kids = {
        { kind = "line", key = "title", text = head },
        { kind = "line", key = "line", text = line },
    }
    if #points == 0 then return kids end
    local shown, thinned = PW.Thin(points, PW.MAX_BARS)
    if thinned then
        kids[#kids + 1] = { kind = "line", key = "thin", text = PW.THIN:format(#points, #shown) }
    end
    local t0, t1, lo, hi = PC.Range(points)
    local _, top = PC.Axis(lo, hi)
    local span = t1 - t0
    for i, p in ipairs(shown) do
        local label = ns.Prices.Coin(p.price)
        local stamp = stampOf(p.at, span, now, date)
        if stamp then label = stamp .. " · " .. label end
        kids[#kids + 1] = { kind = "bar", key = "bar" .. i, text = label, value = p.price, max = top }
    end
    if #points > 1 and t1 > t0 then
        local labels = {}
        for _, tick in ipairs(PC.Ticks(t0, t1, 3)) do
            local s = stampOf(tick.at, span, now, date)
            if s then labels[#labels + 1] = s end
        end
        if #labels > 0 then
            kids[#kids + 1] = { kind = "line", key = "axis", text = table.concat(labels, "  ·  ") }
        end
    end
    return kids
end

function PW.ClickId(arg)
    if type(arg) ~= "string" then return nil end
    local fromLink = arg:match("item:(%d+)")
    if fromLink then return tonumber(fromLink) end
    local bare = arg:match("^%s*(%d+)%s*$")
    if bare then return tonumber(bare) end
    return nil
end

function PW.LinkName(arg)
    if type(arg) ~= "string" then return nil end
    local name = arg:match("%[(.-)%]")
    if type(name) == "string" and name ~= "" then return name end
    return nil
end

function PW.Declare(k, diag)
    local api = {}
    local ctx
    local handle
    local lastId, lastName

    local function now()
        local cl = ctx and ctx.client
        if cl and type(cl.clock) == "function" then
            local ok, t = pcall(cl.clock)
            if ok then return t end
        end
        return nil
    end

    local function dateFn()
        local cl = ctx and ctx.client
        if cl and type(cl.date) == "function" then return cl.date end
        return nil
    end

    -- The kept history for one item, or nil: no look was kept, or the
    -- realm and faction are not known yet (AuctionLog.Read's own rule).
    local function entryFor(id)
        local AL = ns.AuctionLog
        if not ctx or type(AL) ~= "table" or type(AL.Read) ~= "function" then return nil end
        local ok, e = pcall(AL.Read, ctx.store, ctx.client, id)
        if ok then return e end
        return nil
    end

    local function window(kids)
        local cl = ctx and ctx.client
        if not cl or type(cl.kitWindow) ~= "function" then return end
        local id = k.id or ns.id
        local tree, why = ns.Kit.Window({ id = PW.ID, title = tostring(id.title) .. ": " .. PW.HEADER,
            children = kids, width = PW.WIDTH, height = PW.HEIGHT, point = PW.POINT })
        if not tree then
            k.problems:add(PW.NAME, "tree", tostring(why))
            return
        end
        if handle then
            handle.update(tree)
        else
            handle = cl.kitWindow(PW.ID, tree, {
                name = tostring(id.framePrefix) .. "Prices",
                point = PW.POINT, width = PW.WIDTH, height = PW.HEIGHT,
                failed = function(err) k.problems:add(PW.NAME, "draw", tostring(err)) end,
            })
            if not handle then
                k.problems:add(PW.NAME, "window", "the client could not draw the window")
                return
            end
        end
        handle.show(true)
    end

    function api.Show(id, name)
        if not ctx or type(id) ~= "number" then return false end
        lastId, lastName = id, name
        local e = entryFor(id)
        local pts = {}
        if e then pts = PC.Points(e) end
        local shown = name
        if type(shown) ~= "string" or shown == "" then shown = "item " .. tostring(id) end
        window(PW.Parts(shown, pts, now(), dateFn()))
        return handle ~= nil
    end

    -- The Flow windows door: the last item again, or the choosing words.
    function api.Open()
        if lastId then return api.Show(lastId, lastName) end
        window({
            { kind = "line", key = "title", text = PW.HEADER },
            { kind = "line", key = "none", text = PW.NO_ITEM },
        })
        return handle ~= nil
    end

    if diag and type(diag.commands) == "table" then
        diag.commands[PW.WORD] = function(arg)
            local id = PW.ClickId(arg)
            if id then
                api.Show(id, PW.LinkName(arg))
                return
            end
            local cl = ctx and ctx.client
            if cl and type(cl.print) == "function" then
                local idt = k.id or ns.id
                pcall(cl.print, tostring(idt.title) .. ": " .. PW.BAD)
            end
        end
        if type(diag.help) == "table" then diag.help[PW.WORD] = PW.HELP end
    end

    k:Module({
        name = PW.NAME,
        needs = { "client", "store", "settings" },
        provides = {
            Open = function() return api.Open() end,
            Show = function(id, name) return api.Show(id, name) end,
        },
        start = function(c)
            ctx = c
            -- Alt + click an item, through the client's
            -- c.onModifiedItemClick: fn(link, alt, ctrl, shift), three
            -- separate booleans, as the client and its fake both call it.
            -- Registered only while the call exists; without it the word
            -- and the menu door still open the chart, and nothing here
            -- errors or half-works.
            local cl = c.client
            if cl and type(cl.onModifiedItemClick) == "function" then
                pcall(cl.onModifiedItemClick, function(link, alt, ctrl, shift)
                    if not ctx then return end
                    local on = true
                    if ctx.settings and type(ctx.settings.get) == "function" then
                        local okSet, v = pcall(ctx.settings.get, ctx.settings, PC.CLICK_SETTING)
                        if okSet then on = v == true end
                    end
                    local id = PC.IsChartClick(link, alt == true, ctrl == true, shift == true, on)
                    if id then api.Show(id, PW.LinkName(link)) end
                end)
            end
        end,
        stop = function() ctx = nil end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.priceChartWindow = PW.Declare(ns, ns.diag)
