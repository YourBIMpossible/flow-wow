local _, ns = ...

-- Skinning levelling plan (FLOW-PARITY E-new-7, lead DISPATCH section 1158,
-- C-20 scope): the beasts that should still give Skinning points at the
-- player's skill, built from what a corpse's tooltip says it needs
-- ("Requires Skinning N"), the creatures of the player's quests (Questie)
-- and the creatures this character looted (Items/Drops.lua). Skill and cap
-- come from Items/ProfPlan.lua (ProfPlan.Input, its skill-line read).
--
-- Flow (b657e6e5) has no skinning plan to match: Modules/Crafting/
-- SkillPlan.lua plans gathering from map nodes only (:115-:215, gatherNode,
-- Mining and Herbalism) and has Skinning only as a trainer tier (:739-:745).
-- This is our own plan; no guide's route or creature list is used (section 757).
--
-- LOOK ONLY. It reads the target and writes Z-Flow's own saved data. It never
-- targets, skins, loots or moves anything.
--
--   need        = SkinPlan.NeedFromLevel(level)       pure, a first guess
--   ok          = SkinPlan.Record(book, read, now)    pure
--   steps, why  = SkinPlan.Plan(input)                pure
--   lines       = SkinPlan.Lines(input)               pure, the word's lines
--   `<slash> skin`
--
-- read: what client.targetSkinNeed() gives (CLIENT NEED; Core/Client.lua is
--   the lead's): { npc, name, level, needs, skinnable } or nil. needs is the
--   number in the tooltip's "Requires Skinning N"; skinnable is true when the
--   tooltip says "Skinnable". The call may be missing: then nothing is read.
-- book: char "learned.skinNeeds" { [npc] = { name, level, needs, skinnable, at } }
-- input: { skill, max, mobs = { { npc, name, level, needs, sure, skinnable } } }
-- step: { kind = "skin_mob" | "train_tier", npc, name, need, sure, text }
-- why: "no reading" or "none known" (with no steps).
-- Not tested in game.

local SP = {}
ns.SkinPlan = SP

SP.NAME = "skinplan"
SP.WORD = "skin"
SP.PATH = "learned.skinNeeds"
SP.DROPS_PATH = "learned.drops"   -- Items/Drops.lua Drops.PATH
SP.EVENT = "PLAYER_TARGET_CHANGED"
SP.PROF = "Skinning"
SP.LIST_MAX = 6

-- Researched: the skill a creature of a level needs. 10 and below: 1; 11 to
-- 20: (level - 10) * 10; above 20: level * 5. A first guess: no page read on
-- 2026-12-01 gave it (warcraft.wiki.gg/wiki/Skinning has no such formula);
-- the corpse's own "Requires Skinning N" replaces it whenever read.
SP.LEVEL_RULE = {
    source = "unconfirmed: commonly given rule; https://warcraft.wiki.gg/wiki/Skinning has no formula",
    read = "2026-12-01",
    firstGuess = true,
}
-- Researched: how far above the need a creature still gives points.
-- warcraft.wiki.gg/wiki/Skinning (read 2026-12-01): orange always gives a
-- point, yellow probably, green probably not, grey never; the page gives no
-- numbers. 50 (taken as the end of yellow) is our first guess.
SP.POINTS_UNTIL = 50
SP.BANDS_RULE = {
    source = "https://warcraft.wiki.gg/wiki/Skinning (colours only; the 50 is ours)",
    read = "2026-12-01",
    firstGuess = true,
}

local function whole(n)
    return type(n) == "number" and n == n and n >= 0 and n < math.huge and n == math.floor(n)
end

local function tbl(v)
    if type(v) == "table" then return v end
    return {}
end

function SP.NeedFromLevel(level)
    if not whole(level) or level < 1 then return nil end
    if level <= 10 then return 1 end
    if level <= 20 then return (level - 10) * 10 end
    return level * 5
end

function SP.Record(book, read, now)
    if type(book) ~= "table" or type(read) ~= "table" then return false end
    if not whole(read.npc) or read.npc < 1 then return false end
    local needs
    if whole(read.needs) then needs = read.needs end
    if needs == nil and read.skinnable ~= true then return false end
    local row = { at = now }
    if type(read.name) == "string" and read.name ~= "" then row.name = read.name end
    if whole(read.level) then row.level = read.level end
    if needs ~= nil then row.needs = needs end
    if read.skinnable == true then row.skinnable = true end
    book[read.npc] = row
    return true
end

local function stepText(m)
    if m.sure then
        return string.format("%s: needs Skinning %d, read on its corpse", m.name, m.need)
    end
    local line = string.format("%s: about level %d, so it likely needs Skinning %d", m.name, m.level, m.need)
    if m.skinnable ~= true then line = line .. ", if it can be skinned" end
    return line
end

local function needOf(m)
    if m.sure == true and whole(m.needs) then return m.needs, true end
    return SP.NeedFromLevel(m.level), false
end

function SP.Plan(input)
    if type(input) ~= "table" or not whole(input.skill) or not whole(input.max) then return {}, "no reading" end
    local skill = input.skill
    if skill >= input.max then
        return { { kind = "train_tier", text = string.format(
            "Skinning is at its cap (%d): train the next tier to go on.", input.max) } }
    end
    local list = {}
    for _, m in ipairs(tbl(input.mobs)) do
        if type(m) == "table" and type(m.name) == "string" then
            local need, sure = needOf(m)
            if need and skill >= need and skill < need + SP.POINTS_UNTIL then
                local row = { kind = "skin_mob", npc = m.npc, name = m.name, need = need, sure = sure,
                    level = m.level, skinnable = m.skinnable }
                row.text = stepText(row)
                list[#list + 1] = row
            end
        end
    end
    table.sort(list, function(a, b)
        if a.sure ~= b.sure then return a.sure end
        if a.need ~= b.need then return a.need > b.need end
        return a.name < b.name
    end)
    while #list > SP.LIST_MAX do table.remove(list) end
    if #list == 0 then return {}, "none known" end
    return list
end

function SP.Lines(input)
    local steps, why = SP.Plan(input)
    if why == "no reading" then
        return { "no Skinning reading: learn Skinning at a trainer first." }
    end
    if why == "none known" then
        return { string.format("Skinning %d/%d: no beast known yet that should still give points. "
            .. "Target a skinnable corpse and Z-Flow notes what it needs.", input.skill, input.max) }
    end
    if steps[1].kind == "train_tier" then return { steps[1].text } end
    local out = { string.format("Skinning %d/%d: beasts that should still give points:", input.skill, input.max) }
    for _, s in ipairs(steps) do out[#out + 1] = "  " .. s.text end
    return out
end

-- Reads -------------------------------------------------------------------

local function query(db, name, id, field)
    if type(db) ~= "table" or type(db[name]) ~= "function" then return nil end
    local ok, v = pcall(db[name], id, field)
    if ok then return v end
    return nil
end

local function questieNpc(db, id)
    local name = query(db, "QueryNPCSingle", id, "name")
    if type(name) ~= "string" or name == "" then return nil end
    local lo = query(db, "QueryNPCSingle", id, "minLevel")
    local m = { npc = id, name = name }
    if whole(lo) then m.level = lo end
    return m
end

local function questRows(client)
    local Nav = ns.Nav
    if type(Nav) ~= "table" or type(Nav.QuestLogRows) ~= "function" then return {} end
    local ok, rows = pcall(Nav.QuestLogRows, client)
    if not ok then return {} end
    return tbl(rows)
end

-- The creatures: corpses read first, then loot records, then quest creatures.
function SP.Mobs(client, store)
    local out, seen = {}, {}
    local function add(m)
        if type(m) ~= "table" or seen[m.npc] then return end
        seen[m.npc] = true
        out[#out + 1] = m
    end
    for npc, row in pairs(tbl(store:get("char", SP.PATH))) do
        if type(row) == "table" and type(row.name) == "string" then
            local m = { npc = npc, name = row.name, level = row.level, skinnable = row.skinnable }
            if whole(row.needs) then
                m.needs = row.needs
                m.sure = true
            end
            add(m)
        end
    end
    local db
    if type(client.questieModule) == "function" then
        local ok, d = pcall(client.questieModule, "QuestieDB")
        if ok then db = d end
    end
    for npc in pairs(tbl(store:get("char", SP.DROPS_PATH))) do
        if whole(npc) and not seen[npc] then add(questieNpc(db, npc)) end
    end
    for _, r in ipairs(questRows(client)) do
        local obj = tbl(query(db, "QueryQuestSingle", r.id, "objectives"))
        for _, c in ipairs(tbl(obj[1])) do
            local id = tbl(c)[1]
            if whole(id) and not seen[id] then add(questieNpc(db, id)) end
        end
    end
    return out
end

function SP.Input(client, store)
    local input = { mobs = SP.Mobs(client, store) }
    local PP = ns.ProfPlan
    if type(PP) == "table" and type(PP.Input) == "function" then
        local ok, pin = pcall(PP.Input, client, store, SP.PROF)
        if ok and type(pin) == "table" then
            input.skill = pin.skill
            input.max = pin.max
        end
    end
    return input
end

function SP.Declare(k, diag)
    local ctx
    k:Module({
        name = SP.NAME,
        needs = { "client", "store", "bus" },
        start = function(c)
            ctx = c
            c.bus:on(SP.NAME, SP.EVENT, function()
                local read = c.client.targetSkinNeed
                if type(read) ~= "function" then return end
                local ok, r = pcall(read)
                if not ok or type(r) ~= "table" then return end
                local book = c.store:get("char", SP.PATH)
                if type(book) ~= "table" then book = {} end
                local now
                if type(c.client.now) == "function" then now = c.client.now() end
                if SP.Record(book, r, now) then c.store:set("char", SP.PATH, book) end
            end)
        end,
        stop = function() ctx = nil end,
    })
    if diag and type(diag.commands) == "table" then
        diag.commands[SP.WORD] = function()
            local lines
            if ctx then
                local ok, got = pcall(function() return SP.Lines(SP.Input(ctx.client, ctx.store)) end)
                if ok then lines = got end
            end
            if not lines then lines = SP.Lines({}) end
            for i = 1, #lines do k.client.print(k.id.title .. ": " .. lines[i]) end
        end
        if type(diag.help) == "table" then
            diag.help[SP.WORD] = "beasts that should still give Skinning points at your skill"
        end
    end
end

-- The addon's own: declared when this file loads, started at login.
SP.Declare(ns, ns.diag)
