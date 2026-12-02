local _, ns = ...

-- Fix tests (owner fault 6, 2026-12-01): the gear tooltip must never carry
-- the developer line "Scores use first-guess stat weights". The pack's
-- evidence flag stays what it is; it just never reaches a tooltip.
-- Red before the fix: Gear/TooltipModule.lua's score lines append that
-- note whenever a role's weights are a first guess, and the packs used
-- here mark every role first guess, so these tests fail.

local M = ns.GearTooltipModule
local tests = {}

local STR, STA = "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_STAMINA_SHORT"
local HELM = "item:1"

local function packs()
    return { DRUID = {
        weights = {
            tank = { evidence = "first guess", values = { [STA] = 3 } },
            dps = { evidence = "first guess", values = { [STR] = 2, [STA] = 1 } },
        },
        proficiency = { evidence = "first guess", [4] = { [2] = true }, [2] = { [7] = true } },
    } }
end

local function client()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setClass("DRUID")
    c.setItem(HELM, { kind = "INVTYPE_HEAD", stats = { [STA] = 4 } })
    c.setWorn(1, false)
    local types = { [HELM] = { 4, 2, 1 } }
    c.unmet = { [HELM] = {} }
    local gear = c.gear
    c.gear = function(link)
        local g = gear(link)
        local ty = types[link]
        if ty then g.classID, g.subclassID, g.minLevel = ty[1], ty[2], ty[3] end
        if c.unmet[link] ~= nil then g.unmet = c.unmet[link] end
        return g
    end
    c.myLevel = 10
    c.level = function() return c.myLevel end
    return c
end

local function anyFirstGuess(lines)
    for i = 1, #(lines or {}) do
        local text = lines[i].text
        if type(text) == "string" then
            if text:find("first%-guess") then return true end
            if text:find("first guess") then return true end
        end
    end
    return false
end

tests["gear tooltip fix: a tooltip built with first-guess weights has no first-guess line"] = function(t)
    local c = client()
    local lines = M.Lines(c, packs(), HELM, { role = "tank", score = true })
    t.ok(type(lines) == "table", "the tooltip lines were built")
    if type(lines) ~= "table" then return end
    local scored = false
    for i = 1, #lines do
        if lines[i].text == "Score 12 (tank), 4 (dps)" then scored = true end
    end
    t.ok(scored, "the score lines themselves are still there")
    t.eq(anyFirstGuess(lines), false, "no line on the tooltip mentions a first guess")
end

tests["gear tooltip fix: the score lines alone carry no first-guess note"] = function(t)
    if type(M.ScoreLines) ~= "function" then
        t.eq(type(M.ScoreLines), "function", "the score lines can be asked for")
        return
    end
    local lines = M.ScoreLines({
        { role = "tank", result = { score = 12, delta = 12, empty = true, slot = "head" }, weights = "first guess" },
        { role = "dps", result = { score = 4, delta = 4, empty = true, slot = "head" }, weights = "first guess" },
    }, false)
    t.eq(#lines, 2, "score line and vs line only; no note after them")
    t.eq(anyFirstGuess(lines), false, "no first-guess line")
end

return tests
