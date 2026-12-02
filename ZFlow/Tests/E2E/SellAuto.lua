local _, ns = ...
-- Fault 23 (owner, 2026-12-01) supersedes G2. G2's contract was: with
-- the vendor automations from the import turned on, the sell list at a
-- merchant SAYS what each would do and Z-Flow does none of it by
-- itself. The owner ordered the opposite — upstream Flow auto-sold, so
-- Z-Flow auto-sells. This file pins the new contract end to end: the
-- imported autoJunk flag is now a real switch (on unless turned off),
-- the junk sells when the merchant opens, and no line anywhere claims
-- Z-Flow "sells nothing by itself". Made-up items. Not tested in game.

local tests = {}

local BONE = 3300
local INFO = {
    [BONE] = { name = "Cracked Bone", quality = 0, sellPrice = 5 },
}
local BAG = {
    { bag = 0, slot = 1, item = BONE, count = 2 },
}

local atBoot = setmetatable({}, { __mode = "k" })
local function newProblems(addon) return addon.problems:count() - atBoot[addon] end

local function boot(sell)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { settings = { sell = sell or {} } })
    c.setSaved(ns.id.charDB, {})
    c.setBagItems(BAG)
    c.setItemInfo(INFO)
    c.setWindow("MerchantFrame", { shown = true })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    atBoot[addon] = addon.problems:count()
    return c, addon
end

local function said(c, text)
    for _, line in ipairs(c.printed or {}) do
        if type(line) == "string" and line:find(text, 1, true) then return true end
    end
    return false
end

tests["sell auto e2e: the imported autoJunk flag sells the junk at the merchant"] = function(t)
    local c, addon = boot({ autoJunk = true })
    c.setMerchantOpen(true)
    c.advance(2, 40)
    t.eq(#c.soldSlots, 1, "the bone stack was sold")
    t.ok(said(c, "Sold 2 items for 10c"), "chat says what was sold and for how much")
    t.ok(not said(c, "sells nothing by itself"), "no line claims nothing is done by itself")
    t.eq(newProblems(addon), 0)
end

tests["sell auto e2e: autoJunk off in the account data sells nothing"] = function(t)
    local c, addon = boot({ autoJunk = false })
    c.setMerchantOpen(true)
    c.advance(2, 40)
    t.eq(#c.soldSlots, 0, "turned off: nothing sold")
    t.ok(not said(c, "sells nothing by itself"), "no G2 line either")
    t.eq(newProblems(addon), 0)
end

return tests
