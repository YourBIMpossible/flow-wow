local _, ns = ...

-- FLOW-PARITY B-50, the words-only part (lead sections 1090, 1091; Flow
-- Modules/Nav/Dungeons.lua b657e6e5:1525-1590, D.ModeText, D:ModeItems,
-- D:RefreshToggle): while a dungeon run is prepared, "dungeon run" says the
-- line Flow shows under the arrow and its choices, numbered; "dungeon run
-- leave | back | prep | cancel" makes one (Nav/DungeonRun.lua Act). "ask"
-- stays out (B-51, held). "dungeon" and "dungeon ask" stay
-- Nav/DungeonVisit.lua's. On the whole add-on with a fake client; the run
-- is prepared the way the Dungeon Quests window does (dungeonRun.Prepared).
-- Made-up names. Fails before: no "dungeon run" word.

local tests = {}
local function DRW() return ns.Nav.DungeonRunWords end

-- ------------------------------------------------------------------ pure
tests["dungeon run words B-50: the line, the grey rows, then the choices numbered"] = function(t)
    if type(DRW()) ~= "table" then return t.ok(false, "no Nav/DungeonRunWords.lua") end
    local items = {
        { title = true, text = "Test Caverns" },
        { text = "- You're on 2 quests", disabled = true },
        { sep = true },
        { text = "Leave it", action = "leave" },
        { text = "Ask", action = "ask" },
        { text = "Get ready", action = "prep", checked = true },
        { text = "Cancel it", action = "cancel" },
    }
    t.eq(DRW().Lines("Dungeon route: Test Caverns, 1 of 3", items), {
        "Dungeon route: Test Caverns, 1 of 3",
        "  - You're on 2 quests",
        DRW().CHOICE:format("leave", "Leave it", ""),
        DRW().CHOICE:format("prep", "Get ready", DRW().ON),
        DRW().CHOICE:format("cancel", "Cancel it", ""),
    }, "ask is left out (B-51, held)")
    t.eq(DRW().Lines(nil, {}), { DRW().NONE })
end

-- ------------------------------------------------------------------- e2e
local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setLevel(20)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(2, 4)
    return c, addon
end

local function said(c, rest)
    local before = #c.printed
    c.slashes[ns.id.slash](rest)
    local out, head = {}, ns.id.title .. ": "
    for i = before + 1, #c.printed do
        local s = tostring(c.printed[i])
        if s:sub(1, #head) == head then s = s:sub(#head + 1) end
        out[#out + 1] = s
    end
    return out
end

local function has(lines, text)
    for _, l in ipairs(lines) do
        if l:find(text, 1, true) then return true end
    end
    return false
end

tests["dungeon run words B-50: no run prepared says so"] = function(t)
    if type(DRW()) ~= "table" then return t.ok(false, "no Nav/DungeonRunWords.lua") end
    local c = boot()
    t.eq(said(c, "Dungeon RUN"), { DRW().NONE })
    t.eq(said(c, "dungeon run back"), { DRW().NONE }, "nothing to choose")
end

tests["dungeon run words B-50: a prepared run's line and choices, typed in any case"] = function(t)
    if type(DRW()) ~= "table" then return t.ok(false, "no Nav/DungeonRunWords.lua") end
    local c, addon = boot()
    local run = addon.use("dungeonRun")
    run.Prepared("testcaverns", "Test Caverns", nil, 3)
    local out = said(c, "Dungeon RUN")
    local all = table.concat(out, " | ")
    t.eq(out[1], run.Line(), "the line the arrow will show: " .. all)
    t.ok(has(out, DRW().CHOICE:format("leave", ns.DungeonMode.LEAVE, "")), "on the run: leave it: " .. all)
    t.ok(has(out, DRW().CHOICE:format("cancel", ns.DungeonMode.CANCEL, "")), all)
    t.ok(not has(out, ns.DungeonMode.ASK), "ask is left out: " .. all)
end

tests["dungeon run words B-50: leave, back, prep and cancel act through dungeonRun"] = function(t)
    if type(DRW()) ~= "table" then return t.ok(false, "no Nav/DungeonRunWords.lua") end
    local c, addon = boot()
    local run = addon.use("dungeonRun")
    run.Prepared("testcaverns", "Test Caverns", nil, 3)
    local out = said(c, "dungeon run LEAVE")
    t.eq(run.State().only, false, "off the dungeon route; the run kept")
    t.eq(out[1], run.Line(), "says the new line")
    said(c, "dungeon run back")
    t.eq(run.State().only, true, "back on it")
    local prep = run.State().prep
    said(c, "dungeon run prep")
    t.eq(run.State().prep == false, prep ~= false, "get ready on the way flipped")
    t.eq(said(c, "dungeon run cancel"), { DRW().CANCELLED })
    t.eq(run.State(), nil, "no run now")
end

tests["dungeon run words B-50: another word gives the usage; dungeon and dungeon ask are as before"] = function(t)
    if type(DRW()) ~= "table" then return t.ok(false, "no Nav/DungeonRunWords.lua") end
    local c, addon = boot()
    local slash = ns.id.slash
    -- No run yet: "dungeon ask" is DungeonVisit's own answer (api.AskLines).
    -- Lazy's CH1 (lead section 1095): this boot has no Questie, so that
    -- answer is DungeonStates' no-Questie line, not V.ASK_NONE.
    local asked = said(c, "dungeon ask")
    t.ok(has(asked, ns.DungeonStates.WHY.noQuestie[1]), "dungeon ask is DungeonVisit's: " .. table.concat(asked, " | "))
    addon.use("dungeonRun").Prepared("testcaverns", "Test Caverns", nil, 3)
    t.eq(said(c, "dungeon run nonsense"), { DRW().USAGE:format(slash, slash) })
    t.eq(said(c, "dungeon run ask"), { DRW().USAGE:format(slash, slash) }, "ask is not one of these choices")
    local plain = said(c, "dungeon")
    t.ok(#plain > 0 and not has(plain, DRW().CANCELLED) and plain[1] ~= addon.use("dungeonRun").Line(),
        "dungeon alone is DungeonVisit's: " .. table.concat(plain, " | "))
end

return tests
