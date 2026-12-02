local _, ns = ...
-- The bank list's Deposit button, end to end, on the whole add-on loaded
-- on a fake client (owner fault 19, 2026-12-01: the bank list window is
-- "a duplicate of my bank but with words and zero function"). What is
-- held here: the list no longer opens itself when the bank opens (the
-- bank window's "Bank list" button opens it, on demand); the count of
-- kinds stands once, in the header, not again in the footer; the footer
-- carries a Deposit button; and no bank advice prompt is raised at the
-- bank. The deposit itself asks the client's c.bankBagItem(bag, slot)
-- (CLIENT NEED: the mirror of c.sellBagItem with the bank as its gate);
-- the real fake has no such call yet, so one test models the contract on
-- the client instance (the stack leaves the bags, in the order banked)
-- and another holds what happens until the call lands: the click says
-- this client can't do it, and nothing moves. Made-up items. Not tested
-- in game.
--
-- Fails before the change: the list opens with the bank, the footer
-- repeats the header's count, there is no part keyed bankDeposit, and a
-- bank prompt is raised at the bank.
local tests = {}

local CLOTH, LEATHER, POTION = 2589, 2318, 858
local INFO = {
    [CLOTH] = { name = "Linen Cloth", quality = 1, sellPrice = 13, classID = 7 },
    [LEATHER] = { name = "Light Leather", quality = 1, sellPrice = 15, classID = 7 },
    [POTION] = { name = "Lesser Healing Potion", quality = 1, sellPrice = 20, classID = 0 },
}
local BAG = {
    { bag = 0, slot = 1, item = CLOTH, count = 20 },
    { bag = 0, slot = 2, item = POTION, count = 5 },
    { bag = 0, slot = 3, item = CLOTH, count = 5 },
    { bag = 1, slot = 1, item = LEATHER, count = 4 },
}

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setBagItems(BAG)
    c.setItemInfo(INFO)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon, addon.problems:count()
end

-- The named client contract, modelled on the instance: with the bank
-- open and out of combat, one bag slot goes to the bank.
local function stubBankCall(c)
    local banked = {}
    c.bankBagItem = function(bag, slot)
        if c.bankOpen() ~= true then return nil, "closed" end
        if c.combatLockdown() ~= false then return nil, "combat" end
        for _, r in ipairs(c.bagSlots() or {}) do
            if r.bag == bag and r.slot == slot then
                banked[#banked + 1] = { bag = bag, slot = slot, item = r.item, count = r.count }
                local kept = {}
                for _, s in ipairs(c.bagItems()) do
                    if not ((s.bag or 0) == bag and (s.slot or 0) == slot) then kept[#kept + 1] = s end
                end
                c.setBagItems(kept)
                return true
            end
        end
        return nil, "bad"
    end
    return banked
end

local function atBank(c)
    c.setWindow("BankFrame", { shown = true })
    c.setBankOpen(true)
end

local function button(c)
    for _, h in ipairs(c.windowButtons or {}) do
        if h.frame == "BankFrame" then return h end
    end
    return nil
end

local function listShown(c)
    local w = c.kitWindows().BankList
    return type(w) == "table" and w.shown == true
end

local function part(c, key)
    local win = c.kitWindows().BankList
    for _, p in ipairs(type(win) == "table" and win.parts or {}) do
        if p.key == key then return p end
    end
    return nil
end

local function shows(c, kind, text)
    local win = c.kitWindows().BankList
    for _, p in ipairs(type(win) == "table" and win.parts or {}) do
        if p.kind == kind and p.text == text then return true end
    end
    return false
end

local function openList(t, c)
    local h = button(c)
    t.ok(h ~= nil, "a button on the bank window")
    if not h then return false end
    h.click()
    t.eq(listShown(c), true, "the button opens the list")
    return listShown(c)
end

local function frame(c) c.advance(0.02, 1) end

tests["bank deposit: the list stays closed when the bank opens, and the bank button opens it"] = function(t)
    local c, addon, before = boot()
    atBank(c)
    t.eq(listShown(c), false, "the bank opening does not open the list uninvited")
    openList(t, c)
    c.setBankOpen(false)
    t.eq(listShown(c), false, "the bank closing hides it")
    atBank(c)
    t.eq(listShown(c), false, "and the next visit starts closed too")
    t.eq(addon.problems:count(), before)
end

tests["bank deposit: the count stands once, in the header, and the footer carries the button"] = function(t)
    local c, addon, before = boot()
    atBank(c)
    if not openList(t, c) then return end
    t.ok(shows(c, "header", "2 kinds of item to bank"), "the count in the header")
    local win = c.kitWindows().BankList
    local footer
    for _, p in ipairs(win.parts or {}) do
        if p.kind == "footer" then footer = p end
    end
    t.ok(footer ~= nil, "a footer")
    if footer then
        t.ok(footer.text ~= "2 kinds of item to bank", "the footer does not repeat the count")
    end
    local b = part(c, "bankDeposit")
    t.ok(b ~= nil, "the Deposit button")
    if b then
        t.eq(b.kind, "button")
        t.eq(b.text, "Deposit")
    end
    t.eq(addon.problems:count(), before)
end

tests["bank deposit: a click puts the listed stacks in the bank, one stack per frame"] = function(t)
    local c, addon, before = boot()
    local banked = stubBankCall(c)
    atBank(c)
    if not openList(t, c) then return end
    t.eq(c.kitClick("BankList", "bankDeposit"), true, "the player presses Deposit")
    t.eq(#banked, 1, "one stack at the click")
    frame(c)
    t.eq(#banked, 2, "the next one frame later")
    frame(c)
    t.eq(#banked, 3, "the last one frame later")
    frame(c); frame(c)
    t.eq(#banked, 3, "only the listed stacks")
    local where = {}
    for i, s in ipairs(banked) do where[i] = s.bag .. ":" .. s.slot end
    t.eq(where, { "0:1", "0:3", "1:1" }, "by bag and slot, the potion left alone")
    t.ok(shows(c, "line", "Deposited 29 items."), "the note says what was done")
    t.ok(not shows(c, "itemLine", "Linen Cloth"), "the banked rows leave the list")
    t.eq(addon.problems:count(), before)
end

tests["bank deposit: without the bank call, a click says this client can't do it"] = function(t)
    local c, addon, before = boot()
    atBank(c)
    if not openList(t, c) then return end
    t.eq(c.bankBagItem, nil, "the fake has no bank call yet (the CLIENT NEED)")
    t.eq(c.kitClick("BankList", "bankDeposit"), true, "the button can be pressed")
    frame(c); frame(c)
    t.ok(shows(c, "line", "Nothing deposited: this game client can't put items in the bank."),
        "the click says why, and nothing pretends to move")
    t.ok(shows(c, "itemLine", "Linen Cloth"), "the rows are still listed")
    t.eq(addon.problems:count(), before)
end

tests["bank deposit: closing the bank mid-run stops it"] = function(t)
    local c, addon, before = boot()
    local banked = stubBankCall(c)
    atBank(c)
    if not openList(t, c) then return end
    c.kitClick("BankList", "bankDeposit")
    t.eq(#banked, 1)
    c.setBankOpen(false)
    c.advance(1, 10)
    t.eq(#banked, 1, "nothing after the bank closes")
    t.eq(addon.problems:count(), before)
end

tests["bank deposit: no bank advice prompt is raised at the bank"] = function(t)
    local c, addon, before = boot()
    atBank(c)
    c.advance(1, 10)
    local found = nil
    for _, p in ipairs(addon.advisor.List()) do
        if p.id == addon.BankList.PROMPT_ID then found = p end
    end
    t.eq(found, nil, "the card that duplicates the list is not raised at the bank")
    t.eq(addon.problems:count(), before)
end

return tests
