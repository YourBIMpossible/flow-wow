local _, ns = ...

-- Deals panel (E-38): what the Deals tab on the auction house window
-- lists — this session's deals from Items/Trader.lua (api.deals(), the
-- larger gain first), one row a deal: the item's name and how many, what
-- it costs and the gain, with the data's own advice (Trader.TipLines)
-- as smaller lines under it. Before any deal, one line says what will
-- be listed; its "half" is Trader.DEAL's, read from the constant.
--
-- LOOK ONLY: the panel lists. Clicking a row does nothing; the player
-- acts on a deal in Blizzard's own search, as with the tooltip line.
-- Nothing here buys, bids or posts.
--
--   DealsPanel.Parts(deals, coin[, lastAt, now]) -> kit parts (pure)
--   DealsPanel.EmptyText([lastAt, now]) -> the no-deals line
--   DealsPanel.LastAgo(lastAt, now) -> "5 min", or nil
--
-- lastAt/now: Flow's deals note says when its prices were last read
-- ("No deals in the last read (X ago)"). Z-Flow reads nothing itself;
-- the trader judges the player's own searches as they come, so the
-- honest time is the last judged search. That read is the trader
-- module's LastAt (the trader's api.lastAt: the client.clock() time,
-- in seconds, of the last judged search this session, or nil when no
-- search has been judged) — NOT in the trader yet. Parts reads it the
-- way it reads Deals, pcall and all, and while the trader gives no
-- such read the panel's words are exactly today's: no line is drawn
-- from a time that was not given.
--   DealsPanel.Declare(k) -> api   (api.parts(), api.on(), api.open(), api.follow())
--   ns.use(DealsPanel.NAME) -> { Parts, On, Open }
--     Parts: the panel's parts now, or nil while the trader's switch
--     (trader.off) says nothing — the tab is not shown then.
--     On: whether the tab is shown at all; it follows the trader.
--
-- On the auction house: a Deals button on AuctionFrame, the "deals" row of
-- UI/WindowButtons.lua (setting buttons.deals, hidden while trader.off is
-- set; it calls Open). Not a
-- real tab: Blizzard's tab code (PanelTemplates_SetNumTabs and the tab
-- click) runs over AuctionFrame's own tabs and panels by number, and an
-- added tab would be in that loop. The click opens the Deals window (a
-- kit window at a screen point beside where the auction frame stands) filled from Parts(); it is filled
-- again on each click and each time the auction house opens. Trader has
-- no deals-changed signal, so an open window is not refilled between.
--
-- Reads: the trader module through ctx.use, the trader.off setting.
-- Not tested in game.
local DP = {}
ns.DealsPanel = DP

DP.NAME = "dealsPanel"
DP.ID = "dealsPanel"
DP.HEADER = "Deals"
DP.WIDTH, DP.HEIGHT = 320, 360
-- A point on the screen (client.kitWindow places against UIParent, not
-- against another frame): from the left edge, past where AuctionFrame
-- usually stands, so the window opens beside it. Not tied to AuctionFrame;
-- the player can move it, as any kit window.
DP.POINT = { "TOPLEFT", "TOPLEFT", 860, -104 }

-- Items/Trader.lua loads after this file, so the trader's table is read
-- when a function runs, never at load.
local function trader() return ns.Trader end

local function whole(v)
    return type(v) == "number" and v == v and v >= 0 and v ~= math.huge and v == math.floor(v)
end

-- How long ago the last judged search was, in PriceChart.Span's words;
-- nil when either time is not a number or the clock stands behind the
-- read — the age is left out then, never guessed.
function DP.LastAgo(lastAt, now)
    if type(lastAt) ~= "number" or type(now) ~= "number" then return nil end
    if now < lastAt then return nil end
    return ns.PriceChart.Span(now - lastAt)
end

-- The no-deals line. The share is Trader.DEAL's own: at 0.5 it reads
-- "half", as the design agreed; any other value reads as a percent, so
-- the line follows the constant, not a copy of the number. With a last
-- search time, the line says when it was; without one, today's words.
function DP.EmptyText(lastAt, now)
    local share
    if trader().DEAL == 0.5 then
        share = "half its usual price"
    else
        share = string.format("%d%% of its usual price", math.floor(trader().DEAL * 100 + 0.5))
    end
    local ago = DP.LastAgo(lastAt, now)
    if ago then
        return "No deals yet. Your last search was " .. ago .. " ago, and anything priced at "
            .. share .. " or less will be listed here."
    end
    return "No deals yet. Search the auction house, and anything priced at "
        .. share .. " or less will be listed here."
end

