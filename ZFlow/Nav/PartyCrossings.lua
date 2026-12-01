local _, ns = ...
-- Party crossings (FLOW-PARITY B-01, option (1), lead section 1102; Zen-3's
-- PLAN B-01; Flow Modules/Nav/Crossings.lua b657e6e5:284-313 offered five
-- crossings it typed in itself, which owner section 611 forbids here). Party
-- members who run the add-on tell each other the boats and zeppelins they
-- learned on their own trips (Nav/Crossings.lua, account
-- learned.places.crossings), so a player who never crossed still gets the
-- step, from a member who did. Built as Nav/PartyPlaces.lua (A2-29).
--
-- WHAT IS SENT: only the player's own learned crossings that the crossings
-- step would use (N.CrossingUsable: both ends known, on two continents,
-- taken N.CROSSING_SURE times): how (boat, zeppelin or not known) and each
-- end's continent, map, spot and name. Never the wait, the trip count or
-- anything received from another member.
--
-- WHERE RECEIVED CROSSINGS GO: account P.STORE, keyed by the two ends, each
-- { key = "party:<key>", how, a, b, seen = N.CROSSING_SURE, from = the
-- member's name, source = "party", at }. Never into the player's own list.
-- Nav/Crossings.lua's way reads them, while P.SETTING is on (Twin's CH1,
-- lead section 1108), after the player's own: a crossing of
-- your own that joins the same two maps wins; a step on a member's crossing
-- carries sharedBy, and Nav/Travel.lua says "(from <member>)" after it.
--
-- SAFETY: add-on messages only, on the "PARTY" channel only, only in a
-- party (not alone, not in a raid), only while P.SETTING is on (off by
-- default; it gates sending and keeping alike). A send at most every EVERY
-- seconds, only crossings new since the last send (all again once when a
-- member joins), at most MAX_PARTS messages a send. Received: own echo,
-- anyone not in the party, another channel and anything P.Decode refuses
-- are dropped; at most MAX_SHARED kept. Nothing received is run, printed
-- or used as a format.
--
-- Messages (prefix P.Prefix(): ns.id.commPrefix and "X"), each at most
-- MAX_BYTES: "<ver>|X|<seq>|<count>|<crossing>~<crossing>..."
--   crossing = "<how>,<cont>,<map>,<x>,<y>,<name>,<cont>,<map>,<x>,<y>,<name>"
-- x and y in ten-thousandths of the map; a name may be empty.
--
-- Pure:
--   P.Mine(list, faction) -> rows { how, a = { cont, map, x, y, name }, b }
--   P.Encode(rows, ver) -> messages, number of rows that fit
--   P.Decode(message, ver) -> { seq, count, crossings = rows } or nil, why
--   P.Key(row) -> "map:x:y>map:x:y" (the two ends, rounded)
-- Module "partyCrossings" provides Shared() -> list.
-- Not tested in game: the two-client game test is an owner item.
ns.Nav = ns.Nav or {}
local N = ns.Nav
local P = {}
N.PartyCrossings = P

P.NAME = "partyCrossings"
P.SETTING = "party.crossingsShare"
P.STORE = "learned.places.partyCrossings"
P.CHANNEL = "PARTY"
P.KIND = "X"
P.MAX_BYTES = 255
P.MAX_PARTS = 3
P.MAX_PER_MESSAGE = 2
P.MAX_SHARED = 40
P.MAX_NAME = 48
P.MAX_MAP_DIGITS = 6
P.MAX_CONT_DIGITS = 4
P.SCALE = 10000
P.EVERY = 30         -- seconds between sends, at least
P.HOW = { boat = true, zeppelin = true }

function P.Prefix()
    return tostring(ns.id.commPrefix) .. P.KIND
end

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function onMap(v) return finite(v) and v >= 0 and v <= 1 end

