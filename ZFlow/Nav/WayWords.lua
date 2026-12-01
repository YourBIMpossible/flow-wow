local _, ns = ...
-- Z-Flow: the waypoint words past "x y" (lead section 460, parity rows
-- A1-39, A1-41, A1-42). The /way command hands its text here first; a
-- text this file does not take goes on to N.Waypoint.Set as before.
--   A1-39  "Zone Name x y [label]" for a zone the player is not in: the
--          zone's map is found by its name (client.mapName over the map
--          numbers, read once). The player's own zone stays N.Waypoint's.
--   A1-41  "repair", "vendor", "flight", "inn", "bank", "auction", "mail":
--          a waypoint at the nearest one this character has seen
--          (N.Errand.Find, saved places only), or a nearer one the
--          player's own Questie add-on lists (as Flow's
--          Modules/Nav/Services.lua; the answer then says it is from
--          Questie, never that it was seen). Flow's other words for
--          them are taken too (WW.ALIAS, its ALIAS table: sell, taxi, fly,
--          flightmaster, innkeeper, hearth, banker, ah, auctioneer,
--          mailbox). With none known the line names the kind and says how
--          one comes to be known (WW.NONE; Flow: "it learns each one you
--          use").
--   A1-42  a party member's name: a waypoint where they stand now. It
--          stays where it was set; "follow" is the word that keeps pointing
--          at them. The arrow menu's row "Waypoint at <name>" does the same.
-- Compared with Flow Modules/Nav/Waypoint.lua: W.Parse (zone names through
-- C_Map.GetMapInfo over map numbers 1 to 2500) and W:SetFromText (a name
-- follows the member there; here it is a waypoint, follow stays its own
-- word). LOOK ONLY: nothing moves, targets or speaks for the player.
-- Not tested in game: the map-name scan is a first guess.
--
--   WW.Declare(k, diag) -> api
--     api.Take(text) -> true, line when the text was one of these words
--                       (set or turned down), false when it is not
--     api.At(which)  -> true, line or nil, line: which is a party unit or name
--     api.SetFromText(text) -> true, line | false, line (A1-40): any text
--                       the way word takes, in one place, as Flow's
--                       W:SetFromText: these words first (Take), else
--                       "x y [label]" or "Zone x y" on the map you are on
--                       (N.Waypoint.Set), the same path as the way word.
--                       false: nothing was set (no text, or not a waypoint).
--     api.Prompt()   -> true | false, WW.NO_BOX (A1-40): opens the client's
--                       input box (client.inputBox) with WW.PROMPT; what is
--                       typed goes through SetFromText and its line is said
--                       in chat. As Flow's waypoint popup
--                       (Modules/Nav/Waypoint.lua:217-231), opened from the
--                       arrow menu's "Set a waypoint..." row (Menu.lua:575;
--                       here that row is a lead patch on UI/ArrowMenu.lua).
--   WW.Word(word) -> the place word it means ("sell" -> "vendor"), any
--     case, or nil for a word that is no place.                       pure
ns.Nav = ns.Nav or {}
local N = ns.Nav

local WW = {}
N.WayWords = WW

WW.NAME = "wayWords"
WW.MAP_MAX = 2500      -- map numbers read for a zone's name, as Flow does
-- The word typed -> N.Errand's kind.
WW.ERRANDS = { repair = "repair", vendor = "vendor", flight = "flight", inn = "inn",
    bank = "bank", auction = "auction", mail = "mail" }
-- Flow's other words for the same places (Modules/Nav/Waypoint.lua, ALIAS).
WW.ALIAS = { sell = "vendor", taxi = "flight", fly = "flight", flightmaster = "flight",
    innkeeper = "inn", hearth = "inn", banker = "bank", ah = "auction", auctioneer = "auction",
    mailbox = "mail" }
