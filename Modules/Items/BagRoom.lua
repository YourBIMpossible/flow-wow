-------------------------------------------------------------------------------
-- Flow - Items/BagRoom.lua
-- Room in your bags before you need it (0.35.639).
--
-- "I had a bunch of clams in my bag. It should have told me to open those,
-- because then getting the clam meat out would open up a lot of spaces ...
-- and it really sucks if you do that after you don't have any [room] ...
-- food and a drink ... too low level for my character ... these waylaid
-- crates ... fish scales ... feathers ... these things can probably just be
-- safely destroyed for running out of bag room for gear."
--
--   * Things to open (clams, crates, boxes: the game says they hold loot, or
--     their words say "Right Click to Open"): your Flow key opens them when
--     it has nothing else to press, one a press, while there's a slot free
--     for what comes out; Flow Improvements lists them. Early, while there's
--     room: a dozen clams are a dozen slots, their meat is one stack.
--   * Bags nearly full (BR.TIGHT free or fewer): Flow Improvements names the
--     stacks worth least that Flow would part with anyway (to sell or for the
--     auction house: outgrown food and drink, other classes' reagents, junk),
--     cheapest first, so you know what to drop when a better thing drops.
--     Flow never destroys anything by itself here.
-- /flow bagroom: what Flow sees.
-------------------------------------------------------------------------------

local _, ns = ...
local BR = {}
ns.bagRoom = BR

BR.TIGHT = 4          -- free slots or fewer: name what to drop
BR.SHOW = 3           -- stacks named
BR.MAX_WORTH = 10000  -- copper (1 gold) a stack: worth more is never offered to drop

function BR.On() return not (ns.db and ns.db.sell and ns.db.sell.openOnKey == false) end

-------------------------------------------------------------------------------
-- Pure parts
-------------------------------------------------------------------------------

-- Pure: is a bag slot something to open? info: the game's slot info ({ hasLoot, isLocked });
-- lines: its tooltip lines ({ left }) when the game says nothing about loot (nil: not read).
function BR.Openable(info, lines)
    if type(info) == "table" then
        if info.isLocked then return false end    -- (a locked box: a rogue's, or a key's)
        if info.hasLoot == true then return true end
    end
    for _, l in ipairs(lines or {}) do
        local text = type(l.left) == "string" and l.left or ""
        for _, w in ipairs(ns.disposition and ns.disposition.OPEN_WORDS or { "Right Click to Open" }) do
            if text:find(w, 1, true) then return true end
        end
    end
    return false
end

-- Pure: the openable things, one row per kind, most first. slots: { { id, name, count, open } }
-- -> { { id, name, count } }
function BR.Opens(slots)
    local by, out = {}, {}
    for _, s in ipairs(slots or {}) do
        if s.open and s.id then
            local e = by[s.id]
            if not e then e = { id = s.id, name = s.name, count = 0 }; by[s.id] = e; out[#out + 1] = e end
            e.count = e.count + (s.count or 1)
        end
    end
    table.sort(out, function(a, b) if a.count ~= b.count then return a.count > b.count end return a.id < b.id end)
    return out
end

-- Pure: the stacks worth least that Flow would part with anyway. items: { { id, name, count, action,
-- worth (copper, the whole stack), quest } }; kept: { [id] = true } (yours to keep). -> the cheapest `n`
function BR.LeastWorth(items, kept, n, max)
    local out = {}
    for _, it in ipairs(items or {}) do
        local let = it.action == "sell" or it.action == "ah"
        if let and not it.quest and it.id and not (kept and kept[it.id]) and (it.worth or 0) <= (max or BR.MAX_WORTH) then
            out[#out + 1] = it
        end
    end
    table.sort(out, function(a, b)
        if (a.worth or 0) ~= (b.worth or 0) then return (a.worth or 0) < (b.worth or 0) end
        return a.id < b.id
    end)
    for i = #out, (n or BR.SHOW) + 1, -1 do out[i] = nil end
    return out
end

-------------------------------------------------------------------------------
-- Reading your bags
-------------------------------------------------------------------------------
local openCache = {}   -- [itemID] = true/false, from the tooltip when the game says nothing about loot
local function slotInfo(bag, slot)
    local get = C_Container and C_Container.GetContainerItemInfo
    if not get then return nil end
    local ok, info = pcall(get, bag, slot)
    return ok and type(info) == "table" and info or nil
end

-- Every bag slot: { id, name, count, open, link, bag, slot }
function BR.Slots()
    local out = {}
    local D, G = ns.disposition, ns.gear
    if not (D and D.EachBagItem) then return out end
    D:EachBagItem(function(bag, slot, link)
        local id = tonumber(link:match("item:(%d+)"))
        local info = slotInfo(bag, slot)
        local open
        if info and info.hasLoot ~= nil then
            open = BR.Openable(info, nil)
        elseif id then
            if openCache[id] == nil then
                local ok, lines = pcall(function() return G and G.TooltipLines and G:TooltipLines("item:" .. id) end)
                openCache[id] = BR.Openable(info, ok and lines or nil)
            end
            open = openCache[id] and not (info and info.isLocked)
        end
        out[#out + 1] = { id = id, name = link:match("%[(.-)%]") or "?", count = info and info.stackCount or 1, open = open,
                          link = link, bag = bag, slot = slot }
    end)
    return out
end

local function free() return ns.export and ns.export.BagsFree and ns.export.BagsFree() or nil end

-- The stacks Flow would part with, with what each is worth.
function BR.Disposable()
    local D = ns.disposition
    local out = {}
    if not (D and D.Decide) then return out end
    for _, s in ipairs(BR.Slots()) do
        local ok, v = pcall(D.Decide, D, s.bag, s.slot, s.link)
        if ok and v and s.id then
            local each = (v.item and v.item.sellPrice) or 0
            local ah = D.AuctionPrice and D:AuctionPrice(s.link) or nil
            local worth = math.max(each, tonumber(ah) or 0) * (s.count or 1)
            out[#out + 1] = { id = s.id, name = s.name, count = s.count, action = v.action, worth = worth,
                              quest = v.item and v.item.classID == 12 or nil }
        end
    end
    return out
end

-------------------------------------------------------------------------------
-- The Flow key opens them
-------------------------------------------------------------------------------
local cache, cacheAt = nil, -10
function BR.OpensNow()
    if cache and GetTime() - cacheAt < 2 then return cache end
    cache, cacheAt = BR.Opens(BR.Slots()), GetTime()
    return cache
end
for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "LOOT_CLOSED" }) do ns:On(ev, function() cacheAt = -10 end) end

ns:Register("action", "bag:open", { order = 2.5, get = function(ctx)
    if not BR.On() or ctx.fishing or UnitIsDeadOrGhost("player") then return nil end
    local f = free()
    if f and f < 1 then return nil end   -- (no room for what comes out: Flow Improvements says so)
    local first = BR.OpensNow()[1]
    if not first then return nil end
    local icon = ns.api and ns.api.ItemIcon and ns.api.ItemIcon(first.id)
    return { type = "item", item = "item:" .. first.id, icon = icon,
             label = string.format("Open %s%s", first.name, first.count > 1 and (" (" .. first.count .. ")") or "") }
end })

-------------------------------------------------------------------------------
-- Flow Improvements
-------------------------------------------------------------------------------
ns:Register("advisor", "bagRoom", {
    check = function()
        local out = {}
        local f = free()
        local opens = BR.OpensNow()
        if #opens > 0 then
            local names = {}
            for _, o in ipairs(opens) do names[#names + 1] = string.format("%d x %s", o.count, o.name) end
            out[#out + 1] = { importance = (f and f <= BR.TIGHT) and 80 or 60,
                text = string.format("Open %s while there's room for what's inside%s", table.concat(names, ", "),
                    (f and f < 1) and ": free a slot first" or " (your Flow key opens them)"),
                improves = { "Bags" } }
        end
        if f and f <= BR.TIGHT then
            local least = BR.LeastWorth(BR.Disposable(), ns.lootRoom and ns.lootRoom.Kept and ns.lootRoom.Kept() or {}, BR.SHOW)
            if #least > 0 then
                local money = ns.auction and ns.auction.Money or ns.Money or tostring
                local names = {}
                for _, it in ipairs(least) do names[#names + 1] = string.format("%s%s (%s)", it.count > 1 and (it.count .. " x ") or "", it.name, money(it.worth)) end
                out[#out + 1] = { importance = 75,
                    text = string.format("Bags nearly full (%d free): worth least, to drop when something better needs the room: %s", f, table.concat(names, ", ")),
                    improves = { "Bags" } }
            end
        end
        return out
    end,
})

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "bags", label = "The Flow key opens clams, crates and boxes in your bags",
        tip = "Out of a fight with nothing else to press, your Flow key opens what you carry that holds loot, one a press, "
            .. "while a slot is free for what comes out. Early is better: a dozen clams take a dozen slots, their meat one stack.",
        get = BR.On, set = function(on) ns.db.sell = ns.db.sell or {}; ns.db.sell.openOnKey = (not on) and false or nil end }
end

function BR.Lines()
    local out = { string.format("Flow: bag room: %s free; the key opens things: %s", tostring(free()), tostring(BR.On())) }
    local opens = BR.Opens(BR.Slots())
    local parts = {}
    for _, o in ipairs(opens) do parts[#parts + 1] = string.format("%d x %s [%d]", o.count, o.name, o.id) end
    out[#out + 1] = "  to open: " .. (#parts > 0 and table.concat(parts, ", ") or "nothing")
    local least = BR.LeastWorth(BR.Disposable(), ns.lootRoom and ns.lootRoom.Kept and ns.lootRoom.Kept() or {}, 5)
    parts = {}
    for _, it in ipairs(least) do parts[#parts + 1] = string.format("%s x%d (%dc, %s)", it.name, it.count or 1, it.worth or 0, tostring(it.action)) end
    out[#out + 1] = "  worth least of what Flow would part with: " .. (#parts > 0 and table.concat(parts, ", ") or "nothing")
    return out
end
ns.commands.bagroom = function()
    for i, l in ipairs(BR.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
end
