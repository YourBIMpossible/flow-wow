local _, ns = ...

-- Point me at a quest (owner fault F8 (a), lead sections 1162, 1163; Zen-3's
-- findings §3 (a)): the owner could not change where the arrow points. This
-- is the list behind the arrow menu's "Point me at a quest..." row (the row
-- itself is the lead's, in UI/ArrowMenu.lua) and the "quest point" word.
-- Flow b657e6e5 had "Go here next" on a step (Modules/Nav/Nav.lua
-- :3115-3143, N:Select, saved per character as nav.selectedKey); this is
-- the same idea for a quest of the log, in our own words.
--
-- A quest whose step is on the planned route is moved to the route's front
-- (tripRoute.First); any other is saved per character (char QP.PATH) and
-- the quest arrow (Nav/QuestRead.lua N.QuestWatch) takes that quest first.
-- The pick is forgotten when the quest leaves the log. Look only: nothing
-- is accepted, handed in, tracked or abandoned in the game.
--
--   QP.Items(rows, chosen) -> { { key = "pick.<id>", text, checked } ... }
--     pure. rows = { { id, title, level, zone } } (level, zone may be nil);
--     lowest level first (no level last), then the title; at most QP.MAX;
--     text "<title> (<zone>)", or the title alone with no zone read; then
--     { key = "pick.off", text = QP.OFF } while one is chosen.
--   QP.KeyId(key) -> quest id | "off" | nil   pure
--   QP.Declare(k[, diag]) -> api, module "questPick" providing Items,
--     Point, Chosen, Choose:
--     api.Items()       the items for the menu, read now
--     api.Point(id)     "route" | "picked" | "off" (id nil) | nil (not a
--                       quest of the log that can be done)
--     api.Chosen()      the saved quest id, or nil
--     api.Choose(key)   a menu key: "pick.<id>" or "pick.off"; nil for
--                       any other key
--
-- Reads: the quest log (client.questLog), and from the player's Questie at
-- runtime each quest's level and zone (nil when not known). No new client
-- read.

ns.Nav = ns.Nav or {}
local QP = {}
ns.Nav.QuestPick = QP

QP.NAME = "questPick"
QP.PATH = "nav.questPick"   -- char
QP.MAX = 15
QP.PREFIX = "pick."
QP.OFF = "Back to the usual order"
QP.WORD = "quest"
QP.SUBWORD = "point"
QP.HELP = "quest point <quest name or number>: the arrow leads to that quest first; quest point off: the usual order"
QP.SAID_PICKED = "The arrow leads to %s first."
QP.SAID_ROUTE = "%s is next on your route."
QP.SAID_OFF = "The arrow is back to the usual order."
QP.SAID_UNKNOWN = "%s is not a quest in your log that is still to do."
QP.SAID_HOW = "Say quest point and a quest's name or number, or quest point off."

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

