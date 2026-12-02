local _, ns = ...

-- The zone notice bar (FLOW-PARITY A2-24, lead sections 659, 1074, 1075;
-- Flow Modules/Nav/ZoneNotice.lua b657e6e5: the bar :63-74, Quest here
-- :176-184, No thanks :185-188). The notice itself is Nav/ZoneNotice.lua's
-- (data only, merged at ac46138d): after a while in a zone with no quests
-- in the player's level range it names the zone, says why, and names one
-- with quests. The chat words (Nav/ZoneNoticeWords.lua) say it once; this
-- is the bar that stands while the notice is up: the note's own lines and
-- two buttons, "Quest here" and "No thanks", on the data module's own
-- QuestHere / NoThanks. Each answer is kept by the data module and puts
-- the notice away itself (ZoneNotice.QuestHere / NoThanks), so the bar
-- only follows: it stands when zoneNotice.changed says a notice came up
-- (with its map) and goes when it says the notice was put away (nil) —
-- however that happened, an answer here, the typed words, a quest of the
-- player's gaining a step here, or the setting turned off (the data
-- module's own looks retract the notice then). The bar keeps no answer
-- and no setting of its own; nav.zoneNotice stays OFF as made, and with
-- it off the data module raises no notice, so no bar.
--
-- LOOK ONLY: a button calls ZoneNotice's QuestHere or NoThanks and
-- nothing else; neither changes a route, an arrow or a setting
-- (Nav/ZoneNotice.lua: QuestHere / NoThanks).
--   ZB.Lines(notice) -> the bar's lines: the note's lines (ZoneNoticeWords'
--     own words) without the typed-words hint — the buttons are the answer.
--   ZB.Declare(k) -> api     api.Refresh(), api.Close(), api.Shown()
--   ns.zoneNoticeBar         the same api, declared at load.
-- Not tested in game.

local ZB = {}
ns.ZoneNoticeBar = ZB

ZB.NAME = "zoneNoticeBar"
ZB.ID = "zoneNoticeBar"
ZB.HEADER = "Zone notice"
ZB.HERE = "Quest here"
ZB.NO = "No thanks"
ZB.WIDTH = 440

local function nameOf(notice)
    local ZW = ns.Nav and ns.Nav.ZoneNoticeWords
    local z = type(notice) == "table" and notice.zone or nil
    if type(z) == "table" and type(z.name) == "string" and z.name ~= "" then return z.name end
    if type(ZW) == "table" then return ZW.THIS_ZONE end
    return "This zone"
end

-- The note's lines in the words module's own words, minus its hint line:
-- on the bar the two buttons are how the player answers.
function ZB.Lines(notice)
    if type(notice) ~= "table" then return {} end
    local Z = ns.Nav and ns.Nav.ZoneNotice
    local ZW = ns.Nav and ns.Nav.ZoneNoticeWords
    if type(Z) ~= "table" or type(ZW) ~= "table" then return {} end
    local out = { ZW.HEAD:format(nameOf(notice), tostring(notice.reason)) }
    local b = notice.better
    if type(b) == "table" and type(b.name) == "string" and type(b.count) == "number" then
        if b.count == 1 then
            out[#out + 1] = ZW.BETTER_ONE:format(b.name)
        else
            out[#out + 1] = ZW.BETTER:format(b.name, b.count)
        end
    end
    local u = notice.unplaced
    if type(u) == "number" and u > 0 then
        if u == 1 then out[#out + 1] = Z.UNPLACED_ONE else out[#out + 1] = Z.UNPLACED:format(u) end
    end
    return out
end

function ZB.Declare(k)
    local api = {}
    local ctx = nil
    local handle = nil

    local function client()
        if ctx then return ctx.client end
        return nil
    end

    local function problems(where, why)
        if k.problems then k.problems:add(ZB.NAME, where, tostring(why)) end
    end

    local function notices()
        if type(k.use) ~= "function" then return nil end
        local Z = ns.Nav and ns.Nav.ZoneNotice
        if type(Z) ~= "table" then return nil end
        local ok, z = pcall(k.use, Z.NAME)
        if ok and type(z) == "table" then return z end
        return nil
    end

    local function current()
        local z = notices()
        if not z or type(z.Notice) ~= "function" then return nil end
        local ok, n = pcall(z.Notice)
        if ok and type(n) == "table" then return n end
        return nil
    end

    -- An answer: the bar goes first, then the data module's own call,
    -- which keeps the answer and puts the notice away (its changed event
    -- says so too, to a bar already gone).
    local function choose(word)
        api.Close()
        local z = notices()
        if not z or type(z[word]) ~= "function" then return end
        local ok, err = pcall(z[word])
        if not ok then problems(word, err) end
    end

    local function tree(notice)
        local children = {}
        for _, line in ipairs(ZB.Lines(notice)) do
            children[#children + 1] = { kind = "line", text = line, wrap = true }
        end
        children[#children + 1] = { kind = "footer", buttons = {
            { kind = "button", key = "questHere", text = ZB.HERE, onClick = function() choose("QuestHere") end },
            { kind = "button", key = "noThanks", text = ZB.NO, onClick = function() choose("NoThanks") end },
        } }
        local id = k.id or ns.id
        return ns.Kit.Window({ id = ZB.ID, title = id.title .. ": " .. ZB.HEADER,
            width = ZB.WIDTH, fit = true, movable = true, closable = true, escape = true,
            children = children })
    end

    -- Stand with the notice that is up, or go when there is none.
    function api.Refresh()
        local notice = current()
        if not notice then
            api.Close()
            return false
        end
        local c = client()
        if type(c) ~= "table" or type(c.kitWindow) ~= "function" then return false end
        local okT, t = pcall(tree, notice)
        if not okT or type(t) ~= "table" then
            problems("tree", t)
            return false
        end
        if handle then
            handle.update(t)
            handle.show(true)
            return true
        end
        local prefix = ""
        if k.id and type(k.id.framePrefix) == "string" then prefix = k.id.framePrefix end
        local point, width, height = ns.Kit.Place(nil, t)
        handle = c.kitWindow(ZB.ID, t, {
            name = prefix .. "ZoneNotice",
            point = point, width = width, height = height,
            onClose = function() end,
            failed = function(err) problems("draw", err) end,
        })
        if not handle then
            problems("window", "the client could not draw the window")
            return false
        end
        handle.show(true)
        return true
    end

    function api.Close()
        if handle then handle.close() end
    end

    function api.Shown()
        return handle ~= nil and handle.shown() == true
    end

    k:Module({
        name = ZB.NAME,
        needs = { "client", "bus" },
        provides = { Refresh = api.Refresh, Close = api.Close, Shown = api.Shown },
        start = function(c)
            ctx = c
            handle = nil
            local Z = ns.Nav and ns.Nav.ZoneNotice
            if type(Z) == "table" and type(c.bus) == "table" and type(c.bus.on) == "function" then
                c.bus:on(ZB.NAME, Z.EVENT, function(map)
                    if map == nil then api.Close() else api.Refresh() end
                end)
            end
            api.Refresh()
        end,
        stop = function()
            api.Close()
            ctx = nil
            handle = nil
        end,
    })

    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.zoneNoticeBar = ZB.Declare(ns)
