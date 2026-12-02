local _, ns = ...

-- ServiceSeen (G37): the module that saves where this player met a vendor,
-- a repair vendor, a banker, an innkeeper, a flight master, a mailbox or
-- an auctioneer (G36),
-- for N.Nearest (Nav/ServiceNearest.lua) to read. The same pattern as
-- Nav/ProfSeen.lua: only what this client showed, nothing authored,
-- nothing printed. The recorder only reads; it opens no window and talks
-- to no one. The one exception is the bank pick below, which is the
-- owner's own ask, not the recorder's doing.
--
-- What is taken as seen, each from one event the player caused:
--   MERCHANT_SHOW     a vendor; also a repair vendor when
--                     client.merchantRepairs() says true. A plain false
--                     takes a repair mark off again; no answer leaves it.
--                     trade = true when one of its wares
--                     (client.merchantItems()) is a trade good
--                     (client.itemInfo's classID is ServiceSeen.TRADE_CLASS;
--                     a first guess); wares read with none takes it off; no
--                     wares read leaves it. The profession plan's buy step
--                     falls back to the nearest such vendor (Items/ProfPlan.lua).
--   BANKFRAME_OPENED  a banker
--   TAXIMAP_OPENED    a flight master
--   CONFIRM_BINDER    an innkeeper (the player asked to make the inn home)
--   MAIL_SHOW         a mailbox
--   AUCTION_HOUSE_SHOW  an auctioneer (the auction house window opened)
--   GOSSIP_SHOW       (A2-27) each service the npc's gossip options show,
--                     by the game's own option type (GOSSIP_KINDS: vendor,
--                     taxi, banker, binder), saved as one sighting of the
--                     one npc. client.gossipOptions() -> a list of
--                     { type = the option type, icon = number or nil }
--                     (CLIENT NEED: C_GossipInfo.GetOptions, else the older
--                     GetGossipOptions); read once per talk, that one
--                     read shared with the bank pick below, and the
--                     recorder itself never chooses an option. With no
--                     such read, a read that raises, or no option of a
--                     known type, nothing is written. The option's words
--                     and its icon are not read as a kind: the words differ
--                     by language, the icons are not known here. Whether a
--                     vendor repairs or sells trade goods is not asked at
--                     the gossip; those marks stay as saved.
--
-- The bank pick (owner ask, 2026-12-01; a new feature, not upstream
-- Flow's, whose AutoTurnIn only auto-picks quest gossip): with the
-- setting nav.bankStraightAway on (the default), a gossip window whose
-- options hold exactly one bank option has that option picked at once,
-- so talking to a banker opens the bank without the "I would like to
-- look at my bank interface" step. The bank option is known the same
-- way this module knows a banker at all: the game's own option type
-- (GOSSIP_KINDS' banker). The option's words are never read, so an npc
-- whose talk merely mentions a bank is never picked. Two bank options,
-- or one with no id to pick by, pick nothing. While the bank is
-- already open nothing is picked, and a pick is one per talk window:
-- no state is carried between talks. The pick goes through
-- client.gossipSelect(id) (CLIENT NEED: C_GossipInfo.SelectOption by
-- the gossipOptionID client.gossipOptions() gives; true when the game
-- took the pick, false when it refused, as in a fight). With no such
-- call on the client the pick is not attempted at all: the module is
-- inert and the talk is the plain game's. A refused pick, and one that
-- raises, changes nothing else; the talk window stands as it was.
--
-- Saved per character, char "learned.places.services"[key] =
--   { name, guid, map, x, y, kinds = { [kind] = true }, seen, n }
-- map, x, y are client.position() at the event: where the player stood,
-- which is beside the npc, not on it. seen is client.clock() (a date
-- already saved stays when the clock is not known), n counts the sightings.
-- key is the GUID of the npc, else its name; a mailbox has neither and its
-- key is its map and place to a hundredth of the map, so the same box is
-- one entry. Everything else already on an entry is kept.
--
-- Shared across the account (FLOW-PARITY A2-27, lead section 989; Flow
-- keeps its NPC places account-wide, Modules/Nav/Places.lua ns.db.places):
-- each saved sighting is also copied to account "learned.places.services"
-- (the same key, the account scope; the account's "learned.places.npcs" is
-- another table with another shape, so it is not used), with faction =
-- client.faction() of the character that saw it. The per-character table
-- stays as it is: flight points (FlightPaths), the inn (HearthAdvice) and
-- what a party is sent (PartyPlaces) are still this character's own.
--   ServiceSeen.Merged(mine, shared, faction) -> places   pure: this
--     character's own entries, then the account's entries of the same
--     faction for the where-to-go kinds only (SHARED_KINDS: vendor, repair,
--     banker, auction, mailbox); an entry with no such kind, of another
--     faction, or with no faction is left out; with faction not known no
--     account entry is taken. Copies; nothing handed in is changed.
--   ServiceSeen.Places(store, faction) -> places   the where-to-go readers'
--     table (N.Nearest, ProfPlan's trade vendor, ProfStep's banker and
--     auction): Merged of the two saved tables.
-- At login, once per character (char SEEDED), the character's own places
-- are copied to the account where the account has no entry by that key.
-- No new setting: on as Flow's. A copy the account refuses to save leaves
-- the sighting saved for this character (report.shared = false).
--
-- Moved places: a sighting on the saved map within ServiceSeen.NEAR (a
-- share of the map) of the saved spot keeps the saved spot (the player
-- only stood on another side); a sighting farther away, or on another
-- map, moves the one entry there (report.moved = true). A mailbox has no
-- name to follow, so a sighting within NEAR of a saved mailbox on the same
-- map is that box, whatever its rounded key; one farther off is another
-- box. The saved shape is unchanged.
--
-- The npc is client.serviceNpc() -> { guid, name } (CLIENT NEED), either
-- left out when not known. With neither known, or with no position,
-- nothing is written at all. A new place past ServiceSeen.MAX entries is
-- not written. A store that refuses a write is left as it was.
--
--   ServiceSeen.Seen(kind, client, store[, visit]) -> report   one sighting
--     read. visit: the key of the place the last gossip window was saved
--     under; a service window of that same place is the same visit and is
--     not counted again (n stays), though what it says is still taken.
--   ServiceSeen.GossipKinds(options)      -> kinds    pure: the option rule
--   ServiceSeen.Gossip(client, store)     -> report or nil   one gossip read
--   ServiceSeen.BankOption(options)       -> option or nil   pure: the one
--     bank option of a gossip window (see the bank pick above)
--   ServiceSeen.BankSkip(client, settings) -> report or nil   one talk's
--     bank pick; nil while the client has no pick call (nothing attempted)
--   ServiceSeen.Declare(k)                -> api      declares the module
--     api.last()   the report of the last event read, nil before the first
--     api.bankLast()   the report of the last bank pick, nil while none
--       was attempted
--
--   bank report = { kind = "bankSkip", ok, id (the option picked, when
--              ok), reason (when not ok) }
--   ns.use(ServiceSeen.NAME) -> { Last = api.last, BankLast = api.bankLast }
--
--   report = { kind = "service", service (the kind), ok, reason (when not
--              ok), key, name, repair (vendor: true / false / nil),
--              moved (true / false on a known entry, nil on a new one),
--              gossip = true and services (the kinds, service being the
--              first) when read from a gossip window }
--
-- Keys are names and GUIDs the client gave and may hold a dot, so the
-- table is written by key and never through a dotted path.
--
-- Not tested in game: the event names and every client read used here are
-- first guesses.
-- The event names are on warcraft.wiki.gg (BANKFRAME_OPENED,
-- CONFIRM_BINDER, MAIL_SHOW, MERCHANT_SHOW, TAXIMAP_OPENED,
-- AUCTION_HOUSE_SHOW).

local ServiceSeen = ns.ServiceSeen or {}
ns.ServiceSeen = ServiceSeen

ServiceSeen.NAME = "serviceSeen"
ServiceSeen.PLACES = "learned.places.services"
-- A2-27: the account copy is at PLACES in the account scope; SEEDED (char)
-- marks the one-time copy of this character's places done.
ServiceSeen.SEEDED = "learned.places.servicesShared"
ServiceSeen.SHARED_KINDS = { vendor = true, repair = true, banker = true, auction = true, mailbox = true }
ServiceSeen.MAX = 400
-- A sighting this close (a share of the map) to the saved spot is the same spot.
ServiceSeen.NEAR = 0.01
-- The game's item class for trade goods; a first guess, not seen in game.
ServiceSeen.TRADE_CLASS = 7
-- The order the events are listened for; each names the kind it shows.
ServiceSeen.EVENTS = {
    { event = "MERCHANT_SHOW", kind = "vendor" },
    { event = "BANKFRAME_OPENED", kind = "banker" },
    { event = "TAXIMAP_OPENED", kind = "flight" },
    { event = "CONFIRM_BINDER", kind = "innkeeper" },
    { event = "MAIL_SHOW", kind = "mailbox" },
    { event = "AUCTION_HOUSE_SHOW", kind = "auction" },
}

-- The gossip window (A2-27): the game's own option types that name a
-- service saved here. Every other type (gossip, trainer, battlemaster,
-- healer, petition, tabard, unlearn, ...) is left out. First guesses, not
-- seen in game.
ServiceSeen.GOSSIP_EVENT = "GOSSIP_SHOW"
ServiceSeen.GOSSIP_KINDS = { vendor = "vendor", taxi = "flight", banker = "banker", binder = "innkeeper" }

-- The bank pick's setting: Bags, Vendors and Bank, on unless the player
-- switches it off.
ServiceSeen.BANK_SETTING = "nav.bankStraightAway"

local KINDS = { vendor = true, banker = true, flight = true, innkeeper = true, mailbox = true, auction = true }

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function text(v)
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

-- One read of the client; nil when it has no such read. An error is not
-- caught: the kernel counts it against the module.
local function ask(client, read)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    return client[read]()
end

-- Whether the open merchant sells a trade good: true, false, or nil when
-- the wares cannot be read.
local function sellsTrade(client)
    local rows = ask(client, "merchantItems")
    if type(rows) ~= "table" then return nil end
    if type(client.itemInfo) ~= "function" then return nil end
    for _, r in ipairs(rows) do
        if type(r) == "table" and r.item ~= nil then
            local info = client.itemInfo(r.item)
            if type(info) == "table" and info.classID == ServiceSeen.TRADE_CLASS then return true end
        end
    end
    return false
end

local function refuse(report, reason)
    report.ok, report.reason = false, reason
    return report
end

-- True when the saved entry e is on map and within NEAR of x, y.
local function near(e, map, x, y)
    if type(e) ~= "table" or e.map ~= map or not (finite(e.x) and finite(e.y)) then return false end
    local dx, dy = e.x - x, e.y - y
    return dx * dx + dy * dy <= ServiceSeen.NEAR * ServiceSeen.NEAR
end

-- The key of the saved mailbox nearest to map, x, y within NEAR, or nil.
local function nearMailbox(places, map, x, y)
    local best, bestD
    for key, e in pairs(places) do
        if type(e) == "table" and type(e.kinds) == "table" and e.kinds.mailbox and near(e, map, x, y) then
            local d = (e.x - x) * (e.x - x) + (e.y - y) * (e.y - y)
            if not bestD or d < bestD or (d == bestD and tostring(key) < tostring(best)) then
                best, bestD = key, d
            end
        end
    end
    return best
end

local function count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

-- One sighting. gossip: nil for a service window; for a gossip window the
-- list of kinds its options showed, kind being the first of them. A gossip
-- window is no merchant window: whether the npc repairs and what it sells
-- are not read there, and marks already saved stay.
-- visit (lead section 657): the key of the place the last gossip window
-- was saved under, or nil. A service window of that same npc is the same
-- visit: everything it says is taken, and the sighting is not counted
-- again.
-- A2-27: one entry into the account copy, with the faction; false when
-- the account would not save it. The new entry is in the table handed to
-- store:set (a new table: what get gave is not changed before the set;
-- Lazy's CHANGES, lead section 997).
local function share(store, key, e, faction)
    local ok, shared = pcall(store.get, store, "account", ServiceSeen.PLACES)
    if not ok or (shared ~= nil and type(shared) ~= "table") then return false end
    shared = shared or {}
    if type(shared[key]) ~= "table" and count(shared) >= ServiceSeen.MAX then return false end
    local copy = {}
    for k2, v in pairs(e) do copy[k2] = v end
    if type(e.kinds) == "table" then
        copy.kinds = {}
        for k2, v in pairs(e.kinds) do copy.kinds[k2] = v end
    end
    if type(faction) == "string" and faction ~= "" then copy.faction = faction end
    local nextShared = {}
    for k2, v in pairs(shared) do nextShared[k2] = v end
    nextShared[key] = copy
    local okSet, done = pcall(store.set, store, "account", ServiceSeen.PLACES, nextShared)
    if not okSet or done ~= true then return false end
    return true
end

local function save(kind, client, store, gossip, visit)
    local report = { kind = "service", service = kind }
    if gossip then report.services, report.gossip = gossip, true end
    if not KINDS[kind] then return refuse(report, "not a kind of service") end
    -- Every read comes before the first write.
    local guid, name
    if kind ~= "mailbox" then
        local npc = ask(client, "serviceNpc")
        if type(npc) == "table" then guid, name = text(npc.guid), text(npc.name) end
        if not guid and not name then return refuse(report, "the npc is not known") end
        report.name = name
    end
    local pos = ask(client, "position")
    if type(pos) ~= "table" or not (finite(pos.map) and finite(pos.x) and finite(pos.y)) then
        return refuse(report, "the position is not known")
    end
    local repair
    if kind == "vendor" and not gossip then
        repair = ask(client, "merchantRepairs")
        if type(repair) ~= "boolean" then repair = nil end
        report.repair = repair
    end
    local trade
    if kind == "vendor" and not gossip then trade = sellsTrade(client) end
    local now = ask(client, "clock")
    if not finite(now) then now = nil end

    local key = guid or name
    if kind == "mailbox" then
        key = string.format("mailbox:%s:%d:%d", tostring(pos.map),
            math.floor(pos.x * 100 + 0.5), math.floor(pos.y * 100 + 0.5))
    end

    if type(store) ~= "table" or type(store.get) ~= "function" or type(store.set) ~= "function" then
        return refuse(report, "the places cannot be saved")
    end
    local places = store:get("char", ServiceSeen.PLACES)
    if places ~= nil and type(places) ~= "table" then return refuse(report, "the places cannot be saved") end
    places = places or {}
    if kind == "mailbox" then key = nearMailbox(places, pos.map, pos.x, pos.y) or key end
    report.key = key
    local old = places[key]
    if type(old) ~= "table" and count(places) >= ServiceSeen.MAX then
        return refuse(report, "the list of places is full")
    end

    local e = {}
    if type(old) == "table" then
        for k, v in pairs(old) do e[k] = v end
    end
    local kinds = {}
    if type(e.kinds) == "table" then
        for k, v in pairs(e.kinds) do kinds[k] = v end
    end
    kinds[kind] = true
    for _, more in ipairs(gossip or {}) do kinds[more] = true end
    if repair == true then kinds.repair = true elseif repair == false then kinds.repair = nil end
    e.kinds = kinds
    if trade == true then e.trade = true elseif trade == false then e.trade = nil end
    if guid then e.guid = guid end
    if name then e.name = name end
    if type(old) == "table" then
        report.moved = not near(old, pos.map, pos.x, pos.y)
    end
    if report.moved ~= false then e.map, e.x, e.y = pos.map, pos.x, pos.y end
    if now then e.seen = now end
    local counted = 0
    if finite(e.n) then counted = e.n end
    if gossip or visit == nil or visit ~= key or counted < 1 then counted = counted + 1 end
    e.n = counted

    -- The store is asked first, with the table as it is; only when it says
    -- yes is the key set.
    if store:set("char", ServiceSeen.PLACES, places) ~= true then
        return refuse(report, "the places cannot be saved")
    end
    places[key] = e
    report.ok = true
    report.shared = share(store, key, e, text(ask(client, "faction")))
    return report
end

function ServiceSeen.Merged(mine, shared, faction)
    local out = {}
    if type(mine) == "table" then
        for key, e in pairs(mine) do out[key] = e end
    end
    if type(shared) ~= "table" or type(faction) ~= "string" or faction == "" then return out end
    for key, e in pairs(shared) do
        if out[key] == nil and type(e) == "table" and e.faction == faction and type(e.kinds) == "table" then
            local kinds, any = {}, false
            for kind, on in pairs(e.kinds) do
                if on and ServiceSeen.SHARED_KINDS[kind] then
                    kinds[kind] = true
                    any = true
                end
            end
            if any then
                local copy = {}
                for k2, v in pairs(e) do copy[k2] = v end
                copy.kinds = kinds
                out[key] = copy
            end
        end
    end
    return out
end

function ServiceSeen.Places(store, faction)
    if type(store) ~= "table" or type(store.get) ~= "function" then return {} end
    local okM, mine = pcall(store.get, store, "char", ServiceSeen.PLACES)
    if not okM or type(mine) ~= "table" then mine = nil end
    local okS, shared = pcall(store.get, store, "account", ServiceSeen.PLACES)
    if not okS or type(shared) ~= "table" then shared = nil end
    return ServiceSeen.Merged(mine, shared, faction)
end

-- A2-27: once per character, its own places into the account copy, where
-- the account has none by that key.
local function seed(client, store)
    if type(store) ~= "table" or type(store.get) ~= "function" or type(store.set) ~= "function" then return end
    local okD, done = pcall(store.get, store, "char", ServiceSeen.SEEDED)
    if okD and done == true then return end
    local faction = text(ask(client, "faction"))
    if not faction then return end
    local okM, mine = pcall(store.get, store, "char", ServiceSeen.PLACES)
    if okM and type(mine) == "table" then
        local okS, shared = pcall(store.get, store, "account", ServiceSeen.PLACES)
        if not okS or (shared ~= nil and type(shared) ~= "table") then return end
        for key, e in pairs(mine) do
            if type(e) == "table" and (type(shared) ~= "table" or shared[key] == nil) then
                if not share(store, key, e, faction) then return end
                local okA, again = pcall(store.get, store, "account", ServiceSeen.PLACES)
                if okA then shared = again end
            end
        end
    end
    pcall(store.set, store, "char", ServiceSeen.SEEDED, true)
end

function ServiceSeen.Seen(kind, client, store, visit)
    return save(kind, client, store, nil, visit)
end

-- Pure: the kinds a list of gossip options shows, in the order of the
-- options, each once. An option is { type = the game's own option type };
-- anything else, and a type not in GOSSIP_KINDS, is left out.
function ServiceSeen.GossipKinds(options)
    local out, had = {}, {}
    if type(options) ~= "table" then return out end
    for _, o in ipairs(options) do
        local kind
        if type(o) == "table" and type(o.type) == "string" then kind = ServiceSeen.GOSSIP_KINDS[o.type] end
        if kind and KINDS[kind] and not had[kind] then
            had[kind] = true
            out[#out + 1] = kind
        end
    end
    return out
end

-- The sighting half of one talk, from options already read: the report
-- of the one sighting saved (or refused) for all the kinds shown, or
-- nil when no option is a service. A read that raised hands in no list,
-- and no list shows no kind: nil, nothing written. The recorder itself
-- never chooses an option; the choosing is the bank pick's, from the
-- same read (see Declare: one talk, one read, shared by both halves).
local function gossipFromOptions(options, client, store)
    local kinds = ServiceSeen.GossipKinds(options)
    if not kinds[1] then return nil end
    return save(kinds[1], client, store, kinds)
end

-- One gossip window read: the options are read once, never chosen. Nil,
-- and nothing written, when the client has no gossip read, the read
-- raises or answers no list, or no option is a service; else the report
-- of the one sighting saved (or refused) for all the kinds shown.
function ServiceSeen.Gossip(client, store)
    if type(client) ~= "table" or type(client.gossipOptions) ~= "function" then return nil end
    local ok, options = pcall(client.gossipOptions)
    if not ok then return nil end
    return gossipFromOptions(options, client, store)
end

-- Pure: the one bank option of a gossip window, or nil. An option is
-- the bank option when this module's own rule calls it one (GOSSIP_KINDS
-- maps its game type to banker); its words are never read. Nil when
-- there is no bank option, when two or more disagree about which to
-- pick, or when the one bank option carries no id to pick by.
function ServiceSeen.BankOption(options)
    if type(options) ~= "table" then return nil end
    local found
    for _, o in ipairs(options) do
        if type(o) == "table" and ServiceSeen.GOSSIP_KINDS[o.type] == "banker" then
            if found then return nil end
            found = o
        end
    end
    if found == nil then return nil end
    if type(found.id) ~= "number" then return nil end
    return found
end

local function bankRefuse(reason)
    return { kind = "bankSkip", ok = false, reason = reason }
end

-- The pick half of one talk, from options already read (a read that
-- raised, or answered no list, hands in no table). Nil, and nothing
-- attempted, while the client has no pick call: the module is inert.
-- Else a report: ok with the picked option's id, or not ok with the
-- reason nothing was picked (or the pick did not take). A pick that
-- does not take changes nothing: no state is kept here at all.
local function bankPickFromOptions(options, client, settings)
    if type(client.gossipSelect) ~= "function" then return nil end
    local on
    if type(settings) == "table" and type(settings.get) == "function" then
        local okGet, v = pcall(settings.get, settings, ServiceSeen.BANK_SETTING)
        if okGet then on = v end
    end
    if on ~= true then return bankRefuse("the setting is off") end
    if type(client.bankOpen) == "function" then
        local okOpen, open = pcall(client.bankOpen)
        if okOpen and open == true then return bankRefuse("the bank is already open") end
    end
    if type(options) ~= "table" then return bankRefuse("the options cannot be read") end
    local option = ServiceSeen.BankOption(options)
    if option == nil then return bankRefuse("this talk has no one bank option to pick") end
    local okPick, picked = pcall(client.gossipSelect, option.id)
    if not okPick or picked ~= true then return bankRefuse("the pick was refused") end
    return { kind = "bankSkip", ok = true, id = option.id }
end

-- One talk's bank pick (see the header). Nil, and nothing attempted,
-- while the client has no pick call or no gossip read: the module is
-- inert and the talk is the plain game's. Else a report: ok with the
-- picked option's id, or not ok with the reason nothing was picked (or
-- the pick did not take).
function ServiceSeen.BankSkip(client, settings)
    if type(client) ~= "table" then return nil end
    if type(client.gossipSelect) ~= "function" then return nil end
    if type(client.gossipOptions) ~= "function" then return nil end
    local okOpts, options = pcall(client.gossipOptions)
    if not okOpts then options = nil end
    return bankPickFromOptions(options, client, settings)
end

-- Declares the module on kernel k. Usable at once: before the first event
-- last() is nil.
function ServiceSeen.Declare(k)
    local api = {}
    local last
    -- The report of the last bank pick attempted; nil while none was
    -- (the client has no pick call: nothing is attempted).
    local bankLast
    -- The key of the place the last gossip window was saved under: one
    -- visit, counted once (lead section 657). Kept for the session only.
    local visit
    function api.last() return last end
    function api.bankLast() return bankLast end
    k:Module({
        name = ServiceSeen.NAME,
        needs = { "client", "store", "settings", "bus" },
        settings = { {
            key = ServiceSeen.BANK_SETTING, scope = "account", type = "bool", default = true,
            label = "Open the bank straight away",
            help = "When you talk to a banker, the bank opens at once: the talk window's bank option "
                .. "is picked for you. Turn this off to pick it yourself, as the plain game does.",
            group = "bags", synonyms = { "bank", "banker", "talk", "gossip" },
        } },
        provides = { Last = api.last, BankLast = api.bankLast },
        -- Registered here, after the watches of the client, and not in
        -- `events`, so the client hears each window before this does (the
        -- same order as Nav/ProfSeen.lua).
        start = function(ctx)
            -- A2-27: this character's places into the account copy, once.
            pcall(seed, ctx.client, ctx.store)
            if type(ctx.client.watchMerchant) == "function" then ctx.client.watchMerchant() end
            if type(ctx.client.watchBank) == "function" then ctx.client.watchBank() end
            for _, row in ipairs(ServiceSeen.EVENTS) do
                ctx.bus:on(ServiceSeen.NAME, row.event, function()
                    last = ServiceSeen.Seen(row.kind, ctx.client, ctx.store, visit)
                    -- A window of another place ends the gossip visit.
                    if type(last) == "table" and last.ok and last.key ~= visit then visit = nil end
                end)
            end
            -- One talk, one read: the options are read once here, and
            -- the one read feeds both halves of the talk — the sighting
            -- first, the bank pick after it, picked while the talk
            -- stands. A window with no service among its options is no
            -- sighting: the last report stays. The pick keeps no state
            -- between talks.
            ctx.bus:on(ServiceSeen.NAME, ServiceSeen.GOSSIP_EVENT, function()
                if type(ctx.client) ~= "table" or type(ctx.client.gossipOptions) ~= "function" then return end
                local okRead, options = pcall(ctx.client.gossipOptions)
                if not okRead then options = nil end
                local report = gossipFromOptions(options, ctx.client, ctx.store)
                if report then
                    last = report
                    -- The visit this gossip window began: its service
                    -- windows are not counted again.
                    if report.ok then visit = report.key end
                end
                local pick = bankPickFromOptions(options, ctx.client, ctx.settings)
                if pick then bankLast = pick end
            end)
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.serviceSeen = ServiceSeen.Declare(ns)
