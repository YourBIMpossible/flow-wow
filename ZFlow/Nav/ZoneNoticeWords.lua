local _, ns = ...

-- FLOW-PARITY A2-24, the no-window part (lead sections 1074, 1075), after
-- legacy Flow's zone bar (Modules/Nav/ZoneNotice.lua b657e6e5: the words
-- :63-74, Quest here :176-184, No thanks :185-188). The notice itself is
-- Nav/ZoneNotice.lua's (data only, its rules and its setting, OFF as made:
-- lead section 659). Here it is said once in chat when it comes up, once a
-- visit to that zone, and answered with two words:
--   <slash> zone here   you quest here: the zone is not brought up again
--                       (ZoneNotice QuestHere, kept as Z.YES). The route
--                       does not read that answer yet, so nothing here
--                       says it does (lead section 1075).
--   <slash> zone no     not brought up again (ZoneNotice NoThanks)
--   <slash> zone note   the note again, or that there is none
-- Anything else after "zone" (and "zone" alone) is Nav/ZoneLeft.lua's word,
-- as before. With the setting off nothing is said, and the answers say it
-- is off. Our own words. The bar is the drawing lane's (Muse).
--
-- Pure:
--   ZW.Lines(notice, slash) -> the note's lines ({} with no notice)
-- ZW.Declare(k, diag) -> api; module "zoneNoticeWords".
ns.Nav = ns.Nav or {}
local N = ns.Nav
local ZW = {}
N.ZoneNoticeWords = ZW

ZW.NAME = "zoneNoticeWords"
ZW.WORD = "zone"
ZW.HEAD = "%s has nothing for you right now: %s"
ZW.BETTER = "%s has %d quests for your level."
ZW.BETTER_ONE = "%s has 1 quest for your level."
ZW.HINT = "Say %s zone here if you mean to quest here, or %s zone no; either way this zone is not brought up again."
ZW.HERE_DONE = "%s: noted that you quest here. It is not brought up again."
ZW.NO_DONE = "%s: it is not brought up again."
ZW.NONE = "There is no zone note to answer right now."
-- No player line names Flow (lead section 1076).
ZW.OFF = "The zone note is off; switch on \"%s\" in the settings to have it."
ZW.THIS_ZONE = "This zone"
ZW.HELP_MORE = "; zone here or zone no answers the zone note, zone note says it again"

local function nameOf(notice)
    local z = notice.zone
    if type(z) == "table" and type(z.name) == "string" and z.name ~= "" then return z.name end
    return ZW.THIS_ZONE
end

function ZW.Lines(notice, slash)
    if type(notice) ~= "table" then return {} end
    local Z = N.ZoneNotice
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
    if type(u) == "number" and u > 0 and type(Z) == "table" then
        if u == 1 then out[#out + 1] = Z.UNPLACED_ONE else out[#out + 1] = Z.UNPLACED:format(u) end
    end
    out[#out + 1] = ZW.HINT:format(tostring(slash), tostring(slash))
    return out
end

function ZW.Declare(k, diag)
    local api = {}
    local ctx
    local saidFor = nil      -- the map the note was said for, this visit

    local function client()
        if ctx and ctx.client then return ctx.client end
        return k.client
    end
    local function slash()
        local id = k.id or ns.id
        if type(id) == "table" then return tostring(id.slash) end
        return ""
    end
    local function tell(line)
        local c = client()
        if type(c) ~= "table" or type(c.print) ~= "function" then return end
        local id = k.id or ns.id
        pcall(c.print, id.title .. ": " .. tostring(line))
    end
    local function notices()
        if type(k.use) ~= "function" then return nil end
        local ok, z = pcall(k.use, N.ZoneNotice.NAME)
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
    local function settings()
        if ctx and ctx.settings then return ctx.settings end
        return k.settings
    end
    local function on()
        local s = settings()
        if type(s) ~= "table" then return false end
        local ok, v = pcall(s.get, s, N.ZoneNotice.SETTING)
        return ok and v == true
    end
    local function label()
        local s = settings()
        if type(s) ~= "table" then return N.ZoneNotice.SETTING end
        local ok, row = pcall(s.row, s, N.ZoneNotice.SETTING)
        if ok and type(row) == "table" and type(row.label) == "string" then return row.label end
        return N.ZoneNotice.SETTING
    end

    -- The notice came up (or went): said once a visit.
    local function changed(map)
        if map == nil then return end
        if saidFor == map then return end
        local n = current()
        if not n then return end
        saidFor = map
        for _, line in ipairs(ZW.Lines(n, slash())) do tell(line) end
    end

    local function answer(word)
        if not on() then return tell(ZW.OFF:format(label())) end
        local n = current()
        if not n then return tell(ZW.NONE) end
        local z = notices()
        local fn = z.NoThanks
        local done = ZW.NO_DONE
        if word == "here" then fn, done = z.QuestHere, ZW.HERE_DONE end
        local ok, kept = pcall(fn)
        if ok and kept then tell(done:format(nameOf(n))) else tell(ZW.NONE) end
    end

    function api.Lines() return ZW.Lines(current(), slash()) end

    if diag and type(diag.commands) == "table" then
        local prior = diag.commands[ZW.WORD]
        diag.commands[ZW.WORD] = function(rest, raw)
            local sub = tostring(rest or ""):lower():match("^%s*(%S*)")
            if sub == "here" or sub == "no" then return answer(sub) end
            if sub == "note" then
                if not on() then return tell(ZW.OFF:format(label())) end
                local lines = api.Lines()
                if #lines == 0 then return tell(ZW.NONE) end
                for _, line in ipairs(lines) do tell(line) end
                return
            end
            if type(prior) == "function" then return prior(rest, raw) end
        end
        if type(diag.help) == "table" then
            local was = diag.help[ZW.WORD]
            if type(was) == "string" then diag.help[ZW.WORD] = was .. ZW.HELP_MORE end
        end
    end

    k:Module({
        name = ZW.NAME,
        needs = { "client", "settings", "bus" },
        provides = { Lines = function() return api.Lines() end },
        start = function(c)
            ctx = c
            saidFor = nil
            c.bus:on(ZW.NAME, N.ZoneNotice.EVENT, changed)
            -- A new zone is a new visit.
            c.bus:on(ZW.NAME, "ZONE_CHANGED_NEW_AREA", function() saidFor = nil end)
        end,
        stop = function() ctx, saidFor = nil, nil end,
    })
    return api
end

ns.zoneNoticeWords = ZW.Declare(ns, ns.diag)