local function wholeNum(v, digits)
    return finite(v) and v >= 0 and v == math.floor(v) and #tostring(v) <= digits
end

-- A name fit to send and keep: none of the message's separators, no "%",
-- no control characters, capped. Empty is "not known".
local function goodName(s)
    if s == nil or s == "" then return true end
    if type(s) ~= "string" or #s > P.MAX_NAME then return false end
    return s:find("[%c|~,%%]") == nil
end

local function endOf(p)
    if type(p) ~= "table" or not wholeNum(p.cont, P.MAX_CONT_DIGITS) or not wholeNum(p.map, P.MAX_MAP_DIGITS)
        or not onMap(p.x) or not onMap(p.y) or not goodName(p.name) then
        return nil
    end
    local name = nil
    if p.name ~= "" then name = p.name end
    return { cont = p.cont, map = p.map, x = p.x, y = p.y, name = name }
end

function P.Mine(list, faction)
    local rows = {}
    if type(list) ~= "table" or type(N.CrossingUsable) ~= "function" then return rows end
    for _, cr in ipairs(list) do
        if type(cr) == "table" and cr.source == nil and N.CrossingUsable(cr, faction) then
            local a, b = endOf(cr.a), endOf(cr.b)
            local how = nil
            if P.HOW[cr.how] then how = cr.how end
            if a and b and a.cont ~= b.cont then rows[#rows + 1] = { how = how, a = a, b = b } end
        end
    end
    return rows
end

local function spot(v) return math.floor(v * P.SCALE + 0.5) end

function P.Key(row)
    return ("%d:%d:%d>%d:%d:%d"):format(row.a.map, spot(row.a.x), spot(row.a.y), row.b.map, spot(row.b.x), spot(row.b.y))
end

-- A value as text, or "" when there is none.
local function textOf(v)
    if v == nil then return "" end
    return v
end

local function endText(e)
    return ("%d,%d,%d,%d,%s"):format(e.cont, e.map, spot(e.x), spot(e.y), textOf(e.name))
end

function P.Text(row)
    return textOf(row.how) .. "," .. endText(row.a) .. "," .. endText(row.b)
end

function P.Encode(rows, ver)
    if type(rows) ~= "table" then rows = {} end
    local room = P.MAX_BYTES - #(("%s|%s|%d|%d|"):format(tostring(ver), P.KIND, P.MAX_PARTS, P.MAX_PARTS))
    local bodies, cur, inCur, used = {}, "", 0, 0
    for _, row in ipairs(rows) do
        local text = P.Text(row)
        if #text <= room then
            if cur ~= "" and (#cur + 1 + #text > room or inCur >= P.MAX_PER_MESSAGE) then
                if #bodies + 1 >= P.MAX_PARTS then break end
                bodies[#bodies + 1] = cur
                cur, inCur = "", 0
            end
            if cur == "" then cur = text else cur = cur .. "~" .. text end
            inCur = inCur + 1
        end
        used = used + 1
    end
    if cur ~= "" then bodies[#bodies + 1] = cur end
    local msgs = {}
    for i, body in ipairs(bodies) do
        msgs[i] = ("%s|%s|%d|%d|%s"):format(tostring(ver), P.KIND, i, #bodies, body)
    end
    return msgs, used
end

local function number(s, digits)
    if type(s) ~= "string" or s == "" or #s > digits or s:find("^%d+$") == nil then return nil end
    return tonumber(s)
end

local function decodeEnd(contT, mapT, xT, yT, name)
    local cont, map = number(contT, P.MAX_CONT_DIGITS), number(mapT, P.MAX_MAP_DIGITS)
    local x, y = number(xT, 5), number(yT, 5)
    if not cont or not map or not x or not y or x > P.SCALE or y > P.SCALE then return nil end
    if not goodName(name) then return nil end
    local e = { cont = cont, map = map, x = x / P.SCALE, y = y / P.SCALE }
    if name ~= "" then e.name = name end
    return e
end

local function decodeCrossing(text)
    local f = {}
    for part in (text .. ","):gmatch("([^,]*),") do f[#f + 1] = part end
    if #f ~= 11 then return nil end
    local how = nil
    if f[1] ~= "" then
        if not P.HOW[f[1]] then return nil end
        how = f[1]
    end
    local a = decodeEnd(f[2], f[3], f[4], f[5], f[6])
    local b = decodeEnd(f[7], f[8], f[9], f[10], f[11])
    if not a or not b or a.cont == b.cont then return nil end
    return { how = how, a = a, b = b }
end

function P.Decode(msg, ver)
    if type(msg) ~= "string" then return nil, "not text" end
    if #msg > P.MAX_BYTES then return nil, "too long" end
    local v, kind, seqText, countText, body = msg:match("^(%d+)|(%a)|(%d+)|(%d+)|(.*)$")
    if not v then return nil, "malformed" end
    if tonumber(v) ~= tonumber(ver) then return nil, "unknown version" end
    if kind ~= P.KIND then return nil, "unknown kind" end
    local seq, count = number(seqText, 2), number(countText, 2)
    if not seq or not count or seq < 1 or count < 1 or count > P.MAX_PARTS or seq > count then
        return nil, "bad part number"
    end
    if body == "" then return nil, "no crossings" end
    local crossings = {}
    for text in (body .. "~"):gmatch("([^~]*)~") do
        if #crossings >= P.MAX_PER_MESSAGE then return nil, "too many crossings" end
        local row = decodeCrossing(text)
        if not row then return nil, "bad crossing" end
        crossings[#crossings + 1] = row
    end
    return { seq = seq, count = count, crossings = crossings }
end

-- A sender's name without its realm, capped; nil when not a name.
local function plain(name)
    if type(name) ~= "string" then return nil end
    local base = name:match("^([^%-]+)")
    if not base or #base > P.MAX_NAME or base:find("[%c|%%]") then return nil end
    return base
end

function P.Declare(k)
    local ctx = nil
    local cancels = {}
    local sentKeys = {}         -- key -> true once sent
    local members = nil
    local sentAt = nil
    local prefixOk = false

    local function client()
        if not ctx then return nil end
        return ctx.client
    end

    local function on()
        if not ctx then return false end
        local s = ctx.settings
        if type(s) ~= "table" or type(s.get) ~= "function" then return false end
        local ok, v = pcall(s.get, s, P.SETTING)
        return ok and v == true
    end

    local function ask(name, ...)
        local c = client()
        if type(c) ~= "table" or type(c[name]) ~= "function" then return nil end
        local ok, v = pcall(c[name], ...)
        if ok then return v end
        return nil
    end

    local function me() return plain(ask("playerName")) end

    -- The other party members' names, or nil when not in a party (alone, a
    -- raid, or not known).
    local function party()
        if ask("grouped") ~= true then return nil end
        local rows = ask("party")
        if type(rows) ~= "table" then return nil end
        local names = {}
        for _, r in ipairs(rows) do
            if type(r) == "table" and type(r.unit) == "string" and r.unit:find("^raid") then return nil end
            if type(r) == "table" then
                local n = plain(r.name)
                if n then names[n] = true end
            end
        end
        return names
    end

    local function now()
        local t = ask("now")
        if finite(t) then return t end
        return nil
    end

    local function saved(path)
        if not ctx then return nil end
        local st = ctx.store
        if type(st) ~= "table" or type(st.get) ~= "function" then return nil end
        local ok, v = pcall(st.get, st, "account", path)
        if ok and type(v) == "table" then return v end
        return nil
    end

    local function check()
        if not on() or not prefixOk then return end
        local t = now()
        if not t then return end
        if sentAt and t - sentAt < P.EVERY then return end
        if not party() then return end
        sentAt = t
        local fresh = {}
        for _, row in ipairs(P.Mine(saved(N.CROSSING_PLACES or "learned.places.crossings"), ask("faction"))) do
            if not sentKeys[P.Key(row)] then fresh[#fresh + 1] = row end
        end
        if not fresh[1] then return end
        local msgs, used = P.Encode(fresh, ns.id.commVersion)
        for _, m in ipairs(msgs) do
            if ask("addonSend", P.Prefix(), m, P.CHANNEL) ~= true then return end
        end
        for i = 1, used do sentKeys[P.Key(fresh[i])] = true end
    end

    local function roster()
        local names = party()
        if not names then
            members, sentKeys = nil, {}
            return
        end
        -- Someone new: everything again at the next send.
        for who in pairs(names) do
            if not members or not members[who] then sentKeys = {} end
        end
        members = names
    end

    local function keep(who, rows)
        if not ctx then return end
        local st = ctx.store
        if type(st) ~= "table" or type(st.set) ~= "function" then return end
        local out, n = {}, 0
        for key, e in pairs(saved(P.STORE) or {}) do
            out[key] = e
            n = n + 1
        end
        local at = ask("clock")
        if not finite(at) then at = nil end
        local changed = false
        for _, row in ipairs(rows) do
            local key = P.Key(row)
            if out[key] ~= nil or n < P.MAX_SHARED then
                if out[key] == nil then n = n + 1 end
                out[key] = { key = "party:" .. key, how = row.how, a = row.a, b = row.b,
                    seen = N.CROSSING_SURE, from = who, source = "party", at = at }
                changed = true
            end
        end
        if changed then pcall(st.set, st, "account", P.STORE, out) end
    end

    local function receive(prefix, text, channel, sender)
        if prefix ~= P.Prefix() or channel ~= P.CHANNEL then return end
        if not on() then return end
        local who = plain(sender)
        if not who or who == me() then return end
        local names = party()
        if not names or not names[who] then return end
        local d = P.Decode(text, ns.id.commVersion)
        if not d then return end
        keep(who, d.crossings)
    end

    local api = {}
    -- The crossings members sent, as a list, in the order of their keys.
    function api.Shared()
        local keys, out = {}, {}
        local all = saved(P.STORE) or {}
        for key in pairs(all) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do
            if type(all[key]) == "table" then out[#out + 1] = all[key] end
        end
        return out
    end

    k:Setting({ key = P.SETTING, scope = "account", type = "bool", default = false,
        label = "Share learned boats and zeppelins with your party", group = "party",
        help = "While you are in a party, tells party members who use this add-on the boats and zeppelins"
            .. " you learned on your own trips, and uses the ones they send, kept apart from your own"
            .. " (a crossing of your own for the same two maps comes first). Off: nothing is sent,"
            .. " kept or used. Add-on data only, never to chat, a raid or anyone else.",
        synonyms = { "party", "share", "boat", "zeppelin", "crossing", "group" } })

    k:Module({
        name = P.NAME,
        needs = { "client", "settings", "store" },
        provides = { Shared = api.Shared },
        start = function(c)
            ctx = c
            local cl = c.client
            if type(cl.addonPrefix) == "function" then
                local ok, v = pcall(cl.addonPrefix, P.Prefix())
                prefixOk = ok and v == true
            end
            cancels[#cancels + 1] = cl.listen("GROUP_ROSTER_UPDATE", function() pcall(roster) end)
            cancels[#cancels + 1] = cl.listen("CHAT_MSG_ADDON", function(...) pcall(receive, ...) end)
            cancels[#cancels + 1] = cl.onFrame(function() pcall(check) end)
        end,
        stop = function()
            for _, cancel in ipairs(cancels) do
                if type(cancel) == "function" then pcall(cancel) end
            end
            cancels = {}
            ctx = nil
            sentKeys, members, sentAt = {}, nil, nil
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.partyCrossings = P.Declare(ns)
