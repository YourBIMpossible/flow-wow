local _, ns = ...

-- Materials (FLOW-PARITY E-46, lead section 1106; Zen-3's PLAN E-46; Flow
-- Modules/Items/Reagents.lua b657e6e5:1-25 remembers every recipe window's
-- reagents and all its keep rules use them): the one list of profession
-- materials every keep-or-sell reader hands Disposition (its
-- professionMaterial rule reads context.materials), so the bag icon, the
-- sell list, the item tooltip, the loot note, the banker, the auction list
-- and the trader agree. Merged in this order:
--   1. the reagents of the recipes the player's own profession windows
--      showed (char learned.facts.recipeBook, RecipeBook.Materials),
--   2. what the profession plans' steps name (ProfPlan.Materials, with the
--      need each use has),
--   3. gathered goods of a profession the player has (ProfPlan.Gathered).
-- One use per profession per item: a later list adds a profession not yet
-- there, and a plan's need is copied onto the use already there.
-- Only keeps: nothing is sold, bought or moved. Not tested in game.
--
--   M.Merge(book, plan, gathered) -> materials   pure; inputs not changed
--   M.Context(client, store, stacks) -> materials or nil (no store)
--     stacks: the bag stacks for gathered goods; nil: client.bagItems()
--   M.Apply(context, client, store, stacks)   sets context.materials when
--     M.Context gives some; anything that raises leaves context as it was.
--     With no stacks handed in (a tooltip, a loot line, the banker), the
--     last answer for the same client and store is used again for M.FRESH
--     seconds of client.now(): working out every profession's plan on each
--     hover would be too much. A copy is handed out each time.
local M = {}
ns.Materials = M

M.FRESH = 2   -- seconds a merged list is used again (a first guess)

local last = nil   -- { client, store, at, mats }

local function copyUse(u)
    local out = {}
    for key, v in pairs(u) do out[key] = v end
    return out
end

function M.Merge(...)
    local out = {}
    for i = 1, select("#", ...) do
        local list = select(i, ...)
        if type(list) == "table" then
            for key, uses in pairs(list) do
                if type(uses) == "table" then
                    if out[key] == nil then out[key] = {} end
                    local have = out[key]
                    for _, u in ipairs(uses) do
                        if type(u) == "table" and type(u.prof) == "string" and u.prof ~= "" then
                            local same = nil
                            for _, h in ipairs(have) do
                                if h.prof == u.prof then same = h end
                            end
                            if same == nil then
                                have[#have + 1] = copyUse(u)
                            elseif same.need == nil and type(u.need) == "number" then
                                same.need = u.need
                            end
                        end
                    end
                    if #have == 0 then out[key] = nil end
                end
            end
        end
    end
    return out
end

function M.Context(client, store, stacks)
    if type(store) ~= "table" or type(store.get) ~= "function" then return nil end
    local book = nil
    local RB = ns.RecipeBook
    if type(RB) == "table" and type(RB.Materials) == "function" then
        local okB, saved = pcall(store.get, store, "char", RB.PATH)
        if okB and type(saved) == "table" then book = RB.Materials(saved) end
    end
    local plan, gathered = nil, nil
    local PP = ns.ProfPlan
    if type(PP) == "table" and type(PP.Materials) == "function" then
        local okP, mats = pcall(PP.Materials, client, store)
        if okP and type(mats) == "table" then plan = mats end
    end
    if stacks == nil and type(client) == "table" and type(client.bagItems) == "function" then
        local okS, read = pcall(client.bagItems)
        if okS and type(read) == "table" then stacks = read end
    end
    if type(PP) == "table" and type(PP.Gathered) == "function" then
        local okG, mats = pcall(PP.Gathered, client, store, stacks, {})
        if okG and type(mats) == "table" then gathered = mats end
    end
    return M.Merge(book, plan, gathered)
end

local function nowOf(client)
    if type(client) ~= "table" or type(client.now) ~= "function" then return nil end
    local ok, t = pcall(client.now)
    if ok and type(t) == "number" and t == t then return t end
    return nil
end

function M.Apply(context, client, store, stacks)
    if type(context) ~= "table" then return end
    local t = nowOf(client)
    local mats = nil
    if stacks == nil and t ~= nil and last ~= nil and last.client == client and last.store == store
        and t >= last.at and t - last.at < M.FRESH then
        mats = last.mats
    else
        local ok, got = pcall(M.Context, client, store, stacks)
        if ok and type(got) == "table" then mats = got end
        if stacks == nil and t ~= nil and mats ~= nil then
            last = { client = client, store = store, at = t, mats = mats }
        end
    end
    if type(mats) == "table" and next(mats) ~= nil then context.materials = M.Merge(mats) end
end
