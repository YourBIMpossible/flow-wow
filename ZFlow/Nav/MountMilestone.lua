local _, ns = ...
-- Z-Flow mount milestone (FLOW-PARITY B-25, lead section 460): the road to
-- the first mount, in order, as Flow's Modules/Nav/Mounts.lua:77-93 has it:
-- save up before the riding level, learn riding (Nav/RidingStep.lua says
-- that line and points at the trainer), then the mount. LOOK ONLY: nothing
-- trains, buys or mounts.
--
-- Where things come from (never a shipped price):
--   level      client.level()
--   riding     client.skillRanks(), through RidingStep.IsRiding
--   price      a riding trainer's list the player has seen
--              (account "learned.places.npcs", ridingCosts[40], written by
--              RidingStep.Seen); not seen: "price not seen yet"
--   money      client.money()
--   mount      the player seen mounted (client.mounted() true) at a look,
--              recorded as it happens in char M.SEEN; never seen: the mount
--              is still to come. A mount price is never known here (Z-Flow
--              keeps no merchant lists): it stays unknown.
--
-- Pure:
--   M.Next(s) -> "save" | "riding" | "mount" | nil
--     s = { level, rank (riding rank, 0 none; nil not read), mountSeen }
--   M.Cost(npcs) -> copper or nil: the lowest seen price for riding
--   M.Lines(next, cost, money) -> { line, ... }
--   M.Step(next, ridingStep, cost) -> { label, place } or nil: the
--     "Learn riding" step at the trainer RidingStep found on this map.
--
-- FLOW-PARITY A2-08 (lead section 1125; Flow Modules/Nav/Mounts.lua
-- b657e6e5:27, :84, :107-138), in our own words:
--   (c) M.ClassMount(pack, nameOf) -> spell id or nil: a class whose pack
--     (ns.Packs) holds one of Nav/TravelAdvice.lua's T.MOUNT_SPELLS, by the
--     name the client gives (nameOf(id)); its mount comes from its class:
--     M.Next gives "classMount" (M.CLASS_MOUNT, r3: "ask your class trainer") instead of "mount", and no
--     buy step; with the spell known, nothing (done).
--   (a) M.Vendor(raceId) -> { name, what } from Nav/RidingNames.lua;
--     M.MountStep(vendor, place) -> { kind = "mount", label = M.BUY, name,
--     place, detail = M.LISTED, radius }: the step at "mount", placed by the
--     player's own Questie as the riding trainer is (the profession feed's
--     Place, RidingStep.ASK: your faction, this map, then the continent).
--     No vendor name for the race: no step, the words as before. No place
--     found: the step names the vendor with no place.
--   (b) lead sections 1144, 1148 (Flow Mounts.lua :107-138): the mount line
--     says the lowest price the named vendor's own window showed:
--     M.MountPrice(wares, book, npc) over Items/VendorWares.lua ByVendor
--     (char learned.vendorWares) and the price book's "vendor" kind (account
--     learned.prices, Items/PriceObserve.lua); none seen: M.MOUNT as before.
--     CLIENT GUESS: that a mount vendor's window lists only mounts. The one
--     in-game read is the mount word (M.WORD): it prints the vendor's seen
--     items and their prices, so the guess is checked at once.
-- Module "mountMilestone" provides Next, Lines, Step. The arrow call (not
-- wired here; UI/Arrow.lua is not leased): ns.use("mountMilestone").Step().
-- Not tested in game.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local M = {}
N.MountMilestone = M

M.NAME = "mountMilestone"
M.PROMPT = "nav.mountMilestone"
M.PRIORITY = 1
M.SETTING = "nav.mountMilestone"
M.SEEN = "learned.mount.seen"
M.NPCS = "learned.places.npcs"
M.LEVEL = 40          -- the riding level (RidingStep.TIERS[1])
M.RANK = 75           -- the first riding rank
M.SAVE_FROM = 5       -- levels before M.LEVEL the save-up line starts (Flow saveFrom)
M.EVERY = 5           -- seconds between looks

