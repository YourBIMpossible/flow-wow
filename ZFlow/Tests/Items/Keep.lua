local _, ns = ...

-- Tests for ZFlow/Items/Keep.lua (L6-G, G3): the never-sell list from the
-- chat line. It writes only Z-Flow's own saved data (the character's
-- settings.sell.never) and nothing in the game.

local K = ns.ItemKeep
local tests = {}
-- Item names carry the game's quality colour (Items/Present.lua, Tint; the
-- colour itself is tested in Tests/Items/ItemColourTests.lua). These tests are
-- about the words, so they read them with the colour taken off.
local plain = ns.ItemPresent.Plain

local INFO = {
    [97] = { name = "Broken Fang", quality = 0, sellPrice = 4 },
    [2318] = { name = "Light Leather", quality = 1, sellPrice = 15, classID = 7 },
}

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    if opts.char ~= false then c.setSaved(ns.id.charDB, opts.char or {}) end
    c.setBagItems({ { item = 97, count = 3 } })
    if type(c.setItemInfo) == "function" then
        c.setItemInfo(INFO)
    else
        c.itemInfo = function(item)
            local i = INFO[ns.Items.Id(item) or 0]
            if not i then return nil end
            local out = {}
            for k, v in pairs(i) do out[k] = v end
            return out
        end
    end
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    -- Fault 23: the auto-sell row, off — the listing is the subject,
    -- and a sale at the merchant would take the fangs out of the bags.
    k:Setting({ key = "sell.autoJunk", scope = "account", type = "bool", default = true, label = "Sell junk automatically" })
    ns.Reservations.Declare(k)
    local sell = ns.SellList.Declare(k)
    local keep = K.Start(k, diag, sell)
    k:Boot()
    k.settings:set("sell.autoJunk", false)
    if opts.beforeLoad then return k, c, keep, diag, sell end
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, keep, diag, sell
end

local function never(c)
    local saved = c.saved(ns.id.charDB)
    local s = type(saved) == "table" and saved.settings or nil
    local sell = type(s) == "table" and s.sell or nil
    return type(sell) == "table" and type(sell.never) == "table" and sell.never or {}
end

local function said(c, part)
    for _, p in ipairs(c.printed) do
        if plain(p):find(part, 1, true) then return true end
    end
    return false
end

local function has(lines, text)
    for _, l in ipairs(lines or {}) do
        if plain(l) == text then return true end
    end
    return false
end

local LINK = "|cff9d9d9d|hitem:97:0:0:0:0:0:0:0|h[broken fang]|h|r"   -- as the slash command hands it over: lower-cased

tests["keep: the word is added to the slash command"] = function(t)
    local _, _, _, diag = start()
    t.ok(type(diag.commands[K.WORD]) == "function", "the word is there")
    t.eq(K.WORD, "keep")
end

tests["keep: an item link is put on the never-sell list"] = function(t)
    local k, c = start()
    local lines, changed = K.Run(k, LINK)
    t.eq(changed, true)
    t.eq(never(c)[97], true, "saved for this character")
    t.eq(lines, { "Broken Fang is now on your never-sell list." })
end

tests["keep: a plain item ID works, and an item with no name read is 'item <key>'"] = function(t)
    local k, c = start()
    local lines = K.Run(k, "4444")
    t.eq(never(c)[4444], true)
    t.eq(lines, { "item 4444 is now on your never-sell list." })
end

tests["keep: adding it twice changes nothing and says so"] = function(t)
    local k = start()
    K.Run(k, "97")
    local lines, changed = K.Run(k, "97")
    t.eq(changed, false)
    t.eq(lines, { "Broken Fang is already on your never-sell list." })
end

tests["keep remove: takes it off the list"] = function(t)
    local k, c = start({ char = { settings = { sell = { never = { [97] = true, [2318] = true } } } } })
    local lines, changed = K.Run(k, "remove " .. LINK)
    t.eq(changed, true)
    t.eq(never(c)[97], nil, "gone")
    t.eq(never(c)[2318], true, "the other stays")
    t.eq(lines, { "Broken Fang is off your never-sell list." })
    local again, changed2 = K.Run(k, "remove 97")
    t.eq(changed2, false)
    t.eq(again, { "Broken Fang is not on your never-sell list." })
