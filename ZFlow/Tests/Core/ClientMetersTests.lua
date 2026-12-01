-- c.groupThreat() / c.damageMeter() (FLOW-PARITY D-33, the lead reads Zen's
-- Rotation/Meters.lua asks for). Rows { name, value, me, hidden }; nil when
-- the read is not on this client or failed. No game client is involved:
-- both reads are first guesses, not seen in game on 16001.
-- Red before the code: neither function on either client.
local _, ns = ...

local SECRET = {}

local function env(extra)
    local e = {
        issecretvalue = function(v) return v == SECRET end,
        UnitExists = function(u) return u == "target" or u == "player" or u == "party1" or u == "party2" end,
        UnitIsUnit = function(a, b) return a == b end,
        UnitName = function(u) return ({ player = "Me", party1 = "Ann", party2 = "Bo" })[u] end,
    }
    for k, v in pairs(extra or {}) do e[k] = v end
    return e
end

return {
    ["c.groupThreat: you first, then the party; no place on the list is left out"] = function(t)
        if type(ns.make.client({}).groupThreat) ~= "function" then return t.ok(false, "no c.groupThreat") end
        local c = ns.make.client(env({
            UnitDetailedThreatSituation = function(u, mob)
                t.eq(mob, "target")
                if u == "player" then return false, 1, 40, 35, 400 end
                if u == "party1" then return true, 3, 100, 100, 1000 end
                return nil
            end,
        }))
        local rows = c.groupThreat()
        t.eq(#rows, 2)
        t.eq(rows[1].name, "Me")
        t.eq(rows[1].value, 40)
        t.eq(rows[1].me, true)
        t.eq(rows[1].hidden, false)
        t.eq(rows[2].name, "Ann")
        t.eq(rows[2].value, 100)
        t.eq(rows[2].me, false)
    end,

    ["c.groupThreat: a hidden share is handed on, marked, never looked at"] = function(t)
        local c = ns.make.client(env({
            UnitDetailedThreatSituation = function(u)
                if u == "player" then return false, 1, SECRET end
                return nil
            end,
        }))
        local rows = c.groupThreat()
        t.eq(#rows, 1)
        t.ok(rawequal(rows[1].value, SECRET))
        t.eq(rows[1].hidden, true)
        t.eq(rows[1].me, true)
    end,

    ["c.groupThreat: no read is nil, no target is an empty list"] = function(t)
        t.eq(ns.make.client(env()).groupThreat(), nil, "no such call")
        t.eq(ns.make.client(env({ UnitDetailedThreatSituation = function() error("no") end })).groupThreat(), nil,
            "raised")
        local c = ns.make.client(env({
            UnitExists = function() return false end,
            UnitDetailedThreatSituation = function() return false, 1, 40 end,
        }))
        t.eq(#c.groupThreat(), 0)
    end,

    ["c.damageMeter: the game's order, per second, and who you are"] = function(t)
        if type(ns.make.client({}).damageMeter) ~= "function" then return t.ok(false, "no c.damageMeter") end
        local asked
        local c = ns.make.client(env({
            Enum = { DamageMeterSessionType = { Current = 1 }, DamageMeterType = { DamageDone = 0 } },
            C_DamageMeter = {
                GetCombatSessionFromType = function(session, kind)
                    asked = { session, kind }
                    return { combatSources = {
                        { name = "Ann", amountPerSecond = 90, isLocalPlayer = false },
                        { name = "Me", amountPerSecond = 120, isLocalPlayer = true },
                        { name = SECRET, amountPerSecond = SECRET, isLocalPlayer = false },
                        { name = "Bad", amountPerSecond = "x" },
                    } }
                end,
            },
        }))
        local rows = c.damageMeter()
        t.eq(asked[1], 1)
        t.eq(asked[2], 0)
        t.eq(#rows, 3)
        t.eq(rows[1].name, "Ann")
        t.eq(rows[1].value, 90)
        t.eq(rows[2].me, true)
        t.eq(rows[2].hidden, false)
        t.eq(rows[3].hidden, true)
        t.ok(rawequal(rows[3].value, SECRET))
        t.ok(rawequal(rows[3].name, SECRET))
    end,

    ["c.damageMeter: not on this client, a raised call, no fight yet"] = function(t)
        t.eq(ns.make.client(env()).damageMeter(), nil, "no C_DamageMeter")
        local enum = { DamageMeterSessionType = { Current = 1 }, DamageMeterType = { DamageDone = 0 } }
        t.eq(ns.make.client(env({ Enum = enum, C_DamageMeter = {} })).damageMeter(), nil, "no such call")
        t.eq(ns.make.client(env({ Enum = enum, C_DamageMeter = {
            GetCombatSessionFromType = function() error("no") end } })).damageMeter(), nil, "raised")
        t.eq(#ns.make.client(env({ Enum = enum, C_DamageMeter = {
            GetCombatSessionFromType = function() return nil end } })).damageMeter(), 0, "no fight yet")
    end,

    ["fake client: the meter lists are missing until set; a secret is marked"] = function(t)
        local c = ns.make.fakeClient()
        if type(c.setGroupThreat) ~= "function" then return t.ok(false, "no c.setGroupThreat") end
        t.eq(c.groupThreat(), nil)
        t.eq(c.damageMeter(), nil)
        c.setGroupThreat({ { name = "Me", value = 40, me = true }, { name = "Ann", value = c.SECRET } })
        local rows = c.groupThreat()
        t.eq(#rows, 2)
        t.eq(rows[1].hidden, false)
        t.eq(rows[1].me, true)
        t.eq(rows[2].hidden, true)
        t.ok(rawequal(rows[2].value, c.SECRET))
        c.setDamageMeter({ { name = c.SECRET, value = 5 }, { name = "x", value = "bad" } })
        rows = c.damageMeter()
        t.eq(#rows, 1)
        t.eq(rows[1].hidden, true)
        c.setDamageMeter(nil)
        t.eq(c.damageMeter(), nil)
    end,

    -- Twin's review of d4c2fb96, N2: the three cases with no test.
    ["c.damageMeter: a hidden isLocalPlayer is not you; the row is kept"] = function(t)
        local c = ns.make.client(env({
            Enum = { DamageMeterSessionType = { Current = 1 }, DamageMeterType = { DamageDone = 0 } },
            C_DamageMeter = { GetCombatSessionFromType = function()
                return { combatSources = { { name = "Ann", amountPerSecond = 90, isLocalPlayer = SECRET } } }
            end },
        }))
        local rows = c.damageMeter()
        t.eq(#rows, 1)
        t.eq(rows[1].me, false)
        t.eq(rows[1].hidden, false)
        t.eq(rows[1].value, 90)
    end,

    ["c.damageMeter: a hidden session or a hidden list is no read"] = function(t)
        local enum = { DamageMeterSessionType = { Current = 1 }, DamageMeterType = { DamageDone = 0 } }
        t.eq(ns.make.client(env({ Enum = enum, C_DamageMeter = {
            GetCombatSessionFromType = function() return SECRET end } })).damageMeter(), nil, "session")
        t.eq(ns.make.client(env({ Enum = enum, C_DamageMeter = {
            GetCombatSessionFromType = function() return { combatSources = SECRET } end } })).damageMeter(), nil,
            "list")
    end,

    ["c.groupThreat: the group not read is no read"] = function(t)
        local c = ns.make.client(env({
            UnitExists = function(u)
                if u == "target" then return true end
                error("no")
            end,
            UnitDetailedThreatSituation = function() return false, 1, 40 end,
        }))
        t.eq(c.groupThreat(), nil)
    end,
}
