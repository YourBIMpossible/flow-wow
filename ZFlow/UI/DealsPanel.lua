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
--   DealsPanel.Parts(deals, coin) -> kit parts (pure)
--   DealsPanel.EmptyText() -> the no-deals line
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

-- The no-deals line. The share is Trader.DEAL's own: at 0.5 it reads
-- "half", as the design agreed; any other value reads as a percent, so
-- the line follows the constant, not a copy of the number.
local function share()
    if trader().DEAL == 0.5 then return "half its usual price" end
    return string.format("%d%% of its usual price", math.floor(trader().DEAL * 100 + 0.5))
end

function DP.EmptyText()
    return "No deals yet. Search the auction house, and anything priced at "
        .. share() .. " or less will be listed here."
end

-- E-38: a search was read and gave nothing; ago is a span ("5 min").
DP.EMPTY_AGO = "No deals in your searches this session (last search read %s ago): nothing priced under what a vendor pays, or at %s or less."
function DP.EmptyAgo(ago)
    return DP.EMPTY_AGO:format(tostring(ago), share())
end

-- One session's deals as kit parts, in the order given (the trader's
-- api deals are already the larger gain first). coin: copper -> text,
-- the same function the trader's advice takes. state (E-38, Flow
-- Trader.lua b657e6e5 :49, :182-191, :525-530, :545-546): { followed,
-- ago, store }: a note line from Items/TraderRows, at most TR.ROWS rows in
-- the trader's own sentence (T.Line, colour codes stripped), "N more";
-- empty: not followed, no search read yet, or when the last was read.
function DP.Parts(deals, coin, state)
    if type(coin) ~= "function" then coin = ns.Prices.Coin end
    if type(state) ~= "table" then state = { followed = true } end
    local TR = ns.TraderRows
    if type(deals) ~= "table" or #deals == 0 then
        local text = DP.EmptyText()
        if state.followed == false then
            text = TR.NOT_FOLLOWED
        elseif state.ago ~= nil then
            text = DP.EmptyAgo(state.ago)
        end
        return { { kind = "line", key = "empty", text = text } }
    end
    local T = trader()
    local rows, more = TR.Rows(deals, TR.ROWS)
    local kids = { { kind = "line", key = "note", text = TR.Note(#deals, state.followed ~= false) } }
    for i, row in ipairs(rows) do
        local line = { kind = "line", key = "deal" .. i, text = T.Plain(T.Line(row, coin, state.store)) }
        -- A vendor deal's gain is certain (green, as Trader paints it); a
        -- resell gain is a guess (Flow's gold "about +"; the kit has warn).
        if row.kind == "vendor" then line.tone = "good" else line.tone = "warn" end
        kids[#kids + 1] = line
        local tips = trader().TipLines(row, coin)
        if type(tips) == "table" then
            for j, tip in ipairs(tips) do
                kids[#kids + 1] = { kind = "line", key = "deal" .. i .. "tip" .. j, text = tip }
            end
        end
    end
    if more > 0 then kids[#kids + 1] = { kind = "line", key = "more", text = TR.Foot(more) } end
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
        local deals = nil
        local ok, mod = pcall(ctx.use, trader().NAME)
        if ok and type(mod) == "table" and type(mod.Deals) == "function" then
            local fine, list = pcall(mod.Deals)
            if fine then deals = list end
        end
        local state = { followed = true, store = ctx.store }
        if ok and type(mod) == "table" then
            if type(mod.Followed) == "function" then
                local f, v = pcall(mod.Followed)
                if f then state.followed = v == true end
            end
            if type(mod.LastAt) == "function" then
                local f, at = pcall(mod.LastAt)
                if f and type(at) == "number" then
                    state.ago = ns.PriceChart.Span(ctx.client.clock() - at)
                end
            end
        end
        return DP.Parts(deals, ns.Prices.Coin, state)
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