M.SAVE = "Riding at level %d costs about %s; you have %s. Start saving for it."
M.SAVE_SHORT = "Riding at level %d costs about %s; you have it."
M.SAVE_UNKNOWN = "Riding at level %d (price not seen yet): start saving for it."
M.SAVE_NO_MONEY = "Riding at level %d costs about %s (money not readable): start saving for it."
M.MOUNT = "Next: buy your first mount from a mount vendor (price not seen yet)."
-- A2-08 (b), our own words.
M.MOUNT_PRICE = "Next: buy your first mount from %s; the cheapest their window showed costs %s."
M.WORD = "mount"
M.HELP = "the mount vendor for your race, and what their window showed, with prices"
M.WORD_HEAD = "Mount vendor for your race: %s. What their window showed:"
M.NOT_SEEN = "That vendor's window has not been seen yet."
M.NO_VENDOR = "No mount vendor is named for your race."
M.NO_PRICE = "price not seen"
M.LEARN = "Learn riding (%s)"
M.LEARN_UNKNOWN = "Learn riding (price not seen yet)"
-- A2-08, our own words.
M.CLASS_MOUNT = "Next: %s comes from your class: ask your class trainer."   -- r3, Twin N1: a class quest
M.BUY = "Buy your first mount (%s)"
M.LISTED = "That vendor's name is from a list kept for your race, which is approximate and may be out of date."
M.RADIUS = 10

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function coin(copper)
    local P = ns.Prices
    if finite(copper) and P and type(P.Coin) == "function" then
        local ok, s = pcall(P.Coin, copper)
        if ok and type(s) == "string" and s ~= "" then return s end
    end
    return nil
end

function M.Next(s)
    if type(s) ~= "table" or not finite(s.level) or not finite(s.rank) then return nil end
    if s.rank >= M.RANK then
        -- A2-08 (c): the class's own mount, no purchase.
        if type(s.classMount) == "string" and s.classMount ~= "" then
            if s.classMountKnown then return nil end
            return "classMount"
        end
        if s.mountSeen then return nil end
        return "mount"
    end
    if s.level < M.LEVEL - M.SAVE_FROM then return nil end
    if s.level < M.LEVEL then return "save" end
    return "riding"
end

function M.Cost(npcs)
    if type(npcs) ~= "table" then return nil end
    local best
    for _, e in pairs(npcs) do
        local v
        if type(e) == "table" and type(e.ridingCosts) == "table" then v = e.ridingCosts[M.LEVEL] end
        if finite(v) and v >= 0 and (best == nil or v < best) then best = v end
    end
    return best
end

-- The riding line itself is RidingStep's (it names the trainer); the
-- milestone adds the lines before and after it.
function M.ClassMount(pack, nameOf)
    local T = ns.TravelAdvice
    if type(pack) ~= "table" or type(pack.spells) ~= "table" or type(nameOf) ~= "function" then return nil end
    if type(T) ~= "table" or type(T.MOUNT_SPELLS) ~= "table" then return nil end
    for _, id in ipairs(T.MOUNT_SPELLS) do
        local ok, name = pcall(nameOf, id)
        if ok and type(name) == "string" and pack.spells[name] ~= nil then return id end
    end
    return nil
end

function M.Vendor(raceId)
    local names = N.RidingNames
    if raceId == nil or type(names) ~= "table" or type(names.RACE) ~= "table" or type(names.mount) ~= "table" then
        return nil
    end
    local token = names.RACE[raceId]
    if token == nil then return nil end
    local row = names.mount[token]
    if type(row) ~= "table" or type(row.vendor) ~= "string" or row.vendor == "" then return nil end
    return { name = row.vendor, what = row.what }
end

function M.MountStep(vendor, place)
    if type(vendor) ~= "table" or type(vendor.name) ~= "string" then return nil end
    local what = vendor.what
    if type(what) ~= "string" or what == "" then what = "from " .. vendor.name end
    local step = { kind = "mount", label = M.BUY:format(what), name = vendor.name, detail = M.LISTED,
                   radius = M.RADIUS }
    if type(place) == "table" and place.map ~= nil and finite(place.x) and finite(place.y) then
        step.place = { map = place.map, x = place.x, y = place.y }
    end
    return step
end

