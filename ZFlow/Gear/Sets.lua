local _, ns = ...

-- GearSets (package P-SETS, branch 1): named sets of what the character
-- wears, saved as item keys, so the pieces are kept. The hold goes through
-- Disposition's own inSet rule: every decision context (the sell list, the
-- bank list and what uses its context, the loot note) is given
-- context.sets = GearSets.Facts(store), and a set piece is kept "in your
-- <name> set": never offered for sale, to the bank or for the auction house.
--
--   <slash> set                  your sets with their piece counts, and the
--                                sets imported from Flow (shown only)
--   <slash> set save <name>      what you wear now, saved as set <name>
--   <slash> set forget <name>    that set removed
--   <slash> set fishing          C-41 (lead section 1034): a set recipe by
--                                its key (Gear/SetRecipes.lua): what to put
--                                on and what comes off, or what is missing
--                                (SR.Swaps), and whether you have its skill
--   <slash> set for <role> <set> C-42 (lead sections 1034, 1037; Flow
--                                Sets.lua :1-10, S:Link :84, Score.lua:276):
--                                that role's gear is held up to one of
--                                your own saved sets; "none" clears it.
--                                Saved in char ROLE_OF_PATH, apart from the
--                                game-set roles (ROLES_PATH).
--
-- LOOK ONLY. Nothing is equipped, moved, sold or clicked; equipping a set is
-- not here. It writes only the character's own saved data.
--
--   facts = GearSets.Facts(store[, client])   client: whose equipment sets
--                                   to read (else the one this store's module
--                                   started with) -> { [item key] = { set name, ... } }, or
--                                   nil when no set is saved: what
--                                   Disposition's inSet rule reads
--                                   C-32 (a) (lead section 1128; Flow
--                                   KeepSets.lua b657e6e5 K.Kept :44-49): a
--                                   set linked to a role (ROLE_OF_PATH for
--                                   your own, ROLES_PATH for a game set) that
--                                   GearOffSpec.KeptRoles does not keep holds
--                                   nothing; a set linked to no role is held
--                                   as before, and a piece another held set
--                                   has stays held. The class not read: every
--                                   set is held, as before.
--   kept  = GearSets.KeptSet(linked, kept, roles)  pure: whether a set
--                                   linked to the roles in `linked` is held
--   sets  = GearSets.Saved(store)   { { name, items = { key ... },
--                                   slots = { slot ... } or nil } ... }
--   lines, changed = GearSets.Run(k, rest)
--   lines = GearSets.TipLines(store, link)   the tooltip keep line, or nil
--   api   = GearSets.Declare(k, diag)        adds the word; a module that
--                                   adds the keep line to item tooltips
--
-- Saved data: char state.gearSets = { { name = "tank", items = { 1000,
-- "15234:588", ... }, slots = { 15, 11, ... } } ... }, a list in the order
-- saved. A set holds its name (what the player typed), the item keys
-- (Items/Key.lua: an item with a random suffix is its own key) and the
-- inventory slot each was worn in (a set saved before slots has none),
-- never a character name. Imported
-- sets (account settings.gear.mySets, Flow's { [role] = { [slot] = link } })
-- are read only, listed, and never hold anything: they are account wide, so
-- they may be another character's.
-- Reads: client.wornLinks() -> { [slot] = link } or nil (not known).
-- After a change Reservations.Changed(k): an open sell or bank list lists
-- again, as for goals.

local Sets = {}
ns.GearSets = Sets

Sets.NAME = "gearSets"
Sets.WORD = "set"
Sets.PATH = "state.gearSets"                 -- char
Sets.IMPORTED_PATH = "settings.gear.mySets"  -- account, imported from Flow
Sets.MAX_NAME = 32
Sets.MAX_SETS = 20
Sets.HELP = "save what you wear as a named set (set save <name>), forget one (set forget <name>), "
    .. "or list them; a set's pieces are never offered for sale; set fishing: what to put on to fish;"
    .. " set for <role> <set>: hold that role's gear up to one of your sets"
-- C-41: our own words. Look only: nothing is put on.
Sets.RECIPE_HEAD = "%s set (look only; nothing is put on for you):"
Sets.NO_SKILL = "You have not learned %s yet; its trainer teaches it."
Sets.NOT_LOADED = "Your saved data is not loaded yet; try again after login."
Sets.CANT_READ = "Can't read what you wear right now, so no set was saved."
Sets.NOTHING_WORN = "You wear nothing to save, so no set was saved."
Sets.FAILED = "That could not be saved, so nothing was changed."
Sets.TOO_MANY = "You have " .. Sets.MAX_SETS .. " sets; forget one first. Nothing was saved."
Sets.BAD_NAME = "A set name is up to " .. Sets.MAX_NAME .. " letters, with no bars or control characters."
-- Parity row C-42, read only (lead section 789): the game's own equipment
-- sets (the Equipment Manager), read through client.equipmentSets() (a
-- CLIENT NEED: C_EquipmentSet GetEquipmentSetIDs, GetEquipmentSetInfo,
-- GetItemIDs, on warcraft.wiki.gg for forever 1.60.1; research at
-- from-zen/zflow-equipment-manager.md), listed by the set word beside your
-- own, each with a role you give it, as Flow's sets per role (Modules/Gear/
-- KeepSets.lua :277-311). Nothing creates, saves or equips a game set; the
-- role is Z-Flow's own saved data (char ROLES_PATH = { [set name] = role }).
--   rows = GearSets.Game(list, roles)   { { name, pieces, worn, role } } by
--                                       name; nil when the sets are not read
--   <slash> set role <set name> <dps|heal|tank|none>
Sets.ROLES_PATH = "state.gearSetRoles"
Sets.ROLES = { dps = true, heal = true, tank = true }
Sets.GAME_HEAD = "Your game sets: "
Sets.NO_GAME = "The game's equipment sets can't be read right now."
Sets.NO_SUCH = "You have no game set named %s."
Sets.ROLE_USAGE = "Say %s set role <game set name> <dps, heal, tank or none>."
-- C-42: a role tied to one of your own saved sets. Our own words.
Sets.ROLE_OF_PATH = "state.gearSetRoleOf"   -- char: { [role] = your set's name }
Sets.ROLE_SET = "Your %s gear is now held up to your %s set."
Sets.ROLE_NONE = "Your %s gear is held up to what you wear again."
Sets.NO_OWN = "You have no saved set named %s."
Sets.FOR_USAGE = "Say %s set for <dps, heal or tank> <your set's name>, or none."
-- Section 757 (lead section 1130): the imported sets, with no add-on named.
Sets.IMPORTED_HEAD = "Imported sets (not used to keep items): "

function Sets.Game(list, roles)
    if type(list) ~= "table" then return nil end
    local out = {}
    for _, e in ipairs(list) do
        if type(e) == "table" and type(e.name) == "string" and e.name ~= "" then
            local n = 0
            if type(e.items) == "table" then
                for _, id in pairs(e.items) do
                    if type(id) == "number" and id > 0 then n = n + 1 end
                end
            end
            local row = { name = e.name, pieces = n, worn = e.worn == true }
            if type(roles) == "table" and Sets.ROLES[roles[e.name]] then row.role = roles[e.name] end
            out[#out + 1] = row
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function trim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function goodName(name)
    return type(name) == "string" and name ~= "" and #name <= Sets.MAX_NAME and not name:find("[|%c]")
end

local function plural(n, one, many)
    return n .. " " .. (n == 1 and one or many)
end

local function usage(slash)
    local cmd = tostring(slash or "") .. " " .. Sets.WORD
    return "Say " .. cmd .. " save <name>, " .. cmd .. " forget <name>, " .. cmd
        .. " for <dps, heal or tank> <set>, or " .. cmd .. " to list your sets."
end

local function noSets(slash)
    return "You have no saved sets. Say " .. tostring(slash or "") .. " " .. Sets.WORD
        .. " save <name> to save what you wear as one."
end

local function get(store, scope, path)
    if type(store) ~= "table" or type(store.get) ~= "function" then return nil end
    local ok, v = pcall(store.get, store, scope, path)
    if not ok then return nil end
    return v
end

-- An inventory slot id as saved: a whole number 1..19.
local function goodSlot(slot)
    return type(slot) == "number" and slot >= 1 and slot <= 19 and slot == math.floor(slot)
end

-- The saved sets that read, in order; a set or a key that does not read is
-- left out. slots (the inventory slot each key was worn in, same order) is
-- kept per piece: a piece whose slot does not read has none (slots[i] nil);
-- nil for a set saved before slots were kept.
-- noSlot: how many pieces of a set saved with slots have none that reads.
function Sets.Saved(store)
    local raw, out = get(store, "char", Sets.PATH), {}
    if type(raw) ~= "table" then return out end
    for i = 1, #raw do
        local s = raw[i]
        if type(s) == "table" and goodName(s.name) and type(s.items) == "table" then
            local withSlots = type(s.slots) == "table"
            local items, slots, noSlot = {}, {}, 0
            for j = 1, #s.items do
                local key = ns.Items.Key(s.items[j])
                if key ~= nil then
                    items[#items + 1] = key
                    if withSlots and goodSlot(s.slots[j]) then
                        slots[#items] = s.slots[j]
                    elseif withSlots then
                        noSlot = noSlot + 1
                    end
                end
            end
            local set = { name = s.name, items = items }
            if withSlots then set.slots = slots end
            -- Pieces of a set saved with slots whose slot does not read.
            if noSlot > 0 then set.noSlot = noSlot end
            out[#out + 1] = set
        end
    end
    return out
end

-- C-42 (lead section 1037): each role tied to one of your own saved sets,
-- { [role] = set as Saved gives it }; a name no longer saved is none.
function Sets.RoleSets(store)
    local out = {}
    local ok, map, saved = pcall(function()
        return get(store, "char", Sets.ROLE_OF_PATH), Sets.Saved(store)
    end)
    if not ok or type(map) ~= "table" or type(saved) ~= "table" then return out end
    for role in pairs(Sets.ROLES) do
        local name = map[role]
        if type(name) == "string" then
            for _, s in ipairs(saved) do
                if s.name == name then out[role] = s end
            end
        end
    end
    return out
end

-- C-42, pure: the worn table a role's verdict reads (slot -> { kind, stats }
-- or false, as client.gear(link).worn) with the set's pieces in their
-- slots. pieceOf(key, slot) -> { kind, stats } or nil (not found or not
-- read); such a slot stays as worn and is listed in missing. A set saved
-- with no slots changes nothing.
function Sets.RoleWorn(set, worn, pieceOf)
    if type(set) ~= "table" then return worn, {} end
    local out, missing = {}, {}
    if type(worn) == "table" then
        for slot, e in pairs(worn) do out[slot] = e end
    end
    if type(set.items) ~= "table" or type(set.slots) ~= "table" then return out, missing end
    for i, key in ipairs(set.items) do
        local slot = set.slots[i]
        if slot ~= nil then
            local e = nil
            if type(pieceOf) == "function" then
                local okP, v = pcall(pieceOf, key, slot)
                if okP and type(v) == "table" then e = v end
            end
            if e then out[slot] = e else missing[#missing + 1] = slot end
        end
    end
    return out, missing
end

-- C-42-keep (lead section 791): the client each store's module started
-- with, so Facts can read the game's own equipment sets for every caller
-- (the sell list, the bank list, the loot note, the tooltip) as it is.
-- A caller that holds the client passes it instead (CHANGES-1, section
-- 804): a lookup by store finds nothing for a store this copy of the
-- module did not start with.
local clientOf = setmetatable({}, { __mode = "k" })

function Sets.KeptSet(linked, kept, roles)
    if type(kept) ~= "table" or type(roles) ~= "table" then return true end
    local has = {}
    for _, r in ipairs(roles) do has[r] = true end
    local any = false
    if type(linked) == "table" then
        for _, r in ipairs(linked) do
            if has[r] then
                any = true
                if kept[r] then return true end
            end
        end
    end
    return not any
end

-- C-32 (a): the roles each set is linked to, { [set name] = { role ... } },
-- for your own sets and for the game's.
local function links(store)
    local own, game = {}, {}
    local roleOf = get(store, "char", Sets.ROLE_OF_PATH)
    if type(roleOf) == "table" then
        for role, name in pairs(roleOf) do
            if Sets.ROLES[role] and type(name) == "string" then
                if own[name] == nil then own[name] = {} end
                own[name][#own[name] + 1] = role
            end
        end
    end
    for _, list in pairs(own) do table.sort(list) end
    local roles = get(store, "char", Sets.ROLES_PATH)
    if type(roles) == "table" then
        for name, role in pairs(roles) do
            if type(name) == "string" and Sets.ROLES[role] then game[name] = { role } end
        end
    end
    return own, game
end

function Sets.Facts(store, client)
    local facts, any = {}, false
    local c = client
    if type(c) ~= "table" and type(store) == "table" then c = clientOf[store] end
    -- C-32 (a): the roles kept; not known keeps every set.
    local kept, roles = nil, nil
    local O = ns.GearOffSpec
    if type(O) == "table" and type(O.KeptRoles) == "function" then
        local okK, k1, k2 = pcall(O.KeptRoles, c, store, ns.Packs)
        if okK then kept, roles = k1, k2 end
    end
    local own, game = links(store)
    for _, s in ipairs(Sets.Saved(store)) do
        if Sets.KeptSet(own[s.name], kept, roles) then
            for _, key in ipairs(s.items) do
                local names = facts[key]
                if not names then
                    names = {}
                    facts[key] = names
                end
                -- A set wearing two of one item names it once.
                if names[#names] ~= s.name then names[#names + 1] = s.name end
                any = true
            end
        end
    end
    -- C-42-keep (lead section 791): as Flow's sets, the pieces of the game's
    -- own equipment sets are held too, matched by item ID (the game gives a
    -- set's items as IDs; an item with a random suffix is keyed by more than
    -- its ID, so such a piece is not matched). Read only.
    local list = nil
    if type(c) == "table" and type(c.equipmentSets) == "function" then
        local ok, got = pcall(c.equipmentSets)
        if ok and type(got) == "table" then list = got end
    end
    if list then
        for _, g in ipairs(list) do
            if type(g) == "table" and type(g.name) == "string" and g.name ~= "" and type(g.items) == "table"
                and Sets.KeptSet(game[g.name], kept, roles) then
                local ids = {}
                for _, id in pairs(g.items) do
                    if type(id) == "number" and id > 0 then ids[#ids + 1] = id end
                end
                table.sort(ids)
                for _, id in ipairs(ids) do
                    local key = ns.Items.Key(id)
                    if key ~= nil then
                        local names = facts[key]
                        if not names then
                            names = {}
                            facts[key] = names
                        end
                        if names[#names] ~= g.name then names[#names + 1] = g.name end
                        any = true
                    end
                end
            end
        end
    end
    if not any then return nil end
    return facts
end

-- The imported sets: { { name, pieces } } sorted by name.
local function imported(store)
    local raw, out = get(store, "account", Sets.IMPORTED_PATH), {}
    if type(raw) ~= "table" then return out end
    for name, slots in pairs(raw) do
        if goodName(name) and type(slots) == "table" then
            local n = 0
            for _, link in pairs(slots) do
                if ns.Items.Key(link) ~= nil then n = n + 1 end
            end
            out[#out + 1] = { name = name, pieces = n }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- C-42: the game's equipment sets, as the client reads them, or nil.
local function gameList(k)
    local c = k.client
    if type(c) ~= "table" or type(c.equipmentSets) ~= "function" then return nil end
    local ok, list = pcall(c.equipmentSets)
    if ok and type(list) == "table" then return list end
    return nil
end

-- Is the character's saved data there and the store open? (saved() makes
-- the table when it is missing, so ask whether it exists.)
local function loaded(k)
    local c = k.client
    if type(c) ~= "table" or type(k.store) ~= "table" or not k.store.opened then return false end
    if type(c.savedExists) == "function" then return c.savedExists(k.id.charDB) and true or false end
    return type(c.saved) == "function" and type(c.saved(k.id.charDB)) == "table"
end

-- What is worn now, as item keys in slot order, and the slot of each key
-- (same order); nil when not known.
local function wornKeys(client)
    if type(client) ~= "table" or type(client.wornLinks) ~= "function" then return nil end
    local ok, links = pcall(client.wornLinks)
    if not ok or type(links) ~= "table" then return nil end
    local slots = {}
    for slot in pairs(links) do
        if type(slot) == "number" then slots[#slots + 1] = slot end
    end
    table.sort(slots)
    local keys, at = {}, {}
    for _, slot in ipairs(slots) do
        local key = ns.Items.Key(links[slot])
        if key ~= nil then
            keys[#keys + 1] = key
            at[#keys] = slot
        end
    end
    return keys, at
end

-- The list as saved: plain tables, nothing but name, items and slots.
local function save(k, sets)
    local list = {}
    for i, s in ipairs(sets) do
        local items = {}
        for j, key in ipairs(s.items) do items[j] = key end
        list[i] = { name = s.name, items = items }
        if type(s.slots) == "table" then
            local slots = {}
            for j = 1, #items do slots[j] = s.slots[j] end
            list[i].slots = slots
        end
    end
    local ok, reason = k.store:set("char", Sets.PATH, list)
    if not ok then
        -- The store's reason names internal paths: kept for diagnostics only.
        if type(k.problems) == "table" then k.problems:add("gearSets", "save", tostring(reason)) end
        return false
    end
    return true
end

local function find(sets, name)
    for i, s in ipairs(sets) do
        if s.name == name then return i end
    end
    return nil
end

function Sets.Run(k, rest, raw)
    rest = trim(rest)
    local slash = k.id and k.id.slash
    local word, more = rest:match("^(%S*)%s*(.-)$")
    more = trim(more)

    if rest == "" then
        if not loaded(k) then return { Sets.NOT_LOADED }, false end
        local lines = {}
        local mine = Sets.Saved(k.store)
        if #mine == 0 then
            lines[1] = noSets(slash)
        else
            local parts = {}
            for i, s in ipairs(mine) do parts[i] = s.name .. " (" .. plural(#s.items, "piece", "pieces") .. ")" end
            lines[1] = "Your sets: " .. table.concat(parts, ", ")
        end
        -- C-42: the game's own sets, when the client reads them.
        local game = Sets.Game(gameList(k), get(k.store, "char", Sets.ROLES_PATH))
        if type(game) == "table" and #game > 0 then
            local parts = {}
            for i, g in ipairs(game) do
                local bits = { plural(g.pieces, "piece", "pieces") }
                if g.worn then bits[#bits + 1] = "worn" end
                if g.role then bits[#bits + 1] = g.role end
                parts[i] = g.name .. " (" .. table.concat(bits, ", ") .. ")"
            end
            lines[#lines + 1] = Sets.GAME_HEAD .. table.concat(parts, ", ")
        end
        local theirs = imported(k.store)
        if #theirs > 0 then
            local parts = {}
            for i, s in ipairs(theirs) do parts[i] = s.name .. " (" .. plural(s.pieces, "piece", "pieces") .. ")" end
            lines[#lines + 1] = Sets.IMPORTED_HEAD .. table.concat(parts, ", ")
        end
        return lines, false
    end

    -- C-42: a role for one of the game's sets (Z-Flow's own data only).
    if word == "role" then
        local name, role = more:match("^(.-)%s+(%S+)$")
        if not name or name == "" or not (Sets.ROLES[role] or role == "none") then
            return { Sets.ROLE_USAGE:format(tostring(slash or "")) }, false
        end
        if not loaded(k) then return { Sets.NOT_LOADED }, false end
        local game = Sets.Game(gameList(k), nil)
        if game == nil then return { Sets.NO_GAME }, false end
        local found = false
        for _, g in ipairs(game) do
            if g.name == name then found = true end
        end
        if not found then return { Sets.NO_SUCH:format(name) }, false end
        local roles = {}
        local was = get(k.store, "char", Sets.ROLES_PATH)
        if type(was) == "table" then
            for key, v in pairs(was) do roles[key] = v end
        end
        if role == "none" then roles[name] = nil else roles[name] = role end
        local ok, done = pcall(k.store.set, k.store, "char", Sets.ROLES_PATH, roles)
        if not ok or done ~= true then return { Sets.FAILED }, false end
        if role == "none" then return { "Game set " .. name .. ": no role." }, true end
        return { "Game set " .. name .. ": " .. role .. "." }, true
    end
    -- C-41: a set recipe by its key, look only, in any case (Lazy's nit,
    -- lead section 1039: the slash word comes lower-cased, other callers
    -- may not).
    local SR = ns.GearSetRecipes
    if more == "" and type(SR) == "table" and type(SR.Get) == "function" and SR.Get(word:lower()) ~= nil then
        local recipe = SR.Get(word:lower())
        local lines = { Sets.RECIPE_HEAD:format(recipe.name) }
        local set = SR.For(recipe, k.client)
        if type(set) == "table" and set.skill == false then lines[#lines + 1] = Sets.NO_SKILL:format(recipe.skill) end
        local swaps, why = SR.Swaps(recipe, k.client)
        if type(swaps) ~= "table" then
            lines[#lines + 1] = tostring(why)
        else
            for _, line in ipairs(swaps.lines) do lines[#lines + 1] = line end
        end
        return lines, false
    end

    -- C-42: a role held up to one of your own saved sets.
    if word == "for" then
        local role, name = more:match("^(%S+)%s*(.-)$")
        name = trim(name)
        if not role or not Sets.ROLES[role] or name == "" then
            return { Sets.FOR_USAGE:format(tostring(slash or "")) }, false
        end
        if not loaded(k) then return { Sets.NOT_LOADED }, false end
        -- The slash hands the words over lower-cased and, second, as typed
        -- (Core/Diag.lua Diag.Split). The set is matched in any case and
        -- named as it was saved; a refusal names what was typed.
        if name ~= "none" then
            local typed = name
            if type(raw) == "string" then
                local asTyped = trim(raw):match("^%S+%s+%S+%s*(.-)$")
                if asTyped ~= nil and trim(asTyped) ~= "" then typed = trim(asTyped) end
            end
            local own = nil
            for _, s in ipairs(Sets.Saved(k.store)) do
                if type(s.name) == "string" and s.name:lower() == name:lower() then
                    if own == nil or s.name == typed then own = s.name end
                end
            end
            if own == nil then return { Sets.NO_OWN:format(typed) }, false end
            name = own
        end
        local map = {}
        local was = get(k.store, "char", Sets.ROLE_OF_PATH)
        if type(was) == "table" then
            for r, n in pairs(was) do map[r] = n end
        end
        if name == "none" then map[role] = nil else map[role] = name end
        local okSet, done = pcall(k.store.set, k.store, "char", Sets.ROLE_OF_PATH, map)
        if not okSet or done ~= true then return { Sets.FAILED }, false end
        if name == "none" then return { Sets.ROLE_NONE:format(role) }, true end
        return { Sets.ROLE_SET:format(role, name) }, true
    end
    if word ~= "save" and word ~= "forget" then return { usage(slash) }, false end
    if more == "" then return { usage(slash) }, false end
    if not goodName(more) then return { Sets.BAD_NAME }, false end
    if not loaded(k) then return { Sets.NOT_LOADED }, false end
    local sets = Sets.Saved(k.store)
    local at = find(sets, more)

    if word == "forget" then
        if not at then return { "You have no set named " .. more .. "." }, false end
        table.remove(sets, at)
        if not save(k, sets) then return { Sets.FAILED }, false end
        return { "Set " .. more .. " forgotten." }, true
    end

    local keys, slots = wornKeys(k.client)
    if keys == nil then return { Sets.CANT_READ }, false end
    if #keys == 0 then return { Sets.NOTHING_WORN }, false end
    if not at and #sets >= Sets.MAX_SETS then return { Sets.TOO_MANY }, false end
    local set = { name = more, items = keys, slots = slots }
    if at then sets[at] = set else sets[#sets + 1] = set end
    if not save(k, sets) then return { Sets.FAILED }, false end
    return { "Set " .. more .. " saved: " .. plural(#keys, "piece", "pieces") .. "." }, true
end

-- Disposition's inSet rule alone, so the tooltip says the set and nothing
-- the other rules would add.
local function inSetRule()
    for _, r in ipairs(ns.Disposition.RULES) do
        if r.key == "inSet" then return r end
    end
    return nil
end

function Sets.TipLines(store, link)
    local key = ns.Items.Key(link)
    if key == nil then return nil end
    local facts = Sets.Facts(store)
    if not facts or not facts[key] then return nil end
    local rule = inSetRule()
    if not rule then return nil end
    local d = ns.Disposition.Decide({ key = key }, { sets = facts, rules = { rule } })
    if type(d) ~= "table" or d.rule ~= "inSet" then return nil end
    return ns.TooltipDisposition.Lines(d)
end

-- A line's colour by its tone, as the gear tooltip colours its lines.
Sets.COLOUR = {
    same = { 1, 1, 1 },
    none = { 0.6, 0.6, 0.6 },
}

-- F-23: a tone's r, g, b. Good and bad are the theme's (blue and orange with
-- the colour-blind setting); the others are this file's.
function Sets.Colour(tone, store)
    local r, g, b = ns.KitTheme.Tone(tone, store)
    if r then return r, g, b end
    local c = Sets.COLOUR[tone] or Sets.COLOUR.none
    return c[1], c[2], c[3]
end

function Sets.Declare(k, diag)
    local api = {}
    local hooked, errors, cancel = false, 0, nil
    local seen = {}
    function api.hooked() return hooked end
    function api.errors() return errors end

    local function run(rest, raw)
        local lines, changed = Sets.Run(k, rest, raw)
        for i = 1, #lines do k.client.print(k.id.title .. ": " .. lines[i]) end
        if changed then ns.Reservations.Changed(k) end
        return changed
    end
    api.run = run

    if diag and type(diag.commands) == "table" then
        diag.commands[Sets.WORD] = run
        if type(diag.help) == "table" then diag.help[Sets.WORD] = Sets.HELP end
    end

    k:Module({
        name = Sets.NAME,
        needs = { "client", "store" },
        provides = { Hooked = api.hooked, Errors = api.errors },
        start = function(ctx)
            -- C-42-keep: Facts reads the game's sets through this client.
            if type(ctx.store) == "table" then clientOf[ctx.store] = ctx.client end
            if type(ctx.client.onItemTooltip) ~= "function" then return end
            local got = ctx.client.onItemTooltip(function(link, add)
                if type(add) ~= "function" then return end
                -- Worked out before anything is added: an error leaves the
                -- tooltip as the game made it.
                local ok, lines = pcall(Sets.TipLines, ctx.store, link)
                if not ok then
                    errors = errors + 1
                    local text = tostring(lines)
                    if not seen[text] and type(k.problems) == "table" then
                        seen[text] = true
                        k.problems:add("gearSets", "tooltip", text)
                    end
                    return
                end
                for i = 1, #(lines or {}) do
                    local r, g, b = Sets.Colour(lines[i].tone, ctx.store)
                    add(lines[i].text, r, g, b)
                end
            end)
            if type(got) == "function" then
                cancel, hooked = got, true
            end
        end,
        stop = function()
            if cancel then cancel() end
            cancel, hooked = nil, false
        end,
    })
    return api
end

-- The addon's own: the word is added and the module declared when this
-- file loads; the tooltip is followed from login.
ns.gearSets = Sets.Declare(ns, ns.diag)
