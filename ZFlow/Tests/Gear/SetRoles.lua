local _, ns = ...

-- FLOW-PARITY C-42 (lead sections 1034, 1037; Flow Modules/Gear/Sets.lua
-- :1-10, S:SetFor :73, S:Link :84; Score.lua:276): a role may be tied to
-- one of your own saved sets, and that role's gear is then held up to the
-- set's pieces. Pure: Sets.RoleWorn builds the worn table the verdict
-- reads; a piece not found or not read leaves what you wear there.
-- Fails before: there was no Sets.RoleWorn.

local tests = {}

local function Sets() return ns.GearSets end

local HELM_WORN = { kind = "INVTYPE_HEAD", stats = { STA = 2 } }
local HELM_SET = { kind = "INVTYPE_HEAD", stats = { STA = 10 } }
local RING_SET = { kind = "INVTYPE_FINGER", stats = { STA = 3 } }

tests["gear set roles: RoleWorn puts the set's pieces in their slots; what is missing stays as worn"] = function(t)
    local S = Sets()
    if type(S.RoleWorn) ~= "function" then return t.ok(false, "no Sets.RoleWorn") end
    local worn = { [1] = HELM_WORN, [11] = false, [16] = { kind = "INVTYPE_WEAPON", stats = { STR = 5 } } }
    local set = { name = "Tank Gear", items = { 4141, 4142, 4143 }, slots = { 1, 11, 6 } }
    local pieces = { [4141] = HELM_SET, [4142] = RING_SET }
    local out, missing = S.RoleWorn(set, worn, function(key) return pieces[key] end)
    t.eq(out[1], HELM_SET, "the set's helm")
    t.eq(out[11], RING_SET, "the set's ring where nothing is worn")
    t.eq(out[16], worn[16], "a slot the set has no piece for: as worn")
    t.eq(missing, { 6 }, "the waist piece was not found or not read")
    t.eq(worn[1], HELM_WORN, "what was handed in is not changed")
    local raising = S.RoleWorn(set, worn, function() error("broken read") end)
    t.eq(raising[1], HELM_WORN, "a read that raises: as worn")
    local noSlots, all = S.RoleWorn({ name = "Old", items = { 4141 } }, worn, function(key) return pieces[key] end)
    t.eq(noSlots[1], HELM_WORN, "a set saved with no slots: as worn")
    t.eq(all, {}, "and nothing to say missing: no slot is known")
    t.eq(select(1, S.RoleWorn(nil, worn, nil)), worn)
end

tests["gear set roles: RoleSets gives each role its own saved set, never a game set"] = function(t)
    local S = Sets()
    if type(S.RoleSets) ~= "function" then return t.ok(false, "no Sets.RoleSets") end
    t.eq(S.ROLE_OF_PATH, "state.gearSetRoleOf")
    local data = {
        [S.PATH] = { { name = "Tank Gear", items = { 4141 }, slots = { 1 } }, { name = "Heals", items = { 5000 } } },
        [S.ROLE_OF_PATH] = { tank = "Tank Gear", heal = "Gone Set", dps = "Heals" },
    }
    local store = { get = function(_, scope, path) if scope == "char" then return data[path] end end }
    local roles = S.RoleSets(store)
    t.eq(roles.tank and roles.tank.name, "Tank Gear")
    t.eq(roles.heal, nil, "a set no longer saved: none")
    t.eq(roles.dps and roles.dps.name, "Heals")
    t.eq(S.RoleSets({ get = function() error("no store") end }), {})
end

-- FLOW-PARITY C-32 (a) (lead section 1128; Zen-3's PLAN C-32; Flow
-- Modules/Gear/KeepSets.lua b657e6e5 K.Kept :44-49): a set linked to a role
-- that is not kept no longer keeps its pieces. A set linked to no role is
-- kept as before; a piece another kept set holds stays kept; the chosen
-- role is always kept. Red before: there was no Sets.KeptSet, and Facts
-- kept every set's pieces whatever the ticks said.
local function fakeStore(char, account)
    local data = { char = char or {}, account = account or {} }
    return { get = function(_, scope, path) return data[scope][path] end }
end