end

tests["keep: with nothing after it, the list is shown"] = function(t)
    local k = start({ char = { settings = { sell = { never = { [97] = true, [4444] = true } } } } })
    local lines, changed = K.Run(k, "")
    t.eq(changed, false)
    t.eq(lines[1], "Never sold (2):")
    t.ok(has(lines, "Broken Fang") and has(lines, "item 4444"), "each item, by name when it is read")
    local empty = K.Run((start()), "")
    t.eq(empty, { K.EMPTY })
end

tests["keep: something that is no item is refused and nothing is written"] = function(t)
    local k, c = start()
    local lines, changed = K.Run(k, "the fang thing")
    t.eq(changed, false)
    t.eq(lines, { K.USAGE })
    t.eq(next(never(c)), nil)
    t.eq(K.Run(k, "remove"), { K.USAGE }, "remove with no item: the same")
end

-- Review of fec9e2e, finding 2: more than one item in a line is not guessed at.
tests["keep: more than one item in one line is refused, and nothing is written"] = function(t)
    local k, c = start()
    local lines, changed = K.Run(k, LINK .. " |cffffffff|hitem:2318:0:0:0:0:0:0:0|h[light leather]|h|r")
    t.eq(changed, false)
    t.eq(lines, { K.ONE_AT_A_TIME })
    t.eq(next(never(c)), nil, "neither was stored")
    t.eq(K.Run(k, "remove item:97 item:2318"), { K.ONE_AT_A_TIME })
end

-- Finding 3: the list is read the way the sell list reads it (a set or a
-- list), so a write never loses what was saved in the other shape.
tests["keep: a list saved as a list is kept whole when one more is added"] = function(t)
    local k, c = start({ char = { settings = { sell = { never = { 97, "item:2318" } } } } })
    local lines, changed = K.Run(k, "4444")
    t.eq(changed, true)
    t.eq(never(c), { [97] = true, [2318] = true, [4444] = true }, "both old entries are still there, as a set")
    t.eq(K.Run(k, "")[1], "Never sold (3):")
    t.eq(lines, { "item 4444 is now on your never-sell list." })
end

tests["keep: the kept line says what is true: it is on your list"] = function(t)
    local d = ns.Disposition.Decide({ key = 97, count = 1, quality = 0, sellPrice = 4 },
        { choices = { never = { [97] = true } } })
    t.eq(d.reason, "on your never-sell list", "no buyback is claimed: the list is also filled by hand")
    t.eq(d.basis, "choice")
end

-- Re-review of 0ea8d2e, lows 5 and 7: plain words for the player, the full
-- command in the usage line, and every string from the Items text path.
tests["keep: the usage line gives the whole command"] = function(t)
    t.eq(K.USAGE, "Say " .. ns.id.slash .. " keep <item link>, " .. ns.id.slash .. " keep remove <item link>, or "
        .. ns.id.slash .. " keep for the list.")
end

tests["keep: a write the store refuses is said plainly, and the reason kept as a problem"] = function(t)
    local k = start()
    local set = k.store.set
    k.store.set = function() return false, "path settings.sell.never is blocked at settings" end
    local before = k.problems:count("keep")
    local lines, changed = K.Run(k, "97")
    k.store.set = set
    t.eq(changed, false)
    t.eq(lines, { "That could not be saved, so nothing was changed." }, "no internal path or error text for the player")
    t.eq(k.problems:count("keep"), before + 1, "the reason is kept where diagnostics can see it")
end

