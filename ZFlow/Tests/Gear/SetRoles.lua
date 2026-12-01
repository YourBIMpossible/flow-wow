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

return tests
