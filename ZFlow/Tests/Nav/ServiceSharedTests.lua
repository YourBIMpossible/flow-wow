local _, ns = ...

-- Tests for the account copy of learned NPC places (FLOW-PARITY A2-27, lead
-- section 989 item 3, Zen-3's plan of the section 985 follow-up). Flow keeps
-- its NPC places account-wide (Modules/Nav/Places.lua, ns.db.places): an alt
-- finds the vendor its main saw. ServiceSeen keeps its per-character table,
-- and also an account copy at the same key in the account scope, with the
-- faction that saw it. The where-to-go readers read both, through
-- ServiceSeen.Places: this character's own first, then the account's places
-- of the same faction, for the where-to-go kinds only (vendor, repair,
-- banker, auction, mailbox). Flight points and the inn stay this character's.
-- Fails before: no account copy, no Merged, no Places.

local tests = {}

local function SS() return ns.ServiceSeen end

local MAP = 1429

tests["shared places A2-27: one table from this character's places and the account's"] = function(t)
    t.eq(type(SS().Merged), "function")
    if type(SS().Merged) ~= "function" then return end
    local mine = { bob = { name = "Bob", map = MAP, x = 0.1, y = 0.1, kinds = { vendor = true } } }
    local shared = {
        bob = { name = "Bob", map = MAP, x = 0.9, y = 0.9, kinds = { vendor = true }, faction = "Alliance" },
        ann = { name = "Ann", map = MAP, x = 0.5, y = 0.5, kinds = { banker = true, flight = true }, faction = "Alliance" },
        hal = { name = "Hal", map = MAP, x = 0.3, y = 0.3, kinds = { vendor = true }, faction = "Horde" },
        fly = { name = "Fly", map = MAP, x = 0.2, y = 0.2, kinds = { flight = true, innkeeper = true }, faction = "Alliance" },
        old = { name = "Old", map = MAP, x = 0.4, y = 0.4, kinds = { vendor = true } },
    }
    local out = SS().Merged(mine, shared, "Alliance")
    t.eq(out.bob.x, 0.1, "this character's own entry wins")
    t.eq(out.ann and out.ann.kinds, { banker = true }, "an account entry keeps the where-to-go kinds only")
    t.eq(out.hal, nil, "the other faction's place is left out")
    t.eq(out.fly, nil, "a flight point or an inn is this character's own")
    t.eq(out.old, nil, "an account entry with no faction is left out")
    t.eq(SS().Merged(mine, shared, nil).ann, nil, "your faction not known: no account places")
    t.eq(SS().Merged(nil, nil, "Alliance"), {})
    t.ok(shared.ann.kinds.flight == true, "the tables handed in are not changed")
end

local function boot(char, account, faction)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, account or {})
    c.setSaved(ns.id.charDB, char or {})
    c.setFaction(faction or "Alliance")
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setMapSize(MAP, 1000, 1000)
    local k = ns.Kernel({}, c)
    SS().Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN")
    return c, k
end

tests["shared places A2-27: a sighting is saved for this character and for the account"] = function(t)
    if type(SS().Places) ~= "function" then return t.ok(false, "no Places") end
    local c, k = boot()
    c.setServiceNpc("guid-1", "Bob")
    c.fire("MERCHANT_SHOW")
    local mine = k.store:get("char", SS().PLACES)
    local shared = k.store:get("account", SS().PLACES)
    t.ok(type(mine) == "table" and mine["guid-1"] ~= nil, "this character's own")
    t.ok(type(shared) == "table" and shared["guid-1"] ~= nil, "the account's copy")
    if type(shared) == "table" and shared["guid-1"] then
        t.eq(shared["guid-1"].faction, "Alliance", "with the faction that saw it")
    end
end

tests["shared places A2-27: an alt of the same faction finds the place; another faction does not"] = function(t)
    if type(SS().Places) ~= "function" then return t.ok(false, "no Places") end
    local c, k = boot(nil, {}, "Alliance")
    c.setServiceNpc("guid-1", "Bob")
    c.fire("MERCHANT_SHOW")
    local saved = k.store:get("account", SS().PLACES)
    -- A new character on the same account: its own table is empty.
    local _, alt = boot({}, { learned = { places = { services = saved } } }, "Alliance")
    local places = SS().Places(alt.store, "Alliance")
    t.ok(places["guid-1"] ~= nil, "the alt finds the vendor its main saw")
    t.eq(SS().Places(alt.store, "Horde")["guid-1"], nil, "a Horde alt is not sent to it")
end

tests["shared places A2-27: at login this character's places are copied once to the account"] = function(t)
    if type(SS().Places) ~= "function" then return t.ok(false, "no Places") end
    local mine = { ["guid-2"] = { name = "Ann", map = MAP, x = 0.4, y = 0.4, kinds = { banker = true }, n = 1 } }
    local _, k = boot({ learned = { places = { services = mine } } }, {}, "Alliance")
    local shared = k.store:get("account", SS().PLACES)
    t.ok(type(shared) == "table" and shared["guid-2"] ~= nil, "seeded")
    if type(shared) == "table" and shared["guid-2"] then t.eq(shared["guid-2"].faction, "Alliance") end
    t.eq(k.store:get("char", SS().SEEDED), true, "once: marked for this character")
end

return tests