-- A2-08 (b) delta (lead section 1148, §611): only a price a window showed
-- (Prices.OBSERVED) counts, never an estimate.
local function shownPrice(book, key)
    local P = ns.Prices
    if type(P) ~= "table" then return nil end
    local price = P.Get(book, key, "vendor")
    if price.basis ~= P.OBSERVED or not finite(price.value) or price.value <= 0 then return nil end
    return price.value
end

function M.MountPrice(wares, book, npc)
    local VW = ns.VendorWares
    if type(npc) ~= "string" or type(VW) ~= "table" then return nil end
    local best = nil
    for _, key in ipairs(VW.ByVendor(wares, npc)) do
        local value = shownPrice(book, key)
        if value ~= nil and (best == nil or value < best) then best = value end
    end
    return best
end

-- classMount: the class mount's name, for "classMount"; mountPrice and
-- vendorName (A2-08 (b)): the lowest price the vendor's window showed.
function M.Lines(next, cost, money, classMount, mountPrice, vendorName)
    if next == "save" then
        local price, have = coin(cost), coin(money)
        if not price then return { M.SAVE_UNKNOWN:format(M.LEVEL) } end
        if have and finite(money) and money >= cost then return { M.SAVE_SHORT:format(M.LEVEL, price) } end
        if have then return { M.SAVE:format(M.LEVEL, price, have) } end
        return { M.SAVE_NO_MONEY:format(M.LEVEL, price) }
    end
    if next == "mount" then
        local price = coin(mountPrice)
        if price and type(vendorName) == "string" and vendorName ~= "" then
            return { M.MOUNT_PRICE:format(vendorName, price) }
        end
        return { M.MOUNT }
    end
    if next == "classMount" and type(classMount) == "string" then return { M.CLASS_MOUNT:format(classMount) } end
    return {}
end

function M.Step(next, riding, cost)
    if next ~= "riding" or type(riding) ~= "table" or type(riding.place) ~= "table" then return nil end
    local price = coin(cost)
    local p = riding.place
    return { kind = "riding", label = price and M.LEARN:format(price) or M.LEARN_UNKNOWN,
             place = { map = p.map, x = p.x, y = p.y } }
end