local function warrior(game)
    return {
        class = function() return "WARRIOR" end,
        equipmentSets = function() return game end,
    }
end

local function char(keepFor, role)
    return {
        ["state.gearSets"] = {
            { name = "TankGear", items = { 1001, 1002 } },
            { name = "DpsGear", items = { 1002, 1003 } },
            { name = "Fishing", items = { 1004 } },
        },
        ["state.gearSetRoleOf"] = { tank = "TankGear", dps = "DpsGear" },
        ["state.gearSetRoles"] = { GameTank = "tank" },
        ["settings.spec.role"] = role,
        ["state.gear.keepFor"] = keepFor,
    }
end

local GAME = {
    { name = "GameTank", items = { [1] = 1005 } },
    { name = "GameAny", items = { [2] = 1006 } },
}

local function key(id) return ns.Items.Key(id) end

tests["gear set roles C-32 (a): KeptSet, a set linked to a kept role, none, or one not kept"] = function(t)
    local S = Sets()
    if type(S.KeptSet) ~= "function" then return t.ok(false, "no Sets.KeptSet") end
    local roles = { "dps", "tank" }
    local kept = { dps = true }
    t.eq(S.KeptSet({}, kept, roles), true, "linked to no role: kept")
    t.eq(S.KeptSet({ "dps" }, kept, roles), true, "linked to a kept role")
    t.eq(S.KeptSet({ "tank" }, kept, roles), false, "linked to a role not kept")
    t.eq(S.KeptSet({ "tank", "dps" }, kept, roles), true, "one of its roles kept is enough")
    t.eq(S.KeptSet({ "heal" }, kept, roles), true, "a role the class does not have is no link")
    t.eq(S.KeptSet({ "tank" }, nil, roles), true, "the kept roles not known: kept as before")
end

tests["gear set roles C-32 (a): Facts drops the pieces of a set whose role is not kept"] = function(t)
    local S = Sets()
    local store = fakeStore(char({ tank = false, dps = true }, "dps"), { ["settings.gear.keepOffspec"] = true })
    local facts = S.Facts(store, warrior(GAME))
    t.eq(facts[key(1001)], nil, "the tank set's own piece is not kept")
    t.eq(facts[key(1002)], { "DpsGear" }, "a piece another kept set holds stays kept")
    t.eq(facts[key(1003)], { "DpsGear" })
    t.eq(facts[key(1004)], { "Fishing" }, "a set linked to no role is kept")
    t.eq(facts[key(1005)], nil, "a game set linked to tank is not kept either")
    t.eq(facts[key(1006)], { "GameAny" }, "a game set with no role is kept")
end

tests["gear set roles C-32 (a): a ticked or chosen role keeps its set; no class read keeps all"] = function(t)
    local S = Sets()
    local on = { ["settings.gear.keepOffspec"] = true }
    local ticked = S.Facts(fakeStore(char({ tank = true, dps = true }, "dps"), on), warrior(GAME))
    t.eq(ticked[key(1001)], { "TankGear" }, "ticked: kept")
    t.eq(ticked[key(1002)], { "TankGear", "DpsGear" })
    t.eq(ticked[key(1005)], { "GameTank" })
    local chosen = S.Facts(fakeStore(char({ tank = false, dps = true }, "tank"), on), warrior(GAME))
    t.eq(chosen[key(1001)], { "TankGear" }, "the chosen role is always kept")
    local switchOff = S.Facts(fakeStore(char(nil, "dps"), { ["settings.gear.keepOffspec"] = false }), warrior(GAME))
    t.eq(switchOff[key(1001)], nil, "no tick saved and the one switch off: only the chosen role")
    t.eq(switchOff[key(1003)], { "DpsGear" })
    local switchOn = S.Facts(fakeStore(char(nil, "dps"), on), warrior(GAME))
    t.eq(switchOn[key(1001)], { "TankGear" }, "no tick saved and the switch on: every role")
    local noClass = S.Facts(fakeStore(char({ tank = false, dps = true }, "dps"), on),
        { class = function() return nil end, equipmentSets = function() return GAME end })
    t.eq(noClass[key(1001)], { "TankGear" }, "the class not read: kept as before")
    t.eq(noClass[key(1005)], { "GameTank" })
end

return tests