-- One session's deals as kit parts, in the order given (the trader's
-- api deals are already the larger gain first). coin: copper -> text,
-- the same function the trader's advice takes. With a last search
-- time, a note over the rows says when it was.
function DP.Parts(deals, coin, lastAt, now)
    if type(coin) ~= "function" then coin = ns.Prices.Coin end
    if type(deals) ~= "table" or #deals == 0 then
        -- Overflow audit: the panel is DP.WIDTH (320) wide and these
        -- prose lines run to 100+ letters; a line that does not wrap
        -- paints them past the window's edge. Prose wraps; the row
        -- grows. (The deal rows themselves carry a sub and cannot
        -- wrap; their names fit the pane, see the audit.)
        return { { kind = "line", key = "empty", text = DP.EmptyText(lastAt, now), wrap = true } }
    end
    local kids = {}
    local ago = DP.LastAgo(lastAt, now)
    if ago then
        kids[#kids + 1] = { kind = "line", key = "lastread", wrap = true,
            text = "From your searches this session; the last was " .. ago .. " ago." }
    end
    for i, row in ipairs(deals) do
        local name = row.name
        if type(name) ~= "string" or name == "" then name = "item " .. tostring(row.id) end
        local text = name
        if whole(row.qty) and row.qty > 1 then text = name .. " x" .. row.qty end
        local line = { kind = "line", key = "deal" .. i, text = text }
        local sub = {}
        if type(row.cost) == "number" then sub[#sub + 1] = "Costs " .. coin(row.cost) end
        if type(row.gain) == "number" then sub[#sub + 1] = "gain " .. coin(row.gain) end
        if #sub > 0 then line.sub = table.concat(sub, " · ") end
        -- A vendor deal's gain is certain (Trader.COLOUR paints it
        -- green); a resell deal's is a guess, and keeps no tone.
        if row.kind == "vendor" then line.tone = "good" end
        kids[#kids + 1] = line
        local tips = trader().TipLines(row, coin)
        if type(tips) == "table" then
            for j, tip in ipairs(tips) do
                kids[#kids + 1] = { kind = "line", key = "deal" .. i .. "tip" .. j, text = tip, wrap = true }
            end
        end
    end
    return kids
end

function DP.Declare(k)
    local api = {}
    local ctx

    -- The trader's own switch, read as the trader reads it: the tab is
    -- shown unless "trader.off" is set.
    function api.on()
        if not ctx then return false end
        return ctx.settings:get(trader().SETTING) ~= true
    end

    function api.parts()
        if not api.on() then return nil end
        local deals, lastAt = nil, nil
        local ok, mod = pcall(ctx.use, trader().NAME)
        if ok and type(mod) == "table" then
            if type(mod.Deals) == "function" then
                local fine, list = pcall(mod.Deals)
                if fine then deals = list end
            end
            -- The trader's last-search read, when it gives one (see
            -- the head note): absent today, and the parts are then
            -- exactly what they were before it was asked for.
            if type(mod.LastAt) == "function" then
                local fine, at = pcall(mod.LastAt)
                if fine then lastAt = at end
            end
        end
        local now = nil
        if ctx.client and type(ctx.client.clock) == "function" then
            local fine, t = pcall(ctx.client.clock)
            if fine then now = t end
        end
        return DP.Parts(deals, ns.Prices.Coin, lastAt, now)
    end

    local handle

    local function window(kids)
        local cl = ctx and ctx.client
        if not cl or type(cl.kitWindow) ~= "function" then return end
        local id = k.id or ns.id
        local tree, why = ns.Kit.Window({ id = DP.ID, title = tostring(id.title) .. ": " .. DP.HEADER,
            children = kids, width = DP.WIDTH, height = DP.HEIGHT, point = DP.POINT })
        if not tree then
            k.problems:add(DP.NAME, "tree", tostring(why))
            return
        end
        if handle then
            handle.update(tree)
        else
            handle = cl.kitWindow(DP.ID, tree, {
                name = tostring(id.framePrefix) .. "Deals",
                point = DP.POINT, width = DP.WIDTH, height = DP.HEIGHT,
                failed = function(err) k.problems:add(DP.NAME, "draw", tostring(err)) end,
            })
            if not handle then
                k.problems:add(DP.NAME, "window", "the client could not draw the window")
                return
            end
        end
        handle.show(true)
    end

    -- Opens (or refills) the Deals window. True when it was drawn.
    function api.open()
        local kids = api.parts()
        if not kids then return false end
        window(kids)
        return handle ~= nil
    end

    -- The trader off: an open Deals window is closed (the button itself
    -- follows the trader through its WindowButtons row's offWhen).
    local function follow()
        if not ctx then return end
        if not api.on() and handle and handle.shown() then handle.close() end
    end
    function api.follow() follow() end

    k:Module({
        name = DP.NAME,
        needs = { "settings", "client", "bus" },
        provides = {
            Parts = function() return api.parts() end,
            On = function() return api.on() end,
            Open = function() return api.open() end,
        },
        start = function(c)
            ctx = c
            follow()
            ctx.bus:on(DP.NAME, "AUCTION_HOUSE_SHOW", function()
                follow()
                if handle and handle.shown() then api.open() end
            end)
            ctx.bus:on(DP.NAME, "AUCTION_HOUSE_CLOSED", function()
                if handle and handle.shown() then handle.close() end
            end)
        end,
        stop = function()
            if handle and handle.shown() then handle.close() end
            ctx = nil
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.dealsPanel = DP.Declare(ns)