tests["keep: its words come from the Items text path"] = function(t)
    local P = ns.ItemPresent
    t.eq(K.NOT_LOADED, P.KEEP_NOT_LOADED)
    t.eq(K.EMPTY, P.KEEP_EMPTY)
    t.eq(K.ONE_AT_A_TIME, P.KEEP_ONE_AT_A_TIME)
    t.eq(K.USAGE, P.KeepUsage(ns.id.slash))
    t.eq(P.KeepText("added", "Broken Fang"), "Broken Fang is now on your never-sell list.")
    t.eq(P.KeepText("removed", "Broken Fang"), "Broken Fang is off your never-sell list.")
    t.eq(P.KeepText("already", "Broken Fang"), "Broken Fang is already on your never-sell list.")
    t.eq(P.KeepText("absent", "Broken Fang"), "Broken Fang is not on your never-sell list.")
    t.eq(P.KeepText("failed"), "That could not be saved, so nothing was changed.")
    t.eq(P.KeepText("header", 3), "Never sold (3):")
end

tests["keep: saved data not loaded is said, and nothing is written"] = function(t)
    -- At ADDON_LOADED the kernel makes a new character table when none is
    -- saved, so "not loaded" is the time before it (lead, L6-G merge).
    local k = start({ char = false, beforeLoad = true })
    local lines, changed = K.Run(k, "97")
    t.eq(changed, false)
    t.eq(lines, { K.NOT_LOADED })
end

tests["keep: the command prints its lines with the title"] = function(t)
    local _, c, _, diag = start()
    diag.commands[K.WORD]("97")
    t.ok(said(c, ns.id.title .. ": Broken Fang is now on your never-sell list."))
end

tests["keep: an open sell list shows the change at once"] = function(t)
    local _, c, _, diag, sell = start()
    c.setMerchantOpen(true)
    t.ok(has(sell.last(), "3 x Broken Fang: 4c each, 12c (the item's own sell price)"), "listed to sell first")
    diag.commands[K.WORD]("97")
    t.ok(has(sell.last(), "Broken Fang: on your never-sell list"), "now listed as kept")
    t.eq(sell.shows(), 2, "listed again")
    diag.commands[K.WORD]("remove 97")
    t.ok(has(sell.last(), "3 x Broken Fang: 4c each, 12c (the item's own sell price)"), "and back")
end

tests["keep: with no merchant open the sell list is not read"] = function(t)
    local _, _, _, diag, sell = start()
    diag.commands[K.WORD]("97")
    t.eq(sell.shows(), 0)
end

tests["keep: it writes only the never-sell list"] = function(t)
    local k, c = start({ char = { settings = { sell = { mine = { [5] = "keep" } }, other = 1 }, learned = { x = 1 } } })
    K.Run(k, "97")
    local saved = c.saved(ns.id.charDB)
    t.eq(saved.settings.sell.mine, { [5] = "keep" }, "other choices untouched")
    t.eq(saved.settings.other, 1)
    t.eq(saved.learned, { x = 1 })
end

for name, fn in pairs(tests) do
    tests[name] = function(t)
        return fn(setmetatable({ eq = function(got, want, msg) return t.eq(plain(got), plain(want), msg) end },
            { __index = t }))
    end
end


