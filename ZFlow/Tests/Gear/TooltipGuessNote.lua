local _, ns = ...

-- Fix tests (owner fault 6, 2026-12-01): the gear tooltip must never carry
-- the developer line "Scores use first-guess stat weights". The pack's
-- evidence flag stays what it is; it just never reaches a tooltip.
-- fix-gearverdict: the score lines that once carried that note are gone
-- from the module entirely; these tests now pin the guarantee on the
-- composition that replaced them — the one-verdict form and the per-role
-- lines other readers take — with every role's weights a first guess.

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

tests["gear tooltip fix: the one verdict, built with first-guess weights, has no first-guess line"] = function(t)
    local c = client()
    -- HELM: 12 for a tank against an empty head slot.
    local lines = M.Lines(c, packs(), HELM, { role = "tank", single = true, keepRoles = { tank = true, dps = true } })
    t.eq(lines, { { text = "Upgrade for your head piece (+12, tank)", tone = "good" } },
        "one verdict line, and nothing else")
    t.eq(anyFirstGuess(lines), false, "no line on the tooltip mentions a first guess")
end

tests["gear tooltip fix: the per-role lines carry no first-guess note either"] = function(t)
    local c = client()
    local lines = M.Lines(c, packs(), HELM)
    t.ok(type(lines) == "table" and #lines == 2, "a verdict per role")
    t.eq(anyFirstGuess(lines), false, "no first-guess line")
end

return tests
