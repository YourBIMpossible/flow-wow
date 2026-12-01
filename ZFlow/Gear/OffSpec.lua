local _, ns = ...

-- GearOffSpec (package P-SETS, G13): the keep-off-spec rule's facts for
-- Disposition. Gear in the bags that is an upgrade for another role of your
-- class is kept "better for <role>" (Disposition's laterOrOtherRole), while
-- the setting gear.keepOffspec (account, default on; Flow's own switch of
-- the same name is imported to it) holds. An upgrade for the chosen role
-- (spec.role) is kept as one.
--
--   facts = GearOffSpec.Facts(client, store, packs, stacks)
--     -> { gear = { [item key] = { canUse = true, diffs = { [role] = n } } },
--          role, keptRoles = { [role] = true } or nil (the setting off),
--          roleNames = { [role] = "Protection" }, level = your level or nil },
--          or nil when the class or
--          its pack's weights are not known.
--   GearOffSpec.Apply(context, client, store, packs, stacks)
--     the same facts written into a Disposition context; a read that raises
--     leaves the context as it was (nothing more is kept, nothing sold).
--
-- diffs[role] is the score gain over what is worn (Gear/Score.lua delta),
-- only for a role whose verdict says you can use the item. Gear facts are
-- given only for items that are gear you can use: context.gearRead is never
-- set here, so the "not gear" fallback keeps nothing new.
-- The roles are the pack's weights (all nine class packs have them); a
-- class with one role has no other role to keep for.
-- LOOK ONLY. Nothing is equipped, moved or sold; it reads the bags, the
-- item reads and the saved settings.

local O = {}
ns.GearOffSpec = O

O.NAME = "gearOffSpec"
O.SETTING = "gear.keepOffspec"
O.PATH = "settings.gear.keepOffspec"   -- account
O.ROLE_PATH = "settings.spec.role"     -- char (Rotation/Role.lua's spec.role)
O.DEFAULT = true
-- Parity row C-32, the data half (lead section 789): a tick per role to keep
-- gear for, as Flow's keep-set ticks under the bags (Modules/Gear/
-- KeepSets.lua :277-285). Saved per character at KEEP_FOR_PATH as
-- { [role] = true | false } (a new saved key: lead section 557; it changes
-- nothing until a tick is saved, so the default behaviour is as before).
-- With no tick for any of your roles, gear.keepOffspec decides as before:
-- every role, or none. The ticks are the drawing lane's (a MUSE NEED).
--   kept = GearOffSpec.KeepFor(choices, roles, switch) -> { [role] = true } or nil
--   kept, roles = GearOffSpec.KeptRoles(client, store, packs)  C-32 (a)
--     (lead section 1128): the roles whose gear and sets are kept, the
--     chosen role always among them, and the class's roles in order; nil
--     when the class or its pack is not known (Gear/Sets.lua then keeps
--     every set, as before).
--   roles, names = GearOffSpec.Roles(client, packs)  the class's roles in
--     order and { [role] = the pack's name for it }; nil when the class or
--     its pack is not known (C-32 (b) and (c): the keep word, the strip).
--   lines, changed = GearOffSpec.KeepRun(k, rest)  C-32 (b) (lead section
--     1128; Flow KeepSets.lua b657e6e5 :289-300): the keep word's role
--     asks, or nil when rest is not one (Items/Keep.lua then reads it as
--     an item). "roles": each role, kept or not and why, and the sets
--     linked to it (Gear/Sets.lua ROLE_OF_PATH, then ROLES_PATH).
--     "<role> on|off": that role's tick, by its key, its name or its word
--     (Rotation/Role.lua WORDS), in any case, written as the Flow Seller's
--     tick is (UI/SellList.lua SellList.SaveTick).
O.KEEP_FOR_PATH = "state.gear.keepFor"   -- char
O.GEAR_CLASSES = { [2] = true, [4] = true }   -- the game's weapon and armour item classes
-- C-32 (b), our own words.
O.ROLES_WORD = "roles"
O.SWITCH_LABEL = "Keep gear for your other roles"
O.ROLES_HEAD = "Gear kept for each of your roles:"
O.CHOSEN = "kept: the role you play"
O.TICKED = "kept: ticked"
O.UNTICKED = "not kept: not ticked"
O.BY_SWITCH_ON = 'kept: "' .. O.SWITCH_LABEL .. '" is on'
O.BY_SWITCH_OFF = 'not kept: "' .. O.SWITCH_LABEL .. '" is off'
O.SETS = "; sets: %s"
O.TICK_ON = "Gear for %s is now kept, its sets too."
O.TICK_OFF = "Gear for %s is no longer kept; its sets' pieces may be sold."
O.TICK_NONE = 'No role is ticked now, so "' .. O.SWITCH_LABEL .. '" decides again.'
O.NOT_ROLE = "%s is not one of your roles: %s."
O.NO_CLASS = "Your class's roles are not read yet; try again in a moment."

local function ask(client, read, ...)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    return client[read](...)
end

local function saved(store, scope, path)
    if type(store) ~= "table" or type(store.get) ~= "function" then return nil end
    local ok, v = pcall(store.get, store, scope, path)
    if not ok then return nil end
    return v
end

function O.KeepFor(choices, roles, switch)
    if type(roles) ~= "table" then return nil end
    local ticked, kept = false, {}
    if type(choices) == "table" then
        for _, role in ipairs(roles) do
            if choices[role] == true or choices[role] == false then ticked = true end
            if choices[role] == true then kept[role] = true end
        end
    end
    if not ticked then
        if switch == false then return nil end
        kept = {}
        for _, role in ipairs(roles) do kept[role] = true end
    end
    if next(kept) == nil then return nil end
    return kept
end

local function rolesOf(pack)
    local out = {}
    for role, w in pairs(pack.weights) do
        if type(role) == "string" and type(w) == "table" then out[#out + 1] = role end
    end
    table.sort(out)
    return out
end

function O.KeptRoles(client, store, packs)
    local class = ask(client, "class")
    local pack = nil
    if type(packs) == "table" and class ~= nil then pack = packs[class] end
    if type(pack) ~= "table" or type(pack.weights) ~= "table" then return nil end
    local roles = rolesOf(pack)
    if #roles == 0 then return nil end
    local kept = {}
    local fromTicks = O.KeepFor(saved(store, "char", O.KEEP_FOR_PATH), roles, saved(store, "account", O.PATH))
    if type(fromTicks) == "table" then
        for role in pairs(fromTicks) do kept[role] = true end
    end
    local chosen = saved(store, "char", O.ROLE_PATH)
    if type(chosen) == "string" and type(pack.weights[chosen]) == "table" then kept[chosen] = true end
    return kept, roles
end

local function nameOf(pack, role)
    local row = nil
    if type(pack.roles) == "table" then row = pack.roles[role] end
    if type(row) == "table" and type(row.name) == "string" and row.name ~= "" then return row.name end
    if type(ns.RotationRole) == "table" and type(ns.RotationRole.WORDS) == "table"
        and type(ns.RotationRole.WORDS[role]) == "string" then return ns.RotationRole.WORDS[role] end
    return role
end

local function plain(n)
    return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- One item's gear facts, or nil when it is not gear you can use.
local function factsOf(client, link, who, roles)
    local gear = ask(client, "gear", link)
    if type(gear) ~= "table" then return nil end
    local diffs, canUse = {}, false
    for i = 1, #roles do
        who.role = roles[i]
        local lines, detail = ns.GearVerdict.Lines(gear, who)
        if lines == nil then return nil end
        local use, result = nil, nil
        if type(detail) == "table" then use, result = detail.use, detail.result end
        if type(use) == "table" and use.can == true then
            canUse = true
            if type(result) == "table" and plain(result.delta) then diffs[roles[i]] = result.delta end
        end
    end
    if not canUse then return nil end
    -- The gear read's own level need, so the sell list can say "wear now"
    -- when the item read gave none (Disposition laterOrOtherRole).
    local minLevel = nil
    if plain(gear.minLevel) then minLevel = gear.minLevel end
    return { canUse = true, diffs = diffs, minLevel = minLevel }
end

-- C-32 (b): the sets linked to a role, your own first, then the game's.
local function setsOf(store, role)
    local out = {}
    local S = ns.GearSets
    if type(S) ~= "table" then return out end
    local roleOf = saved(store, "char", S.ROLE_OF_PATH)
    if type(roleOf) == "table" and type(roleOf[role]) == "string" then out[#out + 1] = roleOf[role] end
    local game = {}
    local roles = saved(store, "char", S.ROLES_PATH)
    if type(roles) == "table" then
        for name, r in pairs(roles) do
            if type(name) == "string" and r == role then game[#game + 1] = name end
        end
    end
    table.sort(game)
    for _, name in ipairs(game) do out[#out + 1] = name end
    return out
end

-- C-32 (b): why a role is kept or not.
local function why(role, chosen, choices, switch, roles)
    if role == chosen then return O.CHOSEN end
    local ticked = false
    if type(choices) == "table" then
        for _, r in ipairs(roles) do
            if choices[r] == true or choices[r] == false then ticked = true end
        end
    end
    if ticked then
        if choices[role] == true then return O.TICKED end
        return O.UNTICKED
    end
    if switch == false then return O.BY_SWITCH_OFF end
    return O.BY_SWITCH_ON
end

local function trimLower(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower())
end

function O.Roles(client, packs)
    local class = ask(client, "class")
    local pack = nil
    if type(packs) == "table" and class ~= nil then pack = packs[class] end
    if type(pack) ~= "table" or type(pack.weights) ~= "table" then return nil end
    local roles = rolesOf(pack)
    if #roles == 0 then return nil end
    local names = {}
    for _, role in ipairs(roles) do names[role] = nameOf(pack, role) end
    return roles, names
end

function O.KeepRun(k, rest)
    rest = trimLower(rest)
    local what, arg = nil, nil
    if rest ~= O.ROLES_WORD then
        what, arg = rest:match("^(.-)%s+(%S+)$")
        if what == nil or (arg ~= "on" and arg ~= "off") then return nil end
    end
    local store = k.store
    local roles, names = O.Roles(k.client, ns.Packs)
    if roles == nil then return { O.NO_CLASS }, false end

    if what == nil then
        local choices = saved(store, "char", O.KEEP_FOR_PATH)
        local switch = saved(store, "account", O.PATH)
        local chosen = saved(store, "char", O.ROLE_PATH)
        local lines = { O.ROLES_HEAD }
        for _, role in ipairs(roles) do
            local line = "  " .. names[role] .. " (" .. role .. "): " .. why(role, chosen, choices, switch, roles)
            local sets = setsOf(store, role)
            if #sets > 0 then line = line .. O.SETS:format(table.concat(sets, ", ")) end
            lines[#lines + 1] = line
        end
        return lines, false
    end

    local words = nil
    if type(ns.RotationRole) == "table" then words = ns.RotationRole.WORDS end
    local found = nil
    for _, role in ipairs(roles) do
        local word = nil
        if type(words) == "table" and type(words[role]) == "string" then word = words[role]:lower() end
        if what == role or what == names[role]:lower() or what == word then found = role end
    end
    if found == nil then
        local all = {}
        for _, role in ipairs(roles) do all[#all + 1] = names[role] .. " (" .. role .. ")" end
        return { O.NOT_ROLE:format(what, table.concat(all, ", ")) }, false
    end
    local SL = ns.SellList
    if type(SL) ~= "table" or type(SL.SaveTick) ~= "function" then return { O.NO_CLASS }, false end
    SL.SaveTick(store, found, arg == "on")
    if arg == "on" then return { O.TICK_ON:format(names[found]) }, true end
    local now = saved(store, "char", O.KEEP_FOR_PATH)
    local anyOn = false
    if type(now) == "table" then
        for _, v in pairs(now) do
            if v == true then anyOn = true end
        end
    end
    if not anyOn then return { O.TICK_NONE }, true end
    return { O.TICK_OFF:format(names[found]) }, true
end

function O.Facts(client, store, packs, stacks)
    local class = ask(client, "class")
    local pack = nil
    if type(packs) == "table" and class ~= nil then pack = packs[class] end
    if type(pack) ~= "table" or type(pack.weights) ~= "table" then return nil end
    local roles = rolesOf(pack)
    if #roles == 0 then return nil end

    local out = { gear = {}, roleNames = {} }
    for i = 1, #roles do out.roleNames[roles[i]] = nameOf(pack, roles[i]) end
    local role = saved(store, "char", O.ROLE_PATH)
    if type(role) == "string" and type(pack.weights[role]) == "table" then out.role = role end
    -- C-32: your ticks, else the one switch as before.
    out.keptRoles = O.KeepFor(saved(store, "char", O.KEEP_FOR_PATH), roles, saved(store, "account", O.PATH))

    local who = { pack = pack, level = ask(client, "level") }
    out.level = who.level
    local okSkills, skills = pcall(ask, client, "weaponSkills")
    if okSkills and type(skills) == "table" then who.skills = skills end
    local info = nil
    if type(client) == "table" and type(client.itemInfo) == "function" then info = client.itemInfo end
    for _, s in ipairs(type(stacks) == "table" and stacks or {}) do
        local link, key = nil, nil
        if type(s) == "table" then link = s.item end
        if type(link) == "string" and link ~= "" then key = ns.Items.Key(link) end
        if key ~= nil and out.gear[key] == nil then
            local gearClass = true
            if info then
                local okI, i = pcall(info, link)
                if okI and type(i) == "table" and type(i.classID) == "number" then
                    gearClass = O.GEAR_CLASSES[i.classID] == true
                end
            end
            if gearClass then
                local f = factsOf(client, link, who, roles)
                if f then out.gear[key] = f end
            end
        end
    end
    return out
end

function O.Apply(context, client, store, packs, stacks)
    if type(context) ~= "table" then return false end
    local ok, facts = pcall(O.Facts, client, store, packs, stacks)
    if not ok or type(facts) ~= "table" then return false end
    context.gear = facts.gear
    context.role = facts.role
    context.keptRoles = facts.keptRoles
    context.roleNames = facts.roleNames
    if plain(facts.level) then context.level = facts.level end
    return true
end

-- The setting row. Declared on kernel k when this file loads.
function O.Declare(k)
    k:Module({
        name = O.NAME,
        needs = { "settings" },
        settings = { {
            key = O.SETTING, scope = "account", type = "bool", default = O.DEFAULT,
            label = "Keep gear for your other roles",
            help = "Gear in your bags that is an upgrade for another role of your class (tanking, healing) is "
                .. "kept, never offered for sale. Off: only your chosen role counts.",
            group = "gear", synonyms = { "offspec", "off-spec", "spec", "role", "keep", "dual" },
        } },
        start = function() end,
    })
end

O.Declare(ns)
