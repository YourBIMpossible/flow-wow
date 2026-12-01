local _, ns = ...

-- D-14: after a fight, hurt, one look-only advisor line for the first
-- recovery step you carry, in the saved order (FoodAdvice.RecoverOrder):
-- "After the fight: Linen Bandage". Flow did this on the rotation key
-- (Modules/Rotation/Engine.lua:633 E:Recover; the button,
-- Modules/Rotation/BuffButton.lua:93-98, 245-248); Z-Flow only says it and
-- uses nothing.
--
--   have = RA.Have(client) -> { bandage = name, food = name, heal = name }
--       bandage: "Bandage" in the name, or class 0 subclass 7.
--       food:    class 0 subclass 5 whose tooltip says "health".
--       heal:    the best healthstone or healing potion (HealItems.Read).
--       Flow's rules (BuffItems.lua BI.HealKind); first guesses, not seen
--       in game. The best of each kind by HealItems.Rank.
--
-- Reads: lowHealth() (true only counts; nil is not hurt), inCombat()
-- (false only counts), bagItems, itemInfo, itemLines. Not read yet: mana,
-- so the drink step is never needed; Flow's bandage-smallest-that-fills
-- and "Recently Bandaged" checks are not ported.
--
-- Setting (char, on by default): rotation.recoverAdvice "After-fight recovery".

local RA = {}
ns.RecoverAdvice = RA

RA.NAME = "recoverAdvice"
RA.SETTING = "rotation.recoverAdvice"
RA.ORDER = "settings.rotation.recoverOrder"
RA.PROMPT = "aps.recover.step"
RA.PRIORITY = 3
RA.BANDAGE_SUB = 7
RA.FOOD_SUB = 5

local function has(name, word) return string.find(name, word, 1, true) ~= nil end

local function call(client, name, ...)
    if type(client) ~= "table" then return nil end
    local f = client[name]
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, ...)
    if not ok then return nil end
    return v
end

local function heals(lines)
    if type(lines) ~= "table" then return false end
    for _, l in ipairs(lines) do
        if type(l) == "string" and has(l:lower(), "health") then return true end
    end
    return false
end

-- "bandage", "food" or nil for one item's info (and its tooltip lines).
function RA.Kind(info, lines)
    if type(info) ~= "table" or type(info.name) ~= "string" then return nil end
    if has(info.name, "Bandage") then return "bandage" end
    if info.classID ~= 0 then return nil end
    if info.subclassID == RA.BANDAGE_SUB then return "bandage" end
    if info.subclassID == RA.FOOD_SUB and heals(lines) then return "food" end
    return nil
end

function RA.Have(client)
    local rows = call(client, "bagItems")
    if type(rows) ~= "table" then return nil end
    local have, best = {}, {}
    local Rank = nil
    if ns.HealItems then Rank = ns.HealItems.Rank end
    for _, row in ipairs(rows) do
        local id, info = nil, nil
        if type(row) == "table" then id = row.item end
        if id ~= nil then info = call(client, "itemInfo", id) end
        local kind = nil
        if type(info) == "table" then
            local lines = nil
            if info.classID == 0 and info.subclassID == RA.FOOD_SUB then lines = call(client, "itemLines", id) end
            kind = RA.Kind(info, lines)
        end
        if kind then
            local rank = 0
            if type(Rank) == "function" then rank = Rank(info) end
            if best[kind] == nil or rank > best[kind] then
                best[kind] = rank
                have[kind] = info.name
            end
        end
    end
    if ns.HealItems and type(ns.HealItems.Read) == "function" then
        local ok, pick = pcall(ns.HealItems.Read, client)
        if ok and type(pick) == "table" then
            have.heal = pick.stoneName or pick.potionName
        end
    end
    return have
end

function RA.Declare(k)
    k:Module({
        name = RA.NAME,
        needs = { "client", "store", "bus", "settings", "advisor" },
        settings = {
            { key = RA.SETTING, scope = "char", type = "bool", default = true,
              label = "After-fight recovery",
              help = "After a fight, when you are hurt, say which bandage, food or healing item to use next. It uses nothing.",
              group = "combat.rotation", synonyms = { "recover", "bandage", "eat", "food", "heal up" } },
        },
        start = function(ctx)
            local advisor = ctx.use("advisor")
            local shown = false

            local function remove()
                if shown then advisor.Remove(RA.PROMPT) end
                shown = false
            end

            local function refresh()
                local ok, err = pcall(function()
                    if ctx.settings:get(RA.SETTING) ~= true then remove(); return end
                    local s = {
                        inCombat = ctx.client.inCombat(),
                        healthLow = call(ctx.client, "lowHealth") == true,
                        have = RA.Have(ctx.client),
                    }
                    local saved = {}
                    local order = ctx.store:get("char", RA.ORDER)
                    if type(order) == "table" then saved.order = order end
                    local step = ns.FoodAdvice.Recover(s, saved)
                    if step then
                        if advisor.Add(RA.PROMPT, step.reason, RA.PRIORITY) then shown = true end
                    else
                        remove()
                    end
                end)
                if not ok then k.problems:add("rotation", "recovery advice", tostring(err)) end
            end

            ctx.bus:on(RA.NAME, "PLAYER_REGEN_ENABLED", refresh)
            ctx.bus:on(RA.NAME, "PLAYER_REGEN_DISABLED", refresh)
            ctx.bus:on(RA.NAME, "UNIT_HEALTH", refresh)
            ctx.bus:on(RA.NAME, "BAG_UPDATE_DELAYED", refresh)
            refresh()
        end,
    })
end

-- The addon's own: declared when this file loads, started at login.
RA.Declare(ns)
