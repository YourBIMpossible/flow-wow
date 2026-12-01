local _, ns = ...

-- FLOW-PARITY A2-08 (c) then (a) (lead section 1125; Zen-3's PLAN A2-08,
-- from-zen RESULTS ~:13785-13820; Flow Modules/Nav/Mounts.lua b657e6e5
-- :27, :84 (a class mount skips the purchase), :107-138 (the mount goal at
-- the named vendor)):
-- (c) a class whose pack has a mount spell (the spell ids are Nav/
-- TravelAdvice.lua's T.MOUNT_SPELLS, their names read from the client) is
-- told its mount comes from its class, and gets no buy step; the spell
-- known: done.
-- (a) otherwise, after riding, a "Buy your first mount (<what>)" step at
-- the mount vendor named for your race (Nav/RidingNames.lua), placed by the
-- player's own Questie as the riding trainer is (the profession feed's
-- Place: your faction, this map, then the continent), said to be a name
-- from Flow's list. (b), the price, is not built. Made-up places.
-- Fails before: a Paladin was told to buy a mount, and the mount had no
-- step and no place.
local tests = {}
local N = ns.Nav

local function M() return N.MountMilestone end

tests["mount A2-08 (c): a pack with a mount spell gives the class mount; known: done"] = function(t)
    if type(M().ClassMount) ~= "function" then return t.ok(false, "no MountMilestone.ClassMount") end
    local names = { [13819] = "Summon Warhorse", [5784] = "Summon Felsteed" }
    local function nameOf(id) return names[id] end
    t.eq(M().ClassMount(ns.Packs.PALADIN, nameOf), 13819)
    t.eq(M().ClassMount(ns.Packs.WARRIOR, nameOf), nil, "no mount spell in the pack")
    t.eq(M().ClassMount(ns.Packs.PALADIN, function() return nil end), nil, "the names not read: nothing claimed")
    t.eq(M().Next({ level = 40, rank = 75, classMount = "Summon Warhorse" }), "classMount")
    t.eq(M().Next({ level = 40, rank = 75, classMount = "Summon Warhorse", classMountKnown = true }), nil, "known: done")
    t.eq(M().Next({ level = 40, rank = 0, classMount = "Summon Warhorse" }), "riding", "riding first, as before")
    t.eq(M().Lines("classMount", nil, nil, "Summon Warhorse"), { M().CLASS_MOUNT:format("Summon Warhorse") })
    t.eq(M().Step("classMount", nil, nil), nil, "no buy step")
    t.ok(not M().CLASS_MOUNT:find("Flow", 1, true), "our own words")
end

tests["mount A2-08 (a): the buy step at your race's mount vendor"] = function(t)
    if type(M().Vendor) ~= "function" then return t.ok(false, "no MountMilestone.Vendor") end
    t.eq(M().Vendor(1), { name = "Katie Hunter", what = "a horse" })
    t.eq(M().Vendor(99), nil, "a race not in the list: none")
    t.eq(M().Vendor(nil), nil)
    local s = M().MountStep(M().Vendor(1), { map = 1429, x = 0.84, y = 0.65 })
    t.eq({ s.kind, s.label, s.name, s.detail }, { "mount", M().BUY:format("a horse"), "Katie Hunter", M().LISTED })
    t.eq(s.place, { map = 1429, x = 0.84, y = 0.65 })
    t.eq(M().BUY, "Buy your first mount (%s)")
    local none = M().MountStep(M().Vendor(1), nil)
    t.eq({ none.label, none.place }, { M().BUY:format("a horse"), nil }, "no place found: named, no place")
    t.eq(M().MountStep(nil, { map = 1429, x = 0.5, y = 0.5 }), nil, "no vendor name: no step, words as now")
end

