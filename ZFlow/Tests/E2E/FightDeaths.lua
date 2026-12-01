local _, ns = ...
-- Parity row C-64 (a) (lead section 1054; Zen-3's PLAN, from-zen RESULTS
-- "PLANs C-43 and C-64"; Flow Modules/Deaths.lua): the "fights deaths"
-- word lists the session's deaths, newest first (yours, and a group
-- member's from the combat log), and "fights deaths <n>" shows that death's
-- hits. It is rec:deaths' first caller. Words only: no window, nothing
-- opens at a death. A group member's name is said in chat only, never put
-- in diag or saved data. Every event is written by hand; made-up names.
-- Fails before: "fights deaths" was read as "fights death".
local tests = {}
local F = ns.Fights

local ME, MOB, MATE = "Player-1-0000AAAA", "Creature-0-1-0000CCCC", "Player-1-0000BBBB"

-- ---------------------------------------------------------------- pure
tests["fights deaths C-64: how long ago, in our words"] = function(t)
    if type(F.Ago) ~= "function" then return t.ok(false, "no Fights.Ago") end
    t.eq(F.Ago(100, 112), "12 s ago")
    t.eq(F.Ago(100, 100), "0 s ago")
    t.eq(F.Ago(100, 280), "3 min ago")
    t.eq(F.Ago(nil, 280), F.AGO_UNKNOWN)
    t.eq(F.Ago(100, nil), F.AGO_UNKNOWN)
    t.eq(F.Ago(300, 100), F.AGO_UNKNOWN, "a death after now is not timed")
end

tests["fights deaths C-64: the list, newest first; none says so"] = function(t)
    if type(F.DeathListLines) ~= "function" then return t.ok(false, "no Fights.DeathListLines") end
    t.eq(F.DeathListLines({}, 100), { F.NO_DEATH })
    t.eq(F.DeathListLines(nil, 100), { F.NO_DEATH })
    local deaths = {
        { at = 190, you = false, who = "Quillaby", party = true, rows = {} },
        { at = 100, you = true, rows = { { before = 1, ability = "Bite", source = "Hollow Wolf", amount = 30 } } },
    }
    t.eq(F.DeathListLines(deaths, 200), {
        F.DEATHS_HEAD:format(2),
        F.DEATH_ROW:format(1, "10 s ago", F.DEATH_GROUP:format("Quillaby")),
        F.DEATH_ROW:format(2, "1 min ago", F.DEATH_YOU),
    })
    t.eq(F.DEATH_ROW:format(1, "10 s ago", F.DEATH_GROUP:format("Quillaby")), "1. 10 s ago: Quillaby (group)")
end

tests["fights deaths C-64: one death: your hits, or a group member's none, said so"] = function(t)
    if type(F.DeathOneLines) ~= "function" then return t.ok(false, "no Fights.DeathOneLines") end
    local deaths = {
        { at = 190, you = false, who = "Quillaby", party = true, rows = {} },
        { at = 100, you = true, rows = { { before = 1.5, ability = "Bite", source = "Hollow Wolf", amount = 30 } } },
    }
    t.eq(F.DeathOneLines(deaths, 1), { F.NO_HITS_OTHER:format("Quillaby") })
    t.eq(F.NO_HITS_OTHER:format("Quillaby"),
        "Quillaby died in your group; no hits are read for others, so there is nothing to list.",
        "pinned; no player line names Flow")
    local mine = F.DeathOneLines(deaths, 2)
    t.eq(mine[2], "1.5s before: Bite 30 from Hollow Wolf", "the hit, as fights death says it")
    t.ok(mine[1]:find("you died.", 1, true) ~= nil, mine[1])
    t.eq(F.DeathOneLines(deaths, 3), { F.NO_SUCH_DEATH:format(3, 2) })
    t.eq(F.DeathOneLines({}, 1), { F.NO_DEATH })
    t.eq(F.DeathOneLines({ { at = 5, you = true, rows = {} } }, 1)[1], "you died. No damage to you was read before it.")
end

-- ---------------------------------------------------------------- e2e
local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setVersion("0.1.0")
    c.setGuid("player", ME)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function said(c, rest)
    local before = #c.printed
    c.slashes[ns.id.slash](rest)
    local out = {}
    for i = before + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return out
end

local function has(lines, text)
    for _, l in ipairs(lines) do
        if tostring(l):find(text, 1, true) then return true end
    end
    return false
end

-- You die to a wolf; 30 seconds later a group member dies.
local function twoDeaths(c)
    c.setCombat(true)
    c.combatLog(1000, "SPELL_DAMAGE", false, MOB, "Hollow Wolf", 0, 0, ME, "Zarkon", 0, 0, 17253, "Bite", 1, 30, 0)
    c.advance(1, 1)
    c.fire("PLAYER_DEAD")
    c.advance(30, 4)
    c.combatLog(1000, "UNIT_DIED", false, nil, nil, 0, 0, MATE, "Quillaby", 2, 0)
end