-- E-13 (lead section 660; Flow Modules/Items/Vendor.lua:718-720): an item
-- the player buys back is put on the never-sell list, so it is not sold
-- again. The buy-back read is client.onBoughtBack (CLIENT NEED, stubbed in
-- the fake: c.fireBoughtBack(item) is the player's buy-back).
tests["keep: an item bought back goes on the never-sell list and says so"] = function(t)
    local k, c = start()
    local lines, changed = K.BoughtBack(k, LINK)
    t.eq(changed, true)
    t.eq(never(c)[97], true, "saved for this character")
    t.eq(#lines, 1)
    t.eq(plain(lines[1]), "Broken Fang bought back, so it is now on your never-sell list.")
end

tests["keep: an item bought back that is already kept changes nothing and says nothing"] = function(t)
    local k, c = start()
    K.Run(k, LINK)
    local lines, changed = K.BoughtBack(k, LINK)
    t.eq(changed, false)
    t.eq(#lines, 0)
    t.eq(never(c)[97], true)
end

tests["keep: a buy-back that names no item, or before the saved data loads, writes nothing"] = function(t)
    local k, c = start()
    local lines, changed = K.BoughtBack(k, nil)
    t.eq(changed, false); t.eq(#lines, 0)
    lines, changed = K.BoughtBack(k, "not an item")
    t.eq(changed, false); t.eq(#lines, 0)
    t.eq(next(never(c)), nil)
    local k2 = start({ char = false, beforeLoad = true })
    lines, changed = K.BoughtBack(k2, LINK)
    t.eq(changed, false); t.eq(#lines, 0)
end

tests["keep: the player's buy-back through the client puts it on the list and tells them"] = function(t)
    local _, c = start()
    t.eq(type(c.fireBoughtBack), "function", "the fake has the buy-back")
    if type(c.fireBoughtBack) ~= "function" then return end
    c.fireBoughtBack(LINK)
    t.eq(never(c)[97], true)
    t.ok(said(c, "Broken Fang bought back, so it is now on your never-sell list."))
end

tests["keep: a client with no buy-back read still starts"] = function(t)
    local c = ns.make.fakeClient()
    c.onBoughtBack = nil
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    ns.Reservations.Declare(k)
    local keep = K.Start(k, diag, ns.SellList.Declare(k))
    t.eq(type(keep.run), "function")
end

-- FLOW-PARITY C-32 (b) (lead section 1128; Zen-3's PLAN C-32; Flow
-- Modules/Gear/KeepSets.lua b657e6e5 :289-300, the keepsets lines): the
-- keep word also lists your roles (keep roles): kept or not, why, and the
-- sets linked to each; keep <role> on|off sets that role's tick, the same
-- write as the Flow Seller's tick, in any case. The never-sell list is
-- unchanged. Red before: "keep roles" was read as an item and refused.
local function warriorStart(char)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, char or {})
    c.setClass("WARRIOR")
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    ns.Reservations.Declare(k)
    K.Start(k, diag, ns.SellList.Declare(k))
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, diag
end

local function typed(c, diag, rest)
    local from = #c.printed
    diag.commands[K.WORD](rest)
    local out = {}
    for i = from + 1, #c.printed do out[#out + 1] = plain(c.printed[i]) end
    return out
end

local function hasLine(lines, text)
    for _, l in ipairs(lines) do
        if l == ns.id.title .. ": " .. text then return true end
    end
    return false
end

tests["keep C-32 (b): keep roles lists each role, kept or not and why, with its sets"] = function(t)
    local O = ns.GearOffSpec
    if type(O.KeepRun) ~= "function" then return t.ok(false, "no GearOffSpec.KeepRun") end
    local k, c, diag = warriorStart()
    k.store:set("char", "state.gearSets", { { name = "TankGear", items = { 1001 } } })
    k.store:set("char", "state.gearSetRoleOf", { tank = "TankGear" })
    k.store:set("char", "state.gearSetRoles", { GameTank = "tank" })
    local lines = typed(c, diag, "roles")
    t.ok(hasLine(lines, O.ROLES_HEAD), "the heading")
    t.ok(hasLine(lines, "  Arms / Fury (dps): " .. O.BY_SWITCH_ON), "no tick saved: the switch keeps it")
    t.ok(hasLine(lines, "  Protection (tank): " .. O.BY_SWITCH_ON .. O.SETS:format("TankGear, GameTank")),
        "its sets, yours then the game's")
    k.store:set("char", "settings.spec.role", "dps")
    k.store:set("char", O.KEEP_FOR_PATH, { tank = false, dps = true })
    lines = typed(c, diag, "roles")
    t.ok(hasLine(lines, "  Arms / Fury (dps): " .. O.CHOSEN), "the role you play")
    t.ok(hasLine(lines, "  Protection (tank): " .. O.UNTICKED .. O.SETS:format("TankGear, GameTank")), "unticked")
end

tests["keep C-32 (b): keep <role> on|off sets the tick, in any case, as the Seller does"] = function(t)
    local O = ns.GearOffSpec
    if type(O.KeepRun) ~= "function" then return t.ok(false, "no GearOffSpec.KeepRun") end
    local k, c, diag = warriorStart()
    -- The slash command lower-cases what follows the word.
    t.ok(hasLine(typed(c, diag, ("Protection ON"):lower()), O.TICK_ON:format("Protection")), "by the role's name")
    t.eq(k.store:get("char", O.KEEP_FOR_PATH), { tank = true })
    t.ok(hasLine(typed(c, diag, "dps on"), O.TICK_ON:format("Arms / Fury")), "by the role's key")
    t.ok(hasLine(typed(c, diag, "tanking off"), O.TICK_OFF:format("Protection")), "by the role's word")
    t.eq(k.store:get("char", O.KEEP_FOR_PATH), { tank = false, dps = true })
    t.ok(hasLine(typed(c, diag, "arms / fury off"), O.TICK_NONE), "none ticked: the switch decides again")
    t.eq(k.store:get("char", O.KEEP_FOR_PATH), {}, "cleared, as the Seller's last untick")
    t.ok(hasLine(typed(c, diag, "heal on"), O.NOT_ROLE:format("heal", "Arms / Fury (dps), Protection (tank)")),
        "a role your class does not have")
    t.eq(k.store:get("char", O.KEEP_FOR_PATH), {}, "nothing written")
end

-- E-23: the Banker window's keep clicks (UI/BankerWindow.lua) write
-- through ItemKeep.Set(k, key, on) -> changed: true only when the list
-- changed. Red before: there is no Set, so the clicks did nothing.
tests["keep set: the Banker window's call puts an item on the list and takes it off"] = function(t)
    t.eq(type(K.Set), "function", "ItemKeep.Set is there")
    if type(K.Set) ~= "function" then return end
    local k, c = start()
    t.eq(K.Set(k, 97, true), true, "putting it on is a change")
    t.eq(never(c)[97], true, "and it is on the never-sell list")
    t.eq(K.Set(k, 97, true), false, "already on: no change")
    t.eq(K.Set(k, 97, false), true, "taking it off is a change")
    t.eq(never(c)[97], nil, "and it is off the list")
    t.eq(K.Set(k, 97, false), false, "already off: no change")
end

tests["keep set: an item link and a suffixed key name their item"] = function(t)
    if type(K.Set) ~= "function" then return t.ok(false, "no ItemKeep.Set") end
    local k, c = start()
    t.eq(K.Set(k, LINK, true), true)
    t.eq(never(c)[97], true, "the link's item")
    t.eq(K.Set(k, "2318:588", true), true)
    t.eq(never(c)["2318:588"], true, "the suffixed key, as the list keeps it")
    t.eq(K.Set(k, "not an item", true), false, "no item named: nothing written")
    t.eq(never(c)["not an item"], nil)
end

tests["keep set: before the saved data is loaded, nothing is written"] = function(t)
    if type(K.Set) ~= "function" then return t.ok(false, "no ItemKeep.Set") end
    local k, c = start({ char = false, beforeLoad = true })
    t.eq(K.Set(k, 97, true), false, "not loaded: no change")
    t.eq(never(c)[97], nil)
end

tests["keep C-32 (b): the never-sell list is as before beside the role words"] = function(t)
    local k, c, diag = warriorStart()
    t.ok(hasLine(typed(c, diag, ""), K.EMPTY), "bare keep: the never-sell list")
    local lines = typed(c, diag, "97")
    local list = k.store:get("char", K.PATH)
    t.ok(type(list) == "table" and list[ns.Items.Key(97)] == true, "an item still goes on it")
    t.ok(not hasLine(lines, tostring(ns.GearOffSpec.ROLES_HEAD)), "an item is no role ask")
    t.ok(tostring(diag.help[K.WORD]):find("keep roles", 1, true) ~= nil, "the help names keep roles")
end

return tests