-- The module on a kernel: a stand-in profession feed (Questie's Place) and
-- advisor; a Human at riding 75, or a Paladin with Summon Warhorse.
local function boot(class, race, known)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass(class); c.setRaceId(race); c.setFaction("Alliance"); c.setLevel(41)
    c.setPosition(1429, 0.5, 0.5)
    c.setSkillRanks({ ["Horse Riding"] = { rank = 75, max = 75 } })
    c.setSpellId("Summon Warhorse", 13819)
    if known then c.setSpell(13819, { known = true }) end
    local k = ns.Kernel({}, c)
    local asked = {}
    k:Module({ name = N.ProfFeed.NAME, provides = { Place = function(want)
        asked[#asked + 1] = want
        if type(want) == "table" and want.name == "Katie Hunter" then return { map = 1429, x = 0.84, y = 0.65 } end
        return nil
    end } })
    k:Module({ name = "advisor", provides = { Add = function() end, Remove = function() end, List = function() return {} end } })
    k:Module({ name = "ridingStep", provides = { Step = function() return nil end } })
    local api = M().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return api, asked
end

tests["mount A2-08 e2e: a Human after riding gets the buy step where Questie puts the vendor"] = function(t)
    if type(M().Vendor) ~= "function" then return t.ok(false, "no MountMilestone.Vendor") end
    local api, asked = boot("WARRIOR", 1)
    local s = api.step()
    t.ok(type(s) == "table", "a step")
    if type(s) == "table" then
        t.eq({ s.kind, s.label }, { "mount", "Buy your first mount (a horse)" })
        t.eq(s.place, { map = 1429, x = 0.84, y = 0.65 })
    end
    t.ok(type(asked[1]) == "table" and asked[1].kind == ns.RidingStep.ASK, "asked as the trainer is")
end

tests["mount A2-08 e2e: a Paladin is told the mount comes from the class, with no buy step"] = function(t)
    if type(M().ClassMount) ~= "function" then return t.ok(false, "no MountMilestone.ClassMount") end
    local api = boot("PALADIN", 1)
    t.eq(api.step(), nil, "no buy step")
    t.eq(api.lines(), { M().CLASS_MOUNT:format("Summon Warhorse") })
    local done = boot("PALADIN", 1, true)
    t.eq(done.lines(), {}, "the spell known: nothing more")
end

tests["mount A2-08: the route's town stop at the mount vendor"] = function(t)
    if type(M().MountStep) ~= "function" then return t.ok(false, "no MountMilestone.MountStep") end
    local T = N.TripRoute
    local step = M().MountStep(M().Vendor(1), { map = 1429, x = 0.84, y = 0.65 })
    local stops = T.Town({ map = 1429, mount = step })
    local got = nil
    for _, s in ipairs(stops) do if s.kind == "mount" then got = s end end
    t.ok(got ~= nil, "a mount stop on this map")
    if got then t.eq({ got.label, got.must }, { "Buy your first mount (a horse)", true }) end
    local far = M().MountStep(M().Vendor(1), { map = 1453, x = 0.5, y = 0.5 })
    local _, aside = T.Town({ map = 1429, mount = far })
    t.ok(#aside == 1 and aside[1].why:find("Katie Hunter", 1, true) ~= nil, "on another map: a line naming the vendor")
    t.eq(T.TownDone({ kind = "mount" }, { mount = false }), true, "no longer due: done")
end

-- A2-08 r2 (lead section 1128, section 757): no player line names the
-- add-on; the vendor's and the riding trainer's names are said to come from
-- a list kept for your race. Red on 1059cf67: both said "Flow's list".
tests["mount vendor A2-08 r2: the list words name no add-on"] = function(t)
    local R = ns.RidingStep or {}
    t.eq(M().LISTED, "That vendor's name is from a list kept for your race, which is approximate and may be out of date.")
    t.eq(R.LISTED, "That name is from a list kept for your race, which is approximate and may be out of date.")
    local T = N.TripRoute or {}
    local words = { M().SAVE, M().SAVE_SHORT, M().SAVE_UNKNOWN, M().SAVE_NO_MONEY, M().MOUNT, M().LEARN,
                    M().LEARN_UNKNOWN, M().CLASS_MOUNT, M().BUY, M().LISTED, R.LISTED, R.LABEL, T.MOUNT_DETAIL }
    for i = 1, 13 do
        local w = words[i]
        t.ok(type(w) == "string" and not w:find("Flow", 1, true), "player line " .. i .. " names no add-on: " .. tostring(w))
    end
end

-- A2-08 r3 (lead section 1136, Twin's N1): a class mount comes from a class
-- quest, not bought or trained by name (Flow b657e6e5 Mounts.lua:131), so
-- the line sends you to ask your class trainer. Red on 58f2ae42: it said
-- "learn <spell> from your class trainer".
tests["mount vendor A2-08 r3: the class mount line says to ask your class trainer"] = function(t)
    t.eq(M().CLASS_MOUNT, "Next: %s comes from your class: ask your class trainer.")
    t.eq(M().Lines("classMount", nil, nil, "Summon Warhorse"),
        { "Next: Summon Warhorse comes from your class: ask your class trainer." })
end

-- FLOW-PARITY A2-08 (b) (lead sections 1128, 1144, 1148; Flow b657e6e5
-- Modules/Nav/Mounts.lua :107-138): the first-mount line says the lowest
-- price the named mount vendor's own window showed: the items
-- Items/VendorWares.lua saw at that vendor (VendorWares.ByVendor) priced by
-- the price book's "vendor" kind (Items/PriceObserve.lua). Nothing seen: the
-- line as before. That such a vendor lists only mounts is a first guess
-- about this client; the mount word (one in-game read) prints the vendor's
-- seen items and prices, so it can be checked at once. Made-up items.
-- Red before: there was no ByVendor, MountPrice, MOUNT_PRICE or mount word.
local function priced(value)
    return { value = value, basis = "observed", source = "merchant window", seenAt = 1 }
end

local WARES = {
    [2411] = { ["Katie Hunter"] = { map = 1429, x = 0.84, y = 0.65 } },
    [2414] = { ["Katie Hunter"] = { map = 1429, x = 0.84, y = 0.65 }, ["Other Vendor"] = { map = 1, x = 0.1, y = 0.1 } },
    [5656] = { ["Other Vendor"] = { map = 1, x = 0.1, y = 0.1 } },
    [9999] = { ["Katie Hunter"] = { map = 1429, x = 0.84, y = 0.65 } },
}
local BOOK = { vendor = { [2411] = priced(100000), [2414] = priced(80000), [5656] = priced(1) } }

tests["mount A2-08 (b): the vendor's seen items, and the lowest price among them"] = function(t)
    local VW = ns.VendorWares
    if type(VW.ByVendor) ~= "function" or type(M().MountPrice) ~= "function" then
        return t.ok(false, "no VendorWares.ByVendor or MountMilestone.MountPrice")
    end
    t.eq(VW.ByVendor(WARES, "Katie Hunter"), { 2411, 2414, 9999 }, "the items her window showed")
    t.eq(VW.ByVendor(WARES, "Nobody"), {})
    t.eq(VW.ByVendor(nil, "Katie Hunter"), {})
    t.eq(M().MountPrice(WARES, BOOK, "Katie Hunter"), 80000, "the lowest of her priced items; another vendor's not counted")
    t.eq(M().MountPrice(WARES, {}, "Katie Hunter"), nil, "no price seen: nil")
    t.eq(M().MountPrice(WARES, BOOK, nil), nil)
end

tests["mount A2-08 (b): the mount line says the price when seen, as before when not"] = function(t)
    if type(M().MOUNT_PRICE) ~= "string" then return t.ok(false, "no MountMilestone.MOUNT_PRICE") end
    t.eq(M().Lines("mount", nil, nil, nil, 80000, "Katie Hunter"),
        { M().MOUNT_PRICE:format("Katie Hunter", ns.Prices.Coin(80000)) })
    t.eq(M().Lines("mount", nil, nil, nil, nil, "Katie Hunter"), { M().MOUNT }, "not seen: as before")
    t.ok(not M().MOUNT_PRICE:find("Flow", 1, true), "our own words")
end

-- The module on a kernel with saved wares and prices, and the word.
local function bootPrice(wares, book)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { learned = { prices = book } })
    c.setSaved(ns.id.charDB, { learned = { vendorWares = wares } })
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(41)
    c.setPosition(1429, 0.5, 0.5)
    c.setSkillRanks({ ["Horse Riding"] = { rank = 75, max = 75 } })
    c.setItemInfo({ [2411] = { name = "Test Pinto Bridle" }, [2414] = { name = "Test Brown Horse Bridle" } })
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    k:Module({ name = "advisor", provides = { Add = function() end, Remove = function() end, List = function() return {} end } })
    k:Module({ name = "ridingStep", provides = { Step = function() return nil end } })
    local api = M().Declare(k, diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return api, c, diag
end

tests["mount A2-08 (b) e2e: a Human after riding is told the lowest price Katie's window showed"] = function(t)
    if type(M().MOUNT_PRICE) ~= "string" then return t.ok(false, "no MountMilestone.MOUNT_PRICE") end
    local api = bootPrice(WARES, BOOK)
    t.eq(api.lines(), { M().MOUNT_PRICE:format("Katie Hunter", ns.Prices.Coin(80000)) })
    local none = bootPrice({}, {})
    t.eq(none.lines(), { M().MOUNT }, "her window never seen: as before")
end

tests["mount A2-08 (b): the mount word prints the vendor's seen items and prices (the in-game read)"] = function(t)
    if type(M().WORD) ~= "string" then return t.ok(false, "no MountMilestone.WORD") end
    local _, c, diag = bootPrice(WARES, BOOK)
    local from = #c.printed
    diag.commands[M().WORD]("")
    local said = {}
    for i = from + 1, #c.printed do said[#said + 1] = ns.ItemPresent.Plain(tostring(c.printed[i])) end
    local all = table.concat(said, " | ")
    t.ok(all:find("Katie Hunter", 1, true) ~= nil, "names the vendor: " .. all)
    t.ok(all:find("Test Pinto Bridle: " .. ns.Prices.Coin(100000), 1, true) ~= nil, "an item and its price: " .. all)
    t.ok(all:find("Test Brown Horse Bridle: " .. ns.Prices.Coin(80000), 1, true) ~= nil, "the other")
    t.ok(all:find(M().NO_PRICE, 1, true) ~= nil, "an item seen with no price says so: " .. all)
    local _, c2, diag2 = bootPrice({}, {})
    local from2 = #c2.printed
    diag2.commands[M().WORD]("")
    t.ok(tostring(c2.printed[from2 + 2] or c2.printed[from2 + 1]):find(M().NOT_SEEN, 1, true) ~= nil,
        "her window never seen: says so")
end

-- A2-08 (b) delta (§611): only a price the window showed counts; an
-- estimated one is neither the line's price nor printed as one seen.
-- Red before: MountPrice took an estimate too.
tests["mount A2-08 (b): an estimated price is not one the window showed"] = function(t)
    local guess = { value = 5000, basis = "estimated", source = "a guess", seenAt = 1 }
    local book = { vendor = { [2411] = guess, [2414] = priced(80000) } }
    t.eq(M().MountPrice(WARES, book, "Katie Hunter"), 80000, "the estimate, though lower, is not taken")
    t.eq(M().MountPrice(WARES, { vendor = { [2411] = guess } }, "Katie Hunter"), nil, "only an estimate: no price")
    local _, c, diag = bootPrice(WARES, { vendor = { [2411] = guess } })
    local from = #c.printed
    diag.commands[M().WORD]("")
    local all = {}
    for i = from + 1, #c.printed do all[#all + 1] = ns.ItemPresent.Plain(tostring(c.printed[i])) end
    local text = table.concat(all, " | ")
    t.ok(text:find("Test Pinto Bridle: " .. M().NO_PRICE, 1, true) ~= nil, "the word does not print an estimate: " .. text)
end

return tests