tests["fights deaths C-64: the word lists both deaths, newest first, typed in any case"] = function(t)
    if type(F.DEATHS_HEAD) ~= "string" then return t.ok(false, "no Fights.DEATHS_HEAD") end
    local c = boot()
    t.eq(said(c, "fights deaths"), { ns.id.title .. ": " .. F.NO_DEATH }, "none yet")
    twoDeaths(c)
    local out = said(c, "Fights DEATHS")
    local all = table.concat(out, " | ")
    t.eq(out[1], ns.id.title .. ": " .. F.DEATHS_HEAD:format(2), all)
    t.eq(out[2], ns.id.title .. ": " .. F.DEATH_ROW:format(1, "0 s ago", F.DEATH_GROUP:format("Quillaby")), all)
    t.eq(out[3], ns.id.title .. ": " .. F.DEATH_ROW:format(2, "30 s ago", F.DEATH_YOU), all)
    t.ok(not has(said(c, "fights deaths"), "you died."), "the list is not the last death's report")
    t.ok(has(said(c, "fights death"), "Bite 30 from Hollow Wolf"), "fights death is as before")
end

tests["fights deaths C-64: deaths <n> shows that death's hits; a group member's has none"] = function(t)
    if type(F.DEATHS_HEAD) ~= "string" then return t.ok(false, "no Fights.DEATHS_HEAD") end
    local c = boot()
    twoDeaths(c)
    local mine = said(c, "fights Deaths 2")
    t.ok(has(mine, "you died.") and has(mine, "Bite 30 from Hollow Wolf"), table.concat(mine, " | "))
    t.eq(said(c, "FIGHTS deaths 1"), { ns.id.title .. ": " .. F.NO_HITS_OTHER:format("Quillaby") })
    t.eq(said(c, "fights deaths 7"), { ns.id.title .. ": " .. F.NO_SUCH_DEATH:format(7, 2) })
end

tests["fights deaths C-64: nothing opens at a death, and a group name is in no diag or saved data"] = function(t)
    if type(F.DEATHS_HEAD) ~= "string" then return t.ok(false, "no Fights.DEATHS_HEAD") end
    local c = boot()
    local windows = 0
    if type(c.kitWindows) == "table" then windows = #c.kitWindows end
    twoDeaths(c)
    said(c, "fights deaths")
    said(c, "fights deaths 1")
    if type(c.kitWindows) == "table" then t.eq(#c.kitWindows, windows, "no window made") end
    c.fire("PLAYER_LOGOUT")
    local seen = {}
    local function holds(v)
        if type(v) == "string" then return v:find("Quillaby", 1, true) ~= nil end
        if type(v) ~= "table" or seen[v] then return false end
        seen[v] = true
        for key, x in pairs(v) do
            if holds(key) or holds(x) then return true end
        end
        return false
    end
    t.eq(holds(c.saved(ns.id.accountDB)), false, "not in the account's saved data (diag included)")
    t.eq(holds(c.saved(ns.id.charDB)), false, "not in the character's saved data")
end

-- Zen-3's plan (lead section 1056): an eleventh death drops the oldest; the
-- list says the ten kept, newest first.
tests["fights deaths C-64: an eleventh death drops the oldest from the list"] = function(t)
    if type(F.DeathListLines) ~= "function" then return t.ok(false, "no Fights.DeathListLines") end
    local rec = F.New()
    rec:setMe(ME)
    for i = 1, F.KEEP_DEATHS + 1 do rec:died(i) end
    local lines = F.DeathListLines(rec:deaths(), 20)
    t.eq(#lines, F.KEEP_DEATHS + 1, "the head and ten rows")
    t.eq(lines[1], F.DEATHS_HEAD:format(F.KEEP_DEATHS))
    t.eq(lines[2], F.DEATH_ROW:format(1, "9 s ago", F.DEATH_YOU), "the newest, at 11")
    t.eq(lines[#lines], F.DEATH_ROW:format(F.KEEP_DEATHS, "18 s ago", F.DEATH_YOU), "the oldest kept, at 2")
end

-- Lazy's N2 (lead section 1072): an hour or more is said in hours.
-- Fails before: "120 min ago".
tests["fights deaths C-64 N2: an hour or more is said in hours"] = function(t)
    if type(F.AGO_HOURS) ~= "string" then return t.ok(false, "no Fights.AGO_HOURS") end
    t.eq(F.Ago(0, 59 * 60 + 59), "59 min ago", "under an hour: minutes")
    t.eq(F.Ago(0, 3600), "1 h ago")
    t.eq(F.Ago(0, 2 * 3600 + 59 * 60), "2 h ago", "whole hours, rounded down")
end

-- Lazy's N1 (lead section 1072): "fights deaths <not a number>" shows the
-- list, not "there is no death 0". Through the real slash path, any case.
-- Fails before: it said NO_SUCH_DEATH.
tests["fights deaths C-64 N1: deaths and a word that is no number show the list"] = function(t)
    if type(F.DEATHS_HEAD) ~= "string" then return t.ok(false, "no Fights.DEATHS_HEAD") end
    local c = boot()
    twoDeaths(c)
    local list = said(c, "fights deaths")
    t.eq(said(c, "Fights Deaths ABC"), list, "the list")
    t.eq(said(c, "FIGHTS DEATHS abc 2"), list, "still the list")
    t.eq(said(c, "fights deaths 2")[1] ~= list[1], true, "a number still shows that death")
end

return tests
