local _, ns = ...

-- Tests for ZFlow/Nav/WhereWord.lua (FLOW-PARITY A2-14; lead section 966
-- item 3): the "where" word prints where to quest next, from the whereNext
-- module's answer (Nav/WhereNext.lua, the data), as legacy Flow's /flow
-- where (Modules/Nav/WhereNext.lua :412-437). Its own words; nothing acts.
-- Fails before: there is no WhereWord.

local tests = {}

local function WW() return ns.Nav.WhereWord end
local function X() return ns.Nav.WhereNext end

local function has(lines, text)
    for _, l in ipairs(lines) do
        if type(l) == "string" and l:find(text, 1, true) then return true end
    end
    return false
end

local LIST = {
    { map = 1429, name = "Elwynn Forest", count = 12 },
    { map = 1436, name = "Westfall", count = 7 },
    { map = 1433, count = 2 },
}
local INFO = { level = 9, doneKnown = true, noZone = 0 }

tests["where word A2-14: the zones with quests to take, most first, with counts"] = function(t)
    t.eq(type(WW()), "table")
    if type(WW()) ~= "table" then return end
    local lines = WW().Lines(LIST, nil, INFO)
    t.eq(lines[1], WW().HEAD:format(9))
    t.eq(lines[2], WW().ROW:format("Elwynn Forest", 12))
    t.eq(lines[3], WW().ROW:format("Westfall", 7))
    t.eq(lines[4], WW().ROW:format(WW().NO_NAME:format(1433), 2), "a map with no name says its number")
    t.eq(#lines, 4, "nothing more when everything is known")
end

tests["where word A2-14: a long list is cut; what is not known is said"] = function(t)
    if type(WW()) ~= "table" then return t.ok(false, "no WhereWord") end
    local many = {}
    for i = 1, WW().SHOW + 2 do many[i] = { map = 2000 + i, name = "Zone " .. i, count = 1 } end
    local lines = WW().Lines(many, nil, { level = 20, doneKnown = false, noZone = 3 })
    t.ok(has(lines, WW().MORE:format(2)), table.concat(lines, " / "))
    t.ok(has(lines, WW().DONE_UNKNOWN), "handed-in quests may be counted")
    t.ok(has(lines, WW().NO_ZONE:format(3)), "quests with no zone")
    t.ok(not has(lines, "Zone " .. (WW().SHOW + 1)), "only the first ones shown")
end

-- A2-14 CHANGES-1 (Plexy, lead section 969 item 4): whereNext counts quests
-- it could not rule out (Nav/WhereNext.lua :17-21): a log not read counts
-- quests already in the log, and a race or class not known rules nothing
-- out. The word says each, so the count is not read as "quests you can take".
tests["where word A2-14: a log, race or class not known is said, one line each"] = function(t)
    if type(WW()) ~= "table" then return t.ok(false, "no WhereWord") end
    local function said(info, line)
        local lines = WW().Lines(LIST, nil, info)
        t.ok(has(lines, line), table.concat(lines, " / "))
    end
    said({ level = 9, logKnown = false }, WW().LOG_UNKNOWN)
    said({ level = 9, raceKnown = false }, WW().RACE_UNKNOWN)
    said({ level = 9, classKnown = false }, WW().CLASS_UNKNOWN)
    local all = WW().Lines(LIST, nil, { level = 9, logKnown = true, raceKnown = true, classKnown = true })
    t.ok(not has(all, WW().LOG_UNKNOWN) and not has(all, WW().RACE_UNKNOWN) and not has(all, WW().CLASS_UNKNOWN),
        "known: no such line")
end

tests["where word A2-14: no answer says why; an empty answer says so"] = function(t)
    if type(WW()) ~= "table" then return t.ok(false, "no WhereWord") end
    t.eq(WW().Lines(nil, X().WHY_NO_QUESTIE, nil), { WW().WHY:format(X().WHY_NO_QUESTIE) })
    t.eq(WW().Lines(nil, X().WHY_READING, nil), { WW().WHY:format(X().WHY_READING) .. " " .. WW().AGAIN })
    t.eq(WW().Lines({}, nil, { level = 30 }), { WW().NONE:format(30) })
    t.eq(WW().Lines({}, nil, {}), { WW().NONE_LEVEL })
end

tests["where word A2-14: the word prints whereNext's answer in chat"] = function(t)
    if type(WW()) ~= "table" then return t.ok(false, "no WhereWord") end
    local c = ns.make.fakeClient()
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    k:Module({ name = "whereNext", provides = { Zones = function() return LIST, nil, INFO end } })
    WW().Declare(k, d)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    t.eq(type(d.commands[WW().WORD]), "function")
    if type(d.commands[WW().WORD]) ~= "function" then return end
    local before = #c.printed
    d.commands[WW().WORD]("")
    local said = {}
    for i = before + 1, #c.printed do said[#said + 1] = tostring(c.printed[i]) end
    t.ok(has(said, WW().ROW:format("Elwynn Forest", 12)), table.concat(said, " / "))
    t.eq(type(d.help[WW().WORD]), "string", "listed in help")
end

-- A2-14 (lead section 992 item 1): a zone with a known XP total says it.
tests["where word A2-14: a zone's XP is said when known"] = function(t)
    if type(WW()) ~= "table" then return t.ok(false, "no WhereWord") end
    local list = { { map = 1, name = "Westfall", count = 7, xp = 4200 }, { map = 2, name = "Duskwood", count = 3 } }
    local lines = WW().Lines(list, nil, { level = 20 })
    t.eq(lines[2], WW().ROW_XP:format("Westfall", 7, 4200))
    t.eq(lines[3], WW().ROW:format("Duskwood", 3), "no total known: the count alone")
end

return tests