function QP.Items(rows, chosen)
    local out = {}
    if type(rows) ~= "table" then return out end
    local list = {}
    for _, r in ipairs(rows) do
        if type(r) == "table" and r.id ~= nil and type(r.title) == "string" and r.title ~= "" then
            list[#list + 1] = r
        end
    end
    table.sort(list, function(a, b)
        local la, lb = finite(a.level), finite(b.level)
        if la ~= lb then return la end
        if la and a.level ~= b.level then return a.level < b.level end
        if a.title ~= b.title then return a.title < b.title end
        return tostring(a.id) < tostring(b.id)
    end)
    for i, r in ipairs(list) do
        if i > QP.MAX then break end
        local text = r.title
        if type(r.zone) == "string" and r.zone ~= "" then text = text .. " (" .. r.zone .. ")" end
        out[#out + 1] = { key = QP.PREFIX .. tostring(r.id), text = text, checked = r.id == chosen }
    end
    if chosen ~= nil then out[#out + 1] = { key = QP.PREFIX .. "off", text = QP.OFF } end
    return out
end

function QP.KeyId(key)
    if type(key) ~= "string" or key:sub(1, #QP.PREFIX) ~= QP.PREFIX then return nil end
    local rest = key:sub(#QP.PREFIX + 1)
    if rest == "off" then return "off" end
    return tonumber(rest)
end

-- A quest of the log the arrow can lead to: in it, not failed.
local function doable(row)
    return type(row) == "table" and row.failed ~= true
end

function QP.Declare(k, diag)
    local api = {}
    local ctx

    local function client() return ctx and ctx.client end

    local function logRows()
        local N = ns.Nav
        if type(N.QuestLogRows) ~= "function" then return nil end
        local ok, rows = pcall(N.QuestLogRows, client())
        if ok and type(rows) == "table" then return rows end
        return nil
    end

    local function rowOf(id)
        for _, r in ipairs(logRows() or {}) do
            if r.id == id and doable(r) then return r end
        end
        return nil
    end

    -- Each doable quest with its level and zone, when Questie gives them.
    local function rows()
        local log = logRows()
        if log == nil then return {} end
        local c = client()
        local qdb = ask(c, "questieModule", "QuestieDB")
        local places
        local N = ns.Nav
        local at = ask(c, "position")
        if type(N.QuestiePlaces) == "function" and type(at) == "table" then
            local okP, p = pcall(N.QuestiePlaces, c, log, at.map)
            if okP then places = p end
        end
        local out = {}
        for _, r in ipairs(log) do
            if doable(r) then
                local row = { id = r.id, title = r.title }
                if type(qdb) == "table" and type(qdb.QueryQuestSingle) == "function" then
                    local okL, lv = pcall(qdb.QueryQuestSingle, r.id, "questLevel")
                    if okL and finite(lv) then row.level = lv end
                end
                if places ~= nil and type(N.QuestZone) == "function" then
                    local okZ, map = pcall(N.QuestZone, r, places)
                    if okZ and map ~= nil then
                        local info = ask(c, "mapInfo", map)
                        local name
                        if type(info) == "table" then name = info.name end
                        if type(name) ~= "string" or name == "" then name = ask(c, "mapName", map) end
                        if type(name) == "string" and name ~= "" then row.zone = name end
                    end
                end
                out[#out + 1] = row
            end
        end
        return out
    end

    function api.Chosen()
        if not ctx then return nil end
        local ok, v = pcall(ctx.store.get, ctx.store, "char", QP.PATH)
        if ok and v ~= nil then return v end
        return nil
    end

    local function keep(id)
        if not ctx then return false end
        local ok, done = pcall(ctx.store.set, ctx.store, "char", QP.PATH, id)
        return ok and done ~= false
    end

    function api.Items()
        if not ctx then return {} end
        return QP.Items(rows(), api.Chosen())
    end

    -- The step of the planned route that is this quest's: its place in the
    -- route's view (1 = the step shown now), or nil.
    local function onRoute(id)
        local trip = ctx.use and ctx.use("tripRoute")
        if type(trip) ~= "table" or type(trip.View) ~= "function" then return nil, nil end
        local ok, view = pcall(trip.View)
        if not ok or type(view) ~= "table" or type(view.stops) ~= "table" then return nil, trip end
        for n, s in ipairs(view.stops) do
            if type(s) == "table" and s.quest == id then return n, trip end
        end
        return nil, trip
    end

    function api.Point(id)
        if not ctx then return nil end
        if id == nil then
            keep(nil)
            return "off"
        end
        if rowOf(id) == nil then return nil end
        local n, trip = onRoute(id)
        if n ~= nil and type(trip.First) == "function" then
            local ok, moved = pcall(trip.First, n)
            if ok and moved == true then
                keep(nil)
                return "route"
            end
        end
        keep(id)
        return "picked"
    end

    function api.Choose(key)
        local id = QP.KeyId(key)
        if id == nil then return nil end
        if id == "off" then return api.Point(nil) end
        return api.Point(id)
    end

    -- The quest named, by its number or its title (any case; a title that
    -- holds the words when no title is the same).
    local function named(words)
        local number = tonumber(words)
        local list = logRows() or {}
        if number ~= nil then
            for _, r in ipairs(list) do
                if r.id == number and doable(r) then return r end
            end
        end
        local part = nil
        for _, r in ipairs(list) do
            if doable(r) and type(r.title) == "string" then
                local title = r.title:lower()
                if title == words then return r end
                if part == nil and title:find(words, 1, true) then part = r end
            end
        end
        return part
    end

    function api.Words(rest)
        if not ctx then return end
        local c = client()
        local idt = k.id or ns.id
        local function say(line) c.print(idt.title .. ": " .. line) end
        local words = tostring(rest or ""):lower():match("^%s*(.-)%s*$")
        if words == "" then return say(QP.SAID_HOW) end
        if words == "off" then
            api.Point(nil)
            return say(QP.SAID_OFF)
        end
        local r = named(words)
        if r == nil then return say(QP.SAID_UNKNOWN:format(words)) end
        local how = api.Point(r.id)
        if how == "route" then return say(QP.SAID_ROUTE:format(r.title)) end
        if how == "picked" then return say(QP.SAID_PICKED:format(r.title)) end
        return say(QP.SAID_UNKNOWN:format(words))
    end

    k:Module({
        name = QP.NAME,
        needs = { "client", "store" },
        provides = {
            Items = function() return api.Items() end,
            Point = function(id) return api.Point(id) end,
            Chosen = function() return api.Chosen() end,
            Choose = function(key) return api.Choose(key) end,
        },
        start = function(c) ctx = c end,
        stop = function() ctx = nil end,
    })

    if diag and type(diag.commands) == "table" then
        local prior = diag.commands[QP.WORD]
        diag.commands[QP.WORD] = function(rest)
            local word, more = tostring(rest or ""):lower():match("^%s*(%S*)(.*)$")
            if word == QP.SUBWORD then return api.Words(more) end
            if type(prior) == "function" then return prior(rest) end
            if ctx then ctx.client.print((k.id or ns.id).title .. ": " .. QP.SAID_HOW) end
        end
        if type(diag.help) == "table" then diag.help[QP.WORD] = QP.HELP end
    end
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.questPick = QP.Declare(ns, ns.diag)
