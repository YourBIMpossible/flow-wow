local _, ns = ...

-- FLOW-PARITY D-33, the no-window step (lead section 1079; Zen-3's PLAN,
-- from-zen RESULTS "PLAN D-33 Flow Meters"; Flow Modules/Meters.lua
-- b657e6e5:1-27, M.Pick :96-102, M.Sort :117-127, M.IsDummy :130-132): who
-- has the most threat and damage per second, the top two and you (the
-- third when you are one of them). Readable values are sorted; hidden ones
-- keep the game's order, are never compared and only reach string.format.
-- The two client reads (c.damageMeter, c.groupThreat) are the lead's; these
-- tests put them on their own fake. Made-up names.
-- Fails before: no Rotation/Meters.lua.

local tests = {}
local function M() return ns.Meters end

-- A hidden value: shown, never compared or added.
local function refuse() error("a hidden value was compared", 2) end
local function secret(text)
    return setmetatable({}, { __lt = refuse, __le = refuse, __eq = refuse, __add = refuse, __sub = refuse,
        __concat = refuse, __tostring = function() return text end })
end

local function names(rows)
    local out = {}
    for i, r in ipairs(rows) do out[i] = r.name end
    return out
end

-- ------------------------------------------------------------------ pure
tests["meters D-33: readable values sorted, the top two and you, at most n"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    local list = {
        { name = "Ann", value = 50 }, { name = "Bo", value = 300 }, { name = "Cy", value = 120 },
        { name = "Me", value = 10, me = true }, { name = "Di", value = 200 },
    }
    t.eq(names(M().Rows(list, 3)), { "Bo", "Di", "Me" }, "top two, then you")
    list[4].value = 250
    t.eq(names(M().Rows(list, 3)), { "Bo", "Me", "Di" }, "you in the top two: the third too")
    t.eq(names(M().Rows(list, 5)), { "Bo", "Me", "Di", "Cy", "Ann" })
    list[4].value = 1
    t.eq(names(M().Rows(list, 4)), { "Bo", "Di", "Cy", "Me" }, "more rows: you in the last one")
    t.eq(names(M().Rows(list, 10)), { "Bo", "Di", "Cy", "Ann", "Me" }, "never more than there are")
    t.eq(M().Rows({}, 3), {})
    t.eq(M().Rows(nil, 3), {})
    t.eq(list[1].name, "Ann", "the list handed in is not sorted")
end

tests["meters D-33: hidden values keep the game's order and are never compared"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    local list = {
        { name = "Ann", value = secret("50"), hidden = true }, { name = "Bo", value = secret("300"), hidden = true },
        { name = "Me", value = secret("10"), hidden = true, me = true }, { name = "Di", value = secret("200"), hidden = true },
    }
    local ok, rows = pcall(M().Rows, list, 3)
    t.eq(ok, true, "no comparison: " .. tostring(rows))
    if not ok then return end
    t.eq(names(rows), { "Ann", "Bo", "Me" }, "the game's order; you are third")
    local okL, lines = pcall(M().Lines, M().DPS, list, 3)
    t.eq(okL, true, "said without a comparison: " .. tostring(lines))
    if okL then
        t.eq(lines[1], M().HEAD_HIDDEN:format(M().DPS))
        t.ok(lines[2]:find("Ann", 1, true) ~= nil, lines[2])
    end
end

tests["meters D-33: one hidden value keeps the whole list in the game's order"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    local list = { { name = "Ann", value = 5 }, { name = "Bo", value = secret("9"), hidden = true }, { name = "Cy", value = 7 } }
    local ok, rows = pcall(M().Rows, list, 3)
    t.eq(ok, true)
    if ok then t.eq(names(rows), { "Ann", "Bo", "Cy" }) end
end

tests["meters D-33: a training dummy, and when the meters say anything"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    t.eq(M().IsDummy("Training Dummy"), true)
    t.eq(M().IsDummy("Heroic training DUMMY"), true)
    t.eq(M().IsDummy("Hogger"), false)
    t.eq(M().IsDummy(nil), false)
    t.eq(M().IsDummy(secret("Dummy")), false, "a hidden name is not looked at")
    t.eq(M().Show(true, nil), true, "in a group")
    t.eq(M().Show(false, "Training Dummy"), true, "solo at a dummy")
    t.eq(M().Show(false, "Hogger"), false)
    t.eq(M().Show(nil, nil), false)
end

tests["meters D-33: the lines, in our words"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    local list = { { name = "Bo", value = 1234 }, { name = "Me", value = 56, me = true } }
    t.eq(M().Lines(M().DPS, list, 3), {
        M().HEAD:format(M().DPS),
        M().ROW:format(1, "Bo", "1.2k", ""),
        M().ROW:format(2, "Me", "56", M().YOU),
    })
    t.eq(M().ROW:format(2, "Me", "56", M().YOU), "  2. Me 56 (you)")
    t.eq(M().Lines(M().THREAT, {}, 3), { M().HEAD:format(M().THREAT), M().EMPTY })
end

-- ------------------------------------------------------------------- word
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    -- Twin's N1: grouped is the game's own read, client.grouped().
    c.setGrouped(opts.party ~= nil and #opts.party > 0)
    if opts.target then c.setTargetName(opts.target) end
    -- The lead's reads (lead-meters d4c2fb96): set on the fake; left unset
    -- they answer nil, a client with no such read.
    if opts.threat ~= nil then c.setGroupThreat(opts.threat) end
    if opts.damage ~= nil then c.setDamageMeter(opts.damage) end
    local k = ns.Kernel({}, c)
    local d = ns.Diag.Start(k)
    if type(M()) == "table" then M().Declare(k, d) end
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return k, c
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
        if l:find(text, 1, true) then return true end
    end
    return false
end

tests["meters D-33 word: in a group, threat then damage per second"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    local _, c = start({ party = { { unit = "party1", name = "Bo" } },
        threat = { { name = "Bo", value = 100 }, { name = "Me", value = 40, me = true } },
        damage = { { name = "Bo", value = 80 }, { name = "Me", value = 120, me = true } } })
    local out = said(c, "Meters")
    local all = table.concat(out, " | ")
    t.ok(has(out, M().HEAD:format(M().THREAT)), all)
    t.ok(has(out, M().ROW:format(1, "Bo", "100", "")), "threat: Bo first: " .. all)
    t.ok(has(out, M().HEAD:format(M().DPS)), all)
    t.ok(has(out, M().ROW:format(1, "Me", "120", M().YOU)), "damage: you first: " .. all)
end

tests["meters D-33 word: solo says why; at a dummy it shows; no client read says what is missing"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    local _, c = start({ target = "Hogger",
        threat = { { name = "Me", value = 100, me = true } }, damage = { { name = "Me", value = 5, me = true } } })
    t.eq(said(c, "meters"), { ns.id.title .. ": " .. M().NOT_SHOWN })
    local _, c2 = start({ target = "Training Dummy",
        threat = { { name = "Me", value = 100, me = true } }, damage = { { name = "Me", value = 5, me = true } } })
    t.ok(has(said(c2, "METERS"), M().HEAD:format(M().DPS)), "at a dummy")
    -- A client with no read: both left nil.
    local _, c3 = start({ party = { { unit = "party1", name = "Bo" } } })
    c3.setGroupThreat(nil); c3.setDamageMeter(nil)
    local out = said(c3, "meters")
    t.ok(has(out, "This client gives no threat read yet, so that list cannot be said."), table.concat(out, " | "))
    t.ok(has(out, "This client gives no damage meter read yet, so that list cannot be said."),
        "pinned, in plain words: " .. table.concat(out, " | "))
    t.ok(not has(out, "groupThreat") and not has(out, "damageMeter"), "no client function is named")
end

tests["meters D-33 word: hidden values are said as the game gives them, never compared"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    local _, c = start({ party = { { unit = "party1", name = "Bo" } } })
    -- The fake's own secret (c.SECRET) in name and value, as the lead's read
    -- hands it on (hidden = true).
    c.setGroupThreat({ { name = c.SECRET, value = c.SECRET }, { name = "Me", value = c.SECRET, me = true } })
    c.setDamageMeter({ { name = "Bo", value = c.SECRET } })
    local ok, out = pcall(said, c, "meters")
    t.eq(ok, true, "no comparison: " .. tostring(out))
    if ok then
        local all = table.concat(out, " | ")
        t.ok(has(out, M().HEAD_HIDDEN:format(M().THREAT)), all)
        t.ok(has(out, M().ROW:format(1, tostring(c.SECRET), M().HIDDEN, "")), "a hidden name as the game gives it: " .. all)
        t.ok(has(out, M().ROW:format(2, "Me", M().HIDDEN, M().YOU)), all)
        t.ok(has(out, M().HEAD_HIDDEN:format(M().DPS)), all)
    end
end

-- Twin's CH1 (lead section 1086): a hidden name is never compared, not even
-- with "" or nil; it is only handed to tostring, under pcall (Twin's CH1 on
-- e67023f4, lead section 1095: string.format("%s") refuses a table in Lua
-- 5.1, so every hidden name said "?"). (In this Lua a table with __eq is
-- never asked about "" or nil, so the never-compared part cannot fail
-- before the change; it guards the real client, where a secret may answer
-- type() with "string".)
tests["meters D-33: a hidden name goes only to tostring"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    local name = secret("Bo")
    local list = { { name = name, value = secret("9"), hidden = true }, { name = "Me", value = secret("3"), hidden = true, me = true } }
    local ok, lines = pcall(M().Lines, M().THREAT, list, 3)
    t.eq(ok, true, "no comparison: " .. tostring(lines))
    if ok then
        t.eq(lines[2], M().ROW:format(1, "Bo", M().HIDDEN, ""), "the name as the game gives it")
        t.eq(lines[3], M().ROW:format(2, "Me", M().HIDDEN, M().YOU))
    end
end

-- The lead's reads (lead section 1087): an empty threat list (no target, or
-- no one on its list) and an empty damage meter (no fight now) say so in
-- words that are true, never that a read is missing.
-- Fails before: an empty list said "nothing yet." for both.
tests["meters D-33 word: no target or no fight says so, not a missing read"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    local _, c = start({ party = { { unit = "party1", name = "Bo" } }, threat = {}, damage = {} })
    local out = said(c, "meters")
    local all = table.concat(out, " | ")
    t.ok(has(out, M().EMPTY_FOR.groupThreat), "threat: " .. all)
    t.ok(has(out, M().EMPTY_FOR.damageMeter), "damage: " .. all)
    t.eq(M().EMPTY_FOR.groupThreat, "  no one is on your target's threat list, or you have no target.")
    t.eq(M().EMPTY_FOR.damageMeter, "  no fight on the damage meter now.")
    t.ok(not has(out, "gives no"), "not a missing read: " .. all)
end

-- Twin's N2 (lead section 1095): a hidden name the game gives as "" is said
-- empty, as given, not as M.UNNAMED.
tests["meters D-33: a hidden empty name is said empty"] = function(t)
    if type(M()) ~= "table" then return t.ok(false, "no Rotation/Meters.lua") end
    local list = { { name = "", value = secret("9"), hidden = true } }
    local ok, lines = pcall(M().Lines, M().THREAT, list, 3)
    t.eq(ok, true, tostring(lines))
    if ok then t.eq(lines[2], M().ROW:format(1, "", M().HIDDEN, "")) end
end

return tests
