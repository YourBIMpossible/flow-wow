local _, ns = ...

-- Owner addition (2026-12-01 21:24 PST): per-item ticks on the sell
-- list — keep (never sell this item), sell (always sell it), or
-- unticked (the rules decide). The ticks live in upstream Flow's own
-- per-item choice store, sell.mine, which Z-Flow's import already
-- lands at settings.sell.mine (char): SellList.Choices reads it into
-- the disposition context as choices.keep / choices.sell (one system
-- with the never-sell list), SellList.SaveChoice writes it, and the
-- window's item rows carry the tick as a cycle control.
--
-- Fails before: Choices returns only { never = ... }, SaveChoice is
-- nil, and the tree's item rows carry no tick.

local L = ns.SellList
local tests = {}

local GREEN, GREY, STONE = 4001, 4002, 4003
local INFO = {
    [GREEN] = { name = "Green Blade", quality = 2, sellPrice = 55 },
    [GREY] = { name = "Cracked Fang", quality = 0, sellPrice = 3 },
    [STONE] = { name = "Hearthstone", quality = 1, sellPrice = 0 },
}

local function storeWith(char)
    local saved = { char = char or {}, account = {} }
    return {
        get = function(_, scope, path)
            local node = saved[scope]
            for part in tostring(path):gmatch("[^%.]+") do
                if type(node) ~= "table" then return nil end
                node = node[part]
            end
            return node
        end,
        set = function(_, scope, path, value)
            local node = saved[scope]
            local parts = {}
            for part in tostring(path):gmatch("[^%.]+") do parts[#parts + 1] = part end
            for i = 1, #parts - 1 do
                if type(node[parts[i]]) ~= "table" then node[parts[i]] = {} end
                node = node[parts[i]]
            end
            node[parts[#parts]] = value
        end,
        saved = saved,
    }
end

tests["choice store: Choices reads the saved mine map as keep and sell sets"] = function(t)
    local store = storeWith({ settings = { sell = { mine = { [GREEN] = "sell", [GREY] = "keep" } } } })
    local c = L.Choices(store)
    t.eq(c.sell[GREEN], true, "a sell tick: in the sell set")
    t.eq(c.keep[GREY], true, "a keep tick: in the keep set")
    t.eq(c.sell[GREY], nil, "a keep tick is not a sell tick")
    t.eq(c.never[GREEN], nil, "the never-sell list is its own thing")
    local none = L.Choices(storeWith({}))
    t.eq(next(none.sell), nil, "nothing saved: no sell ticks")
    t.eq(next(none.keep), nil, "nothing saved: no keep ticks")
end

tests["choice store: SaveChoice writes sell.mine, and clearing removes the entry"] = function(t)
    t.eq(type(L.SaveChoice), "function", "the writer is there")
    if type(L.SaveChoice) ~= "function" then return end
    local store = storeWith({})
    t.eq(L.SaveChoice(store, GREEN, "sell"), true, "a new tick: changed")
    t.eq(store.saved.char.settings.sell.mine[GREEN], "sell", "written under sell.mine, by item")
    t.eq(L.SaveChoice(store, GREEN, "sell"), false, "the same tick again: no change")
    t.eq(L.SaveChoice(store, GREEN, "keep"), true, "overwritten with keep")
    t.eq(L.SaveChoice(store, GREEN, nil), true, "cleared")
    t.eq(store.saved.char.settings.sell.mine[GREEN], nil, "the entry is gone, not set to a word")
    t.eq(L.SaveChoice(store, GREEN, "bogus"), false, "a word that is not a choice: refused")
    t.eq(store.saved.char.settings.sell.mine[GREEN], nil, "and nothing written")
end

tests["choice store: a tick survives being read back through a fresh Choices (a reload)"] = function(t)
    local store = storeWith({})
    if type(L.SaveChoice) ~= "function" then t.ok(false, "the writer is there") return end
    L.SaveChoice(store, GREEN, "sell")
    -- A reload is a fresh read of the same saved data.
    local c = L.Choices(store)
    t.eq(c.sell[GREEN], true, "the sell tick is still there")
end

-- The window's tick control: a cycle on the item row itself. The tree
-- carries it (state + onCycle wired to the window's action); the cycle
-- itself is SellList.CycleChoice over the choice store.
local function start(bag, char)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, char or {})
    c.setBagItems(bag)
    c.setItemInfo(INFO)
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    ns.Reservations.Declare(k)
    L.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c
end

local function tickOf(parts, name)
    if type(parts) == "table" and parts[1] == nil and type(parts.children) == "table" then parts = parts.children end
    for _, p in ipairs(parts or {}) do
        if p.kind == "itemLine" and p.name == name then return p.tick end
        if type(p.children) == "table" then
            local found = tickOf(p.children, name)
            if found ~= nil then return found end
        end
    end
    return nil
end

local function treeWith(k, c, action)
    local visit = L.Current(k.use)
    local listing = L.Listing(c, k.store, L.Held(visit), visit)
    return L.TreeOf(listing, c, ns.id, action)
end

tests["choice tick: every item row carries the tick, with its saved state"] = function(t)
    local k, c = start({ { bag = 0, slot = 1, item = GREEN, count = 1 },
                         { bag = 0, slot = 2, item = GREY, count = 2 } },
                       { settings = { sell = { mine = { [GREEN] = "sell" } } } })
    local cycled = {}
    local parts = treeWith(k, c, { choice = function(key) cycled[#cycled + 1] = key end })
    local tick = tickOf(parts, "Green Blade")
    t.eq(type(tick), "table", "the green's row carries a tick")
    if type(tick) ~= "table" then return end
    t.eq(tick.state, "sell", "and it shows the saved sell tick")
    t.eq(type(tickOf(parts, "Cracked Fang")), "table", "the grey's row carries one too")
    t.eq(tickOf(parts, "Cracked Fang").state, nil, "unticked: no state")
    tick.onCycle()
    t.eq(cycled, { GREEN }, "cycling the row hands its item key to the window's action")
    local bare = treeWith(k, c, {})
    t.eq(tickOf(bare, "Green Blade"), nil, "a tree drawn without the wired action carries no tick")
end

tests["choice tick: the cycle runs rules -> sell -> keep -> rules, saved each time"] = function(t)
    local k = start({})
    t.eq(type(L.CycleChoice), "function", "the cycle is there")
    if type(L.CycleChoice) ~= "function" then return end
    t.eq(L.CycleChoice(k.store, GREEN), true, "first cycle: changed")
    t.eq(k.store:get("char", "settings.sell.mine")[GREEN], "sell", "always sell")
    t.eq(L.CycleChoice(k.store, GREEN), true, "second cycle: changed")
    t.eq(k.store:get("char", "settings.sell.mine")[GREEN], "keep", "always keep")
    t.eq(L.CycleChoice(k.store, GREEN), true, "third cycle: changed")
    local after = k.store:get("char", "settings.sell.mine")
    t.eq(after and after[GREEN], nil, "unticked again")
end

tests["choice tick: a sell-ticked item is not held back by the role keep ticks"] = function(t)
    -- The per-item word outranks the per-role one: gear kept for a role
    -- by the C-32 ticks is protected from an automatic sale — unless
    -- the player ticked THIS item "always sell".
    local context = {
        role = "balance", keptRoles = { feral = true },
        choices = { sell = { [GREEN] = true } },
        gear = { [GREEN] = { canUse = true, diffs = { feral = 3 } } },
    }
    local bag = { { key = GREEN, count = 1, quality = 2 } }
    local p = L.ProtectedKeys(bag, context, nil)
    t.eq(p[GREEN], nil, "ticked sell: the role tick does not protect it")
    local context2 = {
        role = "balance", keptRoles = { feral = true },
        gear = { [GREEN] = { canUse = true, diffs = { feral = 3 } } },
    }
    t.eq(L.ProtectedKeys(bag, context2, nil)[GREEN], true, "unticked: the role tick protects it")
end

return tests