-- What each place is called in a line (Flow's Services.lua LABEL).
WW.NAMES = { repair = "repair vendor", vendor = "vendor", flight = "flight master", inn = "innkeeper",
    bank = "banker", auction = "auctioneer", mail = "mailbox" }
-- No place of that kind known: which kind, and how one comes to be known.
WW.NONE = "no %s is known yet: each one is learned when you use it, so visit one and try again; nothing changed."
-- A1-41 (b), lead section 1122: why none, said truly, once Questie was asked.
WW.NONE_NO_QUESTIE = "no %s known on this map yet: one is learned when you talk to it, and the Questie add-on's list is used when it is installed. Nothing changed."
WW.NONE_NEAR = "no %s known on this map: none you or your party have met here, and your Questie add-on lists none near you. Nothing changed."
-- A1-40: the waypoint box's line, and what is said with no box to open.
WW.PROMPT = "Type or paste a waypoint: coordinates, a zone and coordinates, a place (repair, bank, inn...)"
    .. " or a party member's name.\ne.g. 45.2 63.1  or  <zone name> 45.2 63.1 <label>  or  repair"
WW.NO_BOX = "the waypoint box cannot be opened here; type the way word instead."
WW.EMPTY = "nothing was typed; nothing changed."

function WW.Word(word)
    if type(word) ~= "string" then return nil end
    local w = word:lower()
    w = WW.ALIAS[w] or w
    if WW.ERRANDS[w] then return w end
    return nil
end

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function WW.Declare(k, diag)
    local api = {}
    local ctx
    -- Lower-cased map name -> map number, read once and kept for the
    -- session (until the module stops); a map renamed mid-session is not
    -- seen until then.
    local zoneIds

    local function client() return ctx and ctx.client or k.client end

    local function ask(name, ...)
        local c = client()
        if type(c) ~= "table" or type(c[name]) ~= "function" then return nil end
        local ok, v = pcall(c[name], ...)
        if ok then return v end
        return nil
    end

    local function slot()
        local W = N.Waypoint
        local store = ctx and ctx.store or k.store
        if not W then return nil end
        return W.Slot(store)
    end

    -- -> true, the line to say, and was the waypoint set?
    local function setAt(map, x, y, label)
        local W = N.Waypoint
        if type(W) ~= "table" then return true, "waypoints are not loaded." end
        if label and #label > W.LABEL_MAX then label = label:sub(1, W.LABEL_MAX) end
        local wp, why = W.SetAt(slot(), map, x, y, label)
        if not wp then return true, tostring(why) .. "; nothing changed.", false end
        return true, "waypoint set: " .. tostring(W.Text(wp)) .. ".", true
    end

    local function set(map, x, y, label)
        local done, line = setAt(map, x, y, label)
        return done, line
    end

    local function zoneByName(name)
        if not zoneIds then
            zoneIds = {}
            for id = 1, WW.MAP_MAX do
                local n = ask("mapName", id)
                if type(n) == "string" and n ~= "" and not zoneIds[n:lower()] then zoneIds[n:lower()] = id end
            end
        end
        return zoneIds[name:lower()]
    end

    local function member(which)
        local party = ask("party")
        if type(party) ~= "table" or type(which) ~= "string" then return nil end
        local want = which:lower()
        for _, m in ipairs(party) do
            if type(m) == "table" and type(m.unit) == "string"
                and (m.unit == which or (type(m.name) == "string" and m.name:lower() == want)) then
                return m
            end
        end
        return nil
    end

    function api.At(which)
        local m = member(which)
        if not m then return nil, "no party member " .. tostring(which) .. "." end
        local name = type(m.name) == "string" and m.name or m.unit
        local at = ask("unitPosition", m.unit)
        if type(at) ~= "table" or at.map == nil or not finite(at.x) or not finite(at.y) then
            return nil, "where " .. name .. " is is not known (another map or an instance); nothing changed."
        end
        return set(at.map, at.x, at.y, name)
    end

    local function errand(word)
        local E = ns.Errand
        local kind = E and E.KINDS and E.KINDS[WW.ERRANDS[word]]
        if not kind or type(E.Find) ~= "function" then return true, "nearest places are not loaded." end
        local ok, place, why = pcall(E.Find, kind, client(), ctx and ctx.store or k.store, ctx and ctx.use or k.use)
        if not ok or type(place) ~= "table" or place.map == nil then
            -- Questie's list is still being gone through: a later ask may have one.
            if ok and why ~= nil and why == N.READING and type(E.READING) == "string" then return true, E.READING end
            local name = WW.NAMES[word] or word
            if ok and why == N.NO_QUESTIE then return true, WW.NONE_NO_QUESTIE:format(name) end
            if ok and why == N.NONE_NEAR then return true, WW.NONE_NEAR:format(name) end
            return true, WW.NONE:format(name)
        end
        local step
        if type(E.Step) == "function" then step = E.Step(place) end
        local done, line, isSet = setAt(place.map, place.x, place.y, step and step.label or E.LABELS[kind])
        -- A place from the player's own Questie, or a party member's, is said
        -- to be that (A1-41).
        if isSet and type(E.Origin) == "function" then
            local said = E.Origin(place)
            if said then line = line .. " " .. said end
        end
        return done, line
    end

    function api.Take(text)
        if type(text) ~= "string" then return false end
        local body = text:match("^%s*(.-)%s*$")
        local head, rest = body:match("^(%S+)%s*(.*)$")
        if head and (head:lower() == "way" or head:lower() == "/way") then body = rest end
        local word = WW.Word(body)
        if word then return errand(word) end
        if not body:find("%d") and body:find("^%S+$") then
            if member(body) then
                local _, line = api.At(body)
                return true, line
            end
            return false
        end
        local W = N.Waypoint
        if type(W) ~= "table" then return false end
        local parsed = W.Parse(body)
        if not parsed or not parsed.zone then return false end
        local here = ask("position")
        local mine
        if type(here) == "table" then mine = ask("mapName", here.map) end
        if type(mine) == "string" and mine:lower() == parsed.zone:lower() then return false end
        local map = zoneByName(parsed.zone)
        if not map then return true, "no zone named " .. parsed.zone .. " is known; nothing changed." end
        return set(map, parsed.x, parsed.y, parsed.label)
    end

    -- A1-40: one path for any waypoint text, as the way word takes it.
    function api.SetFromText(text)
        if type(text) ~= "string" or not text:find("%S") then return false, WW.EMPTY end
        local took, line = api.Take(text)
        if took then return true, line end
        local W = N.Waypoint
        if type(W) ~= "table" then return false, "waypoints are not loaded." end
        local here = ask("position")
        local zoneName
        if type(here) == "table" then zoneName = ask("mapName", here.map) end
        local wp, why = W.Set(slot(), here, text, zoneName)
        if wp then return true, "waypoint set: " .. tostring(W.Text(wp)) .. "." end
        return false, tostring(why) .. "; nothing changed."
    end

    -- A1-40: the waypoint box. Nothing is set until something is typed.
    function api.Prompt()
        local c = client()
        if type(c) ~= "table" or type(c.inputBox) ~= "function" then return false, WW.NO_BOX end
        local ok, shown = pcall(c.inputBox, WW.PROMPT, function(text)
            local _, line = api.SetFromText(text)
            if type(line) == "string" and type(c.print) == "function" then
                -- The add-on's title read inside the pcall too (Lazy's
                -- CHANGES-1): a missing id or title never raises here, and
                -- the line is then said with no prefix (CHANGES-2).
                pcall(function()
                    local id = k.id or ns.id
                    local said = line
                    if type(id) == "table" and type(id.title) == "string" then said = id.title .. ": " .. line end
                    c.print(said)
                end)
            end
        end)
        if not ok or shown ~= true then return false, WW.NO_BOX end
        return true
    end

    k:Module({
        name = WW.NAME,
        needs = { "client", "store" },
        provides = {
            Take = function(text) return api.Take(text) end,
            At = function(which) return api.At(which) end,
            SetFromText = function(text) return api.SetFromText(text) end,
            Prompt = function() return api.Prompt() end,
        },
        start = function(c) ctx = c end,
        stop = function() zoneIds = nil end,
    })

    return api
end

ns.wayWords = WW.Declare(ns, ns.diag)
