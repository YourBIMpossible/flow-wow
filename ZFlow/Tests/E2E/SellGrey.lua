local _, ns = ...
-- Grey items in the sell list, end to end, on the whole add-on loaded on a
-- fake client (lead section 340): every bag item the list does not offer
-- for sale is accounted for (kept with its reason under its name, a grey
-- item with no vendor price, a price not read yet, the reservations not
-- known, or counted among the not-sold with its reason); item facts that
-- arrive late redraw the list when the game says they arrived
-- (GET_ITEM_INFO_RECEIVED); and the saved diagnostics name the first
-- grey item in the bags and what was done with it (diag.sellGrey).
-- Made-up items. Not tested in game.
--
-- Owner, 2026-12-02: an item no rule sells has no row of its own any
-- more — the "Not sold, and why" section counts it on one line per
-- reason (a row per bag item was the wall he rejected). Two tests below
-- were re-pinned to the counted line; the kept rows keep theirs.
--
-- Fault 23 (owner, 2026-12-01): the greys the list DOES offer are sold
-- by themselves at the merchant opening now (auto-sell) — one test
-- below pins exactly that for a grey whose price is not read yet.
--
-- Fails before the section 340 change: a grey item whose price is not
-- read yet has no line at all (the window says "Nothing to sell."), the
-- window is not drawn again on GET_ITEM_INFO_RECEIVED, an item no rule
-- sells is not accounted for, and diag.sellGrey is nil. (The accounting
-- is a counted line since the owner's 2026-12-02 ruling, not a row.)
local tests = {}

local BONE, ROCK, LETTER, SPOON = 3300, 3301, 3302, 3303
local FULL = {
    [BONE] = { name = "Cracked Bone", quality = 0, sellPrice = 5 },
    [ROCK] = { name = "Dull Rock", quality = 0, sellPrice = 0 },
    [LETTER] = { name = "Sealed Letter", quality = 1, sellPrice = 10, classID = 12 },
    [SPOON] = { name = "Bent Spoon", quality = 1, sellPrice = 7 },
}

local atBoot = setmetatable({}, { __mode = "k" })
local function newProblems(addon) return addon.problems:count() - atBoot[addon] end

-- opts: bag, info (the item facts at the start).
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setBagItems(opts.bag or { { item = BONE, count = 2 } })
    c.setItemInfo(opts.info or FULL)
    c.setWindow("MerchantFrame", { shown = true })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    atBoot[addon] = addon.problems:count()
    return c, addon
end

local function shows(rec, kind, text)
    for _, p in ipairs(type(rec) == "table" and rec.parts or {}) do
        if p.kind == kind and p.text == text then return true end
    end
    return false
end

-- The reason under the name of the item line named `name` in a listing
-- made now, or false when it has no such line.
local function noteOf(c, addon, name, r)
    local tree = ns.Kit.Window(addon.SellList.Tree(c, addon.store, nil, r or { status = addon.Reservations.NONE }))
    local got = false
    ns.Kit.Each(tree, function(p) if p.kind == "itemLine" and p.name == name then got = p.sub end end)
    return got
end

-- The "Not sold, and why" section's counted line in a listing made now,
-- or false when the section is not there.
local function countedOf(c, addon, r)
    local tree = ns.Kit.Window(addon.SellList.Tree(c, addon.store, nil, r or { status = addon.Reservations.NONE }))
    local section, got = nil, false
    ns.Kit.Each(tree, function(p)
        if p.kind == "section" then section = p.text end
        if p.kind == "line" and section == addon.SellList.OTHER_SECTION then got = p.text end
    end)
    return got
end

local function grey(c)
    local db = c.saved(ns.id.accountDB)
    local d = type(db) == "table" and type(db.diag) == "table" and db.diag.sellGrey or nil
    if type(d) ~= "table" then return nil end
    return { item = d.item, rule = d.rule, why = d.why }
end

tests["sell grey: a grey item with no vendor price is a row that says it can't be sold"] = function(t)
    local c, addon = boot({ bag = { { item = ROCK, count = 4 } } })
    if type(c.kitWindows().SellList) ~= "table" then t.ok(false, "a kit window") return end
    c.setMerchantOpen(true)
    t.ok(shows(c.kitWindows().SellList, "itemLine", "Dull Rock"), "the grey item has its line")
    t.eq(noteOf(c, addon, "Dull Rock"), "can't be sold to a merchant", "and why")
    t.eq(grey(c), { item = "Dull Rock", rule = "unsellable", why = "can't be sold to a merchant" },
        "the diagnostics name it")
    t.eq(newProblems(addon), 0)
end

-- Re-pinned at fault 23 (owner, 2026-12-01): a grey whose price is not
-- read yet is no longer a "price not read yet" row that sells nothing.
-- On upstream Flow's rule the quality alone decides: the window lists
-- it to sell, and the merchant opening sells it. This was the owner's
-- case — greys in the bags, "nothing to sell" on the window.
tests["sell grey: price not read yet - listed to sell, and sold at the opening"] = function(t)
    local c, addon = boot({ info = { [BONE] = { name = "Cracked Bone", quality = 0 } } })
    if type(c.kitWindows().SellList) ~= "table" then t.ok(false, "a kit window") return end
    c.setMerchantOpen(true)
    local win = c.kitWindows().SellList
    t.ok(shows(win, "itemLine", "Cracked Bone"), "the grey item does not vanish")
    t.ok(not shows(win, "empty", "Nothing to sell."), "a price not read is not nothing to sell")
    t.ok(shows(win, "header", "1 item to sell"), "listed to sell on its quality alone")
    t.eq(grey(c), { item = "Cracked Bone", rule = "sold", why = "junk" }, "the diagnostics: sold as junk")
    c.advance(1, 6)
    t.eq(#c.soldSlots, 1, "and sold by itself at the opening")
    t.eq(c.soldSlots[1].item, BONE, "the bone")
    t.eq(grey(c), { item = nil, rule = "no grey item", why = nil },
        "after the sale the diagnostics follow the bags: no grey item left")
    t.eq(newProblems(addon), 0)
end

tests["sell grey: nothing read at first, then the list once the game says the facts arrived"] = function(t)
    local c, addon = boot({ info = {} })
    if type(c.kitWindows().SellList) ~= "table" then t.ok(false, "a kit window") return end
    c.setMerchantOpen(true)
    t.ok(shows(c.kitWindows().SellList, "empty", "Items not read yet."), "not read, said so")
    c.setItemInfo(FULL)
    c.fire("GET_ITEM_INFO_RECEIVED", BONE, true)
    c.advance(1, 4)
    t.ok(shows(c.kitWindows().SellList, "header", "1 item to sell"), "drawn again without a bag change")
    t.eq(newProblems(addon), 0)
end

tests["sell grey: a kept item shows its reason, and an item no rule sells is counted, not rowed"] = function(t)
    local c, addon = boot({ bag = { { item = LETTER, count = 1 }, { item = SPOON, count = 1 } } })
    if type(c.kitWindows().SellList) ~= "table" then t.ok(false, "a kit window") return end
    c.setMerchantOpen(true)
    local win = c.kitWindows().SellList
    t.ok(shows(win, "itemLine", "Sealed Letter"), "the kept item")
    t.eq(noteOf(c, addon, "Sealed Letter"), "quest item", "with its reason")
    t.ok(not shows(win, "itemLine", "Bent Spoon"), "the item no rule sells has no row of its own")
    t.ok(shows(win, "line", "1 item: no rule says to sell it"), "it is counted under Not sold, and why")
    t.eq(grey(c), { item = nil, rule = "no grey item", why = nil }, "no grey item in the bags")
    t.eq(newProblems(addon), 0)
end

tests["sell grey: reservations not known - the grey item is counted as not sold, with why"] = function(t)
    local c, addon = boot()
    t.eq(noteOf(c, addon, "Cracked Bone", { status = addon.Reservations.UNAVAILABLE }), false,
        "no row of its own while nothing is offered")
    t.eq(countedOf(c, addon, { status = addon.Reservations.UNAVAILABLE }), "1 item: reservations not known")
end

-- A cold merchant visit fires many GET_ITEM_INFO_RECEIVED in one frame: at
-- most one relist per frame. Fails before: shows() rises by 5 at once.
tests["sell grey: a burst of item-info events in one frame relists once"] = function(t)
    local c, addon = boot({ info = { [BONE] = { name = "Cracked Bone", quality = 0 } } })
    c.setMerchantOpen(true)
    local s0 = addon.sellList.shows()
    for _ = 1, 5 do c.fire("GET_ITEM_INFO_RECEIVED", BONE, true) end
    t.eq(addon.sellList.shows(), s0, "not at once")
    c.advance(0.02, 1)
    t.eq(addon.sellList.shows(), s0 + 1, "one relist for the burst")
    c.advance(0.02, 1)
    t.eq(addon.sellList.shows(), s0 + 1, "nothing more without an event")
    c.fire("GET_ITEM_INFO_RECEIVED", BONE, true)
    c.advance(0.02, 1)
    t.eq(addon.sellList.shows(), s0 + 2, "the next frame's event: one more")
    t.eq(newProblems(addon), 0)
end

return tests
