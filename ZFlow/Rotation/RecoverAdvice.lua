local _, ns = ...

-- D-14: after a fight, hurt, the first recovery step you carry, in
-- the saved order (FoodAdvice.RecoverOrder): a bandage, food that
-- heals, or a healing item. Flow did this on the rotation key
-- (Modules/Rotation/Engine.lua:633 E:Recover; the button,
-- Modules/Rotation/BuffButton.lua:93-98, 245-248); Z-Flow at first
-- only said it as an Advisor line and used nothing.
--
-- Fault 10 restoration, slice 7 (2026-12-02): the Advisor line
-- retired as the carrier. This module now PUBLISHES the step
-- (RA.ButtonStep, api.step()) and the driver offers it as its
-- out-of-fight pick when nothing stronger stands, so the Flow
-- button holds the item as a press. The step is recomputed on the
-- same events the line was.
--
--   have = RA.Have(client) -> { bandage = name, food = name, heal = name }
--       bandage: "Bandage" in the name, or class 0 subclass 7.
--       food:    class 0 subclass 5 whose tooltip says "health".
--       heal:    the best healthstone or healing potion (HealItems.Read).
--       Flow's rules (BuffItems.lua BI.HealKind); first guesses, not seen
--       in game. The best of each kind by HealItems.Rank.
--   RA.HaveIds(client) is the same scan by item id, for the button.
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

-- RA.HaveIds(client) -> { bandage = id, food = id, heal = id }: the
-- same scan as RA.Have, by item id — what a button can hold.
function RA.HaveIds(client)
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
                have[kind] = id
            end
        end
    end
    if ns.HealItems and type(ns.HealItems.Read) == "function" then
        local ok, pick = pcall(ns.HealItems.Read, client)
        if ok and type(pick) == "table" then
            have.heal = pick.stone or pick.potion
        end
    end
    return have
end

-- RA.ButtonStep(client, store) -> { step, item, reason } or nil: the
-- recovery step as the button takes it — the first step in the saved
-- order that is needed and carried, by its item's id. The choice is
-- FoodAdvice.Recover's, over the same state the old line read.
function RA.ButtonStep(client, store)
    local have = RA.Have(client)
    if type(have) ~= "table" then return nil end
    local s = {
        inCombat = call(client, "inCombat"),
        healthLow = call(client, "lowHealth") == true,
        have = have,
    }
    local saved = {}
    if type(store) == "table" and type(store.get) == "function" then
        local ok, order = pcall(store.get, store, "char", RA.ORDER)
        if ok and type(order) == "table" then saved.order = order end
    end
    local step = nil
    if type(ns.FoodAdvice) == "table" and type(ns.FoodAdvice.Recover) == "function" then
        local ok, got = pcall(ns.FoodAdvice.Recover, s, saved)
        if ok then step = got end
    end
    if type(step) ~= "table" or type(step.step) ~= "string" then return nil end
    local ids = RA.HaveIds(client)
    local id = nil
    if type(ids) == "table" then id = ids[step.step] end
    if type(id) ~= "number" then return nil end
    return { step = step.step, item = id, reason = step.reason }
end

function RA.Declare(k)
    local api = {}
    local current = nil
    -- The step the driver offers as its out-of-fight pick (slice 7):
    -- { step, item, reason } or nil.
    function api.step() return current end

    k:Module({
        name = RA.NAME,
        needs = { "client", "store", "bus", "settings" },
        settings = {
            { key = RA.SETTING, scope = "char", type = "bool", default = true,
              label = "After-fight recovery",
              help = "After a fight, when you are hurt, the Flow button offers the first bandage, food or healing item you carry, in your recovery order, as a press. It uses nothing on its own.",
              group = "combat.rotation", synonyms = { "recover", "bandage", "eat", "food", "heal up" } },
        },
        start = function(ctx)
            local function refresh()
                local ok, err = pcall(function()
                    if ctx.settings:get(RA.SETTING) ~= true then
                        current = nil
                        return
                    end
                    current = RA.ButtonStep(ctx.client, ctx.store)
                end)
                if not ok then
                    current = nil
                    k.problems:add("rotation", "recovery step", tostring(err))
                end
            end

            ctx.bus:on(RA.NAME, "PLAYER_REGEN_ENABLED", refresh)
            ctx.bus:on(RA.NAME, "PLAYER_REGEN_DISABLED", refresh)
            ctx.bus:on(RA.NAME, "UNIT_HEALTH", refresh)
            ctx.bus:on(RA.NAME, "BAG_UPDATE_DELAYED", refresh)
            refresh()
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.recoverAdvice = RA.Declare(ns)