function M.Declare(k, diag)
    local api = {}
    local ctx
    local shown

    local function ask(read, ...)
        local c = ctx and ctx.client
        if type(c) ~= "table" or type(c[read]) ~= "function" then return nil end
        local ok, v = pcall(c[read], ...)
        if not ok then return nil end
        return v
    end

    local function get(scope, path)
        local st = ctx and ctx.store
        if type(st) ~= "table" or type(st.get) ~= "function" then return nil end
        local ok, v = pcall(st.get, st, scope, path)
        if ok then return v end
        return nil
    end

    local function on()
        if not ctx or not ctx.settings then return true end
        return ctx.settings:get(M.SETTING) ~= false
    end

    local function rank()
        local ranks = ask("skillRanks")
        if type(ranks) ~= "table" then return nil end
        local R = ns.RidingStep
        local have = 0
        for name, row in pairs(ranks) do
            if R and R.IsRiding(name) then
                local r
                if type(row) == "table" then r = row.rank end
                if not finite(r) then return nil end
                if r > have then have = r end
            end
        end
        return have
    end

    -- A2-08 (c): the class mount's spell id and name, from the class pack.
    local function classMount()
        local packs = ns.Packs
        local class = ask("class")
        if type(packs) ~= "table" or class == nil then return nil, nil end
        local id = M.ClassMount(packs[class], function(sid) return ask("spellName", sid) end)
        if id == nil then return nil, nil end
        return id, ask("spellName", id)
    end

    local function state()
        local s = { level = ask("level"), rank = rank(), mountSeen = get("char", M.SEEN) == true }
        local id, name = classMount()
        if id ~= nil then
            s.classMount = name
            local row = ask("spell", id)
            s.classMountKnown = type(row) == "table" and row.known == true
        end
        return s
    end

    function api.next()
        if not ctx or not on() then return nil end
        return M.Next(state())
    end

    -- A2-08 (b): the race's mount vendor, the wares it showed and the price book.
    local function vendorSeen()
        local vendor = M.Vendor(ask("raceId"))
        local VW = ns.VendorWares
        local wares = nil
        if type(VW) == "table" then wares = get("char", VW.PATH) end
        return vendor, wares, get("account", "learned.prices")
    end

    function api.lines()
        if not ctx or not on() then return {} end
        local s = state()
        local vendor, wares, book = vendorSeen()
        local name = nil
        if vendor then name = vendor.name end
        return M.Lines(M.Next(s), M.Cost(get("account", M.NPCS)), ask("money"), s.classMount,
            M.MountPrice(wares, book, name), name)
    end

    -- A2-08 (b): the mount word, the one in-game read of the client guess.
    function api.word()
        if not ctx then return end
        local c = ctx.client
        local idt = k.id or ns.id
        local function say(line) c.print(line) end
        local vendor, wares, book = vendorSeen()
        if vendor == nil then return say(idt.title .. ": " .. M.NO_VENDOR) end
        say(idt.title .. ": " .. M.WORD_HEAD:format(vendor.name))
        local items = ns.VendorWares.ByVendor(wares, vendor.name)
        if #items == 0 then return say("  " .. M.NOT_SEEN) end
        local IP = ns.ItemPresent
        local names = nil
        if type(c.itemInfo) == "function" then names = IP.Names(c.itemInfo) end
        for _, key in ipairs(items) do
            local price = coin(shownPrice(book, key))
            if price == nil then price = M.NO_PRICE end
            say("  " .. IP.Name(key, names) .. ": " .. price)
        end
    end

    if diag and type(diag.commands) == "table" then
        diag.commands[M.WORD] = function() pcall(api.word) end
        if type(diag.help) == "table" then diag.help[M.WORD] = M.HELP end
    end

    -- A2-08 (a): the buy step at "mount", placed by the profession feed.
    local function mountStep()
        local vendor = M.Vendor(ask("raceId"))
        if vendor == nil then return nil end
        local place = nil
        local feedName = nil
        if type(N.ProfFeed) == "table" then feedName = N.ProfFeed.NAME end
        local R = ns.RidingStep
        if feedName ~= nil and type(ctx.use) == "function" and type(R) == "table" then
            local okUse, feed = pcall(ctx.use, feedName)
            if okUse and type(feed) == "table" and type(feed.Place) == "function" then
                local ok, to = pcall(feed.Place, { kind = R.ASK, name = vendor.name })
                if ok then place = to end
            end
        end
        return M.MountStep(vendor, place)
    end

    function api.step()
        local nx = api.next()
        if nx == "mount" then return mountStep() end
        if nx ~= "riding" then return nil end
        local rs = ctx.use and ctx.use("ridingStep")
        local riding
        if type(rs) == "table" and type(rs.Step) == "function" then
            local ok, v = pcall(rs.Step)
            if ok then riding = v end
        end
        return M.Step(nx, riding, M.Cost(get("account", M.NPCS)))
    end

    function api.look()
        if not ctx then return end
        if ask("mounted") == true and get("char", M.SEEN) ~= true and ctx.store and type(ctx.store.set) == "function" then
            pcall(ctx.store.set, ctx.store, "char", M.SEEN, true)
        end
        local advisor = ctx.use and ctx.use("advisor")
        if type(advisor) ~= "table" then return end
        local lines = api.lines()
        local said
        if #lines > 0 then said = table.concat(lines, " ") end
        if said == shown then return end
        if said then advisor.Add(M.PROMPT, said, M.PRIORITY) else advisor.Remove(M.PROMPT) end
        shown = said
    end

    k:Setting({ key = M.SETTING, scope = "account", type = "bool", default = true,
        label = "Mount milestone", group = "travel.route",
        help = "Before riding, say what it costs from the price you have seen; after it, that the mount is next. It trains and buys nothing.",
        synonyms = { "mount", "riding", "save", "gold" } })

    k:Module({
        name = M.NAME,
        needs = { "client", "store", "settings", "advisor" },
        provides = { Next = function() return api.next() end, Lines = function() return api.lines() end,
                     Step = function() return api.step() end },
        ticks = { { every = M.EVERY, when = "always", run = function() pcall(api.look) end } },
        start = function(c) ctx = c; shown = nil end,
        stop = function() ctx, shown = nil, nil end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.mountMilestone = M.Declare(ns, ns.diag)
