local _, ns = ...
-- N1, N2, N20 and N5 (P-KEYS slice D): what the rotation key (the easy key,
-- Rotation/KeyFrame.lua) does out of a fight when the rotation has nothing
-- stronger to suggest. Every one of these goes on the key as a secure spell
-- or item attribute (Rotation/Cast.lua) and acts only on the player's own
-- press. Nothing here casts, equips, loots or uses anything; nothing is
-- bound and no macro is made (section 246).
--
--   N1  fishing (rotation.fishing, off by default): the fishing pole from
--       the bags, then a lure on it when it has none (D-19, Flow's
--       Actions.lua :4-5 and :46-48), then Fishing on you; with an enemy
--       targeted, your weapons
--       back first (main hand, then the off hand). A fish on the line is
--       only shown: reeling in is the bobber click.
--   N2  a corpse you targeted (rotation.corpseKey): loot on it is only
--       shown (looting is the corpse click); looted, the key skins it or
--       gathers it (Skinning, Herb Gathering, Mining) on the target.
--       Resurrecting a dead friend is the care key's (Rotation/CareKeys.lua,
--       care.revive), not repeated here.
--   N20 a crafting station (rotation.stationKey): by a forge with ore, the
--       key opens Smelting; by an anvil or forge, Blacksmithing; by a fire,
--       Cooking. Stations are learned when a profession window opens by one
--       (client.tradeSkillRows, then client.tradeSkillTools(index) for
--       each row: a tool you have) and kept in the add-on's own
--       saved data (account learned.keyStations). Until one is learned, a
--       profession trainer you have met stands for the station they work
--       by (Flow's craft:station, Modules/Rotation/Actions.lua :480-499):
--       a Blacksmithing trainer for an anvil and a forge, a Cooking
--       trainer for a fire, read from the places the trainer windows
--       saved (account learned.places.npcs, Nav/ProfSeen.lua). A learned
--       station close enough to know the ground stands the guess for
--       that kind down. Making the count stays the craft bar's own click.
--   N5  a better item in the bags (rotation.upgradeKey): the key equips it
--       only when sure (KA.Sure, §447 F1: a role chosen, the game says you
--       can use it, a clear gain); else it is advice to read, not equipped.
--       Scored with the class pack's own weights (Gear/Verdict.lua), never a
--       second set of role tables. A class buff suggestion is never replaced.
--   A recipe in the bags you have not learned (Flow's bag:learn,
--       Modules/Rotation/Actions.lua): the key uses it — "Learn: <recipe>",
--       or "Bags full: learn <recipe>" when one free slot or none is left.
--       Told the ProfLearn way (UI/ProfLearn.lua): the item's name starts
--       with a recipe prefix and the recipe is not in the recipe book
--       (char learned.facts.recipeBook). No setting: Flow has none.
--   The travel action (Flow's travel:go, Modules/Nav/TravelIcon.lua):
--       the travel module's action for the arrow's current step (a
--       teleport spell or the hearthstone) goes on the key under the
--       actions.travel setting (declared by Nav/Travel.lua, on unless
--       switched off), with no enemy targeted; the hearthstone only
--       while one is in the bags.
--
--   KA.Pick(s, current) -> a suggestion or nil. Only with s.inCombat and
--       s.lockdown both a plain false. Weapons back with an enemy targeted
--       goes over any suggestion; the rest only over a weak one (nothing, a
--       look-only one, or a food, tracking or group step).
--   KA.Fishing(s), KA.WeaponsBack(s), KA.Corpse(s), KA.Station(s),
--   KA.Upgrade(s) -> each one action's suggestion, or nil.
--   KA.Learnables(stacks, nameOf, book) -> the unlearned recipes in the
--       bags: { { id, name, recipe } }, first by item id.
--   KA.LearnStep(s), KA.Travel(s) -> the learn and travel suggestions.
--   KA.Learn(list, pos, kind) -> true when a station is added, else false.
--   KA.LureOf(lines) -> the Fishing bonus of a lure, or nil: an item whose
--       tooltip has a "Use:" line naming the fishing pole and "Fishing by
--       N" (D-19). Flow used a typed list of six item ids with no source;
--       the tooltip is the game's own word for it (lead section 611).
--   KA.StationKind(toolName) -> "anvil", "forge", "fire" or nil.
--   KA.TrainerSpots(npcs, faction) -> the guess spots of the profession
--   trainers in the saved places: { { map, x, y, kind } }, a
--   Blacksmithing trainer giving an anvil and a forge spot, a Cooking
--   trainer a fire spot; another faction's trainer is left out when the
--   faction is known.
--   KA.Read(client, input, pack, role, lockdown) -> s, each read under
--       pcall; a read that fails or gives nothing is not known.
--   KA.Declare(k) -> api; api.input(settings) -> what the driver hands
--       KA.Read each tick (the rows, the stations, the weapons, the
--       trainer places, the recipe book, the travel module's action and
--       its setting).
-- First guesses, not tested in game: the tool names, the reach, the ore
-- ids, the gather spell names.
local KA = {}
ns.KeyActions = KA

KA.NAME = "keyActions"
KA.FISHING = "rotation.fishing"
KA.CORPSE = "rotation.corpseKey"
KA.STATION = "rotation.stationKey"
KA.UPGRADE = "rotation.upgradeKey"
KA.STATIONS_PATH = "learned.keyStations"
-- Section 757 r2 (lead section 1135): the setting's help, no add-on named.
-- The stations are account data (STATIONS_PATH is read as "account").
KA.STATION_HELP = "By a forge with ore the rotation key opens Smelting; by an anvil or forge, Blacksmithing;"
    .. " by a fire, Cooking. Stations are learned when you open a profession window by one, and remembered"
    .. " for all your characters."
KA.WEAPONS_PATH = "state.keyWeapons"
KA.STATIONS_MAX = 200
KA.NPCS_PATH = "learned.places.npcs"
KA.BOOK_PATH = "learned.facts.recipeBook"
-- The recipe prefixes, the same list UI/ProfLearn.lua reads by.
KA.RECIPE_PREFIXES = { "Recipe: ", "Pattern: ", "Plans: ", "Formula: ", "Schematic: ", "Manual: " }
-- The travel key's setting, declared by Nav/Travel.lua (account).
KA.TRAVEL_SETTING = "actions.travel"
-- How near a station counts, as a share of the map (first guess).
KA.REACH = 0.004
-- How near a trainer the guess counts, and how near a learned station
-- must be to stand the guess for its kind down (first guesses, as
-- shares of the map: Flow's 15 and 40 yards beside KA.REACH's 8).
KA.TRAINER_REACH = 0.008
KA.KNOWN_REACH = 0.02
-- The station kinds a profession's trainer stands for until the real
-- one is learned (Flow's trainerSpots: blacksmith trainers work by an
-- anvil and a forge, cooking trainers by a fire).
KA.TRAINER_KINDS = { Blacksmithing = { "anvil", "forge" }, Cooking = { "fire" } }
-- Ores that smelt (first guess: classic copper to thorium).
KA.ORES = { 2770, 2771, 2775, 2772, 2776, 3858, 7911, 10620, 11370 }
-- The profession a corpse needs, and the spell that gathers it (the spell
-- names are a first guess, SD-4).
-- Engineering has no gathering spell: nothing is put on the key.
KA.GATHER_SPELL = { Skinning = "Skinning", Herbalism = "Herb Gathering", Mining = "Mining" }
KA.WEAK = { food = true, track = true, group = true }
KA.SPELLS = { "Fishing", "Skinning", "Herb Gathering", "Mining", "Smelting", "Blacksmithing", "Cooking" }
KA.POLE_CLASS, KA.POLE_SUBCLASS = 2, 20
KA.WEAPON_CLASS = 2
-- §447 F1: the share of what it replaces an item must gain before the key
-- equips it (first guess), and what advice says when it is not sure.
KA.CLEAR = 0.10
KA.NOT_SURE = " (not sure: check it and equip it yourself)"

local function on(s, name) return type(s.on) == "table" and s.on[name] == true end
local function has(t, key) return type(t) == "table" and t[key] == true end

-- Weapons back: the main hand first, then the off hand; only an item in
-- the bags is offered.
function KA.WeaponsBack(s)
    if type(s) ~= "table" or type(s.weapons) ~= "table" then return nil end
    local w, worn = s.weapons, type(s.worn) == "table" and s.worn or {}
    if type(w.main) == "number" and worn.main ~= w.main then
        if has(s.bag, w.main) then
            return { itemId = w.main, step = "weaponsBack", reason = "Your main hand weapon back on" }
        end
        return nil
    end
    if type(w.off) == "number" and worn.off ~= w.off and has(s.bag, w.off) then
        return { itemId = w.off, step = "weaponsBack", reason = "Your off hand back on" }
    end
    return nil
end

function KA.LureOf(lines)
    if type(lines) ~= "table" then return nil end
    for _, l in ipairs(lines) do
        if type(l) == "string" then
            local low = l:lower()
            if low:find("^use:") and low:find("fishing pole", 1, true) then
                local n = tonumber(low:match("fishing by (%d+)"))
                if n and n > 0 then return n end
            end
        end
    end
    return nil
end

function KA.Fishing(s)
    if type(s) ~= "table" or not on(s, "fishing") then return nil end
    if s.channel == "Fishing" then
        return { look = true, step = "fishing", reason = "A fish on the line: click the bobber" }
    end
    if s.pole == true then
        -- D-19: a lure from the bags on the pole first, when the game says
        -- plainly that it has none. Nothing is bought.
        local lure = s.lure
        if s.poleLured == false and type(lure) == "table" and type(lure.id) == "number" then
            local name = type(lure.name) == "string" and lure.name or "the lure"
            return { itemId = lure.id, targetSlot = 16, step = "fishing",
                     reason = "Put " .. name .. " on your fishing pole" }
        end
        if not has(s.known, "Fishing") then return nil end
        return { spell = "Fishing", unit = "player", step = "fishing", reason = "Fish" }
    end
    if s.enemy == true then return nil end
    if type(s.poleBag) == "number" and has(s.bag, s.poleBag) then
        return { itemId = s.poleBag, step = "fishing", reason = "Put your fishing pole on" }
    end
    return nil
end

function KA.Corpse(s)
    if type(s) ~= "table" or not on(s, "corpse") then return nil end
    local c = s.corpse
    if type(c) ~= "table" or c.exists ~= true or c.dead ~= true or c.player ~= false then return nil end
    if c.lootable == true then
        return { look = true, step = "loot", reason = "Loot it: right-click the corpse" }
    end
    if c.lootable ~= false or type(c.needs) ~= "string" then return nil end
    local spell = KA.GATHER_SPELL[c.needs]
    if spell == nil or not has(s.professions, c.needs) or not has(s.known, spell) then return nil end
    return { spell = spell, unit = "target", step = "corpse", reason = spell .. " the corpse" }
end

-- The unlearned recipes among the bag stacks (item ids in any order):
-- an item whose name starts with a recipe prefix, whose recipe (the
-- name past the prefix) the book does not hold. First by item id, as
-- ProfLearn lists them. Flow also left out recipes your skill is too
-- low for, by the tooltip's red lines; the client's line read gives no
-- colours, so that much is not told here.
function KA.Learnables(stacks, nameOf, book)
    local out = {}
    if type(stacks) ~= "table" or type(nameOf) ~= "function" then return out end
    for _, id in ipairs(stacks) do
        if type(id) == "number" then
            local ok, name = pcall(nameOf, id)
            if ok and type(name) == "string" then
                for _, prefix in ipairs(KA.RECIPE_PREFIXES) do
                    if name:sub(1, #prefix) == prefix then
                        local recipe = name:sub(#prefix + 1)
                        if type(book) ~= "table" or book[recipe] == nil then
                            out[#out + 1] = { id = id, name = name, recipe = recipe }
                        end
                        break
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

function KA.LearnStep(s)
    if type(s) ~= "table" or type(s.learn) ~= "table" then return nil end
    if type(s.learn.id) ~= "number" or type(s.learn.recipe) ~= "string" then return nil end
    local head = "Learn: "
    if s.bagsFull == true then head = "Bags full: learn " end
    return { itemId = s.learn.id, step = "learn", reason = head .. s.learn.recipe }
end

-- The travel action on the key (Flow's travel:go): off under the
-- setting, with an enemy targeted, or with no action on this step.
-- The hearthstone only while its count in the bags was read above 0.
function KA.Travel(s)
    if type(s) ~= "table" or s.travelOn == false then return nil end
    local act = s.travel
    if type(act) ~= "table" or s.enemy == true then return nil end
    local text = "Travel"
    if type(act.text) == "string" then text = act.text end
    if act.kind == "spell" and type(act.spell) == "string" then
        return { spell = act.spell, unit = "player", step = "travel", reason = text }
    end
    if act.kind == "hearth" then
        if type(s.stones) ~= "number" or s.stones <= 0 then return nil end
        local item = 6948
        if type(ns.Nav) == "table" and type(ns.Nav.HEARTH_ITEM) == "number" then item = ns.Nav.HEARTH_ITEM end
        return { itemId = item, step = "travel", reason = text }
    end
    return nil
end

local function within(a, b, reach)
    if type(a) ~= "table" or type(b) ~= "table" or a.map ~= b.map then return false end
    if type(a.x) ~= "number" or type(a.y) ~= "number" or type(b.x) ~= "number" or type(b.y) ~= "number" then
        return false
    end
    local dx, dy = a.x - b.x, a.y - b.y
    return dx * dx + dy * dy <= reach * reach
end

local function near(a, b) return within(a, b, KA.REACH) end

-- The guess spots of the profession trainers in the saved places
-- (account learned.places.npcs, the shape Nav/ProfSeen.lua writes:
-- { [name] = { map, x, y, roles = { trainer = true }, trains, factions } }).
-- An entry whose factions are known and do not hold the player's is left
-- out; with the faction not known, the guess stands.
function KA.TrainerSpots(npcs, faction)
    local out = {}
    if type(npcs) ~= "table" then return out end
    for _, e in pairs(npcs) do
        if type(e) == "table" and type(e.roles) == "table" and e.roles.trainer == true
            and type(e.trains) == "table" and type(e.map) == "number"
            and type(e.x) == "number" and type(e.y) == "number" then
            local take = true
            if type(faction) == "string" and type(e.factions) == "table" and next(e.factions) ~= nil
                and e.factions[faction] ~= true then
                take = false
            end
            if take then
                for prof, kinds in pairs(KA.TRAINER_KINDS) do
                    if e.trains[prof] == true then
                        for _, kind in ipairs(kinds) do
                            out[#out + 1] = { map = e.map, x = e.x, y = e.y, kind = kind }
                        end
                    end
                end
            end
        end
    end
    return out
end

function KA.Station(s)
    if type(s) ~= "table" or not on(s, "station") or type(s.stations) ~= "table" then return nil end
    local kinds, known = {}, {}
    for _, st in ipairs(s.stations) do
        if near(st, s.position) then kinds[st.kind] = true end
        if within(st, s.position, KA.KNOWN_REACH) then known[st.kind] = true end
    end
    -- The trainers' guess: a kind a learned station nearby already
    -- answers for is not guessed.
    if type(s.trainers) == "table" then
        for _, spot in ipairs(s.trainers) do
            if known[spot.kind] ~= true and within(spot, s.position, KA.TRAINER_REACH) then
                kinds[spot.kind] = true
            end
        end
    end
    local spell
    if kinds.forge and has(s.known, "Smelting") and (s.hasOre == true or not has(s.known, "Blacksmithing")) then
        spell = "Smelting"
    elseif (kinds.anvil or kinds.forge) and has(s.known, "Blacksmithing") then
        spell = "Blacksmithing"
    elseif kinds.fire and has(s.known, "Cooking") then
        spell = "Cooking"
    end
    if spell == nil or s.window == spell then return nil end
    return { spell = spell, unit = "player", step = "station", reason = "Open " .. spell }
end

function KA.Upgrade(s)
    if type(s) ~= "table" or not on(s, "upgrade") or type(s.upgrade) ~= "table" then return nil end
    local id = s.upgrade.itemId
    if type(id) ~= "number" or id <= 0 or id % 1 ~= 0 then return nil end
    local text = "Equip a better item"
    if type(s.upgrade.text) == "string" then text = s.upgrade.text end
    -- §447 F1: only a sure upgrade (KA.Sure) goes on the key; any other is
    -- advice to read, as Flow's advisor gave it, and nothing is equipped.
    if s.upgrade.sure ~= true then
        return { look = true, step = "upgradeAdvice", reason = text .. KA.NOT_SURE }
    end
    return { itemId = id, step = "upgrade", reason = text }
end

-- §447 F1: sure only with a role chosen (the pack's weights for it), the
-- game's own yes that you can use it (not the pack's first guess), an
-- upgrade verdict, and a gain of KA.CLEAR or more over what it replaces (an
-- empty slot counts as clear). detail is GearVerdict.Lines' second answer.
function KA.Sure(detail, byRole)
    if byRole ~= true or type(detail) ~= "table" then return false end
    local use, r = detail.use, detail.result
    if type(use) ~= "table" or use.can ~= true or use.source ~= "client" then return false end
    if type(r) ~= "table" or r.verdict ~= "upgrade" or type(r.delta) ~= "number" or r.delta <= 0 then return false end
    if type(r.against) ~= "number" or r.against <= 0 then return true end
    return r.delta / r.against >= KA.CLEAR
end

local function weak(current)
    if current == nil then return true end
    if type(current) ~= "table" then return false end
    return current.look == true or (type(current.step) == "string" and KA.WEAK[current.step] == true)
end

function KA.Pick(s, current)
    if type(s) ~= "table" or s.inCombat ~= false or s.lockdown ~= false then return nil end
    -- §447 F1: the class pack's buffs (Righteous Fury, an aura, a blessing)
    -- come before any of the key's actions, whatever their step.
    if type(current) == "table" and current.kind == "buff" then return nil end
    local w = type(s.weapons) == "table" and s.weapons or {}
    if s.pole == true and s.enemy == true and (on(s, "fishing") or w.pending == true) then
        return KA.WeaponsBack(s)
    end
    if not weak(current) then return nil end
    local got = KA.Corpse(s)
    if got then return got end
    if on(s, "fishing") then
        got = KA.Fishing(s)
    elseif w.pending == true then
        got = KA.WeaponsBack(s)
    end
    if got then return got end
    got = KA.LearnStep(s)
    if got then return got end
    got = KA.Station(s)
    if got then return got end
    got = KA.Travel(s)
    if got then return got end
    got = KA.Upgrade(s)
    -- Advice (look only) shows only when nothing else is suggested.
    if got and got.look == true and current ~= nil then return nil end
    return got
end

function KA.Learn(list, pos, kind)
    if type(list) ~= "table" or type(kind) ~= "string" or type(pos) ~= "table" then return false end
    if type(pos.map) ~= "number" or type(pos.x) ~= "number" or type(pos.y) ~= "number" then return false end
    for _, st in ipairs(list) do
        if st.kind == kind and near(st, pos) then return false end
    end
    list[#list + 1] = { map = pos.map, x = pos.x, y = pos.y, kind = kind }
    while #list > KA.STATIONS_MAX do table.remove(list, 1) end
    return true
end

function KA.StationKind(name)
    if type(name) ~= "string" then return nil end
    local low = string.lower(name)
    if low:find("anvil", 1, true) then return "anvil" end
    if low:find("forge", 1, true) then return "forge" end
    if low:find("fire", 1, true) then return "fire" end
    return nil
end

-- The reads ----------------------------------------------------------------

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

local function idOf(item)
    if type(item) == "number" then return item end
    if ns.Items and type(ns.Items.Id) == "function" then
        local ok, id = pcall(ns.Items.Id, item)
        if ok and type(id) == "number" then return id end
    end
    return nil
end

local function infoOf(client, id)
    local info = ask(client, "itemInfo", id)
    if type(info) ~= "table" then return nil end
    return info
end

-- The first better item in the bags for your role (else any role the pack
-- has weights for), or nil.
local function upgradeOf(client, links, skip, pack, role)
    local class = ask(client, "class")
    local level = ask(client, "level")
    local byRole = type(pack) == "table" and type(pack.weights) == "table" and type(pack.weights[role]) == "table"
    for _, link in ipairs(links) do
        local id = idOf(link)
        if id and not skip[id] then
            local lines, detail
            if byRole then
                local gear = ask(client, "gear", link)
                local ok, got, more = pcall(ns.GearVerdict.Lines, gear, { pack = pack, role = role, level = level })
                if ok then lines, detail = got, more end
            elseif type(class) == "string" and type(pack) == "table" then
                local ok, got = pcall(ns.GearTooltipModule.Lines, client, { [class] = pack }, link)
                if ok then lines = got end
            end
            for _, line in ipairs(type(lines) == "table" and lines or {}) do
                if type(line) == "table" and line.tone == "good" then
                    return { itemId = id, text = line.text, sure = KA.Sure(detail, byRole) }
                end
            end
        end
    end
    return nil
end

local function signature(links, worn, role)
    local parts = {}
    for _, link in ipairs(links) do parts[#parts + 1] = tostring(link) end
    table.sort(parts)
    local wornParts = {}
    for slot, link in pairs(type(worn) == "table" and worn or {}) do
        wornParts[#wornParts + 1] = tostring(slot) .. "=" .. tostring(link)
    end
    table.sort(wornParts)
    return table.concat(parts, ";") .. "|" .. table.concat(wornParts, ";") .. "|" .. tostring(role)
end

-- Keeps the weapons you wore before the pole went on (state only: what the
-- key puts back; nothing is equipped here).
local function remember(client, s, w)
    if type(w) ~= "table" then return end
    local worn = s.worn
    if s.wornRead ~= true then return end
    if s.pole ~= true and w.pending == true and worn.main == w.main
        and (w.off == nil or worn.off == w.off) then
        w.pending = nil
    end
    if s.pole ~= true and w.pending ~= true and type(worn.main) == "number" then
        w.main = worn.main
        w.off = nil
        if type(worn.off) == "number" then
            -- A weapon in the off hand would be equipped to the main hand by
            -- the item press: only a shield or held item is remembered.
            local info = infoOf(client, worn.off)
            if type(info) == "table" and type(info.classID) == "number" and info.classID ~= KA.WEAPON_CLASS then
                w.off = worn.off
            end
        end
    end
    if s.pole == true and on(s, "fishing") and type(w.main) == "number" then w.pending = true end
end

function KA.Read(client, input, pack, role, lockdown)
    if type(input) ~= "table" then input = {} end
    local s = { lockdown = lockdown, on = {}, known = {}, bag = {}, worn = {}, weapons = {},
                professions = {}, stations = {}, trainers = {} }
    if type(input.on) == "table" then
        for _, name in ipairs({ "fishing", "corpse", "station", "upgrade" }) do s.on[name] = input.on[name] == true end
    end
    if type(input.stations) == "table" then s.stations = input.stations end
    local combat = ask(client, "inCombat")
    if type(combat) == "boolean" then s.inCombat = combat end
    if s.inCombat ~= false or lockdown ~= false then return s end

    local target = ask(client, "target")
    s.enemy = type(target) == "table" and target.exists == true and target.hostile == true and target.dead ~= true
    s.pole = ask(client, "fishingPole") == true

    local links, skip = {}, {}
    local stacks = {}
    local lureBonus
    local rows = ask(client, "bagItems")
    for _, row in ipairs(type(rows) == "table" and rows or {}) do
        local id = type(row) == "table" and idOf(row.item)
        if id and (type(row.count) ~= "number" or row.count > 0) and not s.bag[id] then
            s.bag[id] = true
            stacks[#stacks + 1] = id
            if type(row.item) == "string" then links[#links + 1] = row.item else links[#links + 1] = "item:" .. id end
            local info = infoOf(client, id)
            if s.poleBag == nil and type(info) == "table" and info.classID == KA.POLE_CLASS
                and info.subclassID == KA.POLE_SUBCLASS then
                s.poleBag = id
                skip[id] = true
            end
            -- D-19: the best lure in the bags, by its own tooltip.
            if s.on.fishing and s.pole == true then
                local bonus = KA.LureOf(ask(client, "itemLines", id))
                if bonus and (lureBonus == nil or bonus > lureBonus or (bonus == lureBonus and id < s.lure.id)) then
                    local name
                    if type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
                        name = info.name
                    end
                    s.lure, lureBonus = { id = id, name = name }, bonus
                end
            end
        end
    end
    -- D-19: whether the main hand (the pole) has an enchant: only a plain
    -- answer counts; not read is nil, never "no lure".
    if s.on.fishing and s.pole == true then
        local we = ask(client, "weaponEnchant")
        local main
        if type(we) == "table" then main = we.main end
        if type(main) == "table" and type(main.has) == "boolean" then s.poleLured = main.has end
    end
    local channel = ask(client, "channel")
    if type(channel) == "table" and type(channel.name) == "string" then s.channel = channel.name end

    for _, name in ipairs(KA.SPELLS) do
        local id = ask(client, "spellId", name)
        local row = type(id) == "number" and ask(client, "spell", id)
        s.known[name] = type(row) == "table" and row.known == true
    end

    local worn = ask(client, "wornLinks")
    if type(worn) == "table" then
        s.wornRead = true
        s.worn.main = idOf(worn[16]) or false
        s.worn.off = idOf(worn[17]) or false
    end
    remember(client, s, input.weapons)
    if type(input.weapons) == "table" then
        s.weapons = { main = input.weapons.main, off = input.weapons.off, pending = input.weapons.pending }
        if type(s.weapons.main) == "number" then skip[s.weapons.main] = true end
        if type(s.weapons.off) == "number" then skip[s.weapons.off] = true end
    end

    -- The learn action: the first unlearned recipe in the bags, and
    -- whether the bags are nearly full (one free slot in all, or none:
    -- Flow's freeSlots <= 1 over c.bags' per-bag free counts).
    local learn = KA.Learnables(stacks, function(id)
        local info = infoOf(client, id)
        if type(info) == "table" then return info.name end
        return nil
    end, input.book)
    if learn[1] then s.learn = learn[1] end
    local bags = ask(client, "bags")
    if type(bags) == "table" then
        local free = 0
        for _, row in ipairs(bags) do
            if type(row) == "table" and type(row.free) == "number" then free = free + row.free end
        end
        s.bagsFull = free <= 1
    end
    -- The travel action, as the travel module last kept it, and the
    -- hearthstone's count when the action is the stone.
    if type(input.travel) == "table" then s.travel = input.travel end
    s.travelOn = input.travelOn ~= false
    if type(s.travel) == "table" and s.travel.kind == "hearth" then
        local n = ask(client, "itemCount", 6948)
        if type(n) == "number" then s.stones = n end
    end
    if s.on.corpse then s.corpse = ask(client, "targetCorpse") end
    local professions = ask(client, "professions")
    if type(professions) == "table" then s.professions = professions end
    if s.on.station then
        s.position = ask(client, "position")
        s.trainers = KA.TrainerSpots(input.npcs, ask(client, "faction"))
        s.hasOre = false
        for _, ore in ipairs(KA.ORES) do
            local n = ask(client, "itemCount", ore)
            if type(n) == "number" and n > 0 then
                s.hasOre = true
                break
            end
        end
        local window = ask(client, "tradeSkillRows")
        if type(window) == "table" and type(window.name) == "string" then s.window = window.name end
    end
    if s.on.upgrade and s.pole ~= true then
        local cache = type(input.cache) == "table" and input.cache or {}
        local sig = signature(links, worn, role)
        if cache.sig ~= sig then
            cache.sig, cache.value = sig, upgradeOf(client, links, skip, pack, role)
        end
        s.upgrade = cache.value
    end
    return s
end

-- The module -------------------------------------------------------------

function KA.Declare(k)
    local api = {}
    local state = { stations = {}, weapons = {}, cache = {}, npcs = {} }
    local storeRef

    -- The places the trainer windows saved, read fresh when a store is
    -- known (a trainer met this session counts at once); before the
    -- module starts, or when the read fails, the copy kept from start.
    local function npcsOf()
        if storeRef then
            local ok, list = pcall(storeRef.table, storeRef, "account", KA.NPCS_PATH)
            if ok and type(list) == "table" then
                state.npcs = list
            end
        end
        return state.npcs
    end

    -- The recipe book, read fresh the same way (a recipe learned this
    -- session stops being offered at once); nil when not read. Read
    -- with store:get, never store:table: the book's nil is a meaning
    -- of its own ("no profession window read yet", Items/RecipeBook.lua),
    -- and store:table would write an empty book where none was read.
    local function bookOf()
        if storeRef then
            local ok, book = pcall(storeRef.get, storeRef, "char", KA.BOOK_PATH)
            if ok and type(book) == "table" then return book end
        end
        return nil
    end

    -- The travel module's kept action for the arrow's current step.
    local function travelOf()
        if type(k.use) ~= "function" then return nil end
        local ok, travel = pcall(k.use, "travel")
        if not ok or type(travel) ~= "table" or type(travel.Action) ~= "function" then return nil end
        local okA, action = pcall(travel.Action)
        if okA and type(action) == "table" then return action end
        return nil
    end

    function api.input(settings)
        if type(settings) ~= "table" or type(settings.get) ~= "function" then return nil end
        return {
            on = {
                fishing = settings:get(KA.FISHING) == true,
                corpse = settings:get(KA.CORPSE) ~= false,
                station = settings:get(KA.STATION) ~= false,
                upgrade = settings:get(KA.UPGRADE) ~= false,
            },
            stations = state.stations, weapons = state.weapons, cache = state.cache,
            npcs = npcsOf(), book = bookOf(), travel = travelOf(),
            travelOn = settings:get(KA.TRAVEL_SETTING) ~= false,
        }
    end

    -- A profession window opened: each tool it says you are by is learned
    -- where you stand. State only; nothing acts.
    local function learn(ctx)
        if ctx.settings:get(KA.STATION) == false then return end
        local window = ask(ctx.client, "tradeSkillRows")
        if type(window) ~= "table" or type(window.rows) ~= "table" then return end
        local pos = ask(ctx.client, "position")
        for _, row in ipairs(window.rows) do
            local tools = type(row) == "table" and ask(ctx.client, "tradeSkillTools", row.index) or nil
            if type(tools) == "table" then
                for _, tool in ipairs(tools) do
                    if type(tool) == "table" and tool.has == true then
                        KA.Learn(state.stations, pos, KA.StationKind(tool.name))
                    end
                end
            end
        end
    end

    k:Module({
        name = KA.NAME,
        needs = { "client", "store", "bus" },
        settings = { {
            key = KA.FISHING, scope = "char", type = "bool", default = false,
            label = "The key fishes",
            help = "Out of a fight, the rotation key puts your fishing pole on and casts Fishing. With an enemy targeted it puts your weapons back first. Reeling in stays the bobber click.",
            group = "combat.rotation", synonyms = { "fishing", "fish", "pole", "lure", "weapons", "easy key" },
        }, {
            key = KA.CORPSE, scope = "char", type = "bool", default = true,
            label = "The key skins or gathers a looted corpse",
            help = "Out of a fight, with a looted corpse targeted, the rotation key casts Skinning, Herb Gathering or Mining on it. Loot still on it is only shown: looting stays the corpse click.",
            group = "combat.rotation", synonyms = { "skinning", "skin", "loot", "corpse", "herbalism", "mining", "gather", "easy key" },
        }, {
            key = KA.STATION, scope = "char", type = "bool", default = true,
            label = "The key opens your profession by a station",
            help = KA.STATION_HELP,
            group = "combat.rotation", synonyms = { "forge", "anvil", "smelting", "blacksmithing", "cooking", "campfire", "station", "craft", "easy key" },
        }, {
            key = KA.UPGRADE, scope = "char", type = "bool", default = true,
            label = "The key equips a better item from your bags",
            help = "Out of a fight, the rotation key equips an item from your bags that is an upgrade by your class's own weights. Never in a fight.",
            group = "combat.rotation", synonyms = { "upgrade", "equip", "gear", "better item", "bags", "easy key" },
        } },
        provides = { Input = api.input },
        start = function(ctx)
            local store = ctx.store or k.store
            storeRef = store
            local okS, list = pcall(store.table, store, "account", KA.STATIONS_PATH)
            if okS and type(list) == "table" then state.stations = list else state.stations = {} end
            local okN, npcs = pcall(store.table, store, "account", KA.NPCS_PATH)
            if okN and type(npcs) == "table" then state.npcs = npcs else state.npcs = {} end
            local okW, weapons = pcall(store.table, store, "char", KA.WEAPONS_PATH)
            if okW and type(weapons) == "table" then state.weapons = weapons else state.weapons = {} end
            state.cache = {}
            ctx.bus:on(KA.NAME, "TRADE_SKILL_SHOW", function() learn(ctx) end)
            ctx.bus:on(KA.NAME, "TRADE_SKILL_UPDATE", function() learn(ctx) end)
            -- The bags changed or item data arrived: the upgrade is read again.
            ctx.bus:on(KA.NAME, "BAG_UPDATE_DELAYED", function() state.cache = {} end)
            ctx.bus:on(KA.NAME, "GET_ITEM_INFO_RECEIVED", function() state.cache = {} end)
        end,
        stop = function() state = { stations = {}, weapons = {}, cache = {}, npcs = {} } storeRef = nil end,
    })
    return api
end

ns.keyActions = KA.Declare(ns)
