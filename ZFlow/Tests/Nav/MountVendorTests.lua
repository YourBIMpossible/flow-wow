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

return tests
