local _, ns = ...

-- Tests for ZFlow/UI/BankList.lua (L6-D): the list of what to bank, shown
-- when asked for while the bank window is open (owner fault 19: it no
-- longer opens uninvited, and its Deposit button acts). Fake client; not
-- tested in game.
-- Item facts come through client.itemInfo(item) (CLIENT NEED, as for the
-- sell list); until the fake has setItemInfo the read is put on it directly.

local L = ns.BankList
local tests = {}
-- Item names carry the game's quality colour (Items/Present.lua, Tint; the
-- colour itself is tested in Tests/Items/ItemColourTests.lua). These tests are
-- about the words, so they read them with the colour taken off.
local plain = ns.ItemPresent.Plain

local INFO = {
    [2589] = { name = "Linen Cloth", quality = 1, sellPrice = 13, classID = 7 },
    [858] = { name = "Lesser Healing Potion", quality = 1, sellPrice = 20, classID = 0 },
}

local function setItemInfo(c, map)
    if type(c.setItemInfo) == "function" then return c.setItemInfo(map) end
    c.itemInfo = function(item)
        local id = ns.Items.Id(item)
        local i = id and map[id]
        if not i then return nil end
        local out = {}
        for k, v in pairs(i) do out[k] = v end
        return out
    end
end

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.saved or {})
    if opts.bag ~= false then
        c.setBagItems(opts.bag or { { item = 2589, count = 20 }, { item = 858, count = 5 } })
    end
    setItemInfo(c, INFO)
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    if opts.setting ~= nil then
        k:Setting({ key = L.SETTING, scope = "char", type = "bool", default = true, label = "Bank list" })
    end
    ns.Reservations.Declare(k)
    local api = L.Declare(k)
    c.lists = { BankList = api }
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    if opts.setting == false then k.settings:set(L.SETTING, false) end
    return k, c, api
end

-- The list as the player has it since it moved to the window kit (lead
-- section 303): whether its kit window is shown, and the text lines of the
-- last listing (what the text panel shows on a client that cannot draw the
-- kit). Read each time it is asked, as a panel's own fields were.
local function panelOf(c)
    local id = "BankList"
    if type(c.kitWindows()[id]) ~= "table" then return nil end
    return setmetatable({}, { __index = function(_, field)
        if field == "shown" then return c.kitWindows()[id].shown end
        if field == "lines" then return c.lists[id].last() or {} end
        return nil
    end })
end

local function has(lines, text)
    for _, l in ipairs(lines or {}) do
        if plain(l) == text then return true end
    end
    return false
end

tests["bank list panel: started, and hidden until the bank opens"] = function(t)
    local k, c, api = start()
    t.eq((k:ModuleState(L.NAME)), "started")
    t.eq(panelOf(c).shown, false)
    t.eq(api.shows(), 0)
end

tests["bank list panel: asked for at the bank, it shows what to bank"] = function(t)
    local _, c, api = start()
    c.setBankOpen(true)
    t.eq(panelOf(c).shown, false, "the bank opening alone shows nothing (fault 19)")
    t.eq(api.show(), true)
    local p = panelOf(c)
    t.eq(p.shown, true)
    t.ok(has(p.lines, "20 x Linen Cloth: kept for later"), "trade goods to the bank")
    t.ok(not has(p.lines, "5 x Lesser Healing Potion: kept for later"), "the potion stays")
    t.eq(api.shows(), 1)
    c.setBankOpen(false)
    t.eq(p.shown, false, "hidden when the bank closes")
end

tests["bank list panel: bags not read say so"] = function(t)
    local _, c, api = start({ bag = false })
    c.setBankOpen(true)
    api.show()
    t.eq(panelOf(c).lines, { "Can't list what to bank: the bags have not been read yet" })
end

tests["bank list panel: without the item read it says so, not 'nothing to bank'"] = function(t)
    local _, c, api = start()
    c.itemInfo = nil
    if type(c.setItemInfo) == "function" then c.setItemInfo(nil) end
    c.setBankOpen(true)
    api.show()
    t.eq(panelOf(c).lines, { "Can't tell what to bank: 2 items were not read yet." })
end

tests["bank list panel: the player's carry choice is honoured"] = function(t)
    local _, c, api = start({ saved = { settings = { banker = { rules = { [2589] = "carry" } } } } })
    c.setBankOpen(true)
    api.show()
    t.ok(has(panelOf(c).lines, ns.ItemPresent.NOTHING_TO_BANK), "carried by choice")
end

-- Owner fault 19: "bank.list" gated the automatic opening; there is no
-- automatic opening any more, so the setting no longer gates anything in
-- this module. Off or on, the bank opening shows nothing and asking does.
tests["bank list panel: bank.list no longer gates the list (fault 19)"] = function(t)
    local _, c, api = start({ setting = false })
    c.setBankOpen(true)
    t.eq(panelOf(c).shown, false)
    t.eq(api.shows(), 0)
    t.eq(L.SETTING, "bank.list")
    t.eq(api.show(), true, "asked for: shown even with the setting off")
    t.eq(panelOf(c).shown, true)
    local _, c2, api2 = start()
    c2.setBankOpen(true)
    t.eq(panelOf(c2).shown, false, "no row yet: the bank opening still shows nothing")
    t.eq(api2.show(), true)
    t.eq(panelOf(c2).shown, true, "asked for: shown")
end

tests["bank list panel: look only - only the bag and item reads, no acting names"] = function(t)
    local called = {}
    local only = {
        bagItems = function() called.bagItems = true return { { item = 2589, count = 1 } } end,
        itemInfo = function() called.itemInfo = true return { name = "Linen Cloth", classID = 7 } end,
    }
    local lines = L.Lines(setmetatable(only, { __index = function(_, name)
        called["other:" .. tostring(name)] = true
        return nil
    end }), nil)
    t.ok(#lines > 0, "a listing")
    t.eq(called, { bagItems = true, itemInfo = true })
    for name in pairs(L) do
        local n = tostring(name):lower()
        t.ok(not (n:find("deposit") or n:find("withdraw") or n:find("click")), "no acting function: " .. n)
    end
end

for name, fn in pairs(tests) do
    tests[name] = function(t)
        return fn(setmetatable({ eq = function(got, want, msg) return t.eq(plain(got), plain(want), msg) end },
            { __index = t }))
    end
end

return tests
