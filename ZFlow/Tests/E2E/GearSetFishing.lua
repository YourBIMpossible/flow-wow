local _, ns = ...

-- FLOW-PARITY C-41 (lead section 1034; Flow SetRecipes.lua:304-311): the
-- set word with a recipe's name, "set fishing", says what to put on and
-- what comes off (Gear/SetRecipes.lua SR.Swaps), or what is missing, and
-- whether you have the skill. LOOK ONLY: nothing is equipped. On the whole
-- add-on loaded on a fake client; made-up items read by the game's item
-- class (weapon 2, subclass 20 a fishing pole). Not tested in game.
-- Fails before: "set fishing" said the set word's usage line.

local tests = {}

local function link(id, name)
    return "|cffffffff|Hitem:" .. id .. "::::::::1:::::::|h[" .. name .. "]|h|r"
end

local POLE = link(6256, "Fishing Pole")
local AXE = link(1000, "Bronze Axe")
local INFO = {
    [6256] = { name = "Fishing Pole", classID = 2, subclassID = 20 },
    [1000] = { name = "Bronze Axe", classID = 2, subclassID = 0 },
}

-- opts: worn { [slot] = link }, bags { link ... }, skill (false: no Fishing).
local function boot(opts)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setLevel(12)
    for slot, l in pairs(opts.worn or {}) do c.setWorn(slot, l) end
    local bags = {}
    for i, l in ipairs(opts.bags or {}) do bags[i] = { item = l, count = 1 } end
    c.setBagItems(bags)
    c.setItemInfo(INFO)
    if opts.skill == false then
        c.setSkillRanks({ Defense = { rank = 60, max = 60 } })
    else
        c.setSkillRanks({ Fishing = { rank = 1, max = 75 } })
    end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(2, 10)
    return c, addon
end

local function said(c, rest)
    local from = #c.printed
    c.slashes[ns.id.slash](rest)
    local out = {}
    for i = from + 1, #c.printed do out[#out + 1] = tostring(c.printed[i]) end
    return out
end

local function has(lines, text)
    for _, l in ipairs(lines) do
        if l:find(text, 1, true) then return true end
    end
    return false
end

tests["set fishing: a pole in your bags goes on in place of what you wear; nothing is equipped"] = function(t)
    local Sets = ns.GearSets
    if type(Sets.RECIPE_HEAD) ~= "string" then return t.ok(false, "no Sets.RECIPE_HEAD") end
    local c = boot({ worn = { [16] = AXE }, bags = { POLE } })
    local lines = said(c, "set fishing")
    local all = table.concat(lines, " | ")
    t.ok(has(lines, Sets.RECIPE_HEAD:format("Fishing")), "the head: " .. all)
    t.ok(has(lines, "Fishing Pole is in your bags; it goes on in place of Bronze Axe."), "the swap: " .. all)
    t.eq(c.wornLinks()[16], AXE, "look only: the axe is still worn")
end

tests["set fishing: worn already, or no pole at all"] = function(t)
    local c = boot({ worn = { [16] = POLE } })
    t.ok(has(said(c, "set fishing"), "You wear your Fishing set already."), "worn")
    local c2 = boot({ worn = { [16] = AXE } })
    t.ok(has(said(c2, "set fishing"), "You carry no fishing pole, worn or in your bags."), "none")
end

tests["set fishing: without the Fishing skill it says so first"] = function(t)
    local Sets = ns.GearSets
    if type(Sets.NO_SKILL) ~= "string" then return t.ok(false, "no Sets.NO_SKILL") end
    local c = boot({ worn = { [16] = AXE }, bags = { POLE }, skill = false })
    local lines = said(c, "set fishing")
    t.ok(has(lines, Sets.NO_SKILL:format("Fishing")), "no skill: " .. table.concat(lines, " | "))
    local c2 = boot({ worn = { [16] = AXE }, bags = { POLE } })
    t.ok(not has(said(c2, "set fishing"), Sets.NO_SKILL:format("Fishing")), "with the skill: not said")
end

tests["set fishing: a name that is no recipe still says how to use the word"] = function(t)
    local c = boot({ worn = { [16] = AXE } })
    local lines = said(c, "set nosuchthing")
    t.ok(#lines >= 1, "a line")
    t.ok(not has(lines, ns.GearSets.RECIPE_HEAD or "no head"), "not a recipe")
end

-- Lazy's nit (lead section 1039): the recipe word matches in any case.
-- The slash command already hands words lower-cased (Core/Diag.lua Split),
-- so this is asked of GearSets.Run itself, as any other caller would: the
-- booted add-on's own (ns.offline.addon loads a fresh copy). Fails before:
-- "Fishing" said the set word's usage line.
tests["set fishing: the word matches in any case"] = function(t)
    local _, addon = boot({ worn = { [16] = AXE }, bags = { POLE } })
    local Sets = addon.GearSets
    t.ok(type(Sets) == "table" and type(Sets.Run) == "function", "the booted add-on's GearSets")
    if type(Sets) ~= "table" or type(Sets.Run) ~= "function" then return end
    for _, typed in ipairs({ "Fishing", "FISHING", "fishing" }) do
        local lines = Sets.Run(addon, typed)
        t.ok(type(lines) == "table" and has(lines, Sets.RECIPE_HEAD:format("Fishing")),
            typed .. ": " .. table.concat(lines or {}, " | "))
    end
end

return tests
