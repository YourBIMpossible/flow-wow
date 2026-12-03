local _, ns = ...
-- Outgrown food and drink (G5, lead section 451), end to end, on the whole
-- add-on loaded on a fake client: the two places that hand the rule its
-- facts. The sell list (UI/SellList.lua, SellList.Listing) lists the weak
-- food as a row to sell; the sale itself is the automatic path's (fault
-- 23), pinned below with sell-all on. The bag marks (Items/BagMarks.lua,
-- B.Context) put the sell coin on its slot. The better food, and food
-- eaten for its Well Fed buff, are left alone. Made-up counts; offline:
-- the fake client's reads, not the game's. Not tested in game.
--
-- (Before the owner's 2026-12-02 sell-list fix, the first test below
-- pressed the window's Sell these button; the button is retired — the
-- list explains the sale, it does not make it — so the test now pins
-- the offer and the absence of the button, and the selling itself is
-- pinned by the sell-all test.)
--
-- Fails before the change (fork/zflow f31dd929): no rule sells food, so the
-- button reads "Nothing to sell" and no slot is marked.
local tests = {}

local JERKY, HAUNCH, STEW = 117, 2287, 5525
local EAT = "Use: Restores 61 health over 18 sec. Must remain seated while eating."
local FED = "Use: Restores 243 health over 21 sec. Must remain seated while eating. "
    .. "If you spend at least 10 seconds eating you will become well fed."
local INFO = {
    [JERKY] = { name = "Tough Jerky", quality = 1, sellPrice = 1, classID = 0, subclassID = 5, minLevel = 1 },
    [HAUNCH] = { name = "Haunch of Meat", quality = 1, sellPrice = 6, classID = 0, subclassID = 5, minLevel = 15 },
    [STEW] = { name = "Westfall Stew", quality = 1, sellPrice = 4, classID = 0, subclassID = 5, minLevel = 5 },
}
-- Twelve of the better food, so the weak one is outgrown; the stew is weak
-- too, but it is eaten for its buff.
local BAG = {
    { bag = 0, slot = 1, item = JERKY, count = 4 },
    { bag = 0, slot = 2, item = HAUNCH, count = 12 },
    { bag = 0, slot = 3, item = STEW, count = 2 },
}

local atBoot = setmetatable({}, { __mode = "k" })
local function newProblems(addon) return addon.problems:count() - atBoot[addon] end

-- level: the player's level, or false for a level the client does not give.
-- autoAll: the sell.autoAll switch in the saved settings (fault 23: the
-- food is not junk, so that switch — not autoJunk — sells it by itself).
local function boot(level, autoAll)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { settings = { sell = { autoAll = autoAll == true } } })
    c.setSaved(ns.id.charDB, {})
    c.setBagItems(BAG)
    c.setItemInfo(INFO)
    c.setItemLines(JERKY, { "Tough Jerky", EAT })
    c.setItemLines(HAUNCH, { "Haunch of Meat", EAT })
    c.setItemLines(STEW, { "Westfall Stew", FED })
    if level == false then c.setLevel(nil) else c.setLevel(level or 20) end
    c.setWindow("MerchantFrame", { shown = true })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    c.fire("BAG_UPDATE_DELAYED")
    c.advance(1, 4)
    atBoot[addon] = addon.problems:count()
    return c, addon
end

local function part(c, key)
    local win = c.kitWindows().SellList
    for _, p in ipairs(type(win) == "table" and win.parts or {}) do
        if p.key == key then return p end
    end
    return nil
end

local function soldAt(c)
    local out = {}
    for i, s in ipairs(c.soldSlots or {}) do out[i] = s.bag .. ":" .. s.slot end
    return out
end

local function rowOf(c, name)
    local win = c.kitWindows().SellList
    local parts = {}
    if type(win) == "table" then parts = win.parts or {} end
    for _, p in ipairs(parts) do
        if p.kind == "itemLine" and (p.name == name or (type(p.text) == "string" and p.text:find(name, 1, true))) then return p end
    end
    return nil
end

tests["outgrown food e2e: the sell list offers the weak food, and nothing else, and sells nothing by itself"] = function(t)
    local c, addon = boot()
    c.setMerchantOpen(true)
    t.ok(rowOf(c, "Tough Jerky") ~= nil, "the weak food is a row to sell")
    t.eq(rowOf(c, "Haunch of Meat"), nil, "not the better food")
    t.eq(rowOf(c, "Westfall Stew"), nil, "not the buff food")
    t.eq(part(c, "sellThese"), nil, "no Sell these button: the list explains, it does not sell (owner, 2026-12-02)")
    t.eq(#(c.soldSlots or {}), 0, "nothing is sold at the opening (sell-all is off)")
    t.eq(newProblems(addon), 0)
end

-- Fault 23 (owner, 2026-12-01): with sell-all on, the weak food sells
-- itself at the merchant opening — no click. The window still lists it
-- (the explanation); the sale does not wait for any click.
tests["outgrown food e2e: with sell-all on, the weak food sells itself at the merchant"] = function(t)
    local c, addon = boot(20, true)
    c.setMerchantOpen(true)
    c.advance(1, 10)
    t.eq(soldAt(c), { "0:1" }, "the weak food only: not the better one, not the buff food")
    t.eq(newProblems(addon), 0)
end

tests["outgrown food e2e: the bag marks put the sell coin on the weak food's slot, and no other"] = function(t)
    local c, addon = boot()
    t.eq(c.bagMarksDrawn and c.bagMarksDrawn() or nil, { [0] = { [1] = "sell" } })
    t.eq(#(c.soldSlots or {}), 0, "a mark sells nothing")
    t.eq(newProblems(addon), 0)
end

tests["outgrown food e2e: with your level not known nothing is offered or marked"] = function(t)
    local c, addon = boot(false)
    c.setMerchantOpen(true)
    t.eq(rowOf(c, "Tough Jerky"), nil, "the weak food is not offered")
    t.eq(part(c, "sellThese"), nil, "no Sell these button (owner, 2026-12-02)")
    t.eq(#(c.soldSlots or {}), 0, "nothing sold")
    t.eq(c.bagMarksDrawn and c.bagMarksDrawn() or nil, {}, "nothing marked")
    t.eq(newProblems(addon), 0)
end

return tests
